import '../entities/homework_db.dart';

abstract class HomeworkRepository {
  Future<String> getDataDirectoryPath();
  Future<HomeworkDb> load();
  Future<void> save(HomeworkDb db);
  String exportMarkdown(HomeworkDb db, String dateKey);
  String exportJsonString(HomeworkDb db);
  HomeworkDb mergeImportedJson(HomeworkDb current, String rawJson);
}
