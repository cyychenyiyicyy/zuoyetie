import '../entities/homework_db.dart';

class CloudSyncResult {
  const CloudSyncResult({
    required this.ok,
    required this.message,
    this.mergedDb,
    this.addedCount = 0,
    this.conflictCount = 0,
  });

  final bool ok;
  final String message;
  final HomeworkDb? mergedDb;
  final int addedCount;
  final int conflictCount;
}

abstract class CloudSyncRepository {
  Future<CloudSyncResult> synchronize(HomeworkDb db);
  String computeSyncHash(HomeworkDb db);
}
