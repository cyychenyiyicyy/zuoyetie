import 'dart:convert';
import 'dart:typed_data';

import '../../domain/entities/plugin_models.dart';
import 'plugin_storage_native.dart'
    if (dart.library.js_interop) 'plugin_storage_web.dart'
    as storage_impl;

class PersistedPluginState {
  const PersistedPluginState({
    this.enabledMap = const <String, bool>{},
    this.settingsMap = const <String, Map<String, dynamic>>{},
    this.storageMap = const <String, Map<String, dynamic>>{},
  });

  final Map<String, bool> enabledMap;
  final Map<String, Map<String, dynamic>> settingsMap;
  final Map<String, Map<String, dynamic>> storageMap;

  factory PersistedPluginState.fromJson(dynamic raw) {
    if (raw is! Map) return const PersistedPluginState();
    final enabled = <String, bool>{};
    if (raw['enabled'] is Map<dynamic, dynamic>) {
      for (final e in (raw['enabled'] as Map<dynamic, dynamic>).entries) {
        if (e.value is bool) enabled[e.key.toString()] = e.value as bool;
      }
    }
    Map<String, Map<String, dynamic>> parseNested(dynamic src) {
      final out = <String, Map<String, dynamic>>{};
      if (src is Map<dynamic, dynamic>) {
        for (final e in src.entries) {
          if (e.value is Map<dynamic, dynamic>) {
            out[e.key.toString()] = Map<String, dynamic>.from(
              e.value as Map<dynamic, dynamic>,
            );
          }
        }
      }
      return out;
    }

    return PersistedPluginState(
      enabledMap: enabled,
      settingsMap: parseNested(raw['settings']),
      storageMap: parseNested(raw['storage']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'enabled': enabledMap,
    'settings': settingsMap,
    if (storageMap.isNotEmpty) 'storage': storageMap,
  };
}

class PluginRepository {
  PluginRepository({required this.pluginsDirProvider});

  final Future<String> Function() pluginsDirProvider;

  List<DeprecatedLegacyPlugin> _deprecatedFromLastScan =
      const <DeprecatedLegacyPlugin>[];

  /// Legacy pre-v2.1.0 `.ztp` directories detected during the most recent
  /// [loadDiskPlugins] call (empty for in-memory test doubles).
  List<DeprecatedLegacyPlugin> get lastDeprecatedLegacyPlugins =>
      _deprecatedFromLastScan;

  Future<List<ZuoyetiePluginManifest>> loadDiskPlugins() async {
    final dir = await pluginsDirProvider();
    final plugins = await storage_impl.scanPluginsDirectory(dir);
    _deprecatedFromLastScan = await storage_impl.scanDeprecatedLegacyPlugins(
      dir,
    );
    return plugins;
  }

  Future<List<DeprecatedLegacyPlugin>> loadDeprecatedLegacyPlugins() async {
    final dir = await pluginsDirProvider();
    final legacy = await storage_impl.scanDeprecatedLegacyPlugins(dir);
    _deprecatedFromLastScan = legacy;
    return legacy;
  }

  Future<PersistedPluginState> loadState() async {
    final dir = await pluginsDirProvider();
    final raw = await storage_impl.readPluginStateJson(dir);
    if (raw == null || raw.trim().isEmpty) return const PersistedPluginState();
    try {
      return PersistedPluginState.fromJson(jsonDecode(raw));
    } catch (_) {
      return const PersistedPluginState();
    }
  }

  Future<void> saveState(PersistedPluginState state) async {
    final dir = await pluginsDirProvider();
    await storage_impl.writePluginStateJson(
      dir,
      const JsonEncoder.withIndent('  ').convert(state.toJson()),
    );
  }

  /// Atomically imports a `.mortise` extension package.
  /// Throws [FormatException] with a clear migration hint when given a deprecated `.ztp` file.
  Future<ZuoyetiePluginManifest?> importFromManifestFile(
    String filePath, {
    Set<String> reservedIds = const {},
  }) async {
    final dir = await pluginsDirProvider();
    try {
      return await storage_impl.importPluginFromFile(
        dir,
        filePath,
        reservedIds: reservedIds,
      );
    } on FormatException {
      rethrow;
    } on Exception {
      return null;
    }
  }

  Future<ZuoyetiePluginManifest?> importBytes(Uint8List bytes,Set<String> reserved) async =>
    storage_impl.importPluginFromZtpBytes(await pluginsDirProvider(),bytes,reservedIds:reserved);

  /// Exports a locally installed plugin directory as a single-file `.ztp` package.
  Future<bool> exportToZtp(String pluginDir, String destZtpPath) =>
      storage_impl.exportPluginDirectoryToZtp(pluginDir, destZtpPath);

  /// Removes a user-installed plugin directory.
  Future<bool> removeDiskPlugin(String pluginId, {String? sourceDir}) async {
    final dir = await pluginsDirProvider();
    return storage_impl.deleteDiskPlugin(dir, pluginId, sourceDir: sourceDir);
  }

  /// Atomically installs a remote plugin bundle delivered by Central Control.
  Future<ZuoyetiePluginManifest?> installFromBundle(
    Map<String, dynamic> bundle, {
    String bundleSha256 = '',
  }) async {
    final dir = await pluginsDirProvider();
    return storage_impl.installPluginFromBundle(
      dir,
      bundle,
      bundleSha256: bundleSha256,
    );
  }

  /// Verifies a managed plugin's files on disk still match the signed bundle.
  Future<bool> verifyManagedPluginIntegrity(
    String pluginId,
    String expectedBundleSha256,
  ) async {
    final dir = await pluginsDirProvider();
    return storage_impl.verifyManagedPluginIntegrity(
      dir,
      pluginId,
      expectedBundleSha256,
    );
  }

  /// Invokes a TypeScript/JS plugin's compiled `runtime.js` via Node when
  /// available on desktop, passing JSON context on stdin and reading a
  /// [PluginActionResult] JSON response from stdout.
  Future<PluginActionResult?> invokeExternalRuntime({
    required ZuoyetiePluginManifest plugin,
    required String actionId,
    required Map<String, dynamic> payload,
    String? hookEvent,
    int timeoutMs = 6000,
  }) async {
    if (plugin.sourceDir == null ||
        plugin.runtimeScript == null ||
        plugin.runtimeScript!.isEmpty) {
      return null;
    }
    return storage_impl.invokeNodePluginRuntime(
      pluginDir: plugin.sourceDir!,
      scriptRelPath: plugin.runtimeScript!,
      timeoutMs: timeoutMs,
      requestJson: jsonEncode(<String, dynamic>{
        'pluginId': plugin.id,
        'actionId': actionId,
        'hookEvent': ?hookEvent,
        'payload': payload,
      }),
    );
  }
}
