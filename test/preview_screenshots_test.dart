import 'package:zuoyetie/core/theme/theme_pack.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'package:zuoyetie/domain/entities/ai_lab_models.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/ai_add_dialog.dart';
import 'package:zuoyetie/presentation/common/modal_dialog_helper.dart';

import 'package:zuoyetie/application/providers/device_usage.dart';
import 'package:zuoyetie/core/constants/subjects.dart';

import 'package:file_selector/file_selector.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/card_studio.dart';

import 'dart:ui';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/providers/central_control_controller.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/application/providers/plugin_controller.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/core/utils/date_utils.dart';
import 'package:zuoyetie/data/plugins/plugin_repository.dart';
import 'package:zuoyetie/data/repositories/central_control_repository.dart';
import 'package:zuoyetie/domain/entities/central_control_models.dart';
import 'package:zuoyetie/domain/entities/checkin_models.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/card_style.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/domain/entities/plugin_models.dart';
import 'package:zuoyetie/domain/repositories/homework_repository.dart';
import 'package:zuoyetie/presentation/screens/main_board_screen.dart';
import 'package:zuoyetie/presentation/screens/mini_window_view.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/homework_editor_dialog.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/settings_dialog.dart';

class _InMemoryHomeworkRepo implements HomeworkRepository {
  _InMemoryHomeworkRepo(this._db);
  HomeworkDb _db;

  @override
  Future<String> getDataDirectoryPath() async => Directory.systemTemp.path;

  @override
  Future<HomeworkDb> load() async => _db;

  @override
  Future<void> save(HomeworkDb db) async {
    _db = db;
  }

  @override
  String exportJsonString(HomeworkDb db) => '{}';

  @override
  String exportMarkdown(HomeworkDb db, String dateKey) => '';

  @override
  HomeworkDb mergeImportedJson(HomeworkDb current, String rawJson) => current;
}

class _InMemoryPluginRepo extends PluginRepository {
  _InMemoryPluginRepo([this._diskPlugins = const <ZuoyetiePluginManifest>[]])
    : super(pluginsDirProvider: () async => Directory.systemTemp.path);

  final List<ZuoyetiePluginManifest> _diskPlugins;
  PersistedPluginState _state = const PersistedPluginState();

  @override
  Future<List<ZuoyetiePluginManifest>> loadDiskPlugins() async => _diskPlugins;

  @override
  Future<PersistedPluginState> loadState() async => _state;

  @override
  Future<void> saveState(PersistedPluginState state) async {
    _state = state;
  }
}

class _PreviewCentralRepo extends CentralControlRepository {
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
    final controller = StreamController<CentralSseEvent>();
    return controller.stream;
  }

  @override
  Future<MobileAccessQrInfo> createMobileAccessQr(
    CentralControlConfig config, {
    String role = 'edit',
    int ttlSec = 120,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return MobileAccessQrInfo(
      ticketId: 'qr_preview_1',
      qrUrl: 'https://school.example.edu/m/?class=c1#qr=zt_qr_preview_single_use_token_9876543210',
      role: role,
      readOnlyForced: false,
      classId: config.classId,
      className: config.className,
      expiresAt: now + ttlSec * 1000,
      ttlSec: ttlSec,
      serverTime: now,
    );
  }

  @override
  Future<MobileAccessQrStatus> pollMobileAccessQr(
    CentralControlConfig config,
    String ticketId,
  ) async {
    return MobileAccessQrStatus(
      ticketId: ticketId,
      status: 'pending',
      role: 'edit',
      expiresAt: DateTime.now().millisecondsSinceEpoch + 90000,
      claimedAt: 0,
      canRevokeSession: false,
    );
  }

  @override
  Future<void> revokeMobileAccessQr(
    CentralControlConfig config,
    String ticketId, {
    bool revokeSession = false,
  }) async {}
}

HomeworkDb _samplePopulatedDb(String themeId) {
  final today = ZuoyetieDateUtils.todayKey();
  final yesterday = ZuoyetieDateUtils.shiftKey(today, -1);
  final defaultCheckin = ZuoyetieDateUtils.defaultCheckinDateKey();
  return HomeworkDb(
    prefs: UserPrefs(theme: themeId, scale: 1.0),
    checkin: CheckinData(
      seatConfig: const ClassSeatConfig(seatCount: 48, excludedSeats: [12, 30]),
      days: <String, DayCheckinRecord>{
        defaultCheckin: const DayCheckinRecord(
          leaveSeats: <int>[7, 23],
          missingByItem: <String, List<int>>{
            'ym1': <int>[5, 18, 32],
            'yc1': <int>[9],
          },
        ),
        today: const DayCheckinRecord(
          leaveSeats: <int>[7],
          missingByItem: <String, List<int>>{
            'm1': <int>[5, 18],
          },
        ),
      },
    ),
    cardBg: const <String, CardBgConfig>{
      'chinese': CardBgConfig(on: 1, theme: 'sakura'),
      'math': CardBgConfig(on: 1, theme: 'sky'),
      'english': CardBgConfig(on: 1, theme: 'lemon'),
      'biology': CardBgConfig(on: 1, theme: 'mint'),
    },
    aiOrder: <String, AiOrderCache>{
      today: const AiOrderCache(
        order: <AiOrderStep>[
          AiOrderStep(subject: '数学', why: '晚自习先写'),
          AiOrderStep(subject: '语文', why: '明早默写'),
          AiOrderStep(subject: '物理', why: '题量适中'),
          AiOrderStep(subject: '英语', why: '睡前背词'),
        ],
        tip: '建议先完成晚自习要交的数学与物理，早读前抽 10 分钟复习古诗默写。',
        sig: 'demo',
        at: 1760000000000,
      ),
    },
    days: <String, Map<String, List<HomeworkItem>>>{
      today: <String, List<HomeworkItem>>{
        'chinese': const <HomeworkItem>[
          HomeworkItem(
            id: 'c1',
            book: '同步学与练',
            detail: 'P42-44',
            due: '明天交',
            note: '第5题选做',
            ts: 1,
          ),
          HomeworkItem(
            id: 'c2',
            book: '背诵',
            detail: '《赤壁赋》 全篇',
            due: '明天默写',
            note: '重点句子理解性默写',
            ts: 2,
          ),
        ],
        'math': const <HomeworkItem>[
          HomeworkItem(
            id: 'm1',
            book: '导学案',
            detail: '5.4.1',
            lessonTitle: '正弦函数、余弦函数的图象',
            due: '晚自习下课交',
            note: '第3、7题不用写；红笔订正错题',
            ts: 3,
          ),
          HomeworkItem(
            id: 'm2',
            book: '校本作业',
            detail: 'P18-19',
            due: '明天交',
            source: 'ai-lab',
            ts: 4,
          ),
        ],
        'english': const <HomeworkItem>[
          HomeworkItem(
            id: 'e1',
            book: '阳光课堂',
            detail: 'P30-31',
            due: '明天交',
            ts: 5,
          ),
          HomeworkItem(
            id: 'e2',
            book: '背诵',
            detail: 'Unit 4 全部单词',
            due: '明天早读听写',
            ts: 6,
          ),
        ],
        'physics': const <HomeworkItem>[
          HomeworkItem(
            id: 'p1',
            book: '优化学案',
            detail: 'P55-56',
            due: '今天放学前交',
            note: '画清受力分析图',
            ts: 7,
          ),
        ],
        'biology': const <HomeworkItem>[
          HomeworkItem(
            id: 'b1',
            book: '名校学案',
            detail: 'P21',
            due: '下周一交',
            note: '细胞呼吸过程图记熟',
            ts: 8,
          ),
        ],
      },
      yesterday: <String, List<HomeworkItem>>{
        'math': const <HomeworkItem>[
          HomeworkItem(
            id: 'ym1',
            book: '练习册',
            detail: 'P16-17',
            due: '早读交',
            ts: 1,
          ),
        ],
        'chinese': const <HomeworkItem>[
          HomeworkItem(id: 'yc1', book: '默写', detail: '《登高》', ts: 2),
        ],
        'english': const <HomeworkItem>[
          HomeworkItem(id: 'ye1', book: '阳光课堂', detail: 'P28-29', ts: 3),
        ],
      },
      if (defaultCheckin != yesterday)
        defaultCheckin: <String, List<HomeworkItem>>{
          'math': const <HomeworkItem>[
            HomeworkItem(
              id: 'ym1',
              book: '练习册',
              detail: 'P16-17',
              due: '周一早读交',
              ts: 1,
            ),
          ],
          'chinese': const <HomeworkItem>[
            HomeworkItem(id: 'yc1', book: '默写', detail: '《登高》', ts: 2),
          ],
          'english': const <HomeworkItem>[
            HomeworkItem(id: 'ye1', book: '阳光课堂', detail: 'P28-29', ts: 3),
          ],
        },
    },
  );
}

Future<String?> _loadRealFonts() async {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null && flutterRoot.isNotEmpty) {
    final iconFont = File(
      '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (iconFont.existsSync()) {
      final bytes = iconFont.readAsBytesSync();
      final loader = FontLoader('MaterialIcons')
        ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      await loader.load();
    }
  }

  final cjkPath = Platform.environment['ZUOYETIE_CJK_FONT'];
  if (cjkPath != null && cjkPath.isNotEmpty) {
    final cjkFile = File(cjkPath);
    if (cjkFile.existsSync()) {
      final bytes = cjkFile.readAsBytesSync();
      final loader = FontLoader('ZuoyetieCJK')
        ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      await loader.load();
      return 'ZuoyetieCJK';
    }
  }
  return null;
}

ThemeData _withFont(ThemeData base, String? fontFamily) {
  if (fontFamily == null) return base;
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: fontFamily),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: fontFamily),
  );
}

Future<void> _captureToFile(
  WidgetTester tester,
  GlobalKey boundaryKey,
  String filename,
) async {
  final outDir = Directory(
    Platform.environment['SCREENSHOT_DIR'] ?? 'screenshots',
  );
  if (!outDir.existsSync()) outDir.createSync(recursive: true);

  await tester.runAsync(() async {
    final boundary =
        boundaryKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1.0);
    final byteData = await image.toByteData(format: ImageByteFormat.png);
    await File('${outDir.path}/$filename')
        .writeAsBytes(byteData!.buffer.asUint8List(), flush: true);
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => ThemePack.loadBundled(rootBundle));
  final enabled = Platform.environment['GENERATE_SCREENSHOTS'] == '1';

  testWidgets(
    'render aligned Light/Dark preview screenshots with translucent modals',
    (WidgetTester tester) async {
      final fontFamily = await tester.runAsync(_loadRealFonts);

      Future<GlobalKey> mountApp({
        required String sceneId,
        required Size size,
        required HomeworkDb db,
        required Widget home,
      }) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final key = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey<String>(sceneId),
            overrides: [
              homeworkRepositoryProvider.overrideWithValue(
                _InMemoryHomeworkRepo(db),
              ),
              pluginRepositoryProvider.overrideWithValue(_InMemoryPluginRepo()),
            ],
            child: RepaintBoundary(
              key: key,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                locale: const Locale('zh', 'CN'),
                supportedLocales: const <Locale>[Locale('zh', 'CN')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                theme: _withFont(AppTheme.build(db.prefs.theme), fontFamily),
                home: home,
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 140)),
        );
        await tester.pump(const Duration(milliseconds: 250));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 140)),
        );
        await tester.pump(const Duration(milliseconds: 250));
        return key;
      }

      final lightDb = _samplePopulatedDb('light');
      final darkDb = _samplePopulatedDb('dark');

      // 1. Main Board - Light (白板) with water-bubble cards + WebP themes + AI order card
      final k1 = await mountApp(
        sceneId: '01-board-light',
        size: const Size(1440, 900),
        db: lightDb,
        home: const MainBoardScreen(),
      );
      await _captureToFile(tester, k1, '01-board-light.png');

      // 2. Main Board - Dark (黑板) with crisp white subject icons + WebP themes
      final k2 = await mountApp(
        sceneId: '02-board-dark',
        size: const Size(1440, 900),
        db: darkDb,
        home: const MainBoardScreen(),
      );
      await _captureToFile(tester, k2, '02-board-dark.png');

      // 2b. Christmas homework tree
      final baseChristmas = _samplePopulatedDb('christmas');
      final current = ZuoyetieDateUtils.todayKey();
      final christmasDb = baseChristmas.copyWith(
        days: {
          ...baseChristmas.days,
          current: {
            ...baseChristmas.dayMap(current),
            'chemistry': const [
              HomeworkItem(
                id: 'ch1',
                book: '实验报告',
                detail: '铁的性质',
                due: '周一交',
                note: '整理实验现象和方程式',
                ts: 9,
              ),
            ],
          },
        },
      );
      final kChristmas = await mountApp(
        sceneId: '33-board-christmas',
        size: const Size(1440, 900),
        db: christmasDb,
        home: const MainBoardScreen(),
      );
      await _captureToFile(tester, kChristmas, '33-board-christmas.png');
      if (Platform.environment['TREE_ONLY'] == '1') {
        final single = await mountApp(
          sceneId: 'one-subject',
          size: const Size(1440, 900),
          db: christmasDb.copyWith(
            days: {
              current: {'chinese': christmasDb.dayMap(current)['chinese']!},
            },
            aiOrder: {},
          ),
          home: const MainBoardScreen(),
        );
        await _captureToFile(tester, single, 'christmas-single.png');
        return;
      }

      // 2b-2. Christmas Dual-Ring Bauble Menu
      await tester.tap(find.text('添加作业'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      await _captureToFile(tester, kChristmas, '33c-christmas-dual-ring.png');

      // 2b-3. Christmas Empty Hero Board
      final christmasEmptyDb = HomeworkDb.blank().copyWith(
        prefs: const UserPrefs(theme: 'christmas', scale: 1.0),
      );
      final kChristmasEmpty = await mountApp(
        sceneId: '33b-board-christmas-empty',
        size: const Size(1440, 900),
        db: christmasEmptyDb,
        home: const MainBoardScreen(),
      );
      await _captureToFile(
        tester,
        kChristmasEmpty,
        '33b-board-christmas-empty.png',
      );

      // 2b-4. Christmas Settings Dialog
      final kChristmasSettings = await mountApp(
        sceneId: '33d-christmas-settings',
        size: const Size(1440, 900),
        db: christmasDb,
        home: const Scaffold(
          body: Center(child: SettingsDialog(initialTab: 0)),
        ),
      );
      await _captureToFile(
        tester,
        kChristmasSettings,
        '33d-christmas-settings.png',
      );

      // 2c. Plugin Dock Page & Weather Capsule (手动启用演示插件后切换底栏胶囊)
      final kPluginPage = await mountApp(
        sceneId: '34-plugin-page',
        size: const Size(1440, 900),
        db: lightDb,
        home: const MainBoardScreen(),
      );
      final pluginScope = ProviderScope.containerOf(
        tester.element(find.byType(MainBoardScreen).first),
      );
      await pluginScope
          .read(pluginControllerProvider.notifier)
          .setPluginEnabled('official.class-countdown', true);
      await pluginScope
          .read(pluginControllerProvider.notifier)
          .setPluginEnabled('official.classroom-weather', true);
      await tester.pumpAndSettle();
      await tester.tap(find.text('班级助手'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await _captureToFile(tester, kPluginPage, '34-plugin-page.png');

      // 2d. Plugin Settings Tab (设置页 -> 插件扩展)
      final kPluginSettings = await mountApp(
        sceneId: '35-settings-plugins',
        size: const Size(1440, 900),
        db: lightDb,
        home: const Scaffold(
          body: Center(child: SettingsDialog(initialTab: 9)),
        ),
      );
      await _captureToFile(tester, kPluginSettings, '35-settings-plugins.png');

      // 3. Empty State Hero (Light)
      final k3 = await mountApp(
        sceneId: '03-board-empty',
        size: const Size(1440, 900),
        db: HomeworkDb.blank(),
        home: const MainBoardScreen(),
      );
      await _captureToFile(tester, k3, '03-board-empty.png');

      // 4. Dual-Ring Subject Wheel (Light, NO dark blackout, ambient radial shadow plates)
      final k4 = await mountApp(
        sceneId: '04-dual-ring',
        size: const Size(1440, 900),
        db: lightDb,
        home: const MainBoardScreen(),
      );
      await tester.tap(find.text('添加作业'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      await _captureToFile(tester, k4, '04-dual-ring.png');
      expect(find.byTooltip('不再提示'), findsOneWidget);
      final tip = tester.getRect(find.byTooltip('不再提示'));
      final cancel = tester.getCenter(find.text('取消').last);
      expect(tip.bottom, lessThan(cancel.dy));
      expect(cancel.dy - tip.bottom, lessThan(80));
      expect((tip.center.dx - cancel.dx).abs(), lessThan(90));
      await tester.tap(find.byTooltip('不再提示'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('不再提示'), findsNothing);

      // 5. Real Modal Add/Edit Wizard OVER Live Board (translucent frosted scrim!)
      final k5 = await mountApp(
        sceneId: '05-wizard-modal',
        size: const Size(1440, 900),
        db: lightDb,
        home: const MainBoardScreen(),
      );
      await tester.tap(find.text('数学').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await _captureToFile(tester, k5, '23-choose-book.png');
      await tester.tap(
        find
            .descendant(of: find.byType(Dialog), matching: find.text('校本作业'))
            .first,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await _captureToFile(tester, k5, '05-wizard-step2.png');

      Future<void> click(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await click(find.text('备注与题号').first);
      await click(find.text('选择题号').first);
      await _captureToFile(tester, k5, '08-questions.png');

      final settingsKey = await mountApp(
        sceneId: 'settings',
        size: const Size(1440, 900),
        db: lightDb,
        home: const MainBoardScreen(),
      );
      await click(find.text('设置').first);
      await _captureToFile(tester, settingsKey, '09-settings.png');
      await click(find.text('班级与科目').first);
      await _captureToFile(tester, settingsKey, '10-subjects.png');
      await click(find.text('新增科目').first);
      await _captureToFile(tester, settingsKey, '11-new-subject.png');
      await click(find.text('取消').last);
      await click(find.text('作业本设置').at(1));
      await _captureToFile(tester, settingsKey, '12-books.png');
      await click(find.text('完成').last);
      await click(find.text('外观与显示').first);
      await click(find.text('卡片样式').first);
      await click(find.text('设计卡片').at(1));
      await _captureToFile(tester, settingsKey, '13-card-studio.png');
      await click(find.text('贴纸').last);
      await click(find.byTooltip('添加橘猫').last);
      await click(find.byTooltip('添加小太阳').last);
      await tester.ensureVisible(find.text('添加本地贴纸'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 650)),
      );
      await tester.pumpAndSettle();
      await _captureToFile(tester, settingsKey, '22-stickers.png');
      await click(find.text('内容').last);
      await click(find.byType(DropdownButton<CardPart>).last);
      await click(find.text('备注').last);
      await _captureToFile(tester, settingsKey, '14-card-layer.png');
      await click(find.text('保存样式').last);
      await click(find.byIcon(Icons.close_rounded).last);
      await _captureToFile(tester, settingsKey, '15-styled-board.png');

      await click(find.byTooltip('日历').first);
      await _captureToFile(tester, settingsKey, '16-calendar.png');
      await click(find.text('关闭').last);
      await tester.longPress(find.text('添加作业').last);
      await tester.pumpAndSettle();
      expect(find.text('请先配置语音识别接口'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      final review = showZuoyetieDialog<void>(
        context: tester.element(find.byType(MainBoardScreen).first),
        builder: (_) => AiAddDialog(
          transcript: '数学练习册第十到十二页，明天交。语文背诵《登高》。',
          date: ZuoyetieDateUtils.todayKey(),
          initialItems: const [
            AiParsedItem(
              subjectId: 'math',
              book: '练习册',
              detail: '第 10–12 页',
              due: '明天交',
            ),
            AiParsedItem(subjectId: 'chinese', book: '背诵', detail: '《登高》'),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('核对识别结果'), findsOneWidget);
      await _captureToFile(tester, settingsKey, '17-ai-entry.png');
      await click(find.byIcon(Icons.close_rounded).last);
      await review;
      await click(find.text('AI 识别').last);
      expect(find.text('AI 识别 · 全天课堂自动识别'), findsOneWidget);
      await _captureToFile(tester, settingsKey, '18-ai-lab.png');
      await click(find.byIcon(Icons.close_rounded).last);
      await click(find.text('设置').first);
      await click(find.text('连接与同步').first);
      await click(find.text('独立同步').first);
      await _captureToFile(tester, settingsKey, '19-cloud.png');
      expect(find.byKey(const ValueKey('ai-scheme-cloud')), findsNothing);
      await click(find.text('AI 助手').first);
      await _captureToFile(tester, settingsKey, '37-ai-settings.png');
      await click(find.byKey(const ValueKey('ai-scheme-cloud')));
      await _captureToFile(tester, settingsKey, '34-cloud-selfhosted.png');
      await click(find.byKey(const ValueKey('ai-scheme-providers')));
      await click(find.text('系统与关于').first);
      await _captureToFile(tester, settingsKey, '36-about.png');
      await click(find.text('数据备份').first);
      await _captureToFile(tester, settingsKey, '20-data.png');
      await click(find.text('预览导出').first);
      await _captureToFile(tester, settingsKey, '21-share.png');
      // 6. Real Modal Weekly Overview OVER Live Board (translucent frosted scrim!)
      final k6 = await mountApp(
        sceneId: '06-overview-modal',
        size: const Size(1440, 900),
        db: lightDb,
        home: const MainBoardScreen(),
      );
      await tester.tap(find.text('本周总览'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await _captureToFile(tester, k6, '06-weekly-overview.png');

      // 6b. Sparse 1-card Board (centered bounded width + quick strip)
      final todayKey = ZuoyetieDateUtils.todayKey();
      final sparseDb = HomeworkDb(
        prefs: const UserPrefs(theme: 'light', scale: 1.0),
        cardBg: const <String, CardBgConfig>{
          'math': CardBgConfig(on: 1, theme: 'sky'),
        },
        days: <String, Map<String, List<HomeworkItem>>>{
          todayKey: const <String, List<HomeworkItem>>{
            'math': <HomeworkItem>[
              HomeworkItem(
                id: 'sm1',
                book: '同步学与练',
                detail: 'P42-44',
                due: '明天交',
                note: '第5题选做',
                ts: 1,
              ),
            ],
          },
        },
      );
      final kSparse = await mountApp(
        sceneId: '33-sparse-board',
        size: const Size(1440, 900),
        db: sparseDb,
        home: const MainBoardScreen(),
      );
      await _captureToFile(tester, kSparse, '33-sparse-board.png');

      // 6c. Sparse 2-card Board (editorial two-column centered layout)
      final sparseTwoDb = HomeworkDb(
        prefs: const UserPrefs(theme: 'light', scale: 1.0),
        cardBg: const <String, CardBgConfig>{
          'math': CardBgConfig(on: 1, theme: 'sky'),
          'chinese': CardBgConfig(on: 1, theme: 'sakura'),
        },
        days: <String, Map<String, List<HomeworkItem>>>{
          todayKey: const <String, List<HomeworkItem>>{
            'math': <HomeworkItem>[
              HomeworkItem(
                id: 'sm1',
                book: '同步学与练',
                detail: 'P42-44',
                due: '明天交',
                note: '第5题选做',
                ts: 1,
              ),
            ],
            'chinese': <HomeworkItem>[
              HomeworkItem(
                id: 'sc1',
                book: '背诵',
                detail: '《赤壁赋》 全篇',
                due: '明天默写',
                note: '重点句子理解性默写',
                ts: 2,
              ),
            ],
          },
        },
      );
      final kSparseTwo = await mountApp(
        sceneId: '35-sparse-two-cards',
        size: const Size(1440, 900),
        db: sparseTwoDb,
        home: const MainBoardScreen(),
      );
      await _captureToFile(tester, kSparseTwo, '35-sparse-two-cards.png');

      // 7. Compact Always-on-Top Mini Window (360x620)
      final k7 = await mountApp(
        sceneId: '07-mini-window',
        size: const Size(360, 620),
        db: darkDb,
        home: MiniWindowView(
          db: darkDb,
          activeDate: ZuoyetieDateUtils.todayKey(),
          isPinned: true,
          onTogglePin: () {},
          onRestoreFull: () {},
          onMinimize: () {},
          onStartDrag: () {},
        ),
      );
      await _captureToFile(tester, k7, '07-mini-window.png');

      // 8. Check-in Mode: Full-Screen Classroom Overview + Lower-Half Touch Registration + Seat Settings
      final k8 = await mountApp(
        sceneId: '38-checkin-mode',
        size: const Size(1440, 900),
        db: lightDb,
        home: const MainBoardScreen(),
      );
      await click(find.byKey(const ValueKey('dock-mode-checkin')));
      await _captureToFile(tester, k8, '38-checkin-overview.png');

      await click(find.byKey(const ValueKey('dock-checkin-action')));
      await _captureToFile(tester, k8, '38b-checkin-register.png');
      await click(find.byKey(const ValueKey('dock-checkin-action')));

      await click(find.text('座位设置').first);
      await _captureToFile(tester, k8, '39-checkin-settings.png');
      await click(find.text('外观与显示').first);
      await click(find.text('卡片样式').first);
      await click(find.byKey(const ValueKey('toggle-multi-subject-style')));
      await click(find.text('语文').last);
      await click(find.text('数学').last);
      await _captureToFile(tester, k8, '40-card-studio-multi-subjects.png');
      await click(find.byKey(const ValueKey('batch-design-subjects')));
      await click(find.byKey(const ValueKey('add-caption-btn')));
      await click(find.byKey(const ValueKey('studio-multi-part-toggle')));
      await click(find.byKey(const ValueKey('-1-title')));
      await _captureToFile(tester, k8, '41-card-studio-canva-multi.png');
    },
    skip: !enabled,
  );
  testWidgets(
    '900x600 create, rename, configure, page, assign, archive and restore',
    (tester) async {
      tester.view.physicalSize = const Size(900, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final font = await tester.runAsync(_loadRealFonts);
      final repo = _InMemoryHomeworkRepo(HomeworkDb.blank());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [homeworkRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            locale: const Locale('zh', 'CN'),
            supportedLocales: const [Locale('zh', 'CN')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: _withFont(AppTheme.build('light'), font),
            home: const MainBoardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> click(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: finder.toString());
      }

      Future<void> press(String s) async => click(find.text(s).last);
      Future<void> enter(String text) async {
        await tester.enterText(find.byType(TextFormField).first, text);
        await tester.pumpAndSettle();
      }

      await press('设置');
      await press('班级与科目');
      await press('新增科目');
      await enter('美术');
      await press('保存科目');
      expect(repo._db.subjects.length, 11);
      final id = repo._db.subjects.last.id;
      await click(find.byTooltip('修改科目').last);
      await enter('创意美术');
      await press('保存科目');
      expect(repo._db.subject(id)?.name, '创意美术');
      await press('作业本设置');
      await press('新增作业本');
      await enter('素描本');
      await press('保存');
      expect(repo._db.booksOf(id).last.name, '素描本');
      await press('完成');
      await click(find.byIcon(Icons.close_rounded).last);
      await press('添加作业');
      await click(find.byTooltip('下一组科目'));
      await press('创意美术');
      await press('素描本');
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        ),
        findsNothing,
      );
      await press('7');
      await press('-');
      await press('9');
      await press('截止时间');
      await press('明天交');
      await press('应用');
      await press('添加到今天');
      final item = repo._db.itemsFor(ZuoyetieDateUtils.todayKey(), id).single;
      expect(item.book, '素描本');
      expect(item.detail, 'P7-9');
      expect(item.due, '明天交');
      await press('设置');
      await press('班级与科目');
      await click(find.byTooltip('删除科目').last);
      await press('删除');
      expect(repo._db.subjects.length, 10);
      await press('已删除科目（1）');
      await press('恢复');
      expect(repo._db.subjects.length, 11);
      expect(
        repo._db.itemsFor(ZuoyetieDateUtils.todayKey(), id).single.id,
        item.id,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !enabled,
  );
  testWidgets(
    'local sticker multi-select, transform, layer order, save and reopen',
    (tester) async {
      tester.view.physicalSize = const Size(1140, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = _InMemoryHomeworkRepo(HomeworkDb.blank());
      final font = enabled ? await tester.runAsync(_loadRealFonts) : null;
      final key = GlobalKey();
      final fixture = File('assets/icons/icon256.png').readAsBytesSync();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [homeworkRepositoryProvider.overrideWithValue(repo)],
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: _withFont(AppTheme.build('light'), font),
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => CardStudio(
                        subject: repo._db.subject('math')!,
                        chooseStickers: () async => [
                          XFile.fromData(fixture, name: 'mint.png'),
                          XFile.fromData(
                            File('assets/icons/icon256.png').readAsBytesSync(),
                            name: 'night.png',
                          ),
                        ],
                      ),
                    ),
                    child: const Text('设计卡片'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tap(find.text('设计卡片'));
      await tap(find.text('贴纸'));
      await tester.tap(find.text('添加本地贴纸'));
      for (var n = 0; n < 100; n++) {
        await tester.pump();
        if (find.text('已贴 2 张').evaluate().isNotEmpty) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
      }
      await tester.pumpAndSettle();
      expect(find.text('已贴 2 张'), findsOneWidget);
      final sticker = find.byKey(const ValueKey('sticker-1'));
      expect(
        tester.getRect(sticker).left,
        greaterThan(tester.getRect(find.text('P42–44')).right),
      );
      if (enabled) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 600)),
        );
        await tester.pumpAndSettle();
        await _captureToFile(tester, key, '24-local-stickers.png');
      }
      final original = tester.getCenter(sticker);
      await tester.drag(sticker, const Offset(-70, -35));
      await tester.pumpAndSettle();
      expect(tester.getCenter(sticker).dx, lessThan(original.dx - 20));
      final side = tester.getSize(sticker).width;
      await tester.drag(
        find.byKey(const ValueKey('resize-sticker')),
        const Offset(35, 35),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(sticker).width, greaterThan(side));
      await tester.drag(
        find.byKey(const ValueKey('rotate-sticker')),
        const Offset(-60, 22),
      );
      await tester.pumpAndSettle();
      await tap(find.byTooltip('下移一层'));
      await tap(find.byTooltip('复制贴纸'));
      expect(find.text('已贴 3 张'), findsOneWidget);
      await tap(find.byTooltip('移除贴纸'));
      await tap(find.byKey(const ValueKey('layer-0')));

      await tap(find.text('保存样式'));
      final db = HomeworkDb.fromJson(
        jsonDecode(jsonEncode(repo._db.toSafeExportJson())),
      );
      final saved = db.styles['math']!.stickers;
      expect(saved, hasLength(2));
      expect(saved.first.scale, greaterThan(.16));
      expect(saved.first.rotation.abs(), greaterThan(1));
      expect(saved.first.x, lessThan(.94));
      expect(saved.first.bytes!.take(4), [137, 80, 78, 71]);
      expect(db.styles['chinese'], isNull);
      expect(
        jsonEncode(db.toSafeExportJson(withImages: false)),
        isNot(contains('png')),
      );
      repo._db = db;
      await tap(find.text('设计卡片'));
      await tap(find.text('贴纸'));
      expect(find.text('已贴 2 张'), findsOneWidget);
      await tap(find.byTooltip('移除贴纸'));
      await tap(find.text('取消'));
      expect(repo._db.styles['math']!.stickers, hasLength(2));
    },
  );
  testWidgets(
    'first start applies setup drafts once and manual entry survives switching modes',
    (tester) async {
      tester.view.physicalSize = const Size(900, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final font = enabled ? await tester.runAsync(_loadRealFonts) : null;
      final repo = _InMemoryHomeworkRepo(HomeworkDb.blank());
      final device = DeviceUsage.memory(finished: false);
      final key = GlobalKey();
      Future<void> show() async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              homeworkRepositoryProvider.overrideWithValue(repo),
              deviceUsageProvider.overrideWithValue(device),
            ],
            child: RepaintBoundary(
              key: key,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                locale: const Locale('zh', 'CN'),
                supportedLocales: const [Locale('zh', 'CN')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                theme: _withFont(AppTheme.build('light'), font),
                home: const MainBoardScreen(),
              ),
            ),
          ),
        );
        if (!device.finished) {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump(const Duration(milliseconds: 500));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 300)),
          );
          await tester.pump();
          expect(find.byKey(const ValueKey('brand-intro')), findsOneWidget);
          await _captureToFile(tester, key, '31-opening.png');
        }
        await tester.pumpAndSettle();
      }

      Future<void> shot(String name) async {
        if (!enabled) return;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await tester.pumpAndSettle();
        await _captureToFile(tester, key, '$name.png');
      }

      Future<void> click(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: f.toString());
      }

      Future<void> press(String s) => click(find.text(s).last);
      await show();
      expect(find.text('欢迎使用作业帖'), findsOneWidget);
      await shot('25-welcome');
      await press('开始设置');
      await click(find.byKey(const ValueKey('subject-english')));
      await shot('26-select-subjects');
      await press('下一步');
      await press('新增常用词');
      await tester.enterText(find.byType(TextFormField).last, '晨读');
      await press('保存');
      await press('新增作业本');
      await tester.enterText(find.byType(TextFormField).last, '周练本');
      await press('自己填写');
      await press('保存');
      await shot('27-materials');
      expect(repo._db.archived, isEmpty);
      await press('下一步');
      expect(device.enabled, isFalse);
      await shot('28-preferences');
      await click(find.byKey(const ValueKey('usage-opt-in')));
      await press('进入作业帖');
      expect(device.finished, isTrue);
      expect(device.enabled, isTrue);
      expect(repo._db.archived, contains('english'));
      expect(repo._db.wordsOf('chinese'), contains('晨读'));
      expect(repo._db.booksOf('chinese').last.kind, BookKind.manual);
      await tester.pumpWidget(const SizedBox.shrink());
      await show();
      expect(find.text('欢迎使用作业帖'), findsNothing);
      await press('添加作业');
      await press('语文');
      await press('周练本');
      final manual = find.descendant(
        of: find.byKey(const ValueKey('manual-detail')),
        matching: find.byType(TextField),
      );
      expect(manual, findsOneWidget);
      await tester.enterText(manual, '阅读课文，抄写最后一段');
      Future<void> cycle() => click(find.byKey(const ValueKey('entry-switch')));
      await cycle();
      await press('6');
      await cycle();
      expect(find.text('序号'), findsOneWidget);
      await cycle();
      expect(find.text('阅读课文，抄写最后一段'), findsOneWidget);
      await cycle();
      expect(find.text('P6'), findsOneWidget);
      await cycle();
      await cycle();
      await press('截止时间');
      await press('明天交');
      await press('应用');
      await shot('29-manual-entry');
      await press('添加到今天');
      final item = repo._db
          .itemsFor(ZuoyetieDateUtils.todayKey(), 'chinese')
          .single;
      expect(item.manual, isTrue);
      expect(item.detail, '阅读课文，抄写最后一段');
      expect(item.lessonTitle, isEmpty);
      expect(item.due, '明天交');
      expect(device.count(UsageEvent.manual), 1);
      await press('设置');
      await press('系统与关于');
      await press('引导与隐私');
      await shot('30-local-usage');
      await press('查看日志');
      expect(find.text('本机使用日志'), findsOneWidget);
      await shot('32-logs');
      await click(find.byTooltip('关闭日志'));
      await click(find.byKey(const ValueKey('usage-opt-in')));
      expect(device.enabled, isFalse);
      expect(device.total, 0);
      await press('重新打开使用引导');
      await press('开始设置');
      await click(find.byKey(const ValueKey('subject-english')));
      await press('取消');
      expect(repo._db.archived, contains('english'));
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !enabled,
  );

  testWidgets(
    'render v2.1 feature preview screenshots (plugin board card, mobile QR dock & dialog, AI order & Gitee settings)',
    (WidgetTester tester) async {
      final fontFamily = await tester.runAsync(_loadRealFonts);
      final rawManifest = jsonDecode(
        File('plugins-sdk/examples/custom-board-card/manifest.json')
            .readAsStringSync(),
      ) as Map<String, dynamic>;
      final customCardPlugin = ZuoyetiePluginManifest.fromJson(rawManifest)!;
      final clockDir = Directory('plugins-sdk/examples/study-clock').absolute;
      final clockManifest = jsonDecode(
        File('${clockDir.path}/manifest.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final studyClockPlugin = ZuoyetiePluginManifest.fromJson(
        clockManifest,
        sourceDir: clockDir.path,
      )!;

      const enrolledControl = CentralControlConfig(
        enrolled: true,
        serverUrl: 'https://school.example.edu',
        deviceId: 'dev_preview_1',
        deviceToken: 'zt_dev_preview',
        orgName: '示例中学',
        classId: 'cls_preview_1',
        className: '高一(3)班',
      );

      Future<GlobalKey> mountScene({
        required String sceneId,
        required Size size,
        required HomeworkDb db,
        required Widget home,
        List<ZuoyetiePluginManifest> plugins = const <ZuoyetiePluginManifest>[],
      }) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final key = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey<String>(sceneId),
            overrides: [
              homeworkRepositoryProvider.overrideWithValue(
                _InMemoryHomeworkRepo(db),
              ),
              pluginRepositoryProvider.overrideWithValue(
                _InMemoryPluginRepo(plugins),
              ),
              centralControlRepositoryProvider.overrideWithValue(
                _PreviewCentralRepo(),
              ),
              deviceUsageProvider.overrideWithValue(
                DeviceUsage.memory(finished: true),
              ),
            ],
            child: RepaintBoundary(
              key: key,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                locale: const Locale('zh', 'CN'),
                supportedLocales: const <Locale>[Locale('zh', 'CN')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                theme: _withFont(AppTheme.build(db.prefs.theme), fontFamily),
                home: home,
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 160)),
        );
        await tester.pump(const Duration(milliseconds: 250));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 160)),
        );
        await tester.pump(const Duration(milliseconds: 250));
        return key;
      }

      // 1. Light Board with AI order card (no hide-today button), custom-board-card plugin, & BottomDock 手机访问 button
      final lightConnectedDb = _samplePopulatedDb('light').copyWith(
        control: enrolledControl,
      );
      final kBoardLight = await mountScene(
        sceneId: '36-v21-board-light',
        size: const Size(1440, 900),
        db: lightConnectedDb,
        home: const MainBoardScreen(),
        plugins: <ZuoyetiePluginManifest>[customCardPlugin],
      );
      expect(find.text('班级学习提示'), findsOneWidget);
      expect(find.text('今天不再显示'), findsNothing);
      expect(find.byKey(const ValueKey('dock-mobile-access')), findsOneWidget);
      await _captureToFile(
        tester,
        kBoardLight,
        '36-v21-board-light-plugin-card.png',
      );

      // 2. Tap 手机访问 -> capture MobileAccessQrDialog over the board (1440x900)
      await tester.tap(find.byKey(const ValueKey('dock-mobile-access')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 160)),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey('mobile-access-qr-view')), findsOneWidget);
      await _captureToFile(
        tester,
        kBoardLight,
        '38-v21-mobile-qr-dialog.png',
      );

      // 3. Compact 900x600 MobileAccessQrDialog visual overflow check
      final kQrCompact = await mountScene(
        sceneId: '38b-v21-mobile-qr-compact',
        size: const Size(900, 600),
        db: lightConnectedDb,
        home: const MainBoardScreen(),
        plugins: <ZuoyetiePluginManifest>[customCardPlugin],
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('dock-mobile-access')),
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.byKey(const ValueKey('dock-mobile-access')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 160)),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey('mobile-access-qr-view')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _captureToFile(
        tester,
        kQrCompact,
        '38b-v21-mobile-qr-dialog-compact.png',
      );

      // 4. Dark Board with custom plugin board card + AI order card + 手机访问
      final darkConnectedDb = _samplePopulatedDb('dark').copyWith(
        control: enrolledControl,
      );
      final kBoardDark = await mountScene(
        sceneId: '37-v21-board-dark',
        size: const Size(1440, 900),
        db: darkConnectedDb,
        home: const MainBoardScreen(),
        plugins: <ZuoyetiePluginManifest>[customCardPlugin],
      );
      await _captureToFile(
        tester,
        kBoardDark,
        '37-v21-board-dark-plugin-card.png',
      );

      // 5. Rebuilt Settings -> Appearance & Display (Light 1440x900)
      final kSettingsDisplay = await mountScene(
        sceneId: '39-v21-settings-display',
        size: const Size(1440, 900),
        db: lightConnectedDb,
        home: const Scaffold(
          body: Center(child: SettingsDialog(initialTab: 0)),
        ),
        plugins: <ZuoyetiePluginManifest>[customCardPlugin],
      );
      expect(
        find.byKey(const ValueKey('settings-ai-order-toggle')),
        findsOneWidget,
      );
      await _captureToFile(
        tester,
        kSettingsDisplay,
        '39-v21-settings-display.png',
      );

      // 5b. Instant Search Bar in Settings (search 'AI')
      await tester.enterText(
        find.byKey(const ValueKey('settings-search-input')),
        'AI',
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.textContaining('匹配结果'), findsOneWidget);
      await _captureToFile(
        tester,
        kSettingsDisplay,
        '39b-v21-settings-search.png',
      );

      // Clear search & switch to Classroom -> Seats & Check-in
      await tester.tap(find.byKey(const ValueKey('settings-nav-classroom')));
      await tester.pump(const Duration(milliseconds: 450));
      await tester.tap(find.text('座位与登记').first);
      await tester.pump(const Duration(milliseconds: 450));
      await _captureToFile(
        tester,
        kSettingsDisplay,
        '39c-v21-settings-classroom.png',
      );

      // 5d. Dark Theme Rebuilt Settings (1440x900)
      final kSettingsDark = await mountScene(
        sceneId: '39d-v21-settings-dark',
        size: const Size(1440, 900),
        db: darkConnectedDb,
        home: const Scaffold(
          body: Center(child: SettingsDialog(initialTab: 0)),
        ),
        plugins: <ZuoyetiePluginManifest>[customCardPlugin],
      );
      await _captureToFile(
        tester,
        kSettingsDark,
        '39d-v21-settings-dark.png',
      );

      // 5e. Compact 900x600 Rebuilt Settings (zero overflow check)
      final kSettingsCompact = await mountScene(
        sceneId: '39e-v21-settings-compact',
        size: const Size(900, 600),
        db: lightConnectedDb,
        home: const Scaffold(
          body: Center(child: SettingsDialog(initialTab: 0)),
        ),
        plugins: <ZuoyetiePluginManifest>[customCardPlugin],
      );
      expect(tester.takeException(), isNull);
      await _captureToFile(
        tester,
        kSettingsCompact,
        '39e-v21-settings-compact.png',
      );

      // 6. Settings -> System & About (Update source Gitee / GitHub + Data Backup + Privacy)
      final kSettingsAbout = await mountScene(
        sceneId: '40-v21-settings-about',
        size: const Size(1440, 900),
        db: _samplePopulatedDb('light'),
        home: const Scaffold(
          body: Center(child: SettingsDialog(initialTab: 6)),
        ),
      );
      expect(find.byKey(const ValueKey('update-source-auto')), findsOneWidget);
      expect(find.byKey(const ValueKey('update-source-gitee')), findsOneWidget);
      expect(find.byKey(const ValueKey('update-source-github')), findsOneWidget);
      await _captureToFile(
        tester,
        kSettingsAbout,
        '40-v21-settings-about-gitee.png',
      );

      // 6b. System -> Data Backup grouped cards
      await tester.tap(find.text('数据备份').first);
      await tester.pump(const Duration(milliseconds: 450));
      await _captureToFile(
        tester,
        kSettingsAbout,
        '40b-v21-settings-data.png',
      );

      // 6c. System -> Setup & Privacy grouped cards
      await tester.tap(find.text('引导与隐私').first);
      await tester.pump(const Duration(milliseconds: 450));
      await _captureToFile(
        tester,
        kSettingsAbout,
        '40c-v21-settings-privacy.png',
      );

      // 6d. Plugin Custom Settings Page in Left Sidebar (study-clock under 插件页面)
      final kSettingsPluginPage = await mountScene(
        sceneId: '40d-v21-settings-plugin-page',
        size: const Size(1440, 900),
        db: lightConnectedDb,
        home: const Scaffold(
          body: Center(child: SettingsDialog(initialTab: 0)),
        ),
        plugins: <ZuoyetiePluginManifest>[customCardPlugin, studyClockPlugin],
      );
      final pluginNavFinder = find.byKey(
        const ValueKey<String>(
          'settings-nav-plugin-community.study-clock::focus',
        ),
      );
      expect(find.text('插件页面'), findsOneWidget);
      expect(pluginNavFinder, findsOneWidget);
      await tester.tap(pluginNavFinder);
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('发送测试提醒'), findsOneWidget);
      await _captureToFile(
        tester,
        kSettingsPluginPage,
        '40d-v21-settings-plugin-page.png',
      );

      // 7. Settings -> Classroom -> Custom Note Presets
      final kNotePresets = await mountScene(
        sceneId: '41-v3-settings-note-presets',
        size: const Size(1440, 900),
        db: _samplePopulatedDb('light'),
        home: const Scaffold(
          body: Center(
            child: SettingsDialog(
              initialSection: SettingsSection.classroom,
              initialSubTab: 2,
            ),
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('note-presets-settings-section')),
        findsOneWidget,
      );
      await _captureToFile(
        tester,
        kNotePresets,
        '41-v3-settings-note-presets.png',
      );

      // 8. Quick Add Homework -> Custom Note Input Dialog
      final kQuickNote = await mountScene(
        sceneId: '42-v3-quick-note-custom',
        size: const Size(1440, 900),
        db: _samplePopulatedDb('light'),
        home: Scaffold(
          body: Center(
            child: HomeworkEditorDialog(
              subjectId: 'math',
              onBackToRing: () {},
            ),
          ),
        ),
      );
      await tester.tap(find.text('导学案').first);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('备注与题号'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(
        find.byKey(const ValueKey('quick-note-input')),
        '把大题过程写规范；红笔订正',
      );
      await tester.pump(const Duration(milliseconds: 300));
      await _captureToFile(
        tester,
        kQuickNote,
        '42-v3-quick-note-custom.png',
      );

      // 9. New Transparent PNG Stickers + Precise Spatial Avoidance (full-width rows above/below, wrapped rows beside)
      final todayKey = ZuoyetieDateUtils.todayKey();
      final avoidanceDb = _samplePopulatedDb('light').copyWith(
        styles: <String, CardStyle>{
          'math': CardStyle.defaultStyle.withStickers(<CardSticker>[
            CardSticker.builtin('mint').move(x: 0.98, y: 0.96, scale: 0.21),
          ]),
          'chinese': CardStyle.defaultStyle.withStickers(<CardSticker>[
            CardSticker.builtin('sakura').move(x: 0.98, y: 0.04, scale: 0.20),
          ]),
          'english': CardStyle.defaultStyle.withStickers(<CardSticker>[
            CardSticker.builtin('corgi').move(x: 0.03, y: 0.96, scale: 0.20),
          ]),
          'physics': CardStyle.defaultStyle.withStickers(<CardSticker>[
            CardSticker.builtin('night').move(x: 0.97, y: 0.95, scale: 0.21),
          ]),
          'biology': CardStyle.defaultStyle.withStickers(<CardSticker>[
            CardSticker.builtin('matcha').move(x: 0.97, y: 0.95, scale: 0.21),
          ]),
        },
        days: <String, Map<String, List<HomeworkItem>>>{
          todayKey: <String, List<HomeworkItem>>{
            'math': const <HomeworkItem>[
              HomeworkItem(id: 'm1', book: '同步练习册', detail: 'P18-20 课后基础与巩固题全部完成', due: '明天交', ts: 1),
              HomeworkItem(id: 'm2', book: '导学案', detail: '5.4.1 正弦函数、余弦函数的图象与性质', due: '晚自习交', ts: 2),
              HomeworkItem(id: 'm3', book: '校本作业', detail: '第五章综合提升卷第1-12题，红笔订正错题', due: '明早交', note: '贴纸上方行占满整卡宽度，仅贴纸旁行精准避让', ts: 3),
            ],
            'chinese': const <HomeworkItem>[
              HomeworkItem(id: 'c1', book: '同步学与练', detail: 'P42-44 现代文阅读', due: '明天交', ts: 1),
              HomeworkItem(id: 'c2', book: '背诵', detail: '《赤壁赋》全篇及重点实词虚词注释整理', due: '明天默写', note: '顶部贴纸下方作业行完整舒展不浪费空间', ts: 2),
              HomeworkItem(id: 'c3', book: '周记', detail: '围绕校园秋景完成 800 字随笔', due: '周五交', ts: 3),
            ],
            'english': const <HomeworkItem>[
              HomeworkItem(id: 'e1', book: '阳光课堂', detail: 'P30-31 完形填空与阅读理解两篇', due: '明天交', ts: 1),
              HomeworkItem(id: 'e2', book: '背诵', detail: 'Unit 4 全部核心词汇与重点句型', due: '明天早读听写', note: '左下贴纸仅避让底行左侧区域', ts: 2),
            ],
            'physics': const <HomeworkItem>[
              HomeworkItem(id: 'p1', book: '优化学案', detail: 'P55-56 牛顿第二定律综合应用', due: '今天放学前交', note: '画清受力分析图，保留完整解题步骤', ts: 1),
            ],
            'biology': const <HomeworkItem>[
              HomeworkItem(id: 'b1', book: '名校学案', detail: 'P21 细胞呼吸过程图与对比表格', due: '下周一交', ts: 1),
            ],
          },
        },
      );
      final kAvoidance = await mountScene(
        sceneId: '43-v3-stickers-and-avoidance',
        size: const Size(1440, 900),
        db: avoidanceDb,
        home: const MainBoardScreen(),
      );
      await _captureToFile(tester, kAvoidance, '43-v3-stickers-and-avoidance.png');

      // 10. Card Studio: Transparent PNG Stickers + Live Readability Check Warning
      final lowContrastStyle = CardStyle.defaultStyle
          .change('fill', 0xFFFFFFFF)
          .change('color', 0xFFD4DAD6, part: CardPart.detail)
          .withStickers(<CardSticker>[
            CardSticker.builtin('cocoa').move(x: 0.96, y: 0.94, scale: 0.22),
          ]);
      final kStudioReadability = await mountScene(
        sceneId: '44-v3-card-studio-readability',
        size: const Size(1440, 900),
        db: avoidanceDb.copyWith(styles: {'chinese': lowContrastStyle}),
        home: Scaffold(
          body: Center(child: CardStudio(subject: kSubjectMap['chinese']!)),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('studio-rail-stickers')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 600)),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('card-readability-autofix-btn')),
        findsOneWidget,
      );
      await _captureToFile(
        tester,
        kStudioReadability,
        '44-v3-card-studio-readability.png',
      );

      // 11. Legacy Saved Card Readability Reminder Dialog on Load
      final kLegacyReminder = await mountScene(
        sceneId: '45-v3-legacy-readability-reminder',
        size: const Size(1440, 900),
        db: avoidanceDb.copyWith(
          prefs: const UserPrefs(cardReadabilityCheck: true),
          styles: <String, CardStyle>{
            'chinese': lowContrastStyle,
            'math': CardStyle.defaultStyle
                .change('fill', 0xFF1A2420)
                .change('color', 0xFF2B3A34, part: CardPart.detail),
          },
        ),
        home: const MainBoardScreen(),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await _captureToFile(
        tester,
        kLegacyReminder,
        '45-v3-legacy-readability-reminder.png',
      );

      // 12. Standardized Settings Page (显示与装饰 + 交互与窗口)
      final kSettingsStd1 = await mountScene(
        sceneId: '46-v3-settings-display',
        size: const Size(1440, 900),
        db: _samplePopulatedDb('light'),
        home: const Scaffold(
          body: Center(
            child: SettingsDialog(
              initialSection: SettingsSection.appearance,
              initialSubTab: 0,
            ),
          ),
        ),
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('settings-readability-check-toggle')),
        220,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pump(const Duration(milliseconds: 300));
      await _captureToFile(
        tester,
        kSettingsStd1,
        '46-v3-settings-display.png',
      );

      final kSettingsStd2 = await mountScene(
        sceneId: '47-v3-settings-interaction',
        size: const Size(1440, 900),
        db: _samplePopulatedDb('light'),
        home: const Scaffold(
          body: Center(
            child: SettingsDialog(
              initialSection: SettingsSection.appearance,
              initialSubTab: 2,
            ),
          ),
        ),
      );
      await _captureToFile(
        tester,
        kSettingsStd2,
        '47-v3-settings-interaction.png',
      );

      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !enabled,
  );
}
