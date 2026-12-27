import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zuoyetie/application/providers/unified_class_session.dart';

import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/providers/device_usage.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/application/providers/plugin_controller.dart';
import 'package:zuoyetie/core/constants/bubble_themes.dart';
import 'package:zuoyetie/core/constants/subjects.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/core/theme/theme_pack.dart';
import 'package:zuoyetie/core/theme/zuoyetie_tokens.dart';
import 'package:zuoyetie/core/utils/card_readability.dart';
import 'package:zuoyetie/data/plugins/plugin_repository.dart';
import 'package:zuoyetie/domain/entities/card_style.dart';
import 'package:zuoyetie/domain/entities/central_control_models.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/domain/entities/plugin_models.dart';
import 'package:zuoyetie/domain/repositories/homework_repository.dart';
import 'package:zuoyetie/presentation/screens/main_board_screen.dart';
import 'package:zuoyetie/presentation/widgets/board/designed_card.dart';
import 'package:zuoyetie/presentation/widgets/board/homework_board.dart';
import 'package:zuoyetie/presentation/widgets/board/sticker_avoidance.dart';
import 'package:zuoyetie/presentation/widgets/board/sticker_canvas.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/card_studio.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/settings_dialog.dart';

class _MemRepo implements HomeworkRepository {
  _MemRepo(this.db);
  HomeworkDb db;

  @override
  Future<HomeworkDb> load() async => db;

  @override
  Future<void> save(HomeworkDb next) async => db = next;

  @override
  Future<String> getDataDirectoryPath() async => Directory.systemTemp.path;

  @override
  String exportJsonString(HomeworkDb db) => jsonEncode(db.toSafeExportJson());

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
  Future<List<ZuoyetiePluginManifest>> loadDiskPlugins() async => const [];

  @override
  Future<PersistedPluginState> loadState() async => _state;

  @override
  Future<void> saveState(PersistedPluginState state) async => _state = state;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => ThemePack.loadBundled(rootBundle));

  group('1. Built-in Transparent PNG Stickers', () {
    test('all 20 bubble themes point to valid transparent PNG assets with legacy ID compatibility', () {
      expect(kBubbleThemes, hasLength(20));
      for (final spec in kBubbleThemes) {
        expect(spec.stickerAssetPath, 'assets/stickers/${spec.id}.png');
        final file = File(spec.stickerAssetPath);
        expect(
          file.existsSync(),
          isTrue,
          reason: 'Missing ${spec.stickerAssetPath}',
        );
        final bytes = file.readAsBytesSync();
        expect(bytes.length, greaterThan(200));
        // PNG magic header
        expect(bytes.sublist(0, 4), <int>[0x89, 0x50, 0x4E, 0x47]);
        // Color type at byte 25 in IHDR must be 6 (RGBA truecolor with alpha)
        expect(bytes[25], 6, reason: '${spec.id}.png must be RGBA PNG');
        // Widget is Image.asset, not CustomPaint
        expect(spec.sticker(), isA<Image>());
      }
      // Legacy ID resolution preserved
      expect(resolveBubbleThemeId(null, 'cat'), 'mint');
      expect(resolveBubbleThemeId(null, 'bunny'), 'sakura');
      expect(resolveBubbleThemeId('corgi', null), 'corgi');
    });
  });

  group('2. Precise Sticker-to-Text Spatial Avoidance', () {
    test('StickerAvoidancePlanner only narrows vertical bands intersecting sticker', () {
      final bottomRight = CardSticker.builtin('mint')
          .move(x: 0.97, y: 0.95, scale: 0.22);
      final planner = StickerAvoidancePlanner(
        innerWidth: 360,
        innerHeight: 300,
        padding: 16,
        font: 16,
        stickers: <CardSticker>[bottomRight],
      );

      // Top band (well above bottom-right sticker): 100% full width!
      final topSpan = planner.safeSpanForBand(0, 40);
      expect(topSpan.left, 0);
      expect(topSpan.right, closeTo(360, 0.01));

      // Middle band (above bottom-right sticker): 100% full width!
      final midSpan = planner.safeSpanForBand(70, 120);
      expect(midSpan.left, 0);
      expect(midSpan.right, closeTo(360, 0.01));

      // Bottom band (overlaps sticker): trimmed on right edge only!
      final botSpan = planner.safeSpanForBand(220, 290);
      expect(botSpan.left, 0);
      expect(botSpan.right, lessThan(300));
      expect(botSpan.width, greaterThan(150));

      // Left-side sticker shifts left edge only for overlapping band
      final bottomLeft = CardSticker.builtin('corgi')
          .move(x: 0.02, y: 0.95, scale: 0.22);
      final leftPlanner = StickerAvoidancePlanner(
        innerWidth: 360,
        innerHeight: 300,
        padding: 16,
        font: 16,
        stickers: <CardSticker>[bottomLeft],
      );
      expect(leftPlanner.safeSpanForBand(0, 40).left, 0);
      expect(leftPlanner.safeSpanForBand(220, 290).left, greaterThan(45));
      expect(leftPlanner.safeSpanForBand(220, 290).right, closeTo(360, 0.01));
    });

    testWidgets(
      'DesignedCard keeps rows above bottom-right sticker full width and avoids sticker on bottom row',
      (tester) async {
        final subject = kSubjectMap['math']!;
        final items = <HomeworkItem>[
          const HomeworkItem(
            id: '1',
            book: '同步练习册',
            detail: 'P12-14 全部完成',
            due: '明天交',
            ts: 1,
          ),
          const HomeworkItem(
            id: '2',
            book: '导学案',
            detail: '第五章 第二节 课后习题',
            due: '明早交',
            ts: 2,
          ),
          const HomeworkItem(
            id: '3',
            book: '校本作业',
            detail: 'P28-30 重点题型精练与错题订正',
            due: '晚自习交',
            ts: 3,
          ),
          const HomeworkItem(
            id: '4',
            book: '计算训练',
            detail: '专题六 综合提高卷第一到第八题全部解答',
            due: '后天交',
            ts: 4,
          ),
        ];
        final styleWithSticker = CardStyle.defaultStyle.withStickers([
          CardSticker.builtin('mint').move(x: 0.98, y: 0.98, scale: 0.20),
        ]);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build('light'),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 420,
                  height: 380,
                  child: DesignedCard(
                    style: styleWithSticker,
                    subject: subject,
                    items: items,
                    font: 15,
                  ),
                ),
              ),
            ),
          ),
        );

        final stickerRect = tester.getRect(
          find.byKey(const ValueKey('sticker-0')),
        );
        final countRect = tester.getRect(
          find.byKey(const ValueKey('-1-count')),
        );
        final firstDueRect = tester.getRect(
          find.byKey(const ValueKey('0-due')),
        );
        final lastDetailRect = tester.getRect(
          find.byKey(const ValueKey('3-detail')),
        );

        // Header count & first row due (above sticker) extend cleanly past sticker's left edge!
        expect(countRect.right, greaterThan(stickerRect.left + 10));
        expect(firstDueRect.right, greaterThan(stickerRect.left + 10));
        // Bottom row detail overlapping sticker's Y range does NOT overlap sticker!
        expect(lastDetailRect.overlaps(stickerRect), isFalse);
      },
    );

    test('solveUnboundedLayout eliminates H0->H1->H2 oscillation and locks innerHeight == planner.innerHeight', () {
      final bottomSticker = CardSticker.builtin('cocoa')
          .move(x: 0.96, y: 0.94, scale: 0.22);
      // Step-function simulating discrete wrap oscillation:
      // below 205px sticker hits row 2 (needs 230px); at/above 205px row 2 unwraps (needs 185px).
      final converged = StickerAvoidancePlanner.solveUnboundedLayout<double>(
        initialHeight: 180,
        innerWidth: 460,
        padding: 17,
        font: 17,
        stickers: <CardSticker>[bottomSticker],
        layout: (planner, _) => planner.innerHeight < 205 ? 230.0 : 185.0,
        heightOf: (h) => h,
      );

      expect(converged.innerHeight, equals(converged.planner.innerHeight));
      expect(converged.result, lessThanOrEqualTo(converged.innerHeight + 1e-6));
      expect(converged.innerHeight, greaterThanOrEqualTo(205.0));
      expect(converged.innerHeight, lessThanOrEqualTo(208.0));
    });

    testWidgets(
      'Unbounded DesignedCard (CardStudio & mobile list) guarantees zero overlap between ANY text/due rect and bottom/top stickers',
      (tester) async {
        final subject = kSubjectMap['chinese']!;
        const items = <HomeworkItem>[
          HomeworkItem(
            id: 'c1',
            book: '同步学与练',
            detail: 'P42-44 现代文阅读',
            due: '明天交',
            ts: 1,
          ),
          HomeworkItem(
            id: 'c2',
            book: '背诵',
            detail: '《赤壁赋》全篇及重点实词虚词注释整理',
            due: '明天默写',
            note: '顶部贴纸下方作业行完整舒展不浪费空间',
            ts: 2,
          ),
          HomeworkItem(
            id: 'c3',
            book: '周记',
            detail: '围绕校园秋景完成 800 字随笔',
            due: '周五交',
            ts: 3,
          ),
        ];

        final studioStyle = CardStyle.defaultStyle.withStickers(<CardSticker>[
          CardSticker.builtin('sakura').move(x: 0.98, y: 0.04, scale: 0.16),
          CardSticker.builtin('cocoa').move(x: 0.96, y: 0.94, scale: 0.22),
        ]);

        // Test both CardStudio desktop preview width (520, font 17) and narrow mobile card (340, font 15).
        for (final cfg in const <(double, double)>[
          (520.0, 17.0),
          (420.0, 16.0),
          (340.0, 15.0),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.build('light'),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Center(
                    child: SizedBox(
                      width: cfg.$1,
                      child: DesignedCard(
                        style: studioStyle,
                        subject: subject,
                        items: items,
                        font: cfg.$2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final stickerRects = <Rect>[
            for (var i = 0; i < studioStyle.stickers.length; i++)
              tester.getRect(find.byKey(ValueKey('sticker-$i'))),
          ];
          expect(stickerRects, hasLength(2));

          // Check EVERY rendered CardPart across header (-1) and all rows (0..items.length-1).
          final checkedParts = <String>[];
          for (var row = -1; row < items.length; row++) {
            for (final part in CardPart.values) {
              if (part == CardPart.sticker) continue;
              final f = find.byKey(ValueKey('$row-${part.name}'));
              if (f.evaluate().isEmpty) continue;
              final rect = tester.getRect(f);
              checkedParts.add('$row-${part.name}');
              for (var si = 0; si < stickerRects.length; si++) {
                expect(
                  rect.overlaps(stickerRects[si]),
                  isFalse,
                  reason:
                      'width=${cfg.$1}, font=${cfg.$2}: $row-${part.name} ($rect) overlapped sticker-$si (${stickerRects[si]})',
                );
              }
            }
          }
          expect(checkedParts, contains('1-due'));
          expect(checkedParts, contains('2-due'));
        }

        // Also verify bottom-left sticker on unbounded card has zero overlap with any part (incl. number badge & book).
        final leftStyle = CardStyle.defaultStyle.withStickers(<CardSticker>[
          CardSticker.builtin('corgi').move(x: 0.03, y: 0.96, scale: 0.22),
        ]);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.build('light'),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Center(
                  child: SizedBox(
                    width: 460,
                    child: DesignedCard(
                      style: leftStyle,
                      subject: subject,
                      items: items,
                      font: 16,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final leftStickerRect = tester.getRect(
          find.byKey(const ValueKey('sticker-0')),
        );
        for (var row = -1; row < items.length; row++) {
          for (final part in CardPart.values) {
            if (part == CardPart.sticker) continue;
            final f = find.byKey(ValueKey('$row-${part.name}'));
            if (f.evaluate().isEmpty) continue;
            expect(
              tester.getRect(f).overlaps(leftStickerRect),
              isFalse,
              reason: 'bottom-left sticker overlapped $row-${part.name}',
            );
          }
        }
      },
    );

    testWidgets('DesignedCard respects showStickers=false global toggle', (
      tester,
    ) async {
      final style = CardStyle.defaultStyle.withStickers([
        CardSticker.builtin('sakura'),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build('light'),
          home: Scaffold(
            body: SizedBox(
              width: 380,
              child: DesignedCard(
                style: style,
                subject: kSubjectMap['chinese']!,
                items: const [
                  HomeworkItem(id: '1', book: '练习册', detail: 'P1', ts: 1),
                ],
                font: 15,
                showStickers: false,
              ),
            ),
          ),
        ),
      );
      expect(find.byType(StickerCanvas), findsNothing);
    });
  });

  group('3. Card Readability Check & Legacy Card Reminder', () {
    test('CardReadabilityAnalyzer passes default styles, catches low contrast, and autoFix repairs them', () {
      final subject = kSubjectMap['chinese']!;

      // Default light card passes cleanly
      final goodReport = CardReadabilityAnalyzer.evaluate(
        style: CardStyle.defaultStyle,
        subject: subject,
        tokens: ZuoyetieTokens.light,
      );
      expect(goodReport.passed, isTrue);
      expect(goodReport.minContrastRatio, greaterThanOrEqualTo(4.5));

      // Poor contrast: pale gray text on white card + faint opacity
      final badStyle = CardStyle.defaultStyle
          .change('fill', 0xFFFFFFFF)
          .change('color', 0xFFD4D8D6, part: CardPart.detail)
          .change('opacity', 0.35, part: CardPart.book);
      final badReport = CardReadabilityAnalyzer.evaluate(
        style: badStyle,
        subject: subject,
        tokens: ZuoyetieTokens.light,
      );
      expect(badReport.passed, isFalse);
      expect(badReport.level, ReadabilityLevel.poor);
      expect(badReport.issues, isNotEmpty);
      expect(badReport.suggestions, isNotEmpty);

      // Auto-fix restores readability while preserving stickers
      final withSticker = badStyle.withStickers([CardSticker.builtin('lemon')]);
      final fixed = CardReadabilityAnalyzer.autoFix(
        style: withSticker,
        subject: subject,
        tokens: ZuoyetieTokens.light,
      );
      expect(fixed.stickers, hasLength(1));
      final afterReport = CardReadabilityAnalyzer.evaluate(
        style: fixed,
        subject: subject,
        tokens: ZuoyetieTokens.light,
      );
      expect(afterReport.passed, isTrue);
    });

    testWidgets(
      'CardStudio shows live readability banner and auto-fix repairs low-contrast draft',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final badStyle = CardStyle.defaultStyle
            .change('fill', 0xFFFFFFFF)
            .change('color', 0xFFDADADA, part: CardPart.detail);
        final repo = _MemRepo(HomeworkDb(styles: {'chinese': badStyle}));
        final container = ProviderContainer(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(repo),
            pluginRepositoryProvider.overrideWithValue(_MemPluginRepo()),
          ],
        );
        addTearDown(container.dispose);
        container.read(homeworkControllerProvider);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.build('light'),
              home: Scaffold(
                body: CardStudio(subject: kSubjectMap['chinese']!),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('card-readability-banner')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('card-readability-autofix-btn')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('card-readability-autofix-btn')),
        );
        await tester.pumpAndSettle();

        // After one-click fix, autofix button disappears because card now passes!
        expect(
          find.byKey(const ValueKey('card-readability-autofix-btn')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'MainBoardScreen shows gentle legacy readability dialog on load and allows disabling check',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final badStyle = CardStyle.defaultStyle
            .change('fill', 0xFFFFFFFF)
            .change('color', 0xFFDFDFDF, part: CardPart.detail);
        final repo = _MemRepo(
          HomeworkDb(
            prefs: const UserPrefs(cardReadabilityCheck: true),
            styles: {'math': badStyle},
          ),
        );
        final usage = DeviceUsage.memory(finished: true);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              homeworkRepositoryProvider.overrideWithValue(repo),
              pluginRepositoryProvider.overrideWithValue(_MemPluginRepo()),
              deviceUsageProvider.overrideWithValue(usage),
            ],
            child: MaterialApp(
              theme: AppTheme.build('light'),
              home: const MainBoardScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('legacy-readability-dialog')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('legacy-readability-disable-btn')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('legacy-readability-dialog')),
          findsNothing,
        );
        expect(repo.db.prefs.cardReadabilityCheck, isFalse);
      },
    );
  });

  group('4. Standardized Settings Switches & Persistence', () {
    test('all UserPrefs switches round-trip through JSON with backward-compatible defaults', () {
      // Legacy JSON with missing keys uses safe defaults
      final legacy = UserPrefs.fromJson(<String, dynamic>{'theme': 'dark'});
      expect(legacy.cardReadabilityCheck, isTrue);
      expect(legacy.showCardStickers, isTrue);
      expect(legacy.stickerSmartAvoidance, isTrue);
      expect(legacy.reduceMotion, isFalse);
      expect(legacy.showSplashAnimation, isTrue);
      expect(legacy.keepEditorOpenAfterAdd, isFalse);
      expect(legacy.rememberRecentPages, isTrue);
      expect(legacy.highlightUrgentDue, isTrue);
      expect(legacy.showUndoNotifications, isTrue);
      expect(legacy.confirmBeforeClearDay, isTrue);
      expect(legacy.showAnnouncementBar, isTrue);
      expect(legacy.enableKeyboardShortcuts, isTrue);
      expect(legacy.miniAlwaysOnTop, isTrue);
      expect(legacy.autoSyncOnEdit, isTrue);
      expect(legacy.autoRefreshAiOrder, isTrue);

      final custom = legacy.copyWith(
        cardReadabilityCheck: false,
        showCardStickers: false,
        stickerSmartAvoidance: false,
        reduceMotion: true,
        showSplashAnimation: false,
        keepEditorOpenAfterAdd: true,
        rememberRecentPages: false,
        highlightUrgentDue: false,
        showUndoNotifications: false,
        confirmBeforeClearDay: false,
        showAnnouncementBar: false,
        enableKeyboardShortcuts: false,
        miniAlwaysOnTop: false,
        autoSyncOnEdit: false,
        autoRefreshAiOrder: false,
      );
      final decoded = UserPrefs.fromJson(custom.toJson());
      expect(decoded.cardReadabilityCheck, isFalse);
      expect(decoded.showCardStickers, isFalse);
      expect(decoded.stickerSmartAvoidance, isFalse);
      expect(decoded.reduceMotion, isTrue);
      expect(decoded.showSplashAnimation, isFalse);
      expect(decoded.keepEditorOpenAfterAdd, isTrue);
      expect(decoded.rememberRecentPages, isFalse);
      expect(decoded.highlightUrgentDue, isFalse);
      expect(decoded.showUndoNotifications, isFalse);
      expect(decoded.confirmBeforeClearDay, isFalse);
      expect(decoded.showAnnouncementBar, isFalse);
      expect(decoded.enableKeyboardShortcuts, isFalse);
      expect(decoded.miniAlwaysOnTop, isFalse);
      expect(decoded.autoSyncOnEdit, isFalse);
      expect(decoded.autoRefreshAiOrder, isFalse);
    });

    testWidgets(
      'SettingsDialog switches persist cleanly and render without overflow on mobile 390px',
      (tester) async {
        // Desktop viewport: toggle readability & sticker switches
        tester.view.physicalSize = const Size(1280, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo = _MemRepo(HomeworkDb.blank());
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              homeworkRepositoryProvider.overrideWithValue(repo),
              pluginRepositoryProvider.overrideWithValue(_MemPluginRepo()),
            ],
            child: MaterialApp(
              theme: AppTheme.build('light'),
              home: const Scaffold(body: SettingsDialog()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('settings-readability-check-toggle')),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(
          find.byKey(const ValueKey('settings-readability-check-toggle')),
        );
        await tester.pumpAndSettle();
        expect(repo.db.prefs.cardReadabilityCheck, isFalse);

        // Mobile 390x844 viewport: must render with ZERO overflow errors
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('5. v3 Branch Bug-Fix Regressions', () {
    test('synthetic web-view CentralControlConfig is not treated as managed desktop device', () {
      const synthetic = CentralControlConfig(
        enrolled: true,
        serverUrl: 'https://school.example.edu',
        deviceToken: 'web-view',
        classId: 'c1',
      );
      expect(synthetic.isActive, isTrue);
      expect(synthetic.isManagedDevice, isFalse);
      expect(
        const HomeworkDb(control: synthetic).isEffectiveSyncActive,
        isFalse,
      );

      const realDevice = CentralControlConfig(
        enrolled: true,
        serverUrl: 'https://school.example.edu',
        deviceToken: 'zt_dev_real_token_12345',
        classId: 'c1',
      );
      expect(realDevice.isManagedDevice, isTrue);
      expect(
        const HomeworkDb(control: realDevice).isEffectiveSyncActive,
        isTrue,
      );
    });

    for (final (status, denyWrite) in [
      (401, false),
      (403, false),
      (404, false),
      (403, true),
    ]) {
      test(
        'denied or archived class ($status, write: $denyWrite) discards the private board and write access',
        () async {
          var unavailable = false;
          final reloaded = Completer<void>();
          final container = ProviderContainer(
            overrides: [
              homeworkRepositoryProvider.overrideWithValue(
                _MemRepo(HomeworkDb.blank()),
              ),
              unifiedHttpClientFactoryProvider.overrideWithValue(
                () => MockClient((r) async {
                  if (r.url.path.endsWith('/classes')) {
                    return http.Response('{"classes":[{"id":"a"}]}', 200);
                  }
                  if (r.url.path.endsWith('/events')) {
                    return http.Response('', 403);
                  }
                  if (unavailable) {
                    if (denyWrite && r.method == 'GET') {
                      reloaded.complete();
                      throw http.ClientException('offline');
                    }
                    return http.Response('{}', status);
                  }
                  return http.Response(
                    jsonEncode({
                      'class': {'id': 'a'},
                      'editable': true,
                      'role': 'edit',
                      'board': {
                        'revision': 2,
                        'days': <String, dynamic>{},
                        'checkin': {
                          'seatCount': 33,
                          'excludedSeats': <int>[],
                          'days': {
                            '2026-12-27': {
                              'leaveSeats': [4],
                            },
                          },
                        },
                      },
                    }),
                    200,
                  );
                }),
              ),
            ],
          );
          addTearDown(container.dispose);
          final ctrl = container.read(unifiedClassSessionProvider.notifier);
          await ctrl.connect(serverUrl: 'https://example.org');
          expect(
            container
                .read(homeworkControllerProvider)
                .db
                .checkin
                .isDefaultEmpty,
            isFalse,
          );
          unavailable = true;
          if (denyWrite) {
            ctrl.schedulePushBoard(
              container.read(homeworkControllerProvider).db,
              delay: Duration.zero,
            );
            await reloaded.future.timeout(const Duration(seconds: 3));
            await Future<void>.delayed(Duration.zero);
          } else {
            await ctrl.refreshNow();
          }
          expect(container.read(unifiedClassSessionProvider).editable, isFalse);
          expect(container.read(unifiedClassSessionProvider).role, 'public');
          expect(
            container
                .read(homeworkControllerProvider)
                .db
                .checkin
                .isDefaultEmpty,
            isTrue,
          );
          expect(
            container.read(homeworkControllerProvider).db.control.isActive,
            isFalse,
          );
        },
      );
    }

    test(
      'late writes cannot change classes or persist remote attendance locally',
      () async {
        final repo = _MemRepo(HomeworkDb.blank());
        final started = Completer<void>();
        final result = Completer<http.Response>();
        final writes = <String>[];
        final container = ProviderContainer(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(repo),
            unifiedHttpClientFactoryProvider.overrideWithValue(
              () => MockClient((r) async {
                http.Response reply(Object obj) =>
                    http.Response(jsonEncode(obj), 200);
                if (r.url.path.endsWith('/classes')) {
                  return reply({
                    'classes': [
                      {'id': 'a'},
                      {'id': 'b'},
                    ],
                  });
                }
                if (r.url.path.endsWith('/events')) {
                  return http.Response('', 403);
                }
                if (r.method == 'PUT') {
                  writes.add(r.url.path);
                  started.complete();
                  return result.future;
                }
                final id = r.url.pathSegments[r.url.pathSegments.length - 2];
                return reply({
                  'class': {'id': id},
                  'editable': true,
                  'role': 'edit',
                  'board': {
                    'days': <String, dynamic>{},
                    'revision': id == 'a' ? 5 : 2,
                  },
                });
              }),
            ),
            externalSyncHookProvider.overrideWith(
              (ref) => ExternalBoardSyncHook(
                isReadOnly: () =>
                    !ref.read(unifiedClassSessionProvider).editable,
                onBoardEdited: (db) => ref
                    .read(unifiedClassSessionProvider.notifier)
                    .schedulePushBoard(db, delay: Duration.zero),
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        final ctrl = container.read(unifiedClassSessionProvider.notifier);
        await ctrl.connect(serverUrl: 'https://example.org');
        final hw = container.read(homeworkControllerProvider.notifier);
        hw.toggleLeaveSeat('2026-12-27', 3);
        await started.future.timeout(const Duration(seconds: 3));
        await ctrl.selectClass('b');
        result.complete(http.Response('{"revision":6}', 200));
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(container.read(unifiedClassSessionProvider).revision, 2);
        expect(writes, ['/api/v1/public/classes/a/board']);
        await hw.flushPendingWrites();
        expect(repo.db.checkin.isDefaultEmpty, isTrue);
        expect(repo.db.control.isActive, isFalse);
        expect(
          container.read(homeworkControllerProvider).db.checkin.isDefaultEmpty,
          isTrue,
        );
      },
    );

    test(
      'check-in fast edits invoke ExternalBoardSyncHook on unified Web/Android',
      () async {
        var pushed = 0;
        final repo = _MemRepo(HomeworkDb.blank());
        final container = ProviderContainer(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(repo),
            externalSyncHookProvider.overrideWithValue(
              ExternalBoardSyncHook(
                isReadOnly: () => false,
                onBoardEdited: (_) => pushed++,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        container.read(homeworkControllerProvider);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        container
            .read(homeworkControllerProvider.notifier)
            .toggleLeaveSeat('2026-12-27', 5);
        await Future<void>.delayed(const Duration(milliseconds: 360));
        expect(pushed, 1);
      },
    );

    testWidgets(
      'EmptyBoardHero hides edit actions when readOnly=true and shows when readOnly=false',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        Widget buildBoard(bool readOnly) => MaterialApp(
          theme: AppTheme.build('light'),
          home: Scaffold(
            body: HomeworkBoard(
              db: HomeworkDb.blank(),
              activeDate: '2026-12-27',
              previewScale: 1.0,
              readOnly: readOnly,
              onOpenSubject: (_) {},
              onOpenRingPicker: () {},
              onCopyYesterday: () {},
              onOpenOverview: () {},
            ),
          ),
        );

        await tester.pumpWidget(buildBoard(true));
        await tester.pumpAndSettle();
        expect(find.text('开始添加作业'), findsNothing);

        await tester.pumpWidget(buildBoard(false));
        await tester.pumpAndSettle();
        expect(find.text('开始添加作业'), findsOneWidget);
      },
    );
  });
}
