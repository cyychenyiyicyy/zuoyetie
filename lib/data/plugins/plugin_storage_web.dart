import '../../domain/entities/plugin_models.dart';

Future<List<ZuoyetiePluginManifest>> scanPluginsDirectory(
  String pluginsDir,
) async => const <ZuoyetiePluginManifest>[];

Future<String?> readPluginStateJson(String pluginsDir) async => null;

Future<void> writePluginStateJson(String pluginsDir, String content) async {}

Future<ZuoyetiePluginManifest?> importPluginFromManifest(
  String pluginsDir,
  String manifestPath,
) async => null;

Future<bool> deleteDiskPlugin(
  String pluginsDir,
  String pluginId, {
  String? sourceDir,
}) async => false;

Future<ZuoyetiePluginManifest?> installPluginFromBundle(
  String pluginsDir,
  Map<String, dynamic> bundle,
) async => null;

Future<PluginActionResult?> invokeNodePluginRuntime({
  required String pluginDir,
  required String scriptRelPath,
  required String requestJson,
}) async => null;
