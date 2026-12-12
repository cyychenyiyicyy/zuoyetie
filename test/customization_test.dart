import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zuoyetie/core/constants/subjects.dart';
import 'package:zuoyetie/data/repositories/gitee_cloud_sync_repository.dart';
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
    final (cloud, count) = GiteeCloudSyncRepository.mergeRemoteDays(
      const HomeworkDb(),
      loaded,
    );
    expect(count, 1);
    expect(cloud.itemsFor(date, id), hasLength(1));
    expect(cloud.subject(id)?.name, '美术');
  });
  test('per-subject design, bounds, visibility and local-only image', () {
    final style =
        CardStyle.fromJson({'radius': 500})
            .change('x', .72, part: CardPart.detail)
            .change('visible', false, part: CardPart.note)
          ..image = Uint8List.fromList([1, 2, 3]);
    final db = base.copyWith(styles: {id: style});
    final restored = HomeworkDb.fromJson(
      jsonDecode(jsonEncode(db.toSafeExportJson())),
    );
    expect(restored.styles['math'], isNull);
    final card = restored.styles[id]!;
    expect(card.radius, 48);
    expect(card.elements[CardPart.detail]!.x, .72);
    expect(card.elements[CardPart.note]!.visible, isFalse);
    expect(card.image, [1, 2, 3]);
    expect(
      GiteeCloudSyncRepository().computeSyncHash(db),
      isNot(contains('AQID')),
    );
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
}
