import 'dart:convert';
import 'dart:typed_data';

import 'package:mortise/mortise.dart';
import 'package:web/web.dart' as web;

import '../../domain/entities/plugin_models.dart';
import 'plugin_archive.dart';

const _prefix = 'zyt.scene.1.';
const _mortisePrefix = 'zyt.mortise.1.';
const _state = 'zyt.pluginState.1';
final _memory = <String, String>{};
void _put(String key, String value) {
  _memory[key] = value;
  try {
    web.window.localStorage.setItem(key, value);
  } catch (_) {
    /* Private tab. */
  }
}

void _hydrateFromLocalStorage() {
  try {
    final store = web.window.localStorage;
    for (var i = 0; i < store.length; i++) {
      final key = store.key(i);
      if (key != null &&
          (key.startsWith(_prefix) || key.startsWith(_mortisePrefix))) {
        _memory.putIfAbsent(key, () => store.getItem(key) ?? '');
      }
    }
  } catch (_) {}
}

Future<List<ZuoyetiePluginManifest>> scanPluginsDirectory(
  String pluginsDir,
) async {
  _hydrateFromLocalStorage();
  final list = <ZuoyetiePluginManifest>[];
  for (final e in _memory.entries.where(
    (e) => e.key.startsWith(_mortisePrefix),
  )) {
    try {
      final bytes = base64Decode(e.value);
      final pkg = await MortisePackage.parse(bytes);
      if (e.key == _mortisePrefix + pkg.id) {
        list.add(ZuoyetiePluginManifest.fromMortise(pkg, archiveBytes: bytes));
      }
    } catch (_) {}
  }
  return list;
}

Future<List<DeprecatedLegacyPlugin>> scanDeprecatedLegacyPlugins(
  String pluginsDir,
) async {
  _hydrateFromLocalStorage();
  final out = <DeprecatedLegacyPlugin>[];
  for (final e in _memory.entries.where((e) => e.key.startsWith(_prefix))) {
    final id = e.key.substring(_prefix.length);
    var displayName = id;
    var version = '';
    try {
      final decoded = jsonDecode(e.value);
      if (decoded is Map) {
        final n = decoded['name']?.toString().trim() ?? '';
        if (n.isNotEmpty) displayName = n;
        version = decoded['version']?.toString().trim() ?? '';
      }
    } catch (_) {}
    out.add(DeprecatedLegacyPlugin(id: id, name: displayName, version: version));
  }
  out.sort((a, b) => a.id.compareTo(b.id));
  return out;
}

Future<String?> readPluginStateJson(String pluginsDir) async {
  try {
    return _memory[_state] ?? web.window.localStorage.getItem(_state);
  } catch (_) {
    return _memory[_state];
  }
}

Future<void> writePluginStateJson(String pluginsDir, String content) async =>
    _put(_state, content);

Future<ZuoyetiePluginManifest?> importPluginFromFile(
  String pluginsDir,
  String filePath, {
  Set<String> reservedIds = const {},
}) async => null;

Future<ZuoyetiePluginManifest?> importPluginFromZtpBytes(
  String pluginsDir,
  Uint8List archiveBytes, {
  Set<String> reservedIds = const {},
}) async {
  try {
    final pkg = await MortisePackage.parse(archiveBytes);
    if (reservedIds.contains(pkg.id)) return null;
    // Validate Zuoyetie descriptor BEFORE writing to localStorage.
    final manifest = ZuoyetiePluginManifest.fromMortise(
      pkg,
      archiveBytes: archiveBytes,
    );
    _put(_mortisePrefix + pkg.id, base64Encode(archiveBytes));
    return manifest;
  } on FormatException {
    // Check if it was a legacy `.ztp` archive to return a clear migration notice.
    try {
      final entries = PluginArchive.isZipBytes(archiveBytes)
          ? PluginArchive.readZip(archiveBytes)
          : <String, Uint8List>{'manifest.json': archiveBytes};
      final raw = entries['manifest.json'];
      if (raw != null) {
        final decoded = jsonDecode(utf8.decode(raw));
        if (decoded is Map &&
            (decoded.containsKey('schemaVersion') ||
                decoded.containsKey('extension'))) {
          throw const FormatException(
            '旧版 .ztp 插件格式已于 v2.1.0 弃用，请改用 .mortise 扩展包',
          );
        }
      }
    } on FormatException {
      rethrow;
    } catch (_) {}
    return null;
  } catch (_) {
    return null;
  }
}

Future<Uint8List?> packPluginDirectoryToZtpBytes(String pluginDir) async =>
    null;

Future<bool> exportPluginDirectoryToZtp(
  String pluginDir,
  String destPath,
) async => false;

Future<ZuoyetiePluginManifest?> importPluginFromManifest(
  String pluginsDir,
  String manifestPath,
) async => null;

Future<bool> deleteDiskPlugin(
  String pluginsDir,
  String pluginId, {
  String? sourceDir,
}) async {
  final key = _prefix + pluginId;
  final mortiseKey = _mortisePrefix + pluginId;
  _memory.remove(key);
  _memory.remove(mortiseKey);
  try {
    web.window.localStorage.removeItem(key);
    web.window.localStorage.removeItem(mortiseKey);
  } catch (_) {}
  return true;
}

Future<ZuoyetiePluginManifest?> installPluginFromBundle(
  String pluginsDir,
  Map<String, dynamic> bundle, {
  String bundleSha256 = '',
}) async => null;

Future<bool> verifyManagedPluginIntegrity(
  String pluginsDir,
  String pluginId,
  String expectedBundleSha256,
) async => false;

Future<PluginActionResult?> invokeNodePluginRuntime({
  required String pluginDir,
  required String scriptRelPath,
  required String requestJson,
  int timeoutMs = 6000,
}) async => null;
