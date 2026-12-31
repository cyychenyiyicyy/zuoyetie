// Local Web review only. This entry point is never imported by web_main.
import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;
import 'package:zuoyetie/app.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/application/providers/plugin_controller.dart';
import 'package:zuoyetie/core/theme/theme_pack.dart';
import 'package:zuoyetie/data/repositories/local_homework_repository.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/presentation/screens/main_board_screen.dart';

class _Fixture extends LocalHomeworkRepository {
  _Fixture(this.db);
  final HomeworkDb db;
  @override
  Future<HomeworkDb> load() async => db;
  @override
  Future<void> save(HomeworkDb db) async {}
  @override
  Future<String> getDataDirectoryPath() async => '';
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!['127.0.0.1', 'localhost'].contains(Uri.base.host)) {
    throw StateError('Local preview only');
  }
  await ThemePack.loadBundled(rootBundle);
  final json = jsonDecode(
    utf8.decode((await http.get(Uri.base.resolve('fixture.json'))).bodyBytes),
  );
  final fixture = HomeworkDb.fromJson(json);
  final container = ProviderContainer(
    overrides: [
      homeworkRepositoryProvider.overrideWithValue(_Fixture(fixture)),
      desktopProjectionProvider.overrideWithValue(true),
      externalSyncHookProvider.overrideWithValue(
        ExternalBoardSyncHook(
          isReadOnly: () => true,
          onBoardEdited: (_) {},
          onRequestAccess: (_) async {},
        ),
      ),
    ],
  );
  final ctrl = container.read(pluginControllerProvider.notifier);
  final bytes = (await http.get(Uri.base.resolve('example.ztp'))).bodyBytes;
  final p = await ctrl.importFromManifest('', bytes: bytes);
  if (p == null || p.extension == null) throw StateError('Invalid extension');
  await ctrl.approvePrivileged(p, true);
  if (container.read(pluginControllerProvider).activeExtensions.isEmpty) {
    throw StateError('Consent missing');
  }
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const ZuoyetieApp(enableSplash: false),
    ),
  );
  await WidgetsBinding.instance.endOfFrame;
  web.window.dispatchEvent(web.Event('zyt:board-ready'));
}
