import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../domain/entities/plugin_models.dart';

/// One long-lived process per service, with ordered, acknowledged JSON lines.
/// The worker may also publish unsolicited updates while idle.
abstract interface class PluginWorker {
  Future<void> send(String event, Map<String, dynamic> payload);
  Future<void> stop();
}

typedef WorkerLauncher = Future<PluginWorker> Function(
  ZuoyetiePluginManifest plugin,
  PluginServiceSpec service,
  void Function(Map<String, dynamic>) publish,
  void Function(String) failed,
);

class NodePluginWorker implements PluginWorker {
  NodePluginWorker._(this._process, this._publish, this._failed) {
    _process.stdin.encoding = utf8;
    unawaited(
      _process.stdin.done.catchError((_) {
        _fail('服务输入流已关闭');
      }),
    );
    _process.stderr.listen((_) {}, onError: (_) {});
    _process.stdout.listen(
      _read,
      onDone: () => _fail('服务已退出'),
      onError: (_) => _fail('服务输出流异常'),
    );
  }

  static Future<PluginWorker> launch(
    ZuoyetiePluginManifest plugin,
    PluginServiceSpec spec,
    void Function(Map<String, dynamic>) publish,
    void Function(String) failed,
  ) async {
    final root = await Directory(plugin.sourceDir!).resolveSymbolicLinks();
    final script = await File(p.join(root, plugin.runtimeScript!))
        .resolveSymbolicLinks();
    if (!p.isWithin(root, script)) throw const FormatException('脚本必须位于插件目录内');
    final process = await Process.start('node', [
      script,
      '--service',
      spec.id,
    ], workingDirectory: root);
    return NodePluginWorker._(process, publish, failed);
  }

  final Process _process;
  final void Function(Map<String, dynamic>) _publish;
  final void Function(String) _failed;
  final _line = <int>[];
  Completer<void>? _pending;
  int _seq = 0;
  bool _closed = false;

  void _fail(String message) {
    if (_closed) return;
    _failed(message);
    unawaited(stop());
  }

  void _read(List<int> chunk) {
    try {
      for (final byte in chunk) {
        if (_closed) return;
        if (byte != 10) {
          if (_line.length >= 65536) throw const FormatException();
          _line.add(byte);
          continue;
        }
        final msg = jsonDecode(utf8.decode(_line));
        _line.clear();
        if (msg is! Map<String, dynamic>) throw const FormatException();
        if (msg.containsKey('ack')) {
          if (msg['ack'] != _seq || _pending == null) {
            throw const FormatException();
          }
          _pending!.complete();
          _pending = null;
        }
        if (msg.containsKey('storagePatches') ||
            msg.containsKey('notice') ||
            msg.containsKey('boardCardUpdates') ||
            msg.containsKey('uiSlotUpdates') ||
            msg.containsKey('uiOverrideUpdates')) {
          _publish(msg);
        }
      }
    } catch (_) {
      _fail('服务返回了无效或过长的消息');
    }
  }

  @override
  Future<void> send(String event, Map<String, dynamic> payload) async {
    if (_closed || _pending != null) throw StateError('服务不可用');
    final ack = Completer<void>();
    _pending = ack;
    _process.stdin.writeln(
      jsonEncode({'seq': ++_seq, 'event': event, 'payload': payload}),
    );
    await ack.future.timeout(const Duration(seconds: 5));
  }

  Future<void>? _stopping;
  @override
  Future<void> stop() => _stopping ??= _shutdown();

  Future<void> _shutdown() async {
    _closed = true;
    _pending?.complete();
    _pending = null;
    try {
      _process.stdin.writeln(jsonEncode({'event': 'stop'}));
      unawaited(_process.stdin.close().catchError((_) {}));
      await _process.exitCode.timeout(const Duration(seconds: 1));
    } catch (_) {
      _process.kill(ProcessSignal.sigkill);
    }
  }
}
