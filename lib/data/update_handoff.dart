import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../core/constants/app_constants.dart';

String get installType =>
    !kIsWeb && Platform.isLinux && Platform.resolvedExecutable.startsWith('/opt/')
    ? 'deb → 用户目录'
    : '用户目录';
bool get startedByUpdater =>
    !kIsWeb && (Platform.environment['ZUOYETIE_HEALTH'] ?? '').isNotEmpty;
/// Continuous idle duration required before an automatic update restarts the board
/// when the active policy waits for an idle classroom (`idle` / `window` / `startup`).
const Duration kBoardIdleRestartDelay = Duration(minutes: 2);

Stopwatch? _lastInput;
void recordBoardInput() => _lastInput = Stopwatch()..start();
void resetBoardInputForTest() => _lastInput = null;

/// Remaining idle wait time before background auto-restart is allowed.
Duration boardIdleRemaining([Duration delay = kBoardIdleRestartDelay]) {
  if (_lastInput == null) return Duration.zero;
  final left = delay - _lastInput!.elapsed;
  return left.isNegative ? Duration.zero : left;
}

bool get boardInUse => boardIdleRemaining() > Duration.zero;
bool _marking = false;
Future<void> markBoardHealthy() async {
  if (_marking || !startedByUpdater) return;
  _marking = true;
  if (Platform.environment['ZUOYETIE_EXPECTED_VERSION'] !=
      AppConstants.appVersion) {
    return;
  }
  await Future<void>.delayed(const Duration(seconds: 3));
  await File(Platform.environment['ZUOYETIE_HEALTH']!)
      .writeAsString(AppConstants.appVersion, flush: true);
}

bool _handingOff = false;
Future<bool> hasPreviousVersion(String version) async {
  if (kIsWeb) return false;
  final previous = Platform.isLinux
      ? p.join(
          Platform.environment['HOME']!,
          '.local',
          'share',
          'zuoyetie',
          'app.prev',
        )
      : '${p.dirname(Platform.resolvedExecutable)}.prev';
  final marker = File(p.join(previous, '.version'));
  return await marker.exists() &&
      (await marker.readAsString()).trim() == version;
}

/// Only exit after the independent helper has opened our PID and checked the file.
/// Keep user-controlled paths out of command syntax on both platforms.
Future<void> prepareInstaller(
  String package, {
  required String sha256,
  required String version,
  bool rollback = false,
}) async {
  if (kIsWeb) throw UnsupportedError('Web 不支持本地安装器');
  if (_handingOff) throw StateError('已有更新正在进行');
  _handingOff = true;
  try {
    final win = Platform.isWindows;
    if (!win && !Platform.isLinux) throw UnsupportedError('不支持的平台');
    final script = (await rootBundle.loadString(
      win ? 'assets/update/wait.ps1' : 'assets/update/wait.sh',
    )).replaceAll('\r\n', '\n').replaceFirst('\uFEFF', '');
    final env = <String, String>{
      'ZUOYETIE_TARGET': version,
      'ZUOYETIE_CURRENT': AppConstants.appVersion,
      'ZUOYETIE_SHA256': sha256,
      'ZUOYETIE_ROLLBACK': rollback ? '1' : '0',
      'ZUOYETIE_PARENT': '$pid',
      'ZUOYETIE_PACKAGE': File(package).absolute.path,
      'ZUOYETIE_APP_DIR': File(Platform.resolvedExecutable)
          .absolute
          .parent
          .path,
    };

    if (win) {
      await _prepareWindowsInstaller(script, env);
      return;
    }

    final helper = await Process.start(
      '/bin/sh',
      ['-c', script],
      mode: ProcessStartMode.detachedWithStdio,
      workingDirectory: Directory.systemTemp.path,
      environment: env,
    );
    await helper.stdin.close();
    final errBuf = StringBuffer();
    final errSub = helper.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen((chunk) {
          if (errBuf.length < 4096) errBuf.write(chunk);
        });
    String? ready;
    try {
      await for (final line
          in helper.stdout
              .transform(const Utf8Decoder(allowMalformed: true))
              .transform(const LineSplitter())
              .timeout(const Duration(minutes: 3))) {
        ready = line;
        break;
      }
    } finally {
      unawaited(errSub.cancel());
    }
    if (ready == null) {
      final err = errBuf.toString().trim();
      throw Exception(err.isEmpty ? '更新助手未返回状态，请检查权限或重试' : err);
    }
    if (ready.trim() != 'READY') {
      throw Exception(ready.replaceFirst('ERROR ', ''));
    }
  } catch (_) {
    _handingOff = false;
    rethrow;
  }
}

/// On Windows, Dart's `ProcessStartMode.detached*` sets `DETACHED_PROCESS`,
/// which causes Windows PowerShell 5.1 (`powershell.exe`) to exit silently
/// with empty stdout. Launch the detached worker via PowerShell `Start-Process`
/// and synchronize via an atomic UTF-8 handshake file instead.
Future<void> _prepareWindowsInstaller(
  String script,
  Map<String, String> env,
) async {
  final ps =
      '${Platform.environment['SystemRoot'] ?? r'C:\Windows'}\\System32\\WindowsPowerShell\\v1.0\\powershell.exe';
  final tempDir = await Directory.systemTemp.createTemp('zyt-upd-');
  final scriptFile = File(p.join(tempDir.path, 'wait.ps1'));
  final readyFile = File(p.join(tempDir.path, 'ready.txt'));
  try {
    // Write UTF-8 with BOM so Windows PowerShell 5.1 reads non-ASCII cleanly.
    await scriptFile.writeAsBytes(
      <int>[0xEF, 0xBB, 0xBF, ...utf8.encode(script)],
      flush: true,
    );
    final launch = await Process.run(
      ps,
      [
        '-NoProfile',
        '-NonInteractive',
        '-WindowStyle',
        'Hidden',
        '-Command',
        r"$q=[char]34; $p=Start-Process -FilePath $env:ZUOYETIE_PS -WindowStyle Hidden -PassThru -ArgumentList @('-NoProfile','-NonInteractive','-WindowStyle','Hidden','-ExecutionPolicy','Bypass','-File',($q+$env:ZUOYETIE_SCRIPT+$q)); [Console]::WriteLine($p.Id)",
      ],
      workingDirectory: Directory.systemTemp.path,
      environment: <String, String>{
        ...env,
        'ZUOYETIE_PS': ps,
        'ZUOYETIE_SCRIPT': scriptFile.path,
        'ZUOYETIE_READY_FILE': readyFile.path,
        'ZUOYETIE_SELF_DIR': tempDir.path,
      },
      stdoutEncoding: const Utf8Codec(allowMalformed: true),
      stderrEncoding: const Utf8Codec(allowMalformed: true),
    ).timeout(const Duration(seconds: 30));

    if (launch.exitCode != 0) {
      final err = '${launch.stderr}'.trim();
      throw Exception(err.isEmpty ? '无法启动 Windows 更新助手' : err);
    }

    final workerPid = int.tryParse('${launch.stdout}'.trim());
    final deadline = DateTime.now().add(const Duration(minutes: 3));
    var checks = 0;
    while (DateTime.now().isBefore(deadline)) {
      if (await readyFile.exists()) {
        final line = (await readyFile.readAsString()).trim();
        if (line.isNotEmpty) {
          if (line != 'READY') {
            throw Exception(line.replaceFirst('ERROR ', ''));
          }
          return;
        }
      }
      checks++;
      // Every ~1s check whether the worker process died without writing ready.
      if (workerPid != null && checks % 20 == 0) {
        final alive = await Process.run(
          'tasklist',
          ['/FI', 'PID eq $workerPid', '/NH'],
          workingDirectory: Directory.systemTemp.path,
          stdoutEncoding: const Utf8Codec(allowMalformed: true),
        ).timeout(const Duration(seconds: 10));
        if (!'${alive.stdout}'.contains('$workerPid') &&
            !await readyFile.exists()) {
          throw Exception('更新助手提前退出，请检查安装包或杀毒软件拦截');
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    throw TimeoutException('等待更新助手准备超时');
  } catch (_) {
    try {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    } catch (_) {}
    rethrow;
  }
}
