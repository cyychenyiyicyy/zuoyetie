import 'dart:typed_data';

import '../../domain/entities/plugin_models.dart';

Future<List<ZuoyetiePluginManifest>> scanPluginsDirectory(
  String pluginsDir,
) async => const <ZuoyetiePluginManifest>[];

Future<String?> readPluginStateJson(String pluginsDir) async => null;

Future<void> writePluginStateJson(String pluginsDir, String content) async {}

Future<ZuoyetiePluginManifest?> importPluginFromFile(
  String pluginsDir,
  String filePath, {
  Set<String> reservedIds = const {},
}) async => null;

Future<ZuoyetiePluginManifest?> importPluginFromZtpBytes(
  String pluginsDir,
  Uint8List archiveBytes, {
  Set<String> reservedIds = const {},
}) async => null;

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
}) async => false;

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
