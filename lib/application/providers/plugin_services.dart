import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/plugins/plugin_worker.dart';
import '../../domain/entities/plugin_models.dart';
import 'homework_controller.dart';
import 'plugin_controller.dart';

final workerLauncherProvider = Provider<WorkerLauncher>(
  (_) => NodePluginWorker.launch,
);
final pluginServicesProvider =
    NotifierProvider<PluginServices, Map<String, String>>(PluginServices.new);
final pluginNoticesProvider = StreamProvider<String>(
  (ref) => ref.watch(pluginServicesProvider.notifier).notices,
);

class _Instance {
  _Instance(this.plugin, this.spec);
  final ZuoyetiePluginManifest plugin;
  final PluginServiceSpec spec;
  String get key => plugin.fullPageKey(spec.id);
  PluginWorker? worker;
  Timer? timer;
  bool busy = false;
  String? next;
  DateTime? lastNotice;
  int messages = 0;
  DateTime window = DateTime.now();
}

/// Owned by the application's ProviderScope, independent of the page being shown.
class PluginServices extends Notifier<Map<String, String>> {
  final _instances = <String, _Instance>{};
  final _notices = StreamController<String>.broadcast();
  Stream<String> get notices => _notices.stream;
  final _failures = <String, String>{};
  Future<void> _stopping = Future.value();
  bool _closed = false;

  @override
  Map<String, String> build() {
    final controller = ref.read(pluginControllerProvider.notifier);
    controller.serviceCommand = command;
    ref.onDispose(() {
      if (controller.serviceCommand == command) {
        controller.serviceCommand = null;
      }
    });
    ref.listen(pluginControllerProvider, (old, value) {
      _sync();
      if (old != null && !identical(old.settingsMap, value.settingsMap)) {
        for (final instance in _instances.values) {
          final id = instance.plugin.id;
          if (jsonEncode(old.settingsMap[id]) !=
              jsonEncode(value.settingsMap[id])) {
            _queue(instance, 'settings');
          }
        }
      }
    });
    ref.listen(homeworkControllerProvider, (old, value) {
      _sync();
      if (old == null) return;
      for (final i in _instances.values) {
        final p = i.plugin;
        if (old.activeDate != value.activeDate ||
            (p.hasPermission('homework:read') &&
                old.db.days != value.db.days) ||
            (p.hasPermission('checkin:read') &&
                old.db.checkin != value.db.checkin) ||
            (p.hasPermission('subjects:read') &&
                old.db.subjects != value.db.subjects) ||
            (p.hasPermission('theme:read') &&
                old.db.prefs.theme != value.db.prefs.theme)) {
          _queue(i, 'context');
        }
      }
    });
    ref.onDispose(() {
      unawaited(shutdown());
      unawaited(_notices.close());
    });
    scheduleMicrotask(_sync);
    return const {};
  }

  Future<void> shutdown() {
    _closed = true;
    for (final i in _instances.values.toList()) {
      _stop(i);
    }
    return _stopping;
  }

  String? _blocked(ZuoyetiePluginManifest p) {
    final reg = ref.read(pluginControllerProvider);
    final hw = ref.read(homeworkControllerProvider);
    if (!reg.loaded || !hw.loaded) return '等待加载';
    if (!reg.isEnabled(p) || !reg.plugins.contains(p)) return '已停用';
    if (p.sourceDir == null ||
        p.runtimeScript == null ||
        !p.hasPermission('timer:schedule')) {
      return '未授权后台服务';
    }
    if (!hw.db.control.isActive &&
        reg.settingsMap[p.id]?['__hostServiceVersion'] != p.version) {
      return '等待后台授权';
    }
    return ref
        .read(pluginControllerProvider.notifier)
        .nodeDenial(p, hw.db)
        ?.notice;
  }

  bool _startupSent = false;

  void _sync() {
    if (_closed) return;
    final reg = ref.read(pluginControllerProvider);
    final hw = ref.read(homeworkControllerProvider);
    if (!_startupSent && reg.loaded && hw.loaded) {
      _startupSent = true;
      unawaited(ref.read(pluginControllerProvider.notifier).emitAfterHook(
          event: 'app.onStartup', payload: const {}, db: hw.db, activeDate: hw.activeDate));
    }
    final next = <String, String>{};
    for (final i in _instances.values.toList()) {
      if (_blocked(i.plugin) != null) _stop(i);
    }
    for (final p in reg.enabledPlugins) {
      if (p.backgroundServices.isEmpty) continue;
      final denied = _blocked(p);
      for (final spec in p.backgroundServices) {
        final key = p.fullPageKey(spec.id);
        if (denied != null) {
          next[key] = denied;
          _failures.remove(key);
        } else if (_failures.containsKey(key)) {
          next[key] = _failures[key]!;
        } else if (!_instances.containsKey(key)) {
          final i = _Instance(p, spec);
          _instances[key] = i;
          next[key] = '启动中';
          unawaited(_start(i));
        } else {
          next[key] = state[key] ?? '启动中';
        }
      }
    }
    _failures.removeWhere((k, _) => !next.containsKey(k));
    if (next.length != state.length ||
        next.keys.any((k) => state[k] != next[k])) {
      state = next;
    }
  }

  bool _live(_Instance i) =>
      !_closed && identical(_instances[i.key], i) && _blocked(i.plugin) == null;
  void _stop(_Instance i) {
    _instances.remove(i.key);
    i.timer?.cancel();
    final worker = i.worker;
    if (worker != null) {
      _stopping = Future.wait([_stopping, worker.stop()])
          .then<void>((_) {})
          .catchError((_) {});
    }
  }

  bool canRetry(String key) => _failures.containsKey(key);
  void retry(String key) {
    _failures.remove(key);
    _sync();
  }

  void _fail(_Instance i, String reason) {
    if (!_live(i)) return;
    _stop(i);
    _failures[i.key] = reason;
    state = {...state, i.key: reason};
  }

  Future<void> _start(_Instance i) async {
    try {
      await _stopping;
      if (!_live(i)) return;
      final p = i.plugin,
          control = ref.read(homeworkControllerProvider).db.control;
      if (control.isActive) {
        final valid = await ref
            .read(pluginRepositoryProvider)
            .verifyManagedPluginIntegrity(
              p.id,
              control.installedManagedPluginShas[p.id]!,
            );
        if (!_live(i)) return;
        if (!valid) {
          _fail(i, '集控文件校验失败');
          return;
        }
      }
      final worker = await ref.read(workerLauncherProvider)(
        p,
        i.spec,
        (msg) => _publish(i, msg),
        (why) => _fail(i, why),
      );
      if (!_live(i)) {
        await worker.stop();
        return;
      }
      i.worker = worker;
      await _send(i, 'start');
      if (!_live(i)) return;
      state = {...state, i.key: '运行中'};
      if (i.spec.intervalSec > 0 && p.hasPermission('timer:schedule')) {
        i.timer = Timer.periodic(
          Duration(seconds: i.spec.intervalSec),
          (_) => _queue(i, 'tick'),
        );
      }
    } catch (_) {
      _fail(i, '启动失败，请检查 Node.js 和插件脚本');
    }
  }

  void _queue(_Instance i, String event) {
    if (!_live(i) || i.worker == null) return;
    if (i.busy) {
      i.next = event;
      return;
    }
    unawaited(_send(i, event));
  }

  Future<PluginActionResult> command(
    ZuoyetiePluginManifest plugin,
    Map<String, dynamic> params,
  ) async {
    final id = params['serviceId'];
    final i = id is String ? _instances[plugin.fullPageKey(id)] : null;
    if (i == null || i.plugin != plugin || !_live(i) || i.worker == null) {
      return const PluginActionResult(
        isError: true,
        notice: '后台服务未启动，请检查插件权限和服务状态',
      );
    }
    if (i.busy) {
      return const PluginActionResult(
        isError: true,
        notice: '后台服务正在处理上一个请求，请稍后重试',
      );
    }
    await _send(i, 'command', params);
    return _live(i)
        ? const PluginActionResult()
        : const PluginActionResult(isError: true, notice: '后台服务已停止');
  }

  Future<void> _send(
    _Instance i,
    String event, [
    Map<String, dynamic> params = const {},
  ]) async {
    i.busy = true;
    try {
      final hw = ref.read(homeworkControllerProvider);
      final data = ref
          .read(pluginControllerProvider.notifier)
          .runtimePayloadFor(i.plugin, hw.db, hw.activeDate, params);
      await i.worker!.send(event, data);
    } catch (_) {
      _fail(i, '服务响应超时或通信中断');
    } finally {
      i.busy = false;
      final next = i.next;
      i.next = null;
      if (next != null) _queue(i, next);
    }
  }

  void _publish(_Instance i, Map<String, dynamic> msg) {
    if (!_live(i)) return;
    final now = DateTime.now();
    if (now.difference(i.window).inSeconds >= 1) {
      i.window = now;
      i.messages = 0;
    }
    if (++i.messages > 10) {
      _fail(i, '服务消息过于频繁');
      return;
    }
    final p = i.plugin,
        patch = msg['storagePatches'],
        cardUpdates = msg['boardCardUpdates'],
        slotUpdates = msg['uiSlotUpdates'],
        overrideUpdates = msg['uiOverrideUpdates'],
        notice = msg['notice'];
    if (patch is Map<String, dynamic> &&
        patch.isNotEmpty &&
        p.hasPermission('storage:kv')) {
      unawaited(
        ref
            .read(pluginControllerProvider.notifier)
            .applyServiceStorage(p, patch)
            .catchError((_) {
              _fail(i, '服务存储失败');
            }),
      );
    }
    if (cardUpdates is Map<String, dynamic> &&
        cardUpdates.isNotEmpty &&
        p.hasPermission('board:widget')) {
      ref
          .read(pluginControllerProvider.notifier)
          .applyServiceBoardCards(p, cardUpdates);
    }
    if (slotUpdates is Map<String, dynamic> &&
        slotUpdates.isNotEmpty &&
        p.hasPermission('ui:slots')) {
      ref
          .read(pluginControllerProvider.notifier)
          .applyServiceUiSlots(p, slotUpdates);
    }
    if (overrideUpdates is Map<String, dynamic> &&
        overrideUpdates.isNotEmpty &&
        p.hasPermission('ui:override')) {
      ref
          .read(pluginControllerProvider.notifier)
          .applyServiceUiOverrides(p, overrideUpdates);
    }
    if (notice is String &&
        notice.isNotEmpty &&
        notice.length <= 300 &&
        p.hasPermission('ui:notify') &&
        (i.lastNotice == null ||
            now.difference(i.lastNotice!).inSeconds >= 10)) {
      i.lastNotice = now;
      _notices.add('${p.name} · $notice');
    }
  }
}
