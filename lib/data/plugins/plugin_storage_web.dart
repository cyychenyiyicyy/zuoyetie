import 'dart:typed_data';
import 'dart:convert';

import 'package:web/web.dart' as web;

import 'plugin_archive.dart';

import 'package:crypto/crypto.dart';
import 'package:mortise/mortise.dart';

import '../../domain/entities/plugin_models.dart';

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

Future<List<ZuoyetiePluginManifest>> scanPluginsDirectory(
  String pluginsDir,
) async {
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
  final list = <ZuoyetiePluginManifest>[];
  for (final e in _memory.entries.where((e) => e.key.startsWith(_prefix))) {
    final parsed = ZuoyetiePluginManifest.tryParseJson(e.value);
    if (parsed?.extension != null && e.key == _prefix + parsed!.id) {
      list.add(parsed);
    }
  }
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
    _put(_mortisePrefix + pkg.id, base64Encode(archiveBytes));
    return ZuoyetiePluginManifest.fromMortise(pkg, archiveBytes: archiveBytes);
  } catch (_) {
    // Fall through to legacy/scene .ztp parsing.
  }
  try {
    if (archiveBytes.length > 3 * 1024 * 1024) return null;
    final entries = PluginArchive.isZipBytes(archiveBytes)
        ? PluginArchive.readZip(archiveBytes)
        : {'manifest.json': archiveBytes};
    if (entries.keys.any(
      (k) => k != 'manifest.json' && k != 'package-meta.json',
    )) {
      return null;
    }
    final bytes = entries['manifest.json']!;
    if (entries.containsKey('package-meta.json')) {
      final hash = jsonDecode(
        utf8.decode(entries['package-meta.json']!),
      )['filesSha256']['manifest.json'];
      if (hash != sha256.convert(bytes).toString()) return null;
    }
    final raw = utf8.decode(bytes);
    final plugin = ZuoyetiePluginManifest.tryParseJson(raw);
    if (plugin == null ||
        plugin.extension == null ||
        reservedIds.contains(plugin.id)) {
      return null;
    }
    _put(_prefix + plugin.id, raw);
    return plugin;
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
