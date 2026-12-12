import '../entities/update_manifest.dart';

abstract class UpdateRepository {
  Future<UpdateCheckResult> checkForUpdates({bool syncHotAssets = true});
  Future<bool> verifyManifestSignature(SignedUpdateManifest manifest);
}
