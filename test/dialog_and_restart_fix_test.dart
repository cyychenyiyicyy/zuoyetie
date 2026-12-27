import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show ByteData, FontLoader, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:zuoyetie/application/providers/central_control_controller.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/application/providers/plugin_controller.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/core/theme/theme_pack.dart';
import 'package:zuoyetie/core/utils/date_utils.dart';
import 'package:zuoyetie/data/plugins/plugin_repository.dart';
import 'package:zuoyetie/data/repositories/central_control_repository.dart';
import 'package:zuoyetie/domain/entities/central_control_models.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/domain/entities/plugin_models.dart';
import 'package:zuoyetie/domain/repositories/homework_repository.dart';
import 'package:zuoyetie/presentation/screens/main_board_screen.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/central_control_settings_section.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/homework_editor_dialog.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/settings_dialog.dart';

class _MemHomeworkRepo implements HomeworkRepository {
  _MemHomeworkRepo(this._db);
  HomeworkDb _db;

  @override
  Future<String> getDataDirectoryPath() async => Directory.systemTemp.path;

  @override
  Future<HomeworkDb> load() async => _db;

  @override
  Future<void> save(HomeworkDb db) async => _db = db;

  @override
  String exportJsonString(HomeworkDb db) => '{}';

  @override
  String exportMarkdown(HomeworkDb db, String dateKey) => '';

  @override
  HomeworkDb mergeImportedJson(HomeworkDb current, String rawJson) => current;
}

class _MemPluginRepo extends PluginRepository {
  _MemPluginRepo()
    : super(pluginsDirProvider: () async => Directory.systemTemp.path);

  PersistedPluginState _state = const PersistedPluginState();

  @override
  Future<List<ZuoyetiePluginManifest>> loadDiskPlugins() async =>
      const <ZuoyetiePluginManifest>[];

  @override
  Future<PersistedPluginState> loadState() async => _state;

  @override
  Future<void> saveState(PersistedPluginState state) async => _state = state;
}

class _StubCentralRepo extends CentralControlRepository {
  @override
  Future<CentralDeviceStateSnapshot> fetchDeviceState(
    CentralControlConfig config, {
    String machineId = '',
    String macAddress = '',
  }) async {
    return CentralDeviceStateSnapshot(
      config: config,
      pendingCommands: const <CentralCommand>[],
    );
  }

  @override
  Future<Map<String, dynamic>> sendHeartbeat(
    CentralControlConfig config,
    Map<String, dynamic> telemetry, {
    String machineId = '',
    String macAddress = '',
  }) async => <String, dynamic>{'ok': true};

  @override
  Stream<CentralSseEvent> openEventStream(
    CentralControlConfig config,
    http.Client streamClient,
  ) {
    final c = StreamController<CentralSseEvent>();
    return c.stream;
  }
}

class _ReadyUpdateCentralController extends CentralControlController {
  bool restartInvoked = false;

  @override
  CentralControlRuntimeState build() {
    return const CentralControlRuntimeState(
      sseConnected: true,
      updateReadyToInstall: true,
      readyUpdateVersion: '2.0.6',
      updateStatus: 'v2.0.6 已下载就绪 · 无人操作约 2 分钟后自动重启（可立即重启）',
    );
  }

  @override
  Future<({bool ok, String message})> restartToApplyUpdateNow({
    Future<void> Function(String version)? onBeforeQuit,
  }) async {
    restartInvoked = true;
    state = state.copyWith(updateRestarting: true);
    return (ok: true, message: '已开始立即重启更新至 v2.0.6');
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await ThemePack.loadBundled(rootBundle);
  });

  testWidgets(
    'SettingsDialog clips cleanly to single outer radius with no conflicting inner sidebar borderRadius',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const db = HomeworkDb(prefs: UserPrefs(theme: 'light'));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(_MemHomeworkRepo(db)),
            pluginRepositoryProvider.overrideWithValue(_MemPluginRepo()),
            centralControlRepositoryProvider.overrideWithValue(
              _StubCentralRepo(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.build('light'),
            home: const Scaffold(body: Center(child: SettingsDialog())),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final dialogWidget = tester.widget<Dialog>(
        find.byKey(const ValueKey('settings-dialog')),
      );
      expect(dialogWidget.clipBehavior, Clip.antiAlias);

      // Left sidebar container must NOT specify a conflicting inner borderRadius
      final containers = tester.widgetList<Container>(
        find.descendant(
          of: find.byKey(const ValueKey('settings-dialog')),
          matching: find.byType(Container),
        ),
      );
      final sidebar = containers.where((c) {
        final dec = c.decoration;
        return dec is BoxDecoration &&
            dec.border is Border &&
            (dec.border! as Border).right != BorderSide.none &&
            dec.color != null;
      });
      expect(sidebar, isNotEmpty);
      for (final s in sidebar) {
        final dec = s.decoration! as BoxDecoration;
        expect(
          dec.borderRadius,
          isNull,
          reason:
              'SettingsDialog sidebar must rely on outer Dialog clip rather than painting a second inner corner radius',
        );
      }
    },
  );

  testWidgets(
    'HomeworkEditorDialog transparent split wrapper has borderless shape and Clip.none (zero seam lines between cards)',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final today = ZuoyetieDateUtils.todayKey();
      final db = HomeworkDb(
        prefs: const UserPrefs(theme: 'light'),
        days: <String, Map<String, List<HomeworkItem>>>{
          today: const <String, List<HomeworkItem>>{
            'math': <HomeworkItem>[
              HomeworkItem(id: 'm1', book: '校本作业', detail: 'P18-19', ts: 1),
            ],
          },
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(_MemHomeworkRepo(db)),
            pluginRepositoryProvider.overrideWithValue(_MemPluginRepo()),
            centralControlRepositoryProvider.overrideWithValue(
              _StubCentralRepo(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.build('light'),
            home: Scaffold(
              body: Center(
                child: HomeworkEditorDialog(
                  subjectId: 'math',
                  onBackToRing: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Both Step 1 and Step 2 must render inside a completely borderless transparent Dialog wrapper
      void verifyWrapper() {
        final dialog = tester.widget<Dialog>(find.byType(Dialog).first);
        expect(dialog.backgroundColor, Colors.transparent);
        expect(dialog.elevation, 0);
        expect(dialog.shadowColor, Colors.transparent);
        expect(dialog.clipBehavior, Clip.none);
        expect(dialog.shape, isA<RoundedRectangleBorder>());
        expect(
          (dialog.shape! as RoundedRectangleBorder).side,
          BorderSide.none,
          reason:
              'Outer transparent Dialog wrapper must NOT inherit dialogTheme outline border across the gap between left and right cards',
        );
      }

      verifyWrapper();
      // Advance to Step 2 (concrete filling view after picking a book)
      await tester.tap(find.text('校本作业').first);
      await tester.pumpAndSettle();
      verifyWrapper();
    },
  );

  testWidgets(
    'Desktop floating update banner and Central Control settings both expose one-click immediate restart button',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final controller = _ReadyUpdateCentralController();
      const db = HomeworkDb(
        prefs: UserPrefs(theme: 'light'),
        control: CentralControlConfig(
          enrolled: true,
          serverUrl: 'https://school.example/sync',
          deviceId: 'dev_1',
          deviceToken: 'tok_1',
          orgName: '示例中学',
          classId: 'cls_1',
          className: '高一(1)班',
          updateDirective: CentralUpdateDirective(
            mode: 'latest',
            timing: 'idle',
            targetVersion: '2.0.6',
          ),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(_MemHomeworkRepo(db)),
            pluginRepositoryProvider.overrideWithValue(_MemPluginRepo()),
            centralControlRepositoryProvider.overrideWithValue(
              _StubCentralRepo(),
            ),
            centralControlControllerProvider.overrideWith(() => controller),
          ],
          child: MaterialApp(
            theme: AppTheme.build('light'),
            home: const MainBoardScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Floating card & immediate restart button visible on main board
      expect(
        find.byKey(const ValueKey('floating-update-status-card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('floating-restart-update-btn')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('floating-restart-update-btn')),
      );
      await tester.pump();
      expect(controller.restartInvoked, isTrue);

      // Clean up MainBoardScreen timers before switching widget tree
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      // Also verify Central Control settings section exposes the immediate restart button
      final controller2 = _ReadyUpdateCentralController();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(_MemHomeworkRepo(db)),
            pluginRepositoryProvider.overrideWithValue(_MemPluginRepo()),
            centralControlRepositoryProvider.overrideWithValue(
              _StubCentralRepo(),
            ),
            centralControlControllerProvider.overrideWith(() => controller2),
          ],
          child: MaterialApp(
            theme: AppTheme.build('light'),
            home: const Scaffold(
              body: SingleChildScrollView(
                child: CentralControlSettingsSection(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final settingsBtn = find.byKey(
        const ValueKey('central-restart-update-btn'),
      );
      expect(settingsBtn, findsOneWidget);
      await tester.ensureVisible(settingsBtn);
      await tester.tap(settingsBtn);
      await tester.pump();
      expect(controller2.restartInvoked, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  final captureDir = Platform.environment['ZUOYETIE_CAPTURE_FIX_DIR'] ?? '';
  testWidgets(
    'Visual capture of fixed SettingsDialog, HomeworkEditorDialog split cards, and immediate restart banner',
    (tester) async {
      Directory(captureDir).createSync(recursive: true);
      await tester.runAsync(() async {
        final flutterRoot = Platform.environment['FLUTTER_ROOT'];
        if (flutterRoot != null && flutterRoot.isNotEmpty) {
          final iconFont = File(
            p.join(
              flutterRoot,
              'bin',
              'cache',
              'artifacts',
              'material_fonts',
              'MaterialIcons-Regular.otf',
            ),
          );
          if (iconFont.existsSync()) {
            final bytes = iconFont.readAsBytesSync();
            final loader = FontLoader('MaterialIcons')
              ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
            await loader.load();
          }
        }
        for (final face in const <String>['regular', 'medium']) {
          final f = File(p.join('assets', 'type', 'ui-$face.ttf'));
          if (f.existsSync()) {
            final bytes = f.readAsBytesSync();
            final loader = FontLoader('Board Sans')
              ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
            await loader.load();
          }
        }
      });

      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      Future<void> snap(GlobalKey key, String name) async {
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 1.0);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          await File(
            p.join(captureDir, name),
          ).writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
        });
      }

      final today = ZuoyetieDateUtils.todayKey();
      HomeworkDb sampleDb(String theme) => HomeworkDb(
        prefs: UserPrefs(theme: theme),
        days: <String, Map<String, List<HomeworkItem>>>{
          today: const <String, List<HomeworkItem>>{
            'math': <HomeworkItem>[
              HomeworkItem(
                id: 'm1',
                book: '导学案',
                detail: '5.4.1',
                due: '晚自习下课交',
                note: '第3、7题不用写；红笔订正错题',
                ts: 1,
              ),
              HomeworkItem(
                id: 'm2',
                book: '校本作业',
                detail: 'P18-19',
                due: '明天交',
                ts: 2,
              ),
            ],
            'chinese': <HomeworkItem>[
              HomeworkItem(
                id: 'c1',
                book: '同步学与练',
                detail: 'P42-44',
                due: '明天交',
                ts: 3,
              ),
            ],
          },
        },
        control: const CentralControlConfig(
          enrolled: true,
          serverUrl: 'https://school.example/sync',
          deviceId: 'dev_1',
          deviceToken: 'tok_1',
          orgName: '示例中学',
          classId: 'cls_1',
          className: '高一(1)班',
          updateDirective: CentralUpdateDirective(
            mode: 'latest',
            timing: 'idle',
            targetVersion: '2.0.6',
          ),
        ),
      );

      for (final theme in const <String>['light', 'dark', 'christmas']) {
        final key = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey('cap-settings-$theme'),
            overrides: [
              homeworkRepositoryProvider.overrideWithValue(
                _MemHomeworkRepo(sampleDb(theme)),
              ),
              pluginRepositoryProvider.overrideWithValue(_MemPluginRepo()),
              centralControlRepositoryProvider.overrideWithValue(
                _StubCentralRepo(),
              ),
            ],
            child: RepaintBoundary(
              key: key,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: AppTheme.build(theme),
                home: const Scaffold(
                  backgroundColor: Color(0xFF8CA095),
                  body: Center(child: SettingsDialog()),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await snap(key, 'settings-$theme.png');
      }

      for (final theme in const <String>['light', 'dark']) {
        final key = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey('cap-editor-$theme'),
            overrides: [
              homeworkRepositoryProvider.overrideWithValue(
                _MemHomeworkRepo(sampleDb(theme)),
              ),
              pluginRepositoryProvider.overrideWithValue(_MemPluginRepo()),
              centralControlRepositoryProvider.overrideWithValue(
                _StubCentralRepo(),
              ),
            ],
            child: RepaintBoundary(
              key: key,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: AppTheme.build(theme),
                home: Scaffold(
                  backgroundColor: theme == 'dark'
                      ? const Color(0xFF0A100D)
                      : const Color(0xFF8CA095),
                  body: Center(
                    child: HomeworkEditorDialog(
                      subjectId: 'math',
                      onBackToRing: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await snap(key, 'add-hw-step1-$theme.png');

        await tester.tap(find.text('校本作业').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await snap(key, 'add-hw-step2-$theme.png');
      }

      final readyKey = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('cap-ready'),
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(
              _MemHomeworkRepo(sampleDb('light')),
            ),
            pluginRepositoryProvider.overrideWithValue(_MemPluginRepo()),
            centralControlRepositoryProvider.overrideWithValue(
              _StubCentralRepo(),
            ),
            centralControlControllerProvider.overrideWith(
              _ReadyUpdateCentralController.new,
            ),
          ],
          child: RepaintBoundary(
            key: readyKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.build('light'),
              home: const MainBoardScreen(),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await snap(readyKey, 'floating-restart-banner-light.png');

      final settingsReadyKey = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('cap-settings-ready'),
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(
              _MemHomeworkRepo(sampleDb('light')),
            ),
            pluginRepositoryProvider.overrideWithValue(_MemPluginRepo()),
            centralControlRepositoryProvider.overrideWithValue(
              _StubCentralRepo(),
            ),
            centralControlControllerProvider.overrideWith(
              _ReadyUpdateCentralController.new,
            ),
          ],
          child: RepaintBoundary(
            key: settingsReadyKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.build('light'),
              home: const Scaffold(
                backgroundColor: Color(0xFF8CA095),
                body: Center(
                  child: SettingsDialog(
                    initialSection: SettingsSection.sync,
                    initialSubTab: 0,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await snap(settingsReadyKey, 'settings-central-restart-light.png');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
    skip: captureDir.isEmpty,
  );
}
