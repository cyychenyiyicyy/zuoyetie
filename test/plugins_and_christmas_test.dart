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
import 'package:zuoyetie/presentation/widgets/board/christmas_tree_board.dart';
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
        'physics': <HomeworkItem>[
          HomeworkItem(id: 'p1', book: '导学案', detail: '电路图专项训练', ts: 5),
        ],
        'chemistry': <HomeworkItem>[
          HomeworkItem(id: 'ch1', book: '同步练', detail: '化学方程式配平', ts: 6),
        ],
        'history': <HomeworkItem>[
          HomeworkItem(id: 'h1', book: '笔记', detail: '整理第三单元时间轴', ts: 7),
        ],
      },
    },
  );
}

void main() {
  group('Christmas tree theme & pyramid layout', () {
    test('UserPrefs supports christmas while keeping legacy winter -> light', () {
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
      expect(tokens?.isDark, isTrue);
    });

    test('buildChristmasTreeTiers forms a 1-2-3 pyramid for 6 subjects', () {
      final db = _sampleChristmasDb();
      final dayMap = db.dayMap('2026-12-25');
      final nodes = <ChristmasTreeNode>[
        for (final s in db.allSubjects)
          if ((dayMap[s.id]?.isNotEmpty ?? false))
            ChristmasTreeNode(subject: s, items: dayMap[s.id]!),
      ];

      final tiers = buildChristmasTreeTiers(nodes, viewportWidth: 1280);
      expect(tiers.map((r) => r.length).toList(), <int>[1, 2, 3]);
      // Heaviest subject (math, 2 items) should sit in the wider bottom tier.
      expect(
        tiers.last.any((n) => n.subject.id == 'math'),
        isTrue,
      );
    });

    testWidgets('HomeworkBoard renders ChristmasTreeBoard in christmas theme', (
      tester,
    ) async {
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

      expect(find.byKey(const ValueKey('christmas-tree-board')), findsOneWidget);
      expect(find.text('数学'), findsOneWidget);
      expect(find.textContaining('P42-43 第1-8题'), findsOneWidget);

      await tester.tap(find.text('数学'));
      await tester.pump();
      expect(tappedSubject, 'math');
    });
  });

  group('TypeScript plugin system', () {
    test('parses manifest with dockPages, dockButtons and settings', () {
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
            'body': <String, dynamic>{'type': 'text', 'text': '你好 {{date.key}}'},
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
      expect(parsed.settings.single.type, PluginSettingType.toggle);
      expect(parsed.defaultSettingsMap()['enabledFlag'], isTrue);
    });

    testWidgets('PluginPageView and PluginSettingsSection render cleanly', (
      tester,
    ) async {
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

      final pluginState = container.read(pluginControllerProvider);
      final pageEntry = pluginState.dockPages.first;
      expect(pageEntry.plugin.id, kBuiltinPlugins.first.id);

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

      expect(find.text('TypeScript 插件扩展中心'), findsOneWidget);
      expect(find.text('班级倒计时与值日'), findsOneWidget);
      expect(find.text('今日天气胶囊'), findsOneWidget);
      expect(find.text('倒计时目标名称'), findsOneWidget);
      expect(pluginState.dockCapsules, isNotEmpty);
    });

    test('CheckinData requires explicit registration before showing cards', () {
      const day = '2026-12-16';
      const initial = CheckinData();
      expect(initial.isItemRegistered(day, 'hw-1'), isFalse);

      // Explicit confirmation registers item even with 0 missing seats
      final confirmed = initial.registerItem(day, 'hw-1');
      expect(confirmed.isItemRegistered(day, 'hw-1'), isTrue);
      expect(confirmed.effectiveMissingSeats(day, 'hw-1'), isEmpty);

      // JSON round-trip preserves registered items
      final roundTrip = CheckinData.fromJson(confirmed.toJson());
      expect(roundTrip.isItemRegistered(day, 'hw-1'), isTrue);

      // Unregistering removes it cleanly from overview
      final removed = roundTrip.unregisterItem(day, 'hw-1');
      expect(removed.isItemRegistered(day, 'hw-1'), isFalse);
    });
  });
}
