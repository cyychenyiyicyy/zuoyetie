import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';
import '../../domain/entities/update_manifest.dart';
import '../../domain/repositories/update_repository.dart';

/// GitHub Releases updater with preview-channel toggle, domestic acceleration
/// mirror fallback, streaming in-app download + SHA-256 verification, and
/// legacy Ed25519 signed-manifest verification.
Future<Hash> fileSha256(File file) async {
  final sink = Sha256().newHashSink();
  await for (final chunk in file.openRead()) {
    sink.add(chunk);
  }
  sink.close();
  return sink.hash();
}

class SignedUpdateRepository implements UpdateRepository {
  SignedUpdateRepository({
    this.hotAssetsDirProvider,
    http.Client? client,
    this.releasePublicKey = AppConstants.updateEd25519PubKeyBase64,
  }) : _client = client ?? http.Client();

  final Future<String?> Function()? hotAssetsDirProvider;
  final String releasePublicKey;
  final http.Client _client;
  final Ed25519 _ed25519 = Ed25519();

  static const Map<String, String> _defaultHeaders = <String, String>{
    'Accept': 'application/vnd.github+json',
    'User-Agent': 'Zuoyetie-Updater/${AppConstants.appVersion}',
  };

  /// Builds ordered download URL candidates (custom mirror -> built-in mirrors -> direct GitHub).
  static List<({String label, String url})> buildCandidateUrls(
    String rawUrl, {
    required bool useMirror,
    String customMirror = '',
  }) {
    final cleanRaw = rawUrl.trim();
    if (cleanRaw.isEmpty) return const <({String label, String url})>[];
    if (!useMirror) {
      return <({String label, String url})>[
        (label: 'GitHub 直连', url: cleanRaw),
      ];
    }

    final out = <({String label, String url})>[];
    final seen = <String>{};
    void addPrefix(String label, String prefix) {
      final norm = normalizeMirrorPrefix(prefix);
      if (norm.isEmpty || !seen.add(norm)) return;
      out.add((label: label, url: '$norm$cleanRaw'));
    }

    if (customMirror.trim().isNotEmpty) {
      addPrefix('自定义加速节点', customMirror);
    }
    for (var i = 0; i < AppConstants.updateAccelerationMirrors.length; i++) {
      addPrefix('加速节点 ${i + 1}', AppConstants.updateAccelerationMirrors[i]);
    }
    out.add((label: 'GitHub 直连（回退）', url: cleanRaw));
    return out;
  }

  static String normalizeMirrorPrefix(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (!(trimmed.startsWith('http://') || trimmed.startsWith('https://'))) {
      return '';
    }
    return trimmed.endsWith('/') ? trimmed : '$trimmed/';
  }

  @override
  Future<bool> verifyManifestSignature(SignedUpdateManifest manifest) async {
    final sig = manifest.signature;
    if (sig == null) return false;
    if (sig.alg.toLowerCase() != 'ed25519') return false;
    if (sig.key != AppConstants.updateKeyId) return false;

    try {
      final pubKeyBytes = base64Decode(AppConstants.updateEd25519PubKeyBase64);
      final sigBytes = base64Decode(sig.sig);
      final payloadBytes = utf8.encode(manifest.canonicalSignaturePayload());

      final publicKey = SimplePublicKey(pubKeyBytes, type: KeyPairType.ed25519);
      return await _ed25519.verify(
        payloadBytes,
        signature: Signature(sigBytes, publicKey: publicKey),
      );
    } catch (_) {
      return false;
    }
  }

  @override
  Future<UpdateCheckResult> checkForUpdates({
    bool syncHotAssets = true,
    bool includePreRelease = false,
    bool useMirror = false,
    String customMirror = '',
    String? targetOs,
  }) async {
    try {
      final releases = await _fetchGithubReleases(
        useMirror: useMirror,
        customMirror: customMirror,
      );
      if (releases == null || releases.isEmpty) {
        return const UpdateCheckResult(
          hasUpdate: false,
          signatureVerified: false,
          currentVersion: AppConstants.appVersion,
          latestVersion: AppConstants.appVersion,
          message: '暂时无法连接 GitHub 发布服务，可尝试切换加速下载开关后重试',
        );
      }

      final os = (targetOs ?? Platform.operatingSystem).toLowerCase();
      final selected = _pickBestRelease(
        releases,
        includePreRelease: includePreRelease,
        os: os,
      );
      if (selected == null) {
        return UpdateCheckResult(
          hasUpdate: false,
          signatureVerified: false,
          currentVersion: AppConstants.appVersion,
          latestVersion: AppConstants.appVersion,
          message: includePreRelease
              ? '未发现可用的正式版或预览版发布'
              : '未发现可用的正式版发布',
        );
      }

      final isPreview = selected.isPreRelease;
      final latestVer = selected.versionLabel;
      final hasNewer = _isReleaseNewer(
        selected,
        currentVersion: AppConstants.appVersion,
      );

      final channelTag = isPreview ? '预览版' : '正式版';
      final msg = hasNewer
          ? '发现新$channelTag v$latestVer（当前 v${AppConstants.appVersion}）'
          : '当前已是最新$channelTag v${AppConstants.appVersion}';

      return UpdateCheckResult(
        hasUpdate: hasNewer,
        signatureVerified:
            false, // Verified only after downloading the detached signature.
        currentVersion: AppConstants.appVersion,
        latestVersion: latestVer,
        releaseUrl: selected.htmlUrl,
        isPreRelease: isPreview,
        tagName: selected.tagName,
        releaseNotes: selected.notes,
        publishedAt: selected.publishedAt,
        recommendedAsset: selected.platformAssets.isEmpty
            ? null
            : selected.platformAssets.first,
        platformAssets: selected.platformAssets,
        message: msg,
      );
    } catch (e) {
      return UpdateCheckResult(
        hasUpdate: false,
        signatureVerified: false,
        currentVersion: AppConstants.appVersion,
        latestVersion: AppConstants.appVersion,
        message: '检查更新失败：${_cleanErr(e)}',
      );
    }
  }

  @override
  Future<UpdateDownloadResult> downloadReleaseAsset({
    required UpdateReleaseAsset asset,
    required String destinationDir,
    bool useMirror = false,
    String customMirror = '',
    String authBearerToken = '',
    bool preferServerDownload = true,
    String serverSigningPublicKey = '',
    String assetId = '',
    void Function(UpdateDownloadProgress progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final dir = Directory(destinationDir);
    await dir.create(recursive: true);

    final safeName = p.basename(asset.name);
    if (safeName.isEmpty ||
        safeName != asset.name ||
        safeName.contains('\\') ||
        safeName.contains('..')) {
      throw Exception('安装包名称异常');
    }
    if (asset.serverDownloadUrl.isNotEmpty &&
        !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(asset.expectedSha256)) {
      throw Exception('集控安装包缺少摘要');
    }
    final finalPath = p.join(dir.path, safeName);
    final partPath = '$finalPath.part';
    final candidates = <({String label, String url, bool sendAuth})>[];
    if (preferServerDownload && asset.serverDownloadUrl.trim().isNotEmpty) {
      candidates.add((
        label: '集控服务器高速通道',
        url: asset.serverDownloadUrl.trim(),
        sendAuth: true,
      ));
    }
    for (final c in buildCandidateUrls(
      asset.downloadUrl,
      useMirror: useMirror,
      customMirror: customMirror,
    )) {
      candidates.add((label: c.label, url: c.url, sendAuth: false));
    }
    if (!preferServerDownload && asset.serverDownloadUrl.trim().isNotEmpty) {
      candidates.add((
        label: '集控服务器（回退）',
        url: asset.serverDownloadUrl.trim(),
        sendAuth: true,
      ));
    }
    if (candidates.isEmpty) {
      throw Exception('下载地址为空');
    }

    final errors = <String>[];
    String? succeededLabel;
    var downloadedFromCentral = false;
    String? serverSigHeader;
    for (final candidate in candidates) {
      if (isCancelled?.call() ?? false) {
        throw const UpdateCancelledException();
      }
      final partFile = File(partPath);
      if (await partFile.exists()) {
        await partFile.delete();
      }
      try {
        final respHeaders = await _streamToFile(
          url: candidate.url,
          sourceLabel: candidate.label,
          expectedSize: asset.size,
          partFile: partFile,
          bearerToken: candidate.sendAuth ? authBearerToken : '',
          onProgress: onProgress,
          isCancelled: isCancelled,
        );
        succeededLabel = candidate.label;
        downloadedFromCentral = candidate.sendAuth;
        serverSigHeader = respHeaders['x-signature-ed25519'];
        break;
      } on UpdateCancelledException {
        if (await partFile.exists()) await partFile.delete();
        rethrow;
      } catch (e) {
        if (await partFile.exists()) await partFile.delete();
        errors.add('${candidate.label}: ${_cleanErr(e)}');
      }
    }

    if (succeededLabel == null) {
      throw Exception('所有下载线路均失败：${errors.join('；')}');
    }

    final partFile = File(partPath);
    final digest = await fileSha256(partFile);
    final actualHex = _bytesToHex(digest.bytes);

    String? expectedHex = asset.expectedSha256.trim().isNotEmpty
        ? asset.expectedSha256.trim().toLowerCase()
        : null;
    if (expectedHex == null && asset.sha256Url.isNotEmpty) {
      expectedHex = await _fetchExpectedSha256(
        asset.sha256Url,
        useMirror: useMirror,
        customMirror: customMirror,
      );
    }

    // F3: Mandatory SHA-256 verification — NEVER allow unsigned/unverified installer through!
    if (expectedHex == null || expectedHex.isEmpty) {
      await partFile.delete();
      throw Exception('无法获取安装包 SHA-256 校验值，出于安全考虑已拒绝安装');
    }
    if (actualHex.toLowerCase() != expectedHex.toLowerCase()) {
      await partFile.delete();
      throw Exception('安装包 SHA-256 校验失败，已自动清理损坏文件，请重新下载');
    }

    if (serverSigningPublicKey.isEmpty && !downloadedFromCentral) {
      final sigRawUrl = '${asset.downloadUrl}.sig';
      final sigUrls = <String>[
        sigRawUrl,
        if (useMirror)
          for (final c in buildCandidateUrls(
            sigRawUrl,
            useMirror: true,
            customMirror: customMirror,
          ))
            if (c.url != sigRawUrl) c.url,
      ];
      var verified = false;
      for (final sigUrl in sigUrls) {
        try {
          final signature = await _client
              .get(Uri.parse(sigUrl))
              .timeout(const Duration(seconds: 15));
          if (signature.statusCode == 200 &&
              await _ed25519.verify(
                utf8.encode('release:v2:$safeName:$actualHex'),
                signature: Signature(
                  base64Decode(signature.body.trim()),
                  publicKey: SimplePublicKey(
                    base64Decode(releasePublicKey),
                    type: KeyPairType.ed25519,
                  ),
                ),
              )) {
            verified = true;
            break;
          }
        } catch (_) {
          // Try next mirror candidate; Ed25519 signature still enforces pinned releasePublicKey.
        }
      }
      if (!verified) {
        await partFile.delete();
        throw Exception('公开版更新缺少有效的 Ed25519 签名，已保留当前版本');
      }
    }
    // F3: When downloaded from LAN HTTP Central Control server with a pinned public key,
    // verify the server's Ed25519 signature over `asset:<assetId>:<sha256>` when header is present.
    if (downloadedFromCentral) {
      if (serverSigningPublicKey.isEmpty ||
          assetId.isEmpty ||
          serverSigHeader == null ||
          serverSigHeader.trim().isEmpty) {
        await partFile.delete();
        throw Exception('安装包缺少集控签名');
      }
      try {
        final pkBytes = base64Decode(serverSigningPublicKey.trim());
        final sigBytes = base64Decode(serverSigHeader.trim());
        final ok =
            pkBytes.length == 32 &&
            sigBytes.length == 64 &&
            await _ed25519.verify(
              utf8.encode('asset:${assetId.trim()}:${actualHex.toLowerCase()}'),
              signature: Signature(
                sigBytes,
                publicKey: SimplePublicKey(pkBytes, type: KeyPairType.ed25519),
              ),
            );
        if (!ok) {
          await partFile.delete();
          throw Exception('安装包集控 Ed25519 签名验证失败，已拦截安装');
        }
      } catch (e) {
        if (await partFile.exists()) await partFile.delete();
        if (e is Exception && e.toString().contains('签名验证失败')) rethrow;
        throw Exception('安装包集控签名格式异常，已拦截安装');
      }
    }

    final destFile = File(finalPath);
    if (await destFile.exists()) {
      await destFile.delete();
    }
    await partFile.rename(finalPath);

    return UpdateDownloadResult(
      filePath: finalPath,
      sha256Verified: true,
      sha256Hex: actualHex,
      sourceLabel: succeededLabel,
    );
  }

  Future<Map<String, String>> _streamToFile({
    required String url,
    required String sourceLabel,
    required int expectedSize,
    required File partFile,
    String bearerToken = '',
    void Function(UpdateDownloadProgress progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final req = http.Request('GET', Uri.parse(url));
    req.headers['User-Agent'] = 'Zuoyetie-Updater/${AppConstants.appVersion}';
    if (bearerToken.trim().isNotEmpty) {
      req.followRedirects = false;
      req.headers['Authorization'] = 'Bearer ${bearerToken.trim()}';
    }
    final streamed = await _client
        .send(req)
        .timeout(const Duration(seconds: 25));
    if (streamed.statusCode != 200) {
      await streamed.stream.drain<void>();
      throw Exception('HTTP ${streamed.statusCode}');
    }
    final contentType = (streamed.headers['content-type'] ?? '').toLowerCase();
    if (contentType.contains('text/html')) {
      await streamed.stream.drain<void>();
      throw Exception('镜像返回了非二进制页面');
    }

    final total = (streamed.contentLength ?? 0) > 0
        ? streamed.contentLength!
        : expectedSize;
    final sink = partFile.openWrite();
    var received = 0;
    final sw = Stopwatch()..start();
    var lastEmitMs = 0;

    try {
      await for (final chunk in streamed.stream.timeout(
        const Duration(seconds: 45),
      )) {
        if (isCancelled?.call() ?? false) {
          throw const UpdateCancelledException();
        }
        if (received + chunk.length >
            (expectedSize > 0 ? expectedSize : 512 * 1024 * 1024)) {
          throw Exception('安装包超过预期大小');
        }
        sink.add(chunk);
        received += chunk.length;
        final elapsedMs = sw.elapsedMilliseconds;
        if (elapsedMs - lastEmitMs >= 120 || (total > 0 && received >= total)) {
          lastEmitMs = elapsedMs;
          final speed = elapsedMs > 0 ? received * 1000.0 / elapsedMs : 0.0;
          onProgress?.call(
            UpdateDownloadProgress(
              receivedBytes: received,
              totalBytes: total,
              bytesPerSecond: speed,
              sourceLabel: sourceLabel,
            ),
          );
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    if (received == 0) {
      throw Exception('下载内容为空');
    }
    if (total > 0 && received < total) {
      throw Exception('下载未完整结束（$received / $total 字节）');
    }
    return streamed.headers;
  }

  /// F3: Always fetch `.sha256` directly from GitHub FIRST so a compromised mirror
  /// cannot serve both a tampered binary AND a matching tampered `.sha256` file.
  Future<String?> _fetchExpectedSha256(
    String rawShaUrl, {
    required bool useMirror,
    required String customMirror,
  }) async {
    final cleanRaw = rawShaUrl.trim();
    if (cleanRaw.isEmpty) return null;
    final urls = <String>[cleanRaw];
    for (final url in urls) {
      try {
        final res = await _client
            .get(Uri.parse(url), headers: _defaultHeaders)
            .timeout(const Duration(seconds: 12));
        if (res.statusCode == 200) {
          final m = RegExp(r'\b[a-fA-F0-9]{64}\b').firstMatch(res.body);
          if (m != null) return m.group(0)!.toLowerCase();
        }
      } catch (_) {
        // Try next candidate
      }
    }
    return null;
  }

  Future<List<Map<String, dynamic>>?> _fetchGithubReleases({
    required bool useMirror,
    required String customMirror,
  }) async {
    const apiUrl =
        'https://api.github.com/repos/${AppConstants.githubOwner}/${AppConstants.githubRepo}/releases?per_page=15';
    final urls = <String>[apiUrl];

    for (final url in urls) {
      try {
        final res = await _client
            .get(Uri.parse(url), headers: _defaultHeaders)
            .timeout(const Duration(seconds: 12));
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body);
          if (decoded is List<dynamic>) {
            return decoded
                .whereType<Map<dynamic, dynamic>>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          }
        }
      } catch (_) {
        // Try next endpoint
      }
    }
    return null;
  }

  _ParsedGithubRelease? _pickBestRelease(
    List<Map<String, dynamic>> rawReleases, {
    required bool includePreRelease,
    required String os,
  }) {
    final candidates = <_ParsedGithubRelease>[];
    for (final rel in rawReleases) {
      if (rel['draft'] == true) continue;
      final isPre = rel['prerelease'] == true;
      if (!includePreRelease && isPre) continue;
      final parsed = _parseGithubRelease(rel, os: os);
      if (parsed != null) candidates.add(parsed);
    }
    if (candidates.isEmpty) return null;

    candidates.sort((a, b) {
      final cmp = compareVersions(b.comparableVersion, a.comparableVersion);
      if (cmp != 0) return cmp;
      if (a.isPreRelease != b.isPreRelease) {
        return a.isPreRelease ? 1 : -1;
      }
      return b.publishedAt.compareTo(a.publishedAt);
    });
    return candidates.first;
  }

  _ParsedGithubRelease? _parseGithubRelease(
    Map<String, dynamic> rel, {
    required String os,
  }) {
    final tagName = (rel['tag_name'] ?? '').toString().trim();
    if (tagName.isEmpty) return null;
    final isPre = rel['prerelease'] == true;
    final htmlUrl = (rel['html_url'] ?? '').toString().trim();
    final notes = (rel['body'] ?? '').toString().trim();
    final publishedAt = (rel['published_at'] ?? '').toString().trim();

    final rawAssets = rel['assets'] is List<dynamic>
        ? (rel['assets'] as List<dynamic>)
              .whereType<Map<dynamic, dynamic>>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
        : const <Map<String, dynamic>>[];

    final shaByName = <String, String>{};
    for (final a in rawAssets) {
      final name = (a['name'] ?? '').toString().trim();
      final url = (a['browser_download_url'] ?? '').toString().trim();
      if (name.endsWith('.sha256') && url.isNotEmpty) {
        shaByName[name.substring(0, name.length - 7)] = url;
      }
    }

    final platformAssets = <UpdateReleaseAsset>[];
    for (final a in rawAssets) {
      final name = (a['name'] ?? '').toString().trim();
      final url = (a['browser_download_url'] ?? '').toString().trim();
      final size = (a['size'] as num?)?.toInt() ?? 0;
      if (name.isEmpty || url.isEmpty || name.endsWith('.sha256')) continue;
      final lower = name.toLowerCase();
      if (lower.contains('screenshot') || lower.contains('-ui-')) continue;

      final matchesOs = os == 'windows'
          ? lower.contains('windows') && lower.endsWith('.zip')
          : os == 'linux' && lower.endsWith('.tar.gz');
      if (!matchesOs || !shaByName.containsKey(name)) continue;
      platformAssets.add(
        UpdateReleaseAsset(
          name: name,
          downloadUrl: url,
          size: size,
          sha256Url: shaByName[name] ?? '',
        ),
      );
    }

    if (platformAssets.isEmpty) return null;
    platformAssets.sort((a, b) => b.name.compareTo(a.name));

    var versionLabel = tagName.startsWith('v') || tagName.startsWith('V')
        ? tagName.substring(1)
        : tagName;
    var comparable = versionLabel;

    // For rolling `preview-latest` tag, derive version from newest asset filename if available
    if (tagName.toLowerCase() == 'preview-latest' &&
        platformAssets.isNotEmpty) {
      final m = RegExp(r'(\d+\.\d+\.\d+(?:-[0-9A-Za-z.]+)?)')
          .firstMatch(platformAssets.first.name);
      if (m != null) {
        comparable = m.group(1)!;
        versionLabel = '$comparable (preview)';
      }
    }

    return _ParsedGithubRelease(
      tagName: tagName,
      versionLabel: versionLabel,
      comparableVersion: comparable,
      isPreRelease: isPre,
      htmlUrl: htmlUrl,
      notes: notes,
      publishedAt: publishedAt,
      platformAssets: platformAssets,
    );
  }

  bool _isReleaseNewer(
    _ParsedGithubRelease rel, {
    required String currentVersion,
  }) {
    final cmp = compareVersions(rel.comparableVersion, currentVersion);
    if (cmp != 0) return cmp > 0;
    // Same base version: a formal release supersedes a local prerelease,
    // while a rolling preview build with a newer build suffix is offered when preview is enabled.
    if (rel.tagName.toLowerCase() == 'preview-latest' &&
        rel.comparableVersion.contains('-')) {
      return true;
    }
    return false;
  }

  static int compareVersions(String a, String b) {
    final (coreA, preA) = _splitSemVer(a);
    final (coreB, preB) = _splitSemVer(b);
    final len = coreA.length > coreB.length ? coreA.length : coreB.length;
    for (var i = 0; i < len; i++) {
      final va = i < coreA.length ? coreA[i] : 0;
      final vb = i < coreB.length ? coreB[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    if (preA.isEmpty && preB.isEmpty) return 0;
    if (preA.isEmpty) return 1; // 1.5.0 > 1.5.0-beta.1
    if (preB.isEmpty) return -1;
    final pLen = preA.length > preB.length ? preA.length : preB.length;
    for (var i = 0; i < pLen; i++) {
      if (i >= preA.length) return -1;
      if (i >= preB.length) return 1;
      final na = int.tryParse(preA[i]);
      final nb = int.tryParse(preB[i]);
      if (na != null && nb != null) {
        if (na != nb) return na.compareTo(nb);
      } else {
        final c = preA[i].compareTo(preB[i]);
        if (c != 0) return c;
      }
    }
    return 0;
  }

  static (List<int>, List<String>) _splitSemVer(String raw) {
    var clean = raw.trim();
    if (clean.startsWith('v') || clean.startsWith('V')) {
      clean = clean.substring(1);
    }
    final plusIdx = clean.indexOf('+');
    if (plusIdx >= 0) clean = clean.substring(0, plusIdx);
    final dashIdx = clean.indexOf('-');
    final coreStr = dashIdx >= 0 ? clean.substring(0, dashIdx) : clean;
    final preStr = dashIdx >= 0 ? clean.substring(dashIdx + 1) : '';
    final core = coreStr
        .split('.')
        .map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    final pre = preStr.isEmpty ? const <String>[] : preStr.split('.');
    return (core, pre);
  }

  static String _bytesToHex(List<int> bytes) {
    final buf = StringBuffer();
    for (final b in bytes) {
      buf.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }

  static String _cleanErr(Object e) {
    final s = e.toString();
    return s.startsWith('Exception: ') ? s.substring(11) : s;
  }
}

class UpdateCancelledException implements Exception {
  const UpdateCancelledException();
  @override
  String toString() => '已取消下载';
}

class _ParsedGithubRelease {
  const _ParsedGithubRelease({
    required this.tagName,
    required this.versionLabel,
    required this.comparableVersion,
    required this.isPreRelease,
    required this.htmlUrl,
    required this.notes,
    required this.publishedAt,
    required this.platformAssets,
  });

  final String tagName;
  final String versionLabel;
  final String comparableVersion;
  final bool isPreRelease;
  final String htmlUrl;
  final String notes;
  final String publishedAt;
  final List<UpdateReleaseAsset> platformAssets;
}
