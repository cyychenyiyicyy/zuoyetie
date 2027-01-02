import 'package:flutter/services.dart' show rootBundle;
import 'package:zuoyetie/core/theme/theme_pack.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/application/providers/plugin_controller.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/core/theme/zuoyetie_tokens.dart';
import 'package:zuoyetie/data/plugins/builtin_plugins.dart';
import 'package:zuoyetie/data/plugins/plugin_repository.dart';
import 'package:zuoyetie/domain/entities/checkin_models.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/domain/entities/plugin_models.dart';
import 'package:zuoyetie/domain/repositories/homework_repository.dart';
import 'package:zuoyetie/presentation/widgets/board/homework_board.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/plugin_settings_section.dart';
import 'package:zuoyetie/presentation/widgets/plugins/plugin_page_view.dart';

class _MemHomeworkRepo implements HomeworkRepository {
  _MemHomeworkRepo(this._db);
  HomeworkDb _db;

  @override
  Future<HomeworkDb> load() async => _db;

  @override
  Future<void> save(HomeworkDb db) async {
    _db = db;
  }

  @override
  Future<String> getDataDirectoryPath() async => '/tmp/zuoyetie-test-mem';

  @override
  String exportMarkdown(HomeworkDb db, String dateKey) => '';

  @override
  String exportJsonString(HomeworkDb db) => '{}';

  @override
  HomeworkDb mergeImportedJson(HomeworkDb current, String rawJson) => current;
}

class _MemPluginRepo extends PluginRepository {
  _MemPluginRepo() : super(pluginsDirProvider: () async => '/tmp/zuoyetie-mem');

  PersistedPluginState _state = const PersistedPluginState();

  @override
  Future<List<ZuoyetiePluginManifest>> loadDiskPlugins() async =>
      const <ZuoyetiePluginManifest>[];

  @override
  Future<PersistedPluginState> loadState() async => _state;

  @override
  Future<void> saveState(PersistedPluginState state) async {
    _state = state;
  }
}

HomeworkDb _sampleChristmasDb() {
  const date = '2026-12-25';
  return const HomeworkDb(
    prefs: UserPrefs(theme: 'christmas', scale: 1.0),
    days: <String, Map<String, List<HomeworkItem>>>{
      date: <String, List<HomeworkItem>>{
        'chinese': <HomeworkItem>[
          HomeworkItem(id: 'c1', book: '背诵', detail: '古诗两首', due: '明天', ts: 1),
        ],
        'math': <HomeworkItem>[
          HomeworkItem(
            id: 'm1',
            book: '练习册',
            detail: 'P42-43 第1-8题',
            due: '今天',
            ts: 2,
          ),
          HomeworkItem(
            id: 'm2',
            book: '试卷',
            detail: '期末模拟卷(一)大题',
            due: '晚自习',
            ts: 3,
          ),
        ],
        'english': <HomeworkItem>[
          HomeworkItem(id: 'e1', book: '默写', detail: 'Unit 5 重点词组', ts: 4),
        ],
      },
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => ThemePack.loadBundled(rootBundle));
  group('Christmas atmosphere theme', () {
    test(
      'UserPrefs supports christmas while keeping legacy winter -> light',
      () {
        expect(
          UserPrefs.fromJson(<String, dynamic>{'theme': 'christmas'}).theme,
          'christmas',
        );
        expect(
          UserPrefs.fromJson(<String, dynamic>{'theme': 'winter'}).theme,
          'light',
        );
        final tokens = AppTheme.build('christmas').extension<ZuoyetieTokens>();
        expect(tokens?.themeId, 'christmas');
        expect(tokens?.isDark, isFalse);
        expect(tokens?.pack.canvas?.placesCards, isTrue);
      },
    );

    testWidgets(
      'Christmas tree retains editable homework and readable details',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = _sampleChristmasDb();
        String? tappedSubject;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build('christmas'),
            home: Scaffold(
              body: HomeworkBoard(
                db: db,
                activeDate: '2026-12-25',
                previewScale: 1.0,
                onOpenSubject: (id) => tappedSubject = id,
                onOpenRingPicker: () {},
                onCopyYesterday: () {},
                onOpenOverview: () {},
                onHideAiOrder: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('canvas-board')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('board-content-frame')),
          findsOneWidget,
        );
        expect(find.text('数学'), findsOneWidget);
        expect(
          find.textContaining('P42-43 第1-8题', findRichText: true),
          findsOneWidget,
        );

        await tester.tap(find.text('数学'));
        await tester.pump();
        expect(tappedSubject, 'math');
      },
    );
  });

  testWidgets('tree reflows long homework at 180% and exposes the final note', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(780, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const date = '2026-12-25';
    final base = _sampleChristmasDb();
    final db = base.copyWith(
      days: {
        date: {
          ...base.dayMap(date),
          'biology': [
            HomeworkItem(
              id: 'b',
              book: '观察记录',
              detail: '观察洋葱表皮细胞并整理实验记录。' * 8,
              note: '最后一条不能被工具栏遮挡',
              ts: 10,
            ),
          ],
        },
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build('christmas'),
        home: Scaffold(
          body: HomeworkBoard(
            db: db,
            activeDate: date,
            previewScale: 1.8,
            onOpenSubject: (_) {},
            onOpenRingPicker: () {},
            onCopyYesterday: () {},
            onOpenOverview: () {},
            onHideAiOrder: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));
    final end = find.text('最后一条不能被工具栏遮挡');
    await tester.ensureVisible(end);
    await tester.pump();
    expect(tester.getBottomLeft(end).dy, lessThan(510));
    expect(tester.getTopLeft(end).dy, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  group('TypeScript plugin system & explicit check-in', () {
    test('built-in demo plugins are disabled by default', () {
      for (final plugin in kBuiltinPlugins) {
        expect(plugin.defaultEnabled, isFalse);
      }
    });

    test(
      'parses manifest with dockPages, dockButtons, dockCapsules and settings',
      () {
        final parsed = ZuoyetiePluginManifest.fromJson(<String, dynamic>{
          'id': 'community.demo',
          'name': '演示插件',
          'version': '1.2.0',
          'author': 'Tester',
          'dockPages': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'main',
              'label': '演示页',
              'icon': 'rocket',
              'title': '演示标题',
              'body': <String, dynamic>{
                'type': 'text',
                'text': '你好 {{date.key}}',
              },
            },
          ],
          'dockButtons': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'btn1',
              'label': '快捷动作',
              'icon': 'bolt',
              'actionId': 'notify',
            },
          ],
          'dockCapsules': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'weather',
              'icon': 'sun',
              'title': '晴 20°C',
              'subtitle': '厦门',
            },
          ],
          'settings': <Map<String, dynamic>>[
            <String, dynamic>{
              'key': 'enabledFlag',
              'type': 'toggle',
              'label': '测试开关',
              'defaultValue': true,
            },
          ],
        });

        expect(parsed, isNotNull);
        expect(parsed!.dockPages.single.label, '演示页');
        expect(parsed.dockButtons.single.label, '快捷动作');
        expect(parsed.dockCapsules.single.title, '晴 20°C');
        expect(parsed.settings.single.type, PluginSettingType.toggle);
        expect(parsed.defaultSettingsMap()['enabledFlag'], isTrue);
      },
    );

    testWidgets(
      'Enabling demo plugins renders dock page, weather capsule, and MD3 settings',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 820);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = _sampleChristmasDb();
        final container = ProviderContainer(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(_MemHomeworkRepo(db)),
            pluginRepositoryProvider.overrideWithValue(_MemPluginRepo()),
          ],
        );
        addTearDown(container.dispose);

        // Built-in demo plugins start disabled by default
        expect(
          container.read(pluginControllerProvider).enabledPlugins,
          isEmpty,
        );

        // Enable countdown & weather demo plugins
        final ctrl = container.read(pluginControllerProvider.notifier);
        await ctrl.setPluginEnabled('official.class-countdown', true);
        await ctrl.setPluginEnabled('official.classroom-weather', true);

        final pluginState = container.read(pluginControllerProvider);
        expect(pluginState.dockPages, isNotEmpty);
        expect(pluginState.dockCapsules, isNotEmpty);
        final pageEntry = pluginState.dockPages.first;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.build('light'),
              home: Scaffold(
                body: PluginPageView(
                  entry: pageEntry,
                  onBackToBoard: () {},
                  onOpenPluginSettings: () {},
                  onDispatchAction: (_, _, _) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('班级倒计时与值日助手'), findsOneWidget);
        expect(find.textContaining('期末学业检测'), findsOneWidget);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.build('light'),
              home: const Scaffold(
                body: SingleChildScrollView(child: PluginSettingsSection()),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('powered by mortise'), findsOneWidget);
        expect(find.text('TypeScript 插件扩展中心'), findsNothing);
        expect(find.text('班级倒计时与值日'), findsOneWidget);
        expect(find.text('今日天气胶囊'), findsOneWidget);
        expect(find.text('倒计时目标名称'), findsOneWidget);
      },
    );

    test('CheckinData requires explicit registration before showing cards', () {
      const day = '2026-12-16';
      const initial = CheckinData();
      expect(initial.isItemRegistered(day, 'hw-1'), isFalse);

      final confirmed = initial.registerItem(day, 'hw-1');
      expect(confirmed.isItemRegistered(day, 'hw-1'), isTrue);
      expect(confirmed.effectiveMissingSeats(day, 'hw-1'), isEmpty);

      final roundTrip = CheckinData.fromJson(confirmed.toJson());
      expect(roundTrip.isItemRegistered(day, 'hw-1'), isTrue);

      final removed = roundTrip.unregisterItem(day, 'hw-1');
      expect(removed.isItemRegistered(day, 'hw-1'), isFalse);

      // Unmarking the last missing seat of an already-registered item keeps it registered.
      const legacy = CheckinData(
        days: <String, DayCheckinRecord>{
          day: DayCheckinRecord(
            missingByItem: <String, List<int>>{
              'hw-legacy': <int>[5],
            },
          ),
        },
      );
      expect(legacy.isItemRegistered(day, 'hw-legacy'), isTrue);
      final submitted = legacy.toggleMissing(day, 'hw-legacy', 5);
      expect(submitted.isItemRegistered(day, 'hw-legacy'), isTrue);
      expect(submitted.effectiveMissingSeats(day, 'hw-legacy'), isEmpty);
    });

    test(
      'PluginController concurrent toggle before reload preserves disk state',
      () async {
        final repo = _MemPluginRepo();
        await repo.saveState(
          const PersistedPluginState(
            enabledMap: <String, bool>{'official.class-countdown': true},
            settingsMap: <String, Map<String, dynamic>>{
              'official.classroom-weather': <String, dynamic>{
                'city': '北京',
                'airQuality': '良',
              },
            },
          ),
        );
        final container = ProviderContainer(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(
              _MemHomeworkRepo(_sampleChristmasDb()),
            ),
            pluginRepositoryProvider.overrideWithValue(repo),
          ],
        );
        addTearDown(container.dispose);

        // Trigger concurrent toggle & setting edit while initial reload is pending.
        final ctrl = container.read(pluginControllerProvider.notifier);
        await ctrl.setPluginEnabled('official.classroom-weather', true);
        await ctrl.updatePluginSetting(
          'official.classroom-weather',
          'city',
          '上海',
        );
        await ctrl.reload();

        final st = container.read(pluginControllerProvider);
        expect(st.enabledMap['official.class-countdown'], isTrue);
        expect(st.enabledMap['official.classroom-weather'], isTrue);
        expect(st.settingsMap['official.classroom-weather']?['city'], '上海');
        expect(
          st.settingsMap['official.classroom-weather']?['airQuality'],
          '良',
        );
      },
    );

    testWidgets('PluginUiRenderer handles empty statGrid without throwing', (
      tester,
    ) async {
      final db = _sampleChristmasDb();
      final container = ProviderContainer(
        overrides: [
          homeworkRepositoryProvider.overrideWithValue(_MemHomeworkRepo(db)),
          pluginRepositoryProvider.overrideWithValue(_MemPluginRepo()),
        ],
      );
      addTearDown(container.dispose);

      const emptyGridPage = PluginDockPageSpec(
        id: 'empty-grid',
        label: '空网格',
        icon: 'dashboard',
        title: '空网格容错测试',
        body: PluginUiNode(type: 'statGrid'),
      );
      final entry = RegisteredDockPage(
        plugin: kBuiltinPlugins.first,
        page: emptyGridPage,
        pageKey: 'official.class-countdown::empty-grid',
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.build('christmas'),
            home: Scaffold(
              body: PluginPageView(
                entry: entry,
                onBackToBoard: () {},
                onOpenPluginSettings: () {},
                onDispatchAction: (_, _, _) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('空网格容错测试'), findsOneWidget);
    });
  });
}
