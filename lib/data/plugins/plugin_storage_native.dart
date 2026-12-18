import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../domain/entities/plugin_models.dart';

const int _kMaxCopyDepth = 6;
const int _kMaxCopyFiles = 200;
const int _kMaxCopyTotalBytes = 30 * 1024 * 1024;
const int _kMaxSingleFileBytes = 10 * 1024 * 1024;

String? _sanitizePluginDirName(String rawId) {
  final cleaned = rawId
      .trim()
      .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')
      .replaceFirst(RegExp(r'^[._]+'), '');
  if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') {
    return null;
  }
  return cleaned;
}

bool _isStrictChildPath(String rootDir, String candidatePath) {
  final normRoot = p.canonicalize(rootDir);
  final normCandidate = p.canonicalize(candidatePath);
  return p.isWithin(normRoot, normCandidate);
}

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

int _tmpSeq = 0;

Future<void> writePluginStateJson(String pluginsDir, String content) async {
  final root = Directory(pluginsDir);
  if (!await root.exists()) {
    await root.create(recursive: true);
  }
  final uniqueTag = '${DateTime.now().microsecondsSinceEpoch}-${_tmpSeq++}';
  final tmp = File(p.join(pluginsDir, '_state.$uniqueTag.tmp'));
  final dst = File(p.join(pluginsDir, '_state.json'));
  try {
    await tmp.writeAsString(content, flush: true);
    if (await dst.exists()) {
      await dst.delete();
    }
    await tmp.rename(dst.path);
  } catch (_) {
    if (await tmp.exists()) {
      try {
        await tmp.delete();
      } catch (_) {}
    }
    rethrow;
  }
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

  final safeId = _sanitizePluginDirName(parsed.id);
  if (safeId == null) return null;

  final srcDir = manifestFile.parent;
  final root = Directory(pluginsDir);
  if (!await root.exists()) {
    await root.create(recursive: true);
  }

  final targetDir = Directory(p.join(pluginsDir, safeId));
  if (!_isStrictChildPath(pluginsDir, targetDir.path)) {
    return null;
  }

  // Stage copy first to avoid half-written plugin directories.
  final stageDir = Directory(
    p.join(
      pluginsDir,
      '.staging-$safeId-${DateTime.now().microsecondsSinceEpoch}',
    ),
  );
  await stageDir.create(recursive: true);
  try {
    final budget = _CopyBudget(
      skipPaths: <String>{
        p.canonicalize(stageDir.path),
        p.canonicalize(root.path),
      },
    );
    await _copyDirLimited(srcDir, stageDir, depth: 0, budget: budget);
    if (await targetDir.exists()) {
      await targetDir.delete(recursive: true);
    }
    await stageDir.rename(targetDir.path);
    return ZuoyetiePluginManifest.tryParseJson(raw, sourceDir: targetDir.path);
  } catch (_) {
    if (await stageDir.exists()) {
      try {
        await stageDir.delete(recursive: true);
      } catch (_) {}
    }
    return null;
  }
}

class _CopyBudget {
  _CopyBudget({required this.skipPaths});
  final Set<String> skipPaths;
  int filesCopied = 0;
  int bytesCopied = 0;
}

Future<void> _copyDirLimited(
  Directory src,
  Directory dst, {
  required int depth,
  required _CopyBudget budget,
}) async {
  if (depth > _kMaxCopyDepth) return;
  await for (final entity in src.list(followLinks: false)) {
    if (budget.filesCopied >= _kMaxCopyFiles ||
        budget.bytesCopied >= _kMaxCopyTotalBytes) {
      break;
    }
    final base = p.basename(entity.path);
    if (base == 'node_modules' || base.startsWith('.')) continue;
    final canon = p.canonicalize(entity.path);
    if (budget.skipPaths.contains(canon)) continue;
    if (entity is File) {
      final stat = await entity.stat();
      if (stat.size > _kMaxSingleFileBytes) continue;
      if (budget.bytesCopied + stat.size > _kMaxCopyTotalBytes) continue;
      await entity.copy(p.join(dst.path, base));
      budget.filesCopied++;
      budget.bytesCopied += stat.size;
    } else if (entity is Directory) {
      final childDst = Directory(p.join(dst.path, base));
      await childDst.create(recursive: true);
      await _copyDirLimited(
        entity,
        childDst,
        depth: depth + 1,
        budget: budget,
      );
    }
  }
}

Future<bool> deleteDiskPlugin(
  String pluginsDir,
  String pluginId, {
  String? sourceDir,
}) async {
  if (sourceDir != null && sourceDir.trim().isNotEmpty) {
    final explicit = Directory(sourceDir);
    if (_isStrictChildPath(pluginsDir, explicit.path) &&
        await explicit.exists()) {
      await explicit.delete(recursive: true);
      return true;
    }
  }
  final safeId = _sanitizePluginDirName(pluginId);
  if (safeId == null) return false;
  final target = Directory(p.join(pluginsDir, safeId));
  if (!_isStrictChildPath(pluginsDir, target.path)) return false;
  if (!await target.exists()) return false;
  await target.delete(recursive: true);
  return true;
}

/// Atomically installs a plugin from a remote Central Control JSON bundle
/// (`{ manifest: {...}, files: { "manifest.json": "...", "runtime.mjs": "..." } }`).
Future<ZuoyetiePluginManifest?> installPluginFromBundle(
  String pluginsDir,
  Map<String, dynamic> bundle,
) async {
  final rawManifest = bundle['manifest'];
  if (rawManifest is! Map) return null;
  final parsed = ZuoyetiePluginManifest.fromJson(rawManifest);
  if (parsed == null) return null;
  final safeId = _sanitizePluginDirName(parsed.id);
  if (safeId == null) return null;

  final root = Directory(pluginsDir);
  if (!await root.exists()) {
    await root.create(recursive: true);
  }
  final targetDir = Directory(p.join(pluginsDir, safeId));
  if (!_isStrictChildPath(pluginsDir, targetDir.path)) return null;

  final stageDir = Directory(
    p.join(
      pluginsDir,
      '.remote-$safeId-${DateTime.now().microsecondsSinceEpoch}',
    ),
  );
  await stageDir.create(recursive: true);
  try {
    final rawFiles = bundle['files'];
    var wroteManifest = false;
    if (rawFiles is Map) {
      for (final e in rawFiles.entries) {
        final rel = e.key.toString().replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
        if (rel.isEmpty || rel.contains('..') || rel.startsWith('.')) continue;
        final content = e.value?.toString() ?? '';
        final outFile = File(p.join(stageDir.path, rel));
        if (!_isStrictChildPath(stageDir.path, outFile.path)) continue;
        await outFile.parent.create(recursive: true);
        await outFile.writeAsString(content, flush: true);
        if (rel == 'manifest.json') wroteManifest = true;
      }
    }
    if (!wroteManifest) {
      await File(p.join(stageDir.path, 'manifest.json')).writeAsString(
        const JsonEncoder.withIndent('  ').convert(rawManifest),
        flush: true,
      );
    }
    if (await targetDir.exists()) {
      await targetDir.delete(recursive: true);
    }
    await stageDir.rename(targetDir.path);
    return ZuoyetiePluginManifest.fromJson(rawManifest, sourceDir: targetDir.path);
  } catch (_) {
    if (await stageDir.exists()) {
      try {
        await stageDir.delete(recursive: true);
      } catch (_) {}
    }
    return null;
  }
}

Future<PluginActionResult?> invokeNodePluginRuntime({
  required String pluginDir,
  required String scriptRelPath,
  required String requestJson,
}) async {
  final scriptPath = p.normalize(p.join(pluginDir, scriptRelPath));
  if (!_isStrictChildPath(pluginDir, scriptPath)) {
    return const PluginActionResult(
      notice: '插件脚本路径越界，已拦截执行',
      isError: true,
    );
  }
  final scriptFile = File(scriptPath);
  if (!await scriptFile.exists()) return null;

  Process? proc;
  try {
    proc = await Process.start(
      'node',
      <String>[scriptPath],
      workingDirectory: pluginDir,
    );
    // Always drain stdout & stderr concurrently to prevent pipe buffer deadlocks.
    final stdoutFuture = proc.stdout.transform(utf8.decoder).join();
    final stderrFuture = proc.stderr.transform(utf8.decoder).join();

    proc.stdin.write(requestJson);
    await proc.stdin.close();

    var timedOut = false;
    final exitCode = await proc.exitCode.timeout(
      const Duration(seconds: 4),
      onTimeout: () {
        timedOut = true;
        proc?.kill();
        return -1;
      },
    );
    if (timedOut) {
      unawaited(stdoutFuture.catchError((_) => ''));
      unawaited(stderrFuture.catchError((_) => ''));
      return const PluginActionResult(
        notice: '插件脚本执行超时，已终止',
        isError: true,
      );
    }
    final out = (await stdoutFuture).trim();
    unawaited(stderrFuture.catchError((_) => ''));
    if (exitCode != 0) {
      return const PluginActionResult(notice: '插件脚本执行失败', isError: true);
    }
    if (out.isEmpty) return null;
    return PluginActionResult.fromJson(jsonDecode(out));
  } catch (_) {
    proc?.kill();
    return null;
  }
}
