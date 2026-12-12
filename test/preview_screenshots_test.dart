import 'dart:io';
import 'dart:ui';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/core/utils/date_utils.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/domain/repositories/homework_repository.dart';
import 'package:zuoyetie/presentation/screens/main_board_screen.dart';
import 'package:zuoyetie/presentation/screens/mini_window_view.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/homework_editor_dialog.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/weekly_overview_dialog.dart';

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

HomeworkDb _samplePopulatedDb(String themeId) {
  final today = ZuoyetieDateUtils.todayKey();
  final yesterday = ZuoyetieDateUtils.shiftKey(today, -1);
  return HomeworkDb(
    prefs: UserPrefs(theme: themeId, scale: 1.0, snow: 1, winterSeen: 1),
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
          HomeworkItem(id: 'ym1', book: '练习册', detail: 'P16-17', ts: 1),
        ],
        'chinese': const <HomeworkItem>[
          HomeworkItem(id: 'yc1', book: '默写', detail: '《登高》', ts: 2),
        ],
      },
    },
  );
}

Future<String?> _loadRealFonts() async {
  // 1. Load MaterialIcons from Flutter SDK cache if present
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

  // 2. Load real CJK font provided by CI workflow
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
  final outDir = Directory('screenshots');
  if (!outDir.existsSync()) outDir.createSync(recursive: true);

  await tester.runAsync(() async {
    final boundary = boundaryKey.currentContext!.findRenderObject()
        as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1.0);
    final byteData = await image.toByteData(format: ImageByteFormat.png);
    await File('screenshots/$filename')
        .writeAsBytes(byteData!.buffer.asUint8List(), flush: true);
    image.dispose();
  });
}

void main() {
  final enabled = Platform.environment['GENERATE_SCREENSHOTS'] == '1';

  testWidgets(
    'render preview screenshots for CI showcase',
    (WidgetTester tester) async {
      final fontFamily = await tester.runAsync(_loadRealFonts);

      Future<void> renderScene({
        required String filename,
        required Size size,
        required HomeworkDb db,
        required Widget child,
      }) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final key = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey<String>(filename),
            overrides: [
              homeworkRepositoryProvider
                  .overrideWithValue(_InMemoryHomeworkRepo(db)),
            ],
            child: RepaintBoundary(
              key: key,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                locale: const Locale('zh', 'CN'),
                supportedLocales: const <Locale>[Locale('zh', 'CN')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                theme: _withFont(AppTheme.build(db.prefs.theme), fontFamily),
                home: child,
              ),
            ),
          ),
        );
        // Allow async DB load + WebP asset image decoding to settle before capture
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
        await tester.pump(const Duration(milliseconds: 250));
        await _captureToFile(tester, key, filename);
      }

      // 1. Main Board - Winter theme (populated with bubbles + AI order + due urgency)
      await renderScene(
        filename: '01-board-winter.png',
        size: const Size(1440, 900),
        db: _samplePopulatedDb('winter'),
        child: const MainBoardScreen(),
      );

      // 2. Main Board - Dark blackboard theme
      await renderScene(
        filename: '02-board-dark.png',
        size: const Size(1440, 900),
        db: _samplePopulatedDb('dark'),
        child: const MainBoardScreen(),
      );

      // 3. Empty State Hero + 10-Subject Quick Grid (Winter)
      await renderScene(
        filename: '03-board-empty.png',
        size: const Size(1440, 900),
        db: HomeworkDb.blank(),
        child: const MainBoardScreen(),
      );

      // 4. Dual-Ring Subject Picker expanded around stationary FAB
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      final ringKey = GlobalKey();
      final winterDb = _samplePopulatedDb('winter');
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey<String>('04-dual-ring'),
          overrides: [
            homeworkRepositoryProvider
                .overrideWithValue(_InMemoryHomeworkRepo(winterDb)),
          ],
          child: RepaintBoundary(
            key: ringKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              locale: const Locale('zh', 'CN'),
              supportedLocales: const <Locale>[Locale('zh', 'CN')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              theme: _withFont(AppTheme.build('winter'), fontFamily),
              home: const MainBoardScreen(),
            ),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('添加作业'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 550));
      await _captureToFile(tester, ringKey, '04-dual-ring.png');

      // 5. Add/Edit Wizard (Step 2 - Math Mode A Keypad + Due + Today List)
      final wizKey = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey<String>('05-wizard-step2'),
          overrides: [
            homeworkRepositoryProvider
                .overrideWithValue(_InMemoryHomeworkRepo(winterDb)),
          ],
          child: RepaintBoundary(
            key: wizKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              locale: const Locale('zh', 'CN'),
              supportedLocales: const <Locale>[Locale('zh', 'CN')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              theme: _withFont(AppTheme.build('winter'), fontFamily),
              home: Scaffold(
                body: HomeworkEditorDialog(
                  subjectId: 'math',
                  onBackToRing: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('校本作业').first);
      await tester.pump(const Duration(milliseconds: 250));
      await _captureToFile(tester, wizKey, '05-wizard-step2.png');

      // 6. Weekly Overview Dialog
      await renderScene(
        filename: '06-weekly-overview.png',
        size: const Size(1440, 900),
        db: winterDb,
        child: Scaffold(
          body: WeeklyOverviewDialog(
            db: winterDb,
            activeDate: ZuoyetieDateUtils.todayKey(),
            onJumpDate: (_) {},
          ),
        ),
      );

      // 7. Compact Always-on-Top Mini Window (360x620)
      await renderScene(
        filename: '07-mini-window.png',
        size: const Size(360, 620),
        db: winterDb,
        child: MiniWindowView(
          db: winterDb,
          activeDate: ZuoyetieDateUtils.todayKey(),
          isPinned: true,
          onTogglePin: () {},
          onRestoreFull: () {},
          onMinimize: () {},
          onStartDrag: () {},
        ),
      );
    },
    skip: !enabled,
  );
}
