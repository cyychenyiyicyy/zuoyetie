import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/providers/device_usage.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/core/utils/date_utils.dart';
import 'package:zuoyetie/data/repositories/server_cloud_sync_repository.dart';
import 'package:zuoyetie/domain/entities/checkin_models.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/domain/repositories/homework_repository.dart';
import 'package:zuoyetie/presentation/screens/main_board_screen.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/homework_editor_dialog.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/subject_settings.dart';

class _MemRepo implements HomeworkRepository {
  _MemRepo(this._db);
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

void main() {
  test('check-in counts people separately from submissions and excludes stale records', () {
    const day = '2026-12-27';
    final db = HomeworkDb(
      days: {
        day: {
          'math': [
            for (final id in ['a', 'b', 'c', 'd'])
              HomeworkItem(id: id, book: '练习', detail: id, ts: 1),
          ],
        },
      },
      checkin: const CheckinData(
        seatConfig: ClassSeatConfig(seatCount: 8, excludedSeats: [4, 8]),
        days: {
          day: DayCheckinRecord(
            leaveSeats: [2, 2, 4, 10],
            registeredItems: ['a', 'c', 'deleted'],
            missingByItem: {
              'a': [1, 1, 2, 4, 6, 11],
              'b': [1, 3, 8],
              'deleted': [5],
            },
          ),
        },
      ),
    );
    expect(db.checkinSummary(day), (
      active: 6,
      expected: 5,
      leave: 1,
      registered: 3,
      missingStudents: 3,
      missingSubmissions: 4,
    ));
    expect(db.checkinSummary('2026-12-26').missingStudents, 0);
    expect(
      HomeworkDb.fromJson(db.toJson()).checkinSummary(day),
      db.checkinSummary(day),
    );
    final empty = db.copyWith(
      checkin: db.checkin.copyWith(
        seatConfig: const ClassSeatConfig(seatCount: 1, excludedSeats: [1]),
      ),
    );
    expect(empty.checkinSummary(day).expected, 0);
    expect(empty.checkinSummary(day).missingSubmissions, 0);
  });

  group('Check-in date logic and data model', () {
    test('Monday defaults to last Friday, other weekdays default to yesterday', () {
      // 2026-12-14 is Monday -> should return Friday 2026-12-11
      final monday = DateTime(2026, 12, 14);
      expect(ZuoyetieDateUtils.defaultCheckinDateKey(monday), '2026-12-11');
      expect(ZuoyetieDateUtils.defaultCheckinDateLabel(monday), '上周五');

      // 2026-12-15 is Tuesday -> should return Monday 2026-12-14
      final tuesday = DateTime(2026, 12, 15);
      expect(ZuoyetieDateUtils.defaultCheckinDateKey(tuesday), '2026-12-14');
      expect(ZuoyetieDateUtils.defaultCheckinDateLabel(tuesday), '昨天');

      // 2026-12-18 is Friday -> should return Thursday 2026-12-17
      final friday = DateTime(2026, 12, 18);
      expect(ZuoyetieDateUtils.defaultCheckinDateKey(friday), '2026-12-17');
      expect(ZuoyetieDateUtils.defaultCheckinDateLabel(friday), '昨天');
    });

    test('CheckinData round-trips JSON, excludes seats, and 3-way merges cleanly', () {
      const initial = CheckinData(
        seatConfig: ClassSeatConfig(seatCount: 45, excludedSeats: [12, 30]),
        days: {
          '2026-12-14': DayCheckinRecord(
            leaveSeats: [7, 12],
            missingByItem: {
              'm1': [5, 7, 12, 18],
            },
          ),
        },
      );
      final restored = CheckinData.fromJson(
        jsonDecode(jsonEncode(initial.toJson())),
      );
      expect(restored.seatConfig.seatCount, 45);
      expect(restored.seatConfig.excludedSeats, [12, 30]);
      expect(restored.seatConfig.activeSeats.length, 43);
      expect(restored.effectiveLeaveSeats('2026-12-14'), [7]);
      expect(restored.effectiveMissingSeats('2026-12-14', 'm1'), [5, 18]);

      const baseDb = HomeworkDb(checkin: initial);
      final localDb = baseDb.copyWith(
        checkin: initial.toggleMissing('2026-12-14', 'm1', 22),
      );
      final remoteDb = baseDb.copyWith(
        checkin: initial.toggleLeave('2026-12-14', 9),
      );
      final merged = ServerCloudSyncRepository.mergeRemoteDays(
        localDb,
        remoteDb,
        previous: baseDb,
      ).$1;
      expect(merged.checkin.effectiveLeaveSeats('2026-12-14'), [7, 9]);
      expect(merged.checkin.effectiveMissingSeats('2026-12-14', 'm1'), [
        5,
        18,
        22,
      ]);
    });
  });

  testWidgets(
    'Bottom dock mode capsule switches to check-in mode, hides board-only tools, and registers leave/missing seats',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final defaultCheckinDay = ZuoyetieDateUtils.defaultCheckinDateKey();
      final repo = _MemRepo(
        HomeworkDb(
          checkin: const CheckinData(
            seatConfig: ClassSeatConfig(seatCount: 20, excludedSeats: [4]),
          ),
          days: {
            defaultCheckinDay: const {
              'math': [
                HomeworkItem(id: 'hw-m1', book: '导学案', detail: 'P10', ts: 1),
              ],
            },
          },
        ),
      );
      final device = DeviceUsage.memory(finished: true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            homeworkRepositoryProvider.overrideWithValue(repo),
            deviceUsageProvider.overrideWithValue(device),
          ],
          child: MaterialApp(
            locale: const Locale('zh', 'CN'),
            supportedLocales: const [Locale('zh', 'CN')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: AppTheme.build('light'),
            home: const MainBoardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Board mode shows board-only controls
      expect(find.text('添加作业'), findsOneWidget);
      expect(find.text('本周总览'), findsOneWidget);
      expect(find.byKey(const ValueKey('dock-mode-checkin')), findsOneWidget);

      // Switch to check-in mode
      await tester.tap(find.byKey(const ValueKey('dock-mode-checkin')));
      await tester.pumpAndSettle();

      // Board-only controls are hidden
      expect(find.text('添加作业'), findsNothing);
      expect(find.text('本周总览'), findsNothing);
      expect(find.text('沿用昨天'), findsNothing);
      expect(find.text('AI 识别'), findsNothing);

      // Default view is the full-screen classroom viewing overview
      expect(find.byKey(const ValueKey('checkin-register-page')), findsNothing);
      expect(find.byKey(const ValueKey('dock-checkin-action')), findsOneWidget);
      expect(find.text('开始登记'), findsOneWidget);

      // Switch to native full-page registration view via bottom-right action button
      await tester.tap(find.byKey(const ValueKey('dock-checkin-action')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('checkin-register-page')),
        findsOneWidget,
      );

      // Verify bottom-anchored action bar sits in reachable lower zone of 900px screen
      final bottomBarRect = tester.getRect(
        find.byKey(const ValueKey('checkin-bottom-actions')),
      );
      expect(bottomBarRect.top, greaterThan(680));

      // Excluded seat #4 is hidden; active seat #5 is visible
      expect(find.byKey(const ValueKey('seat-tile-4')), findsNothing);
      expect(find.byKey(const ValueKey('seat-tile-5')), findsOneWidget);

      // Mark seat #5 missing on math item
      await tester.tap(find.byKey(const ValueKey('seat-tile-5')));
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        repo._db.checkin.effectiveMissingSeats(defaultCheckinDay, 'hw-m1'),
        [5],
      );

      // Switch to Leave tab on left pane and mark seat #7 on leave
      await tester.tap(find.byKey(const ValueKey('checkin-leave-tab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('seat-tile-7')));
      await tester.pump(const Duration(milliseconds: 350));
      expect(repo._db.checkin.effectiveLeaveSeats(defaultCheckinDay), [7]);

      // Return to full-screen overview via bottom-right dock button
      await tester.tap(find.byKey(const ValueKey('dock-checkin-action')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('checkin-register-page')), findsNothing);
      expect(find.text('5号'), findsWidgets);
      expect(find.text('7号'), findsWidgets);

      // Switch back to board mode -> board tools restored
      await tester.tap(find.byKey(const ValueKey('dock-mode-board')));
      await tester.pumpAndSettle();
      expect(find.text('添加作业'), findsOneWidget);
    },
  );

  testWidgets(
    'Add homework dialog renders independent right window for added items and lets user click to edit',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final today = ZuoyetieDateUtils.todayKey();
      final repo = _MemRepo(
        HomeworkDb(
          days: {
            today: const {
              'math': [
                HomeworkItem(
                  id: 'm-edit-1',
                  book: '同步练习册',
                  detail: 'P12-13',
                  ts: 1,
                ),
              ],
            },
          },
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [homeworkRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: AppTheme.build('light'),
            home: Scaffold(
              body: HomeworkEditorDialog(subjectId: 'math', onBackToRing: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Independent right window is visible side by side
      expect(
        find.byKey(const ValueKey('added-homework-window')),
        findsOneWidget,
      );
      expect(find.text('已添加作业 · 1 项'), findsOneWidget);
      expect(find.text('同步练习册 P12-13'), findsOneWidget);

      // Click the item on the right to begin editing on the left
      await tester.tap(find.text('同步练习册 P12-13'));
      await tester.pumpAndSettle();
      expect(find.text('保存修改'), findsOneWidget);
      expect(find.text('编辑中'), findsOneWidget);
    },
  );

  testWidgets(
    'CardStyle supports multi-subject unified settings and multi-element batch styling + Canva add element',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _MemRepo(HomeworkDb.blank());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [homeworkRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: AppTheme.build('light'),
            home: const Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: SubjectSettings(studio: true),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enter multi-select mode for subjects and pick Chinese + Math
      await tester.tap(
        find.byKey(const ValueKey('toggle-multi-subject-style')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('语文'));
      await tester.tap(find.text('数学'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('batch-design-subjects')));
      await tester.pumpAndSettle();

      // Batch header is visible
      expect(find.text('统一设计 2 个科目 · 卡片样式'), findsOneWidget);

      // Canva-style 1-click Add Caption button enables and selects caption
      await tester.tap(find.byKey(const ValueKey('add-caption-btn')));
      await tester.pumpAndSettle();
      expect(find.text('认真完成，按时上交'), findsWidgets);

      // Multi-select multiple elements inside CardStudio and unify bold/align
      await tester.tap(find.byKey(const ValueKey('studio-multi-part-toggle')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('-1-title')));
      await tester.pumpAndSettle();
      expect(find.textContaining('多选统一设置（已选 2 个元素）'), findsOneWidget);

      // Save applies unified CardStyle to both Chinese and Math
      await tester.tap(find.text('保存并应用到 2 科'));
      await tester.pumpAndSettle();
      expect(repo._db.styles['chinese']?.caption, '认真完成，按时上交');
      expect(repo._db.styles['math']?.caption, '认真完成，按时上交');
    },
  );
}
