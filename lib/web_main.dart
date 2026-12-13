import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'application/providers/homework_controller.dart';
import 'data/repositories/local_homework_repository.dart';
import 'domain/entities/homework_db.dart';

class _BrowserBoard extends LocalHomeworkRepository {
  @override
  Future<HomeworkDb> load() async => HomeworkDb.blank();
  @override
  Future<void> save(HomeworkDb db) async {} // No credentials on disk.
  @override
  Future<String> getDataDirectoryPath() async => '';
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ProviderScope(
      overrides: [
        homeworkRepositoryProvider.overrideWithValue(_BrowserBoard()),
      ],
      child: const ZuoyetieApp(),
    ),
  );
}
