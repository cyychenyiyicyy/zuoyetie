import 'dart:convert';

import '../../domain/entities/plugin_models.dart';
import 'plugin_storage_native.dart'
    if (dart.library.js_interop) 'plugin_storage_web.dart' as storage_impl;

class PersistedPluginState {
  const PersistedPluginState({
    this.enabledMap = const <String, bool>{},
    this.settingsMap = const <String, Map<String, dynamic>>{},
  });

  final Map<String, bool> enabledMap;
  final Map<String, Map<String, dynamic>> settingsMap;

  factory PersistedPluginState.fromJson(dynamic raw) {
    if (raw is! Map) return const PersistedPluginState();
    final enabled = <String, bool>{};
    if (raw['enabled'] is Map) {
      for (final e in (raw['enabled'] as Map).entries) {
        if (e.value is bool) enabled[e.key.toString()] = e.value as bool;
      }
    }
    final settings = <String, Map<String, dynamic>>{};
    if (raw['settings'] is Map) {
      for (final e in (raw['settings'] as Map).entries) {
        if (e.value is Map) {
          settings[e.key.toString()] = Map<String, dynamic>.from(
            e.value as Map,
          );
        }
      }
    }
    return PersistedPluginState(enabledMap: enabled, settingsMap: settings);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'enabled': enabledMap,
    'settings': settingsMap,
  };
}

class PluginRepository {
  PluginRepository({required this.pluginsDirProvider});

  final Future<String> Function() pluginsDirProvider;

  Future<List<ZuoyetiePluginManifest>> loadDiskPlugins() async {
    final dir = await pluginsDirProvider();
    return storage_impl.scanPluginsDirectory(dir);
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

  /// Atomically imports a plugin from a local manifest JSON file (copies its
  /// directory into `<dataDir>/plugins/<pluginId>` via staging).
  Future<ZuoyetiePluginManifest?> importFromManifestFile(
    String manifestPath,
  ) async {
    final dir = await pluginsDirProvider();
    return storage_impl.importPluginFromManifest(dir, manifestPath);
  }

  /// Removes a user-installed plugin directory.
  Future<bool> removeDiskPlugin(String pluginId, {String? sourceDir}) async {
    final dir = await pluginsDirProvider();
    return storage_impl.deleteDiskPlugin(dir, pluginId, sourceDir: sourceDir);
  }

  /// Invokes a TypeScript/JS plugin's compiled `runtime.js` via Node when
  /// available on desktop, passing JSON context on stdin and reading a
  /// [PluginActionResult] JSON response from stdout.
  Future<PluginActionResult?> invokeExternalRuntime({
    required ZuoyetiePluginManifest plugin,
    required String actionId,
    required Map<String, dynamic> payload,
  }) async {
    if (plugin.sourceDir == null ||
        plugin.runtimeScript == null ||
        plugin.runtimeScript!.isEmpty) {
      return null;
    }
    return storage_impl.invokeNodePluginRuntime(
      pluginDir: plugin.sourceDir!,
      scriptRelPath: plugin.runtimeScript!,
      requestJson: jsonEncode(<String, dynamic>{
        'pluginId': plugin.id,
        'actionId': actionId,
        'payload': payload,
      }),
    );
  }
}
