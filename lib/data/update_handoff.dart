import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// Only exit after the independent helper has opened our PID and checked the file.
/// Keep user-controlled paths out of command syntax on both platforms.
Future<void> prepareInstaller(String package) async {
  final win = Platform.isWindows;
  if (!win && !Platform.isLinux) throw UnsupportedError('不支持的平台');
  final script = await rootBundle.loadString(
    win ? 'assets/update/wait.ps1' : 'assets/update/wait.sh',
  );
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
            '-Command',
            script,
          ]
        : ['-c', script],
    mode: ProcessStartMode.detachedWithStdio,
    workingDirectory: File(package).absolute.parent.path,
    environment: {
      'ZUOYETIE_PARENT': '$pid',
      'ZUOYETIE_PACKAGE': File(package).absolute.path,
      'ZUOYETIE_APP_DIR': File(Platform.resolvedExecutable).absolute.parent.path,
    },
  );
  await helper.stdin.close();
  final ready = await helper.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .first
      .timeout(const Duration(seconds: 12));
  if (ready.trim() != 'READY') {
    throw const ProcessException('installer', [], '无法等待应用退出');
  }
}
