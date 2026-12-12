import '../entities/homework_db.dart';

class CloudSyncResult {
  const CloudSyncResult({
    required this.ok,
    required this.message,
    this.mergedDb,
    this.addedCount = 0,
  });

  final bool ok;
  final String message;
  final HomeworkDb? mergedDb;
  final int addedCount;
}

abstract class CloudSyncRepository {
  Future<CloudSyncResult> upload(HomeworkDb db, {bool writeDailySnapshot = false});
  Future<CloudSyncResult> downloadAndMerge(HomeworkDb currentDb);
  String computeSyncHash(HomeworkDb db);
}
