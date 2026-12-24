import '../entities/update_manifest.dart';

abstract class UpdateRepository {
  Future<UpdateCheckResult> checkForUpdates({
    bool syncHotAssets = true,
    bool includePreRelease = false,
    bool useMirror = false,
    String customMirror = '',
    String source = 'auto',
    String? targetOs,
  });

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
  });

  Future<bool> verifyManifestSignature(SignedUpdateManifest manifest);
}
