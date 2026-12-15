import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/application/providers/homework_controller.dart';
import 'package:zuoyetie/core/constants/subjects.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';
import 'package:zuoyetie/domain/entities/card_style.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/domain/repositories/homework_repository.dart';
import 'package:zuoyetie/presentation/common/modal_dialog_helper.dart';
import 'package:zuoyetie/presentation/widgets/board/designed_card.dart';
import 'package:zuoyetie/presentation/widgets/board/sticker_canvas.dart';
import 'package:zuoyetie/presentation/widgets/dialogs/card_studio.dart';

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
  const sampleItem = HomeworkItem(
    id: 'perf-1',
    book: '同步练习册',
    detail: 'P18–20',
    due: '明天交',
    lessonTitle: '第三单元 · 综合练习',
    note: '第 5 题选做，订正请用红笔',
    ts: 1,
  );

  testWidgets('showZuoyetieDialog renders cleanly without BackdropFilter', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build('light'),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: FilledButton(
                onPressed: () => showZuoyetieDialog<void>(
                  context: ctx,
                  builder: (_) => const AlertDialog(
                    title: Text('性能弹窗测试'),
                    content: Text('无全屏模糊滤镜'),
                  ),
                ),
                child: const Text('打开弹窗'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开弹窗'));
    // Mid-transition frame
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(BackdropFilter), findsNothing);
    // Settled frame
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('性能弹窗测试'), findsOneWidget);
  });

  testWidgets(
    'card part drag accumulates full distance even when multiple pointer moves arrive per frame',
    (tester) async {
      final styleNotifier = ValueNotifier<CardStyle>(CardStyle.fromJson(null));
      addTearDown(styleNotifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build('light'),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 480,
                child: ValueListenableBuilder<CardStyle>(
                  valueListenable: styleNotifier,
                  builder: (context, style, _) => DesignedCard(
                    style: style,
                    subject: kSubjectMap['math']!,
                    items: const [sampleItem],
                    font: 17,
                    selected: CardPart.title,
                    onSelect: (_) {},
                    onPlace: (part, x, y, width) {
                      styleNotifier.value = styleNotifier.value.placePart(
                        part,
                        x: x,
                        y: y,
                        width: width,
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final titleFinder = find.byKey(const ValueKey('-1-title'));
      final before = tester.getRect(titleFinder);

      // Simulate high-polling-rate mouse: 20 small moves batched in groups of 5
      // before pumping frames (total intended delta = +100px right, +60px down).
      final gesture = await tester.startGesture(before.center);
      for (var i = 0; i < 20; i++) {
        await gesture.moveBy(const Offset(5, 3));
        if (i % 5 == 4) {
          await tester.pump();
        }
      }
      await gesture.up();
      await tester.pumpAndSettle();

      final after = tester.getRect(titleFinder);
      expect(after.left - before.left, greaterThan(70));
      expect(after.top - before.top, greaterThan(45));
    },
  );

  testWidgets(
    'sticker drag and resize track continuously across batched pointer updates',
    (tester) async {
      final stickerNotifier = ValueNotifier<CardSticker>(
        CardSticker.builtin('lemon').move(x: 0.85, y: 0.85, scale: 0.2),
      );
      addTearDown(stickerNotifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build('light'),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                height: 300,
                child: ValueListenableBuilder<CardSticker>(
                  valueListenable: stickerNotifier,
                  builder: (context, sticker, _) => StickerCanvas(
                    layers: [sticker],
                    selected: 0,
                    onSelect: (_) {},
                    onChange: (_, next) => stickerNotifier.value = next,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final stickerFinder = find.byKey(const ValueKey('sticker-0'));
      final before = tester.getRect(stickerFinder);

      // Drag left & up across 20 small moves batched across only 4 frames.
      final drag = await tester.startGesture(before.center);
      for (var i = 0; i < 20; i++) {
        await drag.moveBy(const Offset(-5, -4));
        if (i % 5 == 4) {
          await tester.pump();
        }
      }
      await drag.up();
      await tester.pumpAndSettle();

      final after = tester.getRect(stickerFinder);
      expect(before.left - after.left, greaterThan(75));
      expect(before.top - after.top, greaterThan(60));

      // Now drag the resize handle diagonally down-right across batched moves.
      final scaleBefore = stickerNotifier.value.scale;
      final handleFinder = find.byKey(const ValueKey('resize-sticker'));
      final resize = await tester.startGesture(tester.getCenter(handleFinder));
      for (var i = 0; i < 12; i++) {
        await resize.moveBy(const Offset(5, 5));
        if (i % 4 == 3) {
          await tester.pump();
        }
      }
      await resize.up();
      await tester.pumpAndSettle();

      expect(stickerNotifier.value.scale, greaterThan(scaleBefore + 0.08));
    },
  );

  testWidgets(
    'CardStudio vertical drag moves card element without scroll-view gesture theft',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _MemRepo(HomeworkDb.blank());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [homeworkRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: AppTheme.build('light'),
            home: Scaffold(
              body: CardStudio(subject: kSubjectMap['math']!),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final titleFinder = find.byKey(const ValueKey('-1-title'));
      final before = tester.getRect(titleFinder);

      // Pure vertical mouse drag inside CardStudio preview SingleChildScrollView.
      final drag = await tester.startGesture(
        before.center,
        kind: PointerDeviceKind.mouse,
      );
      for (var i = 0; i < 12; i++) {
        await drag.moveBy(const Offset(0, 6));
        await tester.pump();
      }
      await drag.up();
      await tester.pumpAndSettle();

      final after = tester.getRect(titleFinder);
      expect(after.top - before.top, greaterThan(60));
    },
  );

  test('CardStyle.placePart updates bounds cleanly without mutating original', () {
    final original = CardStyle.fromJson(null).withStickers([
      CardSticker.builtin('mint'),
    ]);
    final updated = original.placePart(
      CardPart.title,
      x: 1.5,
      y: -2.0,
      width: 0.42,
    );
    expect(updated.elements[CardPart.title]!.x, 1.0);
    expect(updated.elements[CardPart.title]!.y, 0.0);
    expect(updated.elements[CardPart.title]!.width, 0.42);
    expect(updated.stickers.single.asset, 'mint');
    expect(original.elements[CardPart.title]!.x, CardPart.title.x);
  });
}
