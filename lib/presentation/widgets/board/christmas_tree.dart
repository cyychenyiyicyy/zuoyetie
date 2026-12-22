import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/constants/subjects.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/homework_item.dart';
import 'winter_scene.dart';
import '../../../core/theme/zuoyetie_tokens.dart';

/// Rows are allowed to grow with the actual text metrics. Only the whole
/// tree scrolls, so even the last note can be read without opening an editor.
class ChristmasTree extends StatelessWidget {
  const ChristmasTree({
    super.key,
    required this.db,
    required this.date,
    required this.scale,
    required this.open,
    required this.hot,
    required this.empty,
    this.suggestion,
  });
  final HomeworkDb db;
  final String date;
  final double scale;
  final ValueChanged<String> open;
  final String? hot;
  final Widget empty;
  final Widget? suggestion;

  @override
  Widget build(BuildContext context) {
    final pack = ZuoyetieTokens.of(context).pack;
    final day = db.dayMap(date);
    final subjects = db.allSubjects
        .where((s) => day[s.id]?.isNotEmpty ?? false)
        .toList();
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final font = (w / 77).clamp(17.0, 28.0) * scale.clamp(.85, 2.5);
        final cols = (w / (math.max(285.0, font * 15) + 24)).floor().clamp(
          1,
          4,
        );
        final rows = <List<SubjectConfig>>[];
        for (var i = 0; i < subjects.length;) {
          final remaining = subjects.length - i;
          var n = math.min(remaining, math.min(cols, rows.length + 1));
          if (remaining == n + 1 && n >= 2 && cols > 2) {
            n = (remaining + 1) ~/ 2;
          }
          if (remaining == 3 && n == 2 && rows.length == 1 && cols >= 3) n = 3;
          rows.add(subjects.sublist(i, i + n));
          i += n;
        }
        final crown = (h * .155).clamp(98.0, 162.0);
        final gap = (w * .021).clamp(14.0, 52.0);
        final treeWidth = switch (subjects.length) {
          0 || 1 => math.min(w * .68, h * .74),
          2 || 3 => math.min(w * .72, h * 1.02),
          _ => math.min(w * .78, h * 1.26),
        };
        final count = db.totalCountForDate(date);
        return Stack(
          key: const ValueKey('christmas-atmosphere-board'),
          fit: StackFit.expand,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 94),
              child: SingleChildScrollView(
                key: ValueKey('tree-$date'),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: math.max(0, h - 94)),
                  child: Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      Positioned.fill(
                        top: subjects.length <= 1 ? h * .105 : 15,
                        bottom: subjects.length <= 1 ? h * .057 : 12,
                        child: WinterFir(width: treeWidth, crown: crown),
                      ),
                      if (w >= 790)
                        Positioned(
                          left: w * .048,
                          top: crown * .47,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ZuoyetieDateUtils.formatDisplay(date),
                                style: TextStyle(
                                  color:
                                      pack.color('tree', 'date') ??
                                      const Color(0xffffedc2),
                                  fontSize: (w / 45).clamp(22, 41),
                                  letterSpacing: 1.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 7),
                              Text(
                                '${subjects.length} 科  /  $count 项作业',
                                style: TextStyle(
                                  color:
                                      pack.color('tree', 'summary') ??
                                      const Color(0xffd4e8ef),
                                  fontSize: (w / 80).clamp(15, 24),
                                  letterSpacing: 2,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: math.max(0, h - 94),
                        ),
                        child: Column(
                          key: const ValueKey('board-content-frame'),
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            SizedBox(height: crown - 22),
                            if (rows.isEmpty) empty,
                            for (final (index, row) in rows.indexed)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 9),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    for (final (j, sub) in row.indexed) ...[
                                      if (j > 0) SizedBox(width: gap),
                                      SizedBox(
                                        width: math.min(
                                          (w * .952 - (row.length - 1) * gap) /
                                              row.length,
                                          math.max(
                                                font *
                                                    (row.length == 3
                                                        ? 16.0
                                                        : 18.7),
                                                treeWidth *
                                                    (row.length == 1
                                                        ? .31
                                                        : row.length == 2
                                                        ? .285
                                                        : .26),
                                              ) *
                                              (index > 0 &&
                                                      row.length ==
                                                          rows[index - 1].length
                                                  ? 1.09
                                                  : 1),
                                        ),
                                        child: _GiftTag(
                                          subject: sub,
                                          items: day[sub.id]!,
                                          font: font,
                                          hot: hot == sub.id,
                                          onTap: () => open(sub.id),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (suggestion != null && w >= 790)
              Positioned(
                right: 16,
                top: 12,
                child: ActionChip(
                  avatar: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text('建议顺序'),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (ctx) => Dialog(
                      child: SizedBox(
                        width: 380,
                        height: 350,
                        child: suggestion,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _GiftTag extends StatelessWidget {
  const _GiftTag({
    required this.subject,
    required this.items,
    required this.font,
    required this.onTap,
    required this.hot,
  });
  final SubjectConfig subject;
  final List<HomeworkItem> items;
  final double font;
  final VoidCallback onTap;
  final bool hot;

  @override
  Widget build(BuildContext context) {
    final pack = ZuoyetieTokens.of(context).pack;
    final radius = pack.subjectNumber(subject.id, 'radius', 15);
    final ink =
        pack.subjectColor(subject.id, 'accent') ??
        switch (subject.id) {
          'chinese' ||
          'physics' ||
          'history' => pack.color('tree', 'red') ?? const Color(0xffa22d37),
          'english' ||
          'chemistry' ||
          'geography' => pack.color('tree', 'blue') ?? const Color(0xff305378),
          _ => pack.color('tree', 'green') ?? const Color(0xff106054),
        };
    return RepaintBoundary(
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 25),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x6601101c),
                    offset: Offset(0, 6),
                    blurRadius: 9,
                  ),
                ],
              ),
              child: Material(
                color:
                    pack.subjectColor(subject.id, 'fill') ??
                    const Color(0xfffffaea),
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  side: BorderSide(
                    color: hot
                        ? pack.color('tree', 'highlight') ??
                              const Color(0xfff5ac32)
                        : pack.color('tree', 'border') ??
                              const Color(0xffffdc95),
                    width: hot ? 4 : 1.5,
                  ),
                  borderRadius: BorderRadius.circular(radius),
                ),
                child: InkWell(
                  onTap: onTap,
                  child: Container(
                    margin: const EdgeInsets.all(5),
                    padding: EdgeInsets.fromLTRB(
                      font * .57,
                      font * .35,
                      font * .57,
                      font * .52,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xffe5cca0)),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: font * 1.55,
                              height: font * 1.55,
                              decoration: BoxDecoration(
                                color: ink,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                subject.icon,
                                size: font * 1.04,
                                color:
                                    pack.color('tree', 'icon') ??
                                    const Color(0xfffff4d9),
                              ),
                            ),
                            const SizedBox(width: 9),
                            Flexible(
                              child: Text(
                                subject.name,
                                style: TextStyle(
                                  color: ink,
                                  fontSize: font * 1.19,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.4,
                                  height: 1.32,
                                ),
                              ),
                            ),
                          ],
                        ),
                        for (final (i, item) in items.indexed) ...[
                          if (i > 0)
                            const Divider(height: 13, color: Color(0xffe4d6bb))
                          else
                            const SizedBox(height: 5),
                          Text.rich(
                            TextSpan(
                              children: [
                                if (item.isFromAiLab)
                                  TextSpan(
                                    text: 'AI  ',
                                    style: TextStyle(
                                      color: ink,
                                      fontSize: font * .85,
                                    ),
                                  ),
                                TextSpan(
                                  text: [
                                    item.book,
                                    item.detail,
                                    item.lessonTitle,
                                  ].where((v) => v.isNotEmpty).join('  '),
                                ),
                                if (item.due.isNotEmpty)
                                  TextSpan(
                                    text: '   ${item.due}',
                                    style: TextStyle(
                                      color:
                                          pack.color('tree', 'due') ??
                                          const Color(0xffa32833),
                                      fontSize: font * .86,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                              ],
                            ),
                            style: TextStyle(
                              fontSize: font,
                              height: 1.38,
                              fontWeight: FontWeight.w600,
                              color:
                                  pack.subjectColor(subject.id, 'ink') ??
                                  const Color(0xff162e32),
                            ),
                          ),
                          if (item.note.isNotEmpty)
                            Text(
                              item.note,
                              style: TextStyle(
                                fontSize: font * .87,
                                color:
                                    pack.color('tree', 'note') ??
                                    const Color(0xff485446),
                                height: 1.4,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const IgnorePointer(
            child: CustomPaint(size: Size(60, 40), painter: _Bow()),
          ),
        ],
      ),
    );
  }
}

class _Bow extends CustomPainter {
  const _Bow();
  @override
  void paint(Canvas c, Size s) {
    c.translate(30, 25);
    final p = Paint()
      ..color = const Color(0xffffd680)
      ..strokeWidth = 1.8;
    c.drawLine(const Offset(0, -25), Offset.zero, p);
    c.drawCircle(const Offset(0, 4), 5, p..color = const Color(0xffb07b39));
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.scale(side, 1);
      c.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(12, 13)
          ..lineTo(13, 8)
          ..lineTo(19, 9)
          ..lineTo(5, -3)
          ..close(),
        p..color = const Color(0xffa02032),
      );
      c.drawPath(
        Path()
          ..moveTo(1, 0)
          ..quadraticBezierTo(22, -20, 21, -3)
          ..quadraticBezierTo(21, 6, 1, 0),
        p
          ..shader = const LinearGradient(
            colors: [Color(0xff8b1326), Color(0xffed5146), Color(0xffbf2034)],
          ).createShader(const Rect.fromLTWH(1, -8, 20, 10)),
      );
      p.shader = null;
      c.drawOval(
        const Rect.fromLTWH(5, -3, 14, 4),
        p..color = const Color(0xff8e192b),
      );
      c.restore();
    }
    c.drawCircle(Offset.zero, 4.5, p..color = const Color(0xffecb253));
    c.drawCircle(const Offset(-1, -1), 2, p..color = const Color(0xffffebaa));
  }

  @override
  bool shouldRepaint(_Bow old) => false;
}
