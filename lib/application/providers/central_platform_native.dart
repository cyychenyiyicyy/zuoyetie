import 'dart:io';

import 'package:path/path.dart' as p;

String currentPlatformName() {
  if (Platform.isWindows) return 'windows';
  if (Platform.isLinux) return 'linux';
  if (Platform.isMacOS) return 'macos';
  return Platform.operatingSystem;
}

String currentOsVersion() {
  try {
    return Platform.operatingSystemVersion.trim();
  } catch (_) {
    return Platform.operatingSystem;
  }
}

String currentHostName() {
  try {
    final host = Platform.localHostname.trim();
    if (host.isNotEmpty) return host;
  } catch (_) {}
  return '教室电脑';
}

Future<String?> readEnrollmentProvisioningFile(String dataDir) async {
  try {
    final candidatePaths = <String>[
      p.join(dataDir, 'enrollment.json'),
      p.join(p.dirname(Platform.resolvedExecutable), 'enrollment.json'),
    ];
    for (final path in candidatePaths) {
      final f = File(path);
      if (await f.exists()) {
        return await f.readAsString();
      }
    }
  } catch (_) {}
  return null;
}

Future<void> deleteEnrollmentProvisioningFile(String dataDir) async {
  try {
    final f = File(p.join(dataDir, 'enrollment.json'));
    if (await f.exists()) await f.delete();
  } catch (_) {}
}
