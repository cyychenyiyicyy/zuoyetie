import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';
import '../../domain/entities/update_manifest.dart';
import '../../domain/repositories/update_repository.dart';

/// Pure-Dart Ed25519 signed update verifier + hot-data assets synchronizer.
///
/// Native binary updates use signed release packages (deb / exe / AppImage),
/// while mutable classroom data (textbook catalogs, templates) hot-syncs into
/// `<userData>/zuoyetie/hot_assets/` without reinstalling binaries.
class SignedUpdateRepository implements UpdateRepository {
  SignedUpdateRepository({
    this.hotAssetsDirProvider,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final Future<String?> Function()? hotAssetsDirProvider;
  final http.Client _client;
  final Ed25519 _ed25519 = Ed25519();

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

      final publicKey = SimplePublicKey(
        pubKeyBytes,
        type: KeyPairType.ed25519,
      );
      return await _ed25519.verify(
        payloadBytes,
        signature: Signature(sigBytes, publicKey: publicKey),
      );
    } catch (_) {
      return false;
    }
  }

  @override
  Future<UpdateCheckResult> checkForUpdates({bool syncHotAssets = true}) async {
    try {
      final rawManifest = await _fetchManifestJson();
      if (rawManifest == null) {
        return const UpdateCheckResult(
          hasUpdate: false,
          signatureVerified: false,
          currentVersion: AppConstants.appVersion,
          latestVersion: AppConstants.appVersion,
          message: '暂时无法连接更新服务器',
        );
      }

      final manifest = SignedUpdateManifest.fromJson(rawManifest);
      final verified = await verifyManifestSignature(manifest);
      if (!verified) {
        return UpdateCheckResult(
          hasUpdate: false,
          signatureVerified: false,
          currentVersion: AppConstants.appVersion,
          latestVersion: manifest.version,
          message: '更新清单 Ed25519 签名校验未通过，已拒绝应用',
        );
      }

      var hotUpdated = false;
      if (syncHotAssets && manifest.hotAssetsUrl.isNotEmpty) {
        hotUpdated = await _syncHotAssets(manifest.hotAssetsUrl);
      }

      final hasNewer =
          compareVersions(manifest.version, AppConstants.appVersion) > 0;
      return UpdateCheckResult(
        hasUpdate: hasNewer,
        signatureVerified: true,
        currentVersion: AppConstants.appVersion,
        latestVersion: manifest.version,
        releaseUrl: manifest.releaseUrl,
        hotAssetsUpdated: hotUpdated,
        message: hasNewer
            ? '发现已签名新版本 v${manifest.version}（当前 v${AppConstants.appVersion}）'
            : (hotUpdated
                ? '已是最新版本 v${AppConstants.appVersion}，教材与素材已静默热更'
                : '已是最新版本 v${AppConstants.appVersion}'),
      );
    } catch (e) {
      return UpdateCheckResult(
        hasUpdate: false,
        signatureVerified: false,
        currentVersion: AppConstants.appVersion,
        latestVersion: AppConstants.appVersion,
        message: '检查更新失败：$e',
      );
    }
  }

  Future<Map<String, dynamic>?> _fetchManifestJson() async {
    // Primary: Gitee API v5 contents (bypasses raw CDN staleness)
    final apiUri = Uri.parse(
      'https://gitee.com/api/v5/repos/${AppConstants.updateGiteeOwner}/${AppConstants.updateGiteeRepo}/contents/native-manifest.json?ref=${AppConstants.updateGiteeBranch}',
    );
    try {
      final res = await _client.get(
        apiUri,
        headers: const <String, String>{
          'Accept': 'application/json',
          'User-Agent': 'Zuoyetie-Updater/${AppConstants.appVersion}',
        },
      ).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final wrapper = jsonDecode(res.body) as Map<String, dynamic>;
        final content = (wrapper['content'] ?? '').toString().replaceAll(RegExp(r'\s+'), '');
        if (content.isNotEmpty) {
          return jsonDecode(utf8.decode(base64Decode(content)))
              as Map<String, dynamic>;
        }
      }
    } catch (_) {
      // Fallback to raw URL
    }

    final rawUri = Uri.parse(
      'https://gitee.com/${AppConstants.updateGiteeOwner}/${AppConstants.updateGiteeRepo}/raw/${AppConstants.updateGiteeBranch}/native-manifest.json',
    );
    try {
      final res = await _client.get(rawUri).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        return jsonDecode(res.body) as Map<String, dynamic>;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<bool> _syncHotAssets(String url) async {
    if (hotAssetsDirProvider == null) return false;
    try {
      final hotDir = await hotAssetsDirProvider!();
      if (hotDir == null) return false;
      final res = await _client
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return false;
      final decoded = jsonDecode(res.body);
      if (decoded is! Map) return false;

      final books = decoded['books'];
      if (books is Map) {
        final booksDir = Directory(p.join(hotDir, 'books'));
        await booksDir.create(recursive: true);
        for (final entry in books.entries) {
          final safeName = entry.key.toString().replaceAll(RegExp(r'[^a-z]'), '');
          if (safeName.isEmpty) continue;
          final f = File(p.join(booksDir.path, 'books-$safeName.json'));
          await f.writeAsString(jsonEncode(entry.value), flush: true);
        }
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  static int compareVersions(String a, String b) {
    final pa = a.split('.').map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0).toList();
    final pb = b.split('.').map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0).toList();
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }
}
