import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../domain/entities/plugin_models.dart';

Future<List<ZuoyetiePluginManifest>> scanPluginsDirectory(
  String pluginsDir,
) async {
  final root = Directory(pluginsDir);
  if (!await root.exists()) return const <ZuoyetiePluginManifest>[];
  final out = <ZuoyetiePluginManifest>[];
  await for (final entity in root.list(followLinks: false)) {
    if (entity is! Directory) continue;
    final name = p.basename(entity.path);
    if (name.startsWith('.') || name.startsWith('_')) continue;
    final manifestFile = File(p.join(entity.path, 'manifest.json'));
    if (!await manifestFile.exists()) continue;
    try {
      final raw = await manifestFile.readAsString();
      final parsed = ZuoyetiePluginManifest.tryParseJson(
        raw,
        sourceDir: entity.path,
      );
      if (parsed != null) out.add(parsed);
    } catch (_) {
      // Ignore malformed plugin manifests rather than breaking host startup.
    }
  }
  out.sort((a, b) => a.id.compareTo(b.id));
  return out;
}

Future<String?> readPluginStateJson(String pluginsDir) async {
  final f = File(p.join(pluginsDir, '_state.json'));
  if (!await f.exists()) return null;
  try {
    return await f.readAsString();
  } catch (_) {
    return null;
  }
}

Future<void> writePluginStateJson(String pluginsDir, String content) async {
  final root = Directory(pluginsDir);
  if (!await root.exists()) {
    await root.create(recursive: true);
  }
  final tmp = File(p.join(pluginsDir, '_state.json.tmp'));
  final dst = File(p.join(pluginsDir, '_state.json'));
  await tmp.writeAsString(content, flush: true);
  if (await dst.exists()) {
    await dst.delete();
  }
  await tmp.rename(dst.path);
}

Future<ZuoyetiePluginManifest?> importPluginFromManifest(
  String pluginsDir,
  String manifestPath,
) async {
  final manifestFile = File(manifestPath);
  if (!await manifestFile.exists()) return null;
  final raw = await manifestFile.readAsString();
  final parsed = ZuoyetiePluginManifest.tryParseJson(raw);
  if (parsed == null) return null;

  final safeId = parsed.id.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final srcDir = manifestFile.parent;
  final root = Directory(pluginsDir);
  if (!await root.exists()) {
    await root.create(recursive: true);
  }

  // Stage copy first to avoid half-written plugin directories.
  final stageDir = Directory(
    p.join(
      pluginsDir,
      '.staging-$safeId-${DateTime.now().millisecondsSinceEpoch}',
    ),
  );
  await stageDir.create(recursive: true);
  try {
    await _copyDirLimited(srcDir, stageDir);
    final targetDir = Directory(p.join(pluginsDir, safeId));
    if (await targetDir.exists()) {
      await targetDir.delete(recursive: true);
    }
    await stageDir.rename(targetDir.path);
    return ZuoyetiePluginManifest.tryParseJson(raw, sourceDir: targetDir.path);
  } catch (_) {
    if (await stageDir.exists()) {
      await stageDir.delete(recursive: true);
    }
    return null;
  }
}

Future<void> _copyDirLimited(Directory src, Directory dst) async {
  await for (final entity in src.list(followLinks: false)) {
    final base = p.basename(entity.path);
    if (base == 'node_modules' || base.startsWith('.')) continue;
    if (entity is File) {
      final stat = await entity.stat();
      if (stat.size > 10 * 1024 * 1024) continue;
      await entity.copy(p.join(dst.path, base));
    } else if (entity is Directory) {
      final childDst = Directory(p.join(dst.path, base));
      await childDst.create(recursive: true);
      await _copyDirLimited(entity, childDst);
    }
  }
}

Future<bool> deleteDiskPlugin(String pluginsDir, String pluginId) async {
  final safeId = pluginId.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final target = Directory(p.join(pluginsDir, safeId));
  if (!await target.exists()) return false;
  await target.delete(recursive: true);
  return true;
}

Future<PluginActionResult?> invokeNodePluginRuntime({
  required String pluginDir,
  required String scriptRelPath,
  required String requestJson,
}) async {
  final scriptPath = p.normalize(p.join(pluginDir, scriptRelPath));
  if (!p.isWithin(p.normalize(pluginDir), scriptPath)) {
    return const PluginActionResult(
      notice: '插件脚本路径越界，已拦截执行',
      isError: true,
    );
  }
  final scriptFile = File(scriptPath);
  if (!await scriptFile.exists()) return null;

  try {
    final proc = await Process.start(
      'node',
      <String>[scriptPath],
      workingDirectory: pluginDir,
    );
    proc.stdin.write(requestJson);
    await proc.stdin.close();

    final stdoutFuture = proc.stdout.transform(utf8.decoder).join();
    final exitCode = await proc.exitCode.timeout(const Duration(seconds: 4));
    if (exitCode != 0) {
      return const PluginActionResult(notice: '插件脚本执行失败', isError: true);
    }
    final out = (await stdoutFuture).trim();
    if (out.isEmpty) return null;
    return PluginActionResult.fromJson(jsonDecode(out));
  } catch (_) {
    return null;
  }
}
