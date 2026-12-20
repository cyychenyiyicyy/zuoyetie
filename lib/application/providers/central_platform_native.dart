import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

String? _cachedMachineId;
String? _cachedMacAddress;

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

/// H2: Reads a stable hardware/OS machine identifier so reinstalling or
/// re-enrolling the same classroom PC never creates ghost duplicate devices.
Future<String> readStableMachineId(String dataDir) async {
  if (_cachedMachineId != null && _cachedMachineId!.isNotEmpty) {
    return _cachedMachineId!;
  }
  try {
    if (Platform.isLinux) {
      for (final path in const <String>[
        '/etc/machine-id',
        '/var/lib/dbus/machine-id',
      ]) {
        final f = File(path);
        if (await f.exists()) {
          final id = (await f.readAsString()).trim();
          if (id.length >= 8) {
            _cachedMachineId = 'lin-$id';
            return _cachedMachineId!;
          }
        }
      }
    } else if (Platform.isWindows) {
      final res = await Process.run('reg', const <String>[
        'query',
        r'HKLM\SOFTWARE\Microsoft\Cryptography',
        '/v',
        'MachineGuid',
      ]);
      if (res.exitCode == 0) {
        final out = res.stdout.toString();
        final m = RegExp(r'MachineGuid\s+REG_SZ\s+([0-9a-fA-F-]+)')
            .firstMatch(out);
        if (m != null) {
          _cachedMachineId = 'win-${m.group(1)!.toLowerCase()}';
          return _cachedMachineId!;
        }
      }
    }
  } catch (_) {
    // Fall through to persisted machine-id file
  }

  try {
    final fallbackFile = File(p.join(dataDir, '.machine-id'));
    if (await fallbackFile.exists()) {
      final existing = (await fallbackFile.readAsString()).trim();
      if (existing.length >= 8) {
        _cachedMachineId = existing;
        return existing;
      }
    }
    final rnd = Random.secure();
    final hex = List<int>.generate(
      16,
      (_) => rnd.nextInt(256),
    ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final generated = 'gen-$hex';
    await fallbackFile.parent.create(recursive: true);
    await fallbackFile.writeAsString(generated, flush: true);
    _cachedMachineId = generated;
    return generated;
  } catch (_) {
    return '';
  }
}

String _normalizeMac(String raw) {
  final hex = raw.trim().toUpperCase().replaceAll(RegExp(r'[^0-9A-F]'), '');
  if (hex.length != 12 || hex == '000000000000' || hex == 'FFFFFFFFFFFF') {
    return '';
  }
  final parts = <String>[
    for (var i = 0; i < 12; i += 2) hex.substring(i, i + 2),
  ];
  return parts.join(':');
}

/// H2: Reads the primary physical NIC MAC address for MAC/IP zero-touch
/// provisioning rules and cloned-image detection.
Future<String> readPrimaryMacAddress() async {
  if (_cachedMacAddress != null) return _cachedMacAddress!;
  try {
    if (Platform.isLinux) {
      final netDir = Directory('/sys/class/net');
      if (await netDir.exists()) {
        String? fallbackMac;
        final entries = await netDir.list().toList()
          ..sort((a, b) => a.path.compareTo(b.path));
        for (final entity in entries) {
          final name = p.basename(entity.path);
          if (name == 'lo' ||
              name.startsWith('docker') ||
              name.startsWith('br-') ||
              name.startsWith('veth') ||
              name.startsWith('virbr') ||
              name.startsWith('tun') ||
              name.startsWith('tap')) {
            continue;
          }
          final addrFile = File(p.join(entity.path, 'address'));
          if (!await addrFile.exists()) continue;
          final mac = _normalizeMac(await addrFile.readAsString());
          if (mac.isEmpty) continue;
          final operFile = File(p.join(entity.path, 'operstate'));
          final oper = await operFile.exists()
              ? (await operFile.readAsString()).trim().toLowerCase()
              : '';
          if (oper == 'up') {
            _cachedMacAddress = mac;
            return mac;
          }
          fallbackMac ??= mac;
        }
        if (fallbackMac != null) {
          _cachedMacAddress = fallbackMac;
          return fallbackMac;
        }
      }
    } else if (Platform.isWindows) {
      final res = await Process.run('getmac', const <String>[
        '/fo',
        'csv',
        '/nh',
      ]);
      if (res.exitCode == 0) {
        final out = res.stdout.toString();
        for (final line in out.split(RegExp(r'\r?\n'))) {
          final m = RegExp(r'([0-9A-Fa-f]{2}(?:-[0-9A-Fa-f]{2}){5})')
              .firstMatch(line);
          if (m != null) {
            final mac = _normalizeMac(m.group(1)!);
            if (mac.isNotEmpty) {
              _cachedMacAddress = mac;
              return mac;
            }
          }
        }
      }
    }
  } catch (_) {}
  _cachedMacAddress = '';
  return '';
}

Future<String?> readEnrollmentProvisioningFile(String dataDir) async {
  try {
    final parentDir = p.dirname(dataDir);
    final candidatePaths = <String>[
      p.join(dataDir, 'enrollment.json'),
      p.join(parentDir, 'enrollment.json'),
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
  for (final path in <String>[
    p.join(dataDir, 'enrollment.json'),
    p.join(p.dirname(dataDir), 'enrollment.json'),
    p.join(p.dirname(Platform.resolvedExecutable), 'enrollment.json'),
  ]) {
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}
