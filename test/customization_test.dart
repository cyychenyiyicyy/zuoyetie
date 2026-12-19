import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/core/constants/subjects.dart';
import 'package:zuoyetie/data/repositories/server_cloud_sync_repository.dart';
import 'package:zuoyetie/data/repositories/local_homework_repository.dart';
import 'package:zuoyetie/domain/entities/card_style.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/domain/entities/subject_profile.dart';
import 'package:zuoyetie/presentation/widgets/board/designed_card.dart';
import 'package:zuoyetie/presentation/widgets/dock/dual_ring_menu.dart';
import 'package:zuoyetie/core/theme/app_theme.dart';

void main() {
  const id = 'custom-art1';
  const date = '2026-12-12';
  const profile = SubjectProfile(id, '美术', '美', 10, 2);
  const item = HomeworkItem(
    id: 'one',
    book: '素描本',
    detail: 'P15',
    note: '准备铅笔',
    ts: 2,
  );
  const base = HomeworkDb(
    profiles: {id: profile},
    books: {
      id: [BookEntry(id: 'sketch', name: '素描本', kind: BookKind.lesson)],
    },
    words: {id: []},
    days: {
      date: {
        id: [item],
      },
    },
  );
  test('custom identity survives JSON, archiving and additive merges', () {
    final db = base.copyWith(archived: {id});
    final loaded = HomeworkDb.fromJson(jsonDecode(jsonEncode(db.toJson())));
    expect(loaded.subjects.length, 10);
    expect(loaded.allSubjects.length, 11);
    expect(loaded.subject(id)!.name, '美术');
    expect(loaded.booksOf(id).single.id, 'sketch');
    expect(loaded.booksOf(id).single.kind, BookKind.lesson);
    expect(loaded.wordsOf(id), isEmpty);
    expect(loaded.copyWith(archived: {}).subjects.last.id, id);
    expect(loaded.itemsFor(date, id).single.book, '素描本');
    final repo = LocalHomeworkRepository();
    expect(repo.exportMarkdown(loaded, date), contains('美术'));
    final merged = repo.mergeImportedJson(
      const HomeworkDb(),
      repo.exportJsonString(loaded),
    );
    expect(merged.subject(id)?.name, '美术');
    final (cloud, count) = ServerCloudSyncRepository.mergeRemoteDays(
      const HomeworkDb(),
      loaded,
    );
    expect(count, 1);
    expect(cloud.itemsFor(date, id), hasLength(1));
    expect(cloud.subject(id)?.name, '美术');
  });
  test('per-subject design, bounds, visibility and local-only image', () {
    final pngBytes = Uint8List.fromList(<int>[
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3, 4,
    ]);
    final style =
        CardStyle.fromJson({'radius': 500})
            .change('x', .72, part: CardPart.detail)
            .change('visible', false, part: CardPart.note)
          ..image = pngBytes;
    final db = base.copyWith(styles: {id: style});
    final restored = HomeworkDb.fromJson(
      jsonDecode(jsonEncode(db.toSafeExportJson())),
    );
    expect(restored.styles['math'], isNull);
    final card = restored.styles[id]!;
    expect(card.radius, 48);
    expect(card.elements[CardPart.detail]!.x, .72);
    expect(card.elements[CardPart.note]!.visible, isFalse);
    expect(card.image, pngBytes);
    final reset = card.withStickers([CardSticker.builtin('mint')]).autoLayout();
    expect(reset.elements[CardPart.detail]!.x, CardPart.detail.x);
    expect(reset.elements[CardPart.note]!.visible, isFalse);
    expect(reset.image, pngBytes);
    expect(reset.stickers.single.asset, 'mint');
    expect(card.elements[CardPart.detail]!.x, .72);
    expect(
      ServerCloudSyncRepository().computeSyncHash(db),
      isNot(contains(base64Encode(pngBytes))),
    );
  });
  test('sticker restore clamps transforms and skips invalid images', () {
    final style = CardStyle.fromJson({
      'stickers': [
        {'png': 'invalid!'},
        {
          'asset': 'sky',
          'x': -1,
          'y': 7,
          'scale': 2,
          'rotation': 700,
          'opacity': -1,
        },
        {'asset': '../private'},
      ],
    }).change('radius', 12).change('visible', false, part: CardPart.title);
    final s = style.stickers.single;
    expect([s.x, s.y, s.scale, s.rotation, s.opacity], [0, 1, .8, 180, .05]);
    expect(
      style.withStickers(List.filled(30, s)).stickers.length,
      CardSticker.maxCount,
    );
    expect(style.stickers.length, 1);
    expect(style.toJson(withImage: false).containsKey('stickers'), isFalse);
    expect(CardStyle.fromJson(style.toJson()).stickers.single.asset, 'sky');
  });
  test(
    'wheel geometry remains usable from one to ten subjects at minimum size',
    () {
      for (var n = 1; n <= 10; n++) {
        final layout = DualRingGeometry.solve(
          fabCenter: const Offset(804, 550),
          viewport: const Size(900, 600),
          subjects: kSubjects.take(n).toList(),
          buttonDiameter: 74,
        );
        expect(layout.placements, hasLength(n));
        for (final a in layout.placements) {
          expect(a.position.dy, inInclusiveRange(37, 563));
          expect(a.position.dx, inInclusiveRange(37, 863));
          for (final b in layout.placements) {
            if (a != b) {
              expect((a.position - b.position).distance, greaterThan(74));
            }
          }
        }
      }
    },
  );
  testWidgets(
    'card drag affects both repeated rows, hidden fields stay out of print',
    (tester) async {
      final draft = CardStyle.fromJson(null)
          .change('visible', false, part: CardPart.note);
      var dx = 0.0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build('light'),
          home: Scaffold(
            body: SizedBox(
              width: 410,
              child: DesignedCard(
                style: draft,
                subject: profile.config,
                items: const [item, item],
                font: 16,
                onSelect: (_) {},
                onMove: (p, x, y) {
                  if (p == CardPart.book) dx += x;
                },
              ),
            ),
          ),
        ),
      );
      expect(find.text('素描本'), findsNWidgets(2));
      expect(find.text('准备铅笔'), findsNothing);
      await tester.drag(find.text('素描本').first, const Offset(85, 0));
      await tester.pump();
      expect(dx, greaterThan(0));
    },
  );

  testWidgets('card text shares edges and wraps without collisions', (
    tester,
  ) async {
    for (final width in [490.0, 285.0]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build('light'),
          home: Scaffold(
            body: SizedBox(
              width: width,
              child: DesignedCard(
                style: CardStyle.fromJson(null),
                subject: profile.config,
                font: 16,
                items: [
                  item.copyWith(due: '明天交', lessonTitle: '第三课'),
                  item.copyWith(
                    book: '这是很长的练习册名称',
                    detail: '第14页到第21页，第3题选做',
                    due: '第一节课上课前交齐',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      Rect rect(int row, CardPart p) =>
          tester.getRect(find.byKey(ValueKey('$row-${p.name}')));
      final title = rect(-1, CardPart.title);
      for (final part in [CardPart.book, CardPart.lesson, CardPart.note]) {
        expect(rect(0, part).left, closeTo(title.left, .01));
      }
      expect(
        rect(0, CardPart.detail).left - rect(0, CardPart.book).right,
        closeTo(16 * .48, .01),
      );
      expect(
        rect(0, CardPart.due).right,
        closeTo(rect(-1, CardPart.count).right, .01),
      );
      final row = [
        for (final p in [
          CardPart.book,
          CardPart.detail,
          CardPart.due,
          CardPart.note,
        ])
          rect(1, p),
      ];
      for (var i = 0; i < row.length; i++) {
        for (final other in row.skip(i + 1)) {
          expect(row[i].overlaps(other), isFalse);
        }
      }
    }
  });
}
