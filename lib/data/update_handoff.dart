import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../core/constants/app_constants.dart';

String get installType =>
    Platform.isLinux && Platform.resolvedExecutable.startsWith('/opt/')
    ? 'deb → 用户目录'
    : '用户目录';
bool get startedByUpdater =>
    (Platform.environment['ZUOYETIE_HEALTH'] ?? '').isNotEmpty;
Stopwatch? _lastInput;
void recordBoardInput() => _lastInput = Stopwatch()..start();
bool get boardInUse => _lastInput != null && _lastInput!.elapsed.inMinutes < 5;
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
  if (_handingOff) throw StateError('已有更新正在进行');
  _handingOff = true;
  try {
    final win = Platform.isWindows;
    if (!win && !Platform.isLinux) throw UnsupportedError('不支持的平台');
    final script = (await rootBundle.loadString(
      win ? 'assets/update/wait.ps1' : 'assets/update/wait.sh',
    )).replaceAll('\r\n', '\n').replaceFirst('\uFEFF', '');
    final helper = await Process.start(
      win
          ? '${Platform.environment['SystemRoot']}\\System32\\WindowsPowerShell\\v1.0\\powershell.exe'
          : '/bin/sh',
      win
          ? [
              '-NoProfile',
              '-NonInteractive',
              '-WindowStyle',
              'Hidden',
              '-EncodedCommand',
              base64Encode(
                Uint16List.fromList(script.codeUnits).buffer.asUint8List(),
              ),
            ]
          : ['-c', script],
      mode: ProcessStartMode.detachedWithStdio,
      workingDirectory: Directory.systemTemp.path,
      environment: {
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
      },
    );
    await helper.stdin.close();
    unawaited(helper.stderr.drain<void>());
    final ready = await helper.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .first
        .timeout(const Duration(minutes: 3));
    if (ready.trim() != 'READY') {
      throw Exception(ready.replaceFirst('ERROR ', ''));
    }
  } catch (_) {
    _handingOff = false;
    rethrow;
  }
}
