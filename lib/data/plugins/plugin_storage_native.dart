import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:mortise/mortise.dart';
import 'package:path/path.dart' as p;

import '../../domain/entities/plugin_models.dart';
import 'plugin_archive.dart';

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
  if (cleaned != rawId || PluginArchive.sanitizeEntryPath(cleaned) == null) {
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
    final mortiseFile = File(p.join(entity.path, 'package.mortise'));
    final managedMortiseB64 = File(p.join(entity.path, 'package.mortise.b64'));
    if (await mortiseFile.exists() || await managedMortiseB64.exists()) {
      try {
        String? verifiedSha;
        final meta = File(p.join(entity.path, '.managed-meta.json'));
        if (await meta.exists()) {
          final sha =
              jsonDecode(await meta.readAsString())['bundleSha256'] as String;
          if (!await verifyManagedPluginIntegrity(pluginsDir, name, sha)) {
            continue;
          }
          verifiedSha = sha;
        }
        final Uint8List bytes;
        if (await managedMortiseB64.exists()) {
          bytes = base64Decode(
            (await managedMortiseB64.readAsString()).trim(),
          );
        } else {
          bytes = await mortiseFile.readAsBytes();
        }
        final pkg = await MortisePackage.parse(bytes);
        if (pkg.id != name) continue;
        Map<String, dynamic>? rawManifest;
        final manifestFile = File(p.join(entity.path, 'manifest.json'));
        if (await manifestFile.exists()) {
          final decoded = jsonDecode(await manifestFile.readAsString());
          if (decoded is Map) rawManifest = Map<String, dynamic>.from(decoded);
        }
        out.add(
          ZuoyetiePluginManifest.fromMortise(
            pkg,
            archiveBytes: bytes,
            sourceDir: entity.path,
            verifiedBundle: verifiedSha,
            rawManifest: rawManifest,
          ),
        );
      } catch (_) {
        // Ignore malformed Mortise packages rather than breaking host startup.
      }
      continue;
    }
    final manifestFile = File(p.join(entity.path, 'manifest.json'));
    if (!await manifestFile.exists()) continue;
    try {
      final raw = await manifestFile.readAsString();
      final parsed = ZuoyetiePluginManifest.tryParseJson(
        raw,
        sourceDir: entity.path,
      );
      if (parsed == null) continue;
      if (parsed.extension != null) {
        if (name != parsed.id) continue;
        final meta = File(p.join(entity.path, '.managed-meta.json'));
        if (await meta.exists()) {
          final sha = jsonDecode(await meta.readAsString())['bundleSha256'] as String;
          if (!await verifyManagedPluginIntegrity(pluginsDir, name, sha)) continue;
          if (raw != await manifestFile.readAsString()) continue;
          final verified = ZuoyetiePluginManifest.tryParseJson(
            raw, sourceDir: entity.path, verifiedBundle: sha,
          );
          if (verified != null) out.add(verified);
          continue;
        }
      }
      out.add(parsed);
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

// Validate before moving the previous installation. Restore it if activation fails.
Future<void> _activate(
  Directory stage,
  Directory target,
  ZuoyetiePluginManifest manifest,
) async {
  final installed = ZuoyetiePluginManifest.tryParseJson(
    await File(p.join(stage.path, 'manifest.json')).readAsString(),
  );
  if (installed == null ||
      installed.id != manifest.id ||
      installed.extension?.digest != manifest.extension?.digest ||
      installed.version != manifest.version) {
    throw const FormatException('插件包清单与实际清单不一致');
  }
  final runtime = installed.runtimeScript;
  if (runtime != null && runtime.isNotEmpty) {
    final rel = PluginArchive.sanitizeEntryPath(runtime);
    if (rel == null || !await File(p.join(stage.path, rel)).exists()) {
      throw const FormatException('插件脚本缺失');
    }
  }
  final backup = Directory('${stage.path}.old');
  if (await target.exists()) await target.rename(backup.path);
  try {
    await stage.rename(target.path);
  } catch (_) {
    if (await backup.exists()) await backup.rename(target.path);
    rethrow;
  }
  if (await backup.exists()) {
    try {
      await backup.delete(recursive: true);
    } on FileSystemException {
      // A locked backup is hidden from plugin discovery.
    }
  }
}

/// Unified plugin importer supporting:
/// 1. `.ztp` / `.zytplugin` / `.zip` single-file ZIP packages (ClassIsland `.cipx`-style)
/// 2. `.ztplugin.json` single-file JSON bundles
/// 3. `manifest.json` from a local development directory
Future<ZuoyetiePluginManifest?> importPluginFromFile(
  String pluginsDir,
  String filePath, {
  Set<String> reservedIds = const {},
}) async {
  final file = File(filePath);
  if (!await file.exists()) return null;
  final lower = filePath.toLowerCase();
  if (await file.length() > PluginArchive.maxArchiveBytes) return null;
  final bytes = await file.readAsBytes();

  // Single-file ZIP package (.mortise / .ztp / .zytplugin / .zip)
  if (lower.endsWith('.mortise') ||
      lower.endsWith('.ztp') ||
      lower.endsWith('.zytplugin') ||
      lower.endsWith('.zip') ||
      PluginArchive.isZipBytes(bytes)) {
    return importPluginFromZtpBytes(
      pluginsDir,
      bytes,
      reservedIds: reservedIds,
    );
  }

  // Single-file JSON bundle (.ztplugin.json) vs local manifest.json directory
  try {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map) return null;
    final id =
        ((decoded['manifest'] is Map ? decoded['manifest'] : decoded)['id'] ??
                '')
            .toString()
            .trim();
    if (reservedIds.any((e) => e.toLowerCase() == id.toLowerCase())) {
      return null;
    }
    if (decoded['manifest'] is Map) {
      return await installPluginFromBundle(
        pluginsDir,
        Map<String, dynamic>.from(decoded),
      );
    }
  } catch (_) {
    return null;
  }

  if (p.basename(lower) != 'manifest.json') return null;
  return importPluginFromManifest(pluginsDir, filePath);
}

/// Extracts and atomically installs a `.mortise` or `.ztp` single-file package.
Future<ZuoyetiePluginManifest?> importPluginFromZtpBytes(
  String pluginsDir,
  Uint8List archiveBytes, {
  Set<String> reservedIds = const {},
}) async {
  // Detect native Mortise package first (unambiguous: strict stored ZIP without schemaVersion/extension).
  final mortiseInstalled = await _tryImportMortiseBytes(
    pluginsDir,
    archiveBytes,
    reservedIds: reservedIds,
  );
  if (mortiseInstalled != null) return mortiseInstalled;

  final Map<String, Uint8List> entries;
  try {
    entries = PluginArchive.readZip(archiveBytes);
  } catch (_) {
    return null;
  }
  final metaBytes = entries['package-meta.json'];
  if (metaBytes != null) {
    try {
      final hashes = jsonDecode(utf8.decode(metaBytes))['filesSha256'];
      if (hashes is! Map || hashes.length != entries.length - 1) return null;
      for (final e in entries.entries) {
        if (e.key == 'package-meta.json') continue;
        final digest = await Sha256().hash(e.value);
        final hex = digest.bytes
            .map((b) => b.toRadixString(16).padLeft(2, '0'))
            .join();
        if (hashes[e.key] != hex) return null;
      }
    } catch (_) {
      return null;
    }
  }
  final manifestBytes = entries['manifest.json'];
  if (manifestBytes == null) return null;

  final String rawManifest;
  try {
    rawManifest = utf8.decode(manifestBytes);
  } catch (_) {
    return null;
  }
  final parsed = ZuoyetiePluginManifest.tryParseJson(rawManifest);
  if (parsed?.extension != null && entries.keys.any((key) =>
      key != 'manifest.json' && key != 'package-meta.json')) {
    return null;
  }
  if (parsed == null ||
      reservedIds.any((e) => e.toLowerCase() == parsed.id.toLowerCase())) {
    return null;
  }

  final safeId = _sanitizePluginDirName(parsed.id);
  if (safeId == null) return null;

  final root = Directory(pluginsDir);
  if (!await root.exists()) {
    await root.create(recursive: true);
  }
  final targetDir = Directory(p.join(pluginsDir, safeId));
  if (!_isStrictChildPath(pluginsDir, targetDir.path)) return null;

  final stageDir = Directory(
    p.join(pluginsDir, '.ztp-$safeId-${DateTime.now().microsecondsSinceEpoch}'),
  );
  await stageDir.create(recursive: true);
  try {
    for (final entry in entries.entries) {
      final rel = PluginArchive.sanitizeEntryPath(entry.key);
      if (rel == null) continue;
      if (rel
          .split('/')
          .any((seg) => seg == 'node_modules' || seg.startsWith('.'))) {
        continue;
      }
      final outFile = File(p.join(stageDir.path, rel));
      if (!_isStrictChildPath(stageDir.path, outFile.path)) continue;
      await outFile.parent.create(recursive: true);
      await outFile.writeAsBytes(entry.value, flush: true);
    }
    await _activate(stageDir, targetDir, parsed);
    return ZuoyetiePluginManifest.tryParseJson(
      rawManifest,
      sourceDir: targetDir.path,
    );
  } catch (_) {
    if (await stageDir.exists()) {
      try {
        await stageDir.delete(recursive: true);
      } catch (_) {}
    }
    return null;
  }
}

/// Helper to parse and atomically stage a `.mortise` archive on disk.
Future<ZuoyetiePluginManifest?> _tryImportMortiseBytes(
  String pluginsDir,
  Uint8List archiveBytes, {
  Set<String> reservedIds = const {},
}) async {
  final MortisePackage pkg;
  try {
    pkg = await MortisePackage.parse(archiveBytes);
  } catch (_) {
    return null;
  }
  if (reservedIds.any((e) => e.toLowerCase() == pkg.id.toLowerCase())) {
    return null;
  }
  final safeId = _sanitizePluginDirName(pkg.id);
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
      '.mortise-$safeId-${DateTime.now().microsecondsSinceEpoch}',
    ),
  );
  await stageDir.create(recursive: true);
  try {
    await File(
      p.join(stageDir.path, 'package.mortise'),
    ).writeAsBytes(archiveBytes, flush: true);
    final backup = Directory('${stageDir.path}.old');
    if (await targetDir.exists()) await targetDir.rename(backup.path);
    try {
      await stageDir.rename(targetDir.path);
    } catch (_) {
      if (await backup.exists()) await backup.rename(targetDir.path);
      rethrow;
    }
    if (await backup.exists()) {
      try {
        await backup.delete(recursive: true);
      } on FileSystemException {
        // Ignore locked backup directories; hidden dot-prefixed dirs are skipped.
      }
    }
    return ZuoyetiePluginManifest.fromMortise(
      pkg,
      archiveBytes: archiveBytes,
      sourceDir: targetDir.path,
    );
  } catch (_) {
    if (await stageDir.exists()) {
      try {
        await stageDir.delete(recursive: true);
      } catch (_) {}
    }
    return null;
  }
}

/// Packs a local plugin directory into a standard single-file `.ztp` ZIP archive.
Future<Uint8List?> packPluginDirectoryToZtpBytes(String pluginDir) async {
  final root = Directory(pluginDir);
  if (!await root.exists()) return null;
  final manifestFile = File(p.join(pluginDir, 'manifest.json'));
  if (!await manifestFile.exists()) return null;

  final files = <String, Uint8List>{};
  final filesSha = <String, String>{};
  var totalBytes = 0;

  Future<void> collect(Directory dir, int depth) async {
    if (depth > _kMaxCopyDepth) throw const FormatException('插件目录过深');
    await for (final entity in dir.list(followLinks: false)) {
      final base = p.basename(entity.path);
      if (base == 'node_modules' || base == 'dist' || base.startsWith('.')) {
        continue;
      }
      if (entity is File) {
        final stat = await entity.stat();
        if (stat.size > _kMaxSingleFileBytes ||
            totalBytes + stat.size > _kMaxCopyTotalBytes) {
          throw const FormatException('插件文件过大');
        }
        final rel = p
            .relative(entity.path, from: pluginDir)
            .replaceAll('\\', '/');
        if (rel == 'package-meta.json') continue;
        final data = await entity.readAsBytes();
        files[rel] = data;
        totalBytes += data.length;
        final digest = await Sha256().hash(data);
        filesSha[rel] = digest.bytes
            .map((b) => b.toRadixString(16).padLeft(2, '0'))
            .join();
      } else if (entity is Directory) {
        await collect(entity, depth + 1);
      }
    }
  }

  await collect(root, 0);
  if (!files.containsKey('manifest.json')) return null;

  final metaJson = const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
    'format': 'zuoyetie-plugin-package/v3',
    'packedAt': DateTime.now().toUtc().toIso8601String(),
    'filesSha256': filesSha,
  });
  files['package-meta.json'] = Uint8List.fromList(utf8.encode('$metaJson\n'));
  return PluginArchive.writeZip(files);
}

Future<bool> exportPluginDirectoryToZtp(
  String pluginDir,
  String destPath,
) async {
  try {
    final bytes = await packPluginDirectoryToZtpBytes(pluginDir);
    if (bytes == null) return false;
    await File(destPath).writeAsBytes(bytes, flush: true);
    return true;
  } on Exception {
    return false;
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
    if (parsed.extension != null) {
      await File(p.join(stageDir.path, 'manifest.json')).writeAsString(raw);
    } else {
      await _copyDirLimited(srcDir, stageDir, depth: 0, budget: budget);
    }
    await _activate(stageDir, targetDir, parsed);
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
      await _copyDirLimited(entity, childDst, depth: depth + 1, budget: budget);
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
  Map<String, dynamic> bundle, {
  String bundleSha256 = '',
}) async {
  final rawManifest = bundle['manifest'];
  if (rawManifest is! Map) return null;
  final rawFiles = bundle['files'];

  // Handle Central Control signed Mortise bundles (`files['package.mortise.b64']`).
  if (rawManifest['mortise'] is Map &&
      rawFiles is Map &&
      rawFiles['package.mortise.b64'] is String) {
    final mortiseMeta = rawManifest['mortise'] as Map;
    final expectedDigest = mortiseMeta['digest']?.toString();
    final Uint8List archiveBytes;
    final MortisePackage pkg;
    try {
      archiveBytes = base64Decode(
        (rawFiles['package.mortise.b64'] as String).trim(),
      );
      pkg = await MortisePackage.parse(
        archiveBytes,
        expectedDigest: expectedDigest,
      );
    } catch (_) {
      return null;
    }
    final safeId = _sanitizePluginDirName(pkg.id);
    if (safeId == null) return null;
    final root = Directory(pluginsDir);
    if (!await root.exists()) await root.create(recursive: true);
    final targetDir = Directory(p.join(pluginsDir, safeId));
    if (!_isStrictChildPath(pluginsDir, targetDir.path)) return null;
    final stageDir = Directory(
      p.join(
        pluginsDir,
        '.remote-mortise-$safeId-${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    await stageDir.create(recursive: true);
    try {
      final b64Text = rawFiles['package.mortise.b64'] as String;
      await File(
        p.join(stageDir.path, 'package.mortise.b64'),
      ).writeAsString(b64Text, flush: true);
      final manifestJson = const JsonEncoder.withIndent(
        '  ',
      ).convert(rawManifest);
      await File(
        p.join(stageDir.path, 'manifest.json'),
      ).writeAsString(manifestJson, flush: true);
      if (bundleSha256.isNotEmpty) {
        await File(p.join(stageDir.path, '.managed-meta.json')).writeAsString(
          jsonEncode(<String, dynamic>{
            'bundleSha256': bundleSha256,
            'id': bundle['id'] ?? pkg.id,
            'version': bundle['version'] ?? pkg.version.toString(),
            'hasNodeRuntime': false,
            'manifest': rawManifest,
            'fileKeys': <String>['package.mortise.b64', 'manifest.json'],
            'wroteSynthesizedManifest': true,
          }),
          flush: true,
        );
      }
      final backup = Directory('${stageDir.path}.old');
      if (await targetDir.exists()) await targetDir.rename(backup.path);
      try {
        await stageDir.rename(targetDir.path);
      } catch (_) {
        if (await backup.exists()) await backup.rename(targetDir.path);
        rethrow;
      }
      if (await backup.exists()) {
        try {
          await backup.delete(recursive: true);
        } on FileSystemException {
          // Ignore locked backup directories; hidden dot-prefixed dirs are skipped.
        }
      }
      return ZuoyetiePluginManifest.fromMortise(
        pkg,
        archiveBytes: archiveBytes,
        sourceDir: targetDir.path,
        verifiedBundle: bundleSha256.isNotEmpty ? bundleSha256 : null,
        rawManifest: Map<String, dynamic>.from(rawManifest),
      );
    } catch (_) {
      if (await stageDir.exists()) {
        try {
          await stageDir.delete(recursive: true);
        } catch (_) {}
      }
      return null;
    }
  }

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
    if (parsed.extension != null && rawFiles is Map && rawFiles.keys.any(
      (key) => key != 'manifest.json' && key != 'package-meta.json',
    )) {
      throw const FormatException('扩展资源必须内联');
    }
    final writtenFiles = <String>[];
    var wroteManifest = false;

    if (rawFiles is Map) {
      for (final e in rawFiles.entries) {
        final rel = PluginArchive.sanitizeEntryPath(e.key.toString());
        if (rel == null ||
            rel.split('/').any((s) => s.startsWith('.')) ||
            writtenFiles.any((k) => k.toLowerCase() == rel.toLowerCase())) {
          throw const FormatException('插件包路径非法或重复');
        }
        final content = e.value?.toString() ?? '';
        final outFile = File(p.join(stageDir.path, rel));
        if (!_isStrictChildPath(stageDir.path, outFile.path)) continue;
        await outFile.parent.create(recursive: true);
        await outFile.writeAsBytes(utf8.encode(content), flush: true);
        writtenFiles.add(rel);
        if (rel == 'manifest.json') wroteManifest = true;
      }
    }
    if (!wroteManifest) {
      final manifestBytes = utf8.encode(
        const JsonEncoder.withIndent('  ').convert(rawManifest),
      );
      await File(p.join(stageDir.path, 'manifest.json'))
          .writeAsBytes(manifestBytes, flush: true);
      writtenFiles.add('manifest.json');
    }
    if (bundleSha256.isNotEmpty) {
      // Store canonical envelope metadata only; verification recomputes the exact
      // coreBundleJson from LIVE disk file contents against the server-signed SHA-256!
      await File(p.join(stageDir.path, '.managed-meta.json')).writeAsString(
        jsonEncode(<String, dynamic>{
          'bundleSha256': bundleSha256,
          'id': bundle['id'] ?? parsed.id,
          'version': bundle['version'] ?? parsed.version,
          'hasNodeRuntime': bundle['hasNodeRuntime'] == true,
          'manifest': rawManifest,
          'fileKeys': writtenFiles,
          'wroteSynthesizedManifest': !wroteManifest,
        }),
        flush: true,
      );
    }
    await _activate(stageDir, targetDir, parsed);
    return ZuoyetiePluginManifest.fromJson(
      rawManifest,
      sourceDir: targetDir.path,
    );
  } catch (_) {
    if (await stageDir.exists()) {
      try {
        await stageDir.delete(recursive: true);
      } catch (_) {}
    }
    return null;
  }
}

/// Verifies every installed file of a Central Control managed plugin by
/// reconstructing the canonical coreBundleJson from LIVE disk files and
/// comparing its SHA-256 directly against the server-signed [expectedBundleSha256].
Future<bool> verifyManagedPluginIntegrity(
  String pluginsDir,
  String pluginId,
  String expectedBundleSha256,
) async {
  final safeId = _sanitizePluginDirName(pluginId);
  if (safeId == null || expectedBundleSha256.trim().isEmpty) return false;
  final targetDir = Directory(p.join(pluginsDir, safeId));
  if (!_isStrictChildPath(pluginsDir, targetDir.path) ||
      !await targetDir.exists()) {
    return false;
  }
  final metaFile = File(p.join(targetDir.path, '.managed-meta.json'));
  if (!await metaFile.exists()) return false;
  try {
    final meta = jsonDecode(await metaFile.readAsString());
    if (meta is! Map) return false;
    final rawKeys = meta['fileKeys'];
    if (rawKeys is! List || rawKeys.isEmpty) return false;
    final synthManifest = meta['wroteSynthesizedManifest'] == true;
    final expectedRelPaths = <String>{};
    final liveFiles = <String, String>{};
    for (final k in rawKeys) {
      final rel = k.toString().replaceAll('\\', '/');
      if (rel.isEmpty || rel.contains('..') || rel.startsWith('/')) {
        return false;
      }
      expectedRelPaths.add(rel);
      final f = File(p.join(targetDir.path, rel));
      if (!_isStrictChildPath(targetDir.path, f.path) || !await f.exists()) {
        return false;
      }
      final content = await f.readAsString();
      if (!(synthManifest && rel == 'manifest.json')) {
        liveFiles[rel] = content;
      }
    }
    // Reject any unexpected injected files in the managed plugin directory.
    await for (final entity in targetDir.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) continue;
      final rel = p
          .relative(entity.path, from: targetDir.path)
          .replaceAll('\\', '/');
      if (rel == '.managed-meta.json') continue;
      if (!expectedRelPaths.contains(rel)) return false;
    }
    final coreBundleJson = jsonEncode(<String, dynamic>{
      'id': meta['id'],
      'version': meta['version'],
      'hasNodeRuntime': meta['hasNodeRuntime'] == true,
      'manifest': meta['manifest'],
      'files': liveFiles,
    });
    final digest = await Sha256().hash(utf8.encode(coreBundleJson));
    final actualHex = digest.bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return actualHex == expectedBundleSha256.trim().toLowerCase();
  } catch (_) {
    return false;
  }
}

Future<PluginActionResult?> invokeNodePluginRuntime({
  required String pluginDir,
  required String scriptRelPath,
  required String requestJson,
  int timeoutMs = 6000,
}) async {
  final scriptPath = p.normalize(p.join(pluginDir, scriptRelPath));
  if (!_isStrictChildPath(pluginDir, scriptPath)) {
    return const PluginActionResult(notice: '插件脚本路径越界，已拦截执行', isError: true);
  }
  final scriptFile = File(scriptPath);
  if (!await scriptFile.exists()) return null;

  Process? proc;
  try {
    proc = await Process.start('node', <String>[
      scriptPath,
    ], workingDirectory: pluginDir);
    // Include stdin backpressure and stream draining in the same timeout.
    final process = proc;
    Future<void> send() async {
      process.stdin.add(utf8.encode(requestJson));
      await process.stdin.close();
    }

    final output = BytesBuilder();
    final results = await Future.wait<dynamic>(
      [
        process.exitCode,
        process.stdout.forEach((chunk) {
          if (output.length + chunk.length > PluginArchive.maxArchiveBytes) {
            throw const FormatException('插件返回内容过大');
          }
          output.add(chunk);
        }),
        process.stderr.drain<void>(),
        send(),
      ],
      eagerError: true,
    ).timeout(Duration(milliseconds: timeoutMs.clamp(500, 15000)));
    if (results.first != 0) {
      return const PluginActionResult(notice: '插件脚本执行失败', isError: true);
    }
    final out = jsonDecode(utf8.decode(output.takeBytes()));
    if (out is! Map) return null;
    return PluginActionResult.fromJson(out);
  } on TimeoutException {
    proc?.kill(ProcessSignal.sigkill);
    return const PluginActionResult(notice: '插件脚本执行超时，已终止', isError: true);
  } catch (_) {
    proc?.kill();
    return null;
  }
}
