import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/detail_parser.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/homework_item.dart';

class ChristmasTreeNode {
  const ChristmasTreeNode({required this.subject, required this.items});

  final SubjectConfig subject;
  final List<HomeworkItem> items;

  double get contentWeight {
    var score = 1.0 + items.length * 1.4;
    for (final it in items) {
      score += (it.book.length + it.detail.length + it.note.length) / 26.0;
    }
    return score;
  }
}

/// Arranges subjects into a balanced Christmas tree pyramid (narrow crown at
/// top, wider branches below) while keeping lighter subjects near the top and
/// heavier subjects on the wider lower tiers so classroom readability stays high.
List<List<ChristmasTreeNode>> buildChristmasTreeTiers(
  List<ChristmasTreeNode> nodes, {
  required double viewportWidth,
}) {
  if (nodes.isEmpty) return const <List<ChristmasTreeNode>>[];

  final sorted = List<ChristmasTreeNode>.from(nodes)
    ..sort((a, b) => a.contentWeight.compareTo(b.contentWeight));

  final maxPerRow = viewportWidth >= 1400
      ? 4
      : (viewportWidth >= 960 ? 3 : 2);
  final n = sorted.length;

  final List<int> counts;
  if (n == 1) {
    counts = <int>[1];
  } else if (n == 2) {
    counts = <int>[1, 1];
  } else if (n == 3) {
    counts = <int>[1, 2];
  } else if (n == 4) {
    counts = maxPerRow >= 3 ? <int>[1, 3] : <int>[1, 2, 1];
  } else if (n == 5) {
    counts = <int>[1, 2, 2];
  } else if (n == 6) {
    counts = <int>[1, 2, 3];
  } else if (n == 7) {
    counts = maxPerRow >= 4 ? <int>[1, 2, 4] : <int>[1, 2, 3, 1];
  } else if (n == 8) {
    counts = maxPerRow >= 3 ? <int>[1, 2, 2, 3] : <int>[1, 2, 2, 2, 1];
  } else if (n == 9) {
    counts = maxPerRow >= 3 ? <int>[1, 2, 3, 3] : <int>[1, 2, 2, 2, 2];
  } else {
    counts = <int>[];
    var remaining = n;
    var cap = 1;
    while (remaining > 0) {
      final take = math.min(cap, remaining);
      counts.add(take);
      remaining -= take;
      if (cap < maxPerRow) cap++;
    }
  }

  final tiers = <List<ChristmasTreeNode>>[];
  var cursor = 0;
  for (final count in counts) {
    final end = math.min(cursor + count, sorted.length);
    if (cursor < end) {
      tiers.add(sorted.sublist(cursor, end));
    }
    cursor = end;
  }
  return tiers;
}

/// Festive Christmas-tree homework board:
/// - Starry winter night sky + layered bokeh snow backdrop
/// - Evergreen Christmas tree skeleton with glowing topper star, golden fairy
///   light garlands, ornaments, trunk, and gift boxes
/// - All subjects arranged into a pyramid tree silhouette using high-contrast
///   ornament homework plaques so classroom legibility always comes first.
class ChristmasTreeBoard extends StatelessWidget {
  const ChristmasTreeBoard({
    super.key,
    required this.db,
    required this.activeDate,
    required this.previewScale,
    required this.onOpenSubject,
    required this.onOpenRingPicker,
    required this.onCopyYesterday,
    this.hotSubjectId,
  });

  final HomeworkDb db;
  final String activeDate;
  final double previewScale;
  final ValueChanged<String> onOpenSubject;
  final VoidCallback onOpenRingPicker;
  final VoidCallback onCopyYesterday;
  final String? hotSubjectId;

  @override
  Widget build(BuildContext context) {
    final dayMap = db.dayMap(activeDate);
    final nodes = <ChristmasTreeNode>[
      for (final s in db.allSubjects)
        if ((dayMap[s.id]?.isNotEmpty ?? false))
          ChristmasTreeNode(subject: s, items: dayMap[s.id]!),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final screenScale = ZuoyetieTokens.screenScaleForWidth(width);
        final fontPx = (15.5 * screenScale * previewScale).clamp(13.0, 34.0);
        final tiers = buildChristmasTreeTiers(nodes, viewportWidth: width);
        final totalCount = db.totalCountForDate(activeDate);

        return Stack(
          key: const ValueKey('christmas-tree-board'),
          fit: StackFit.expand,
          children: <Widget>[
            // Layer 1: Starry Christmas night sky + snow hill + crisp snow bokeh
            const RepaintBoundary(
              child: CustomPaint(
                painter: _ChristmasBackdropPainter(),
                size: Size.infinite,
              ),
            ),

            // Layer 2: Centered evergreen Christmas tree skeleton & garlands
            const RepaintBoundary(
              child: CustomPaint(
                painter: _ChristmasTreeSkeletonPainter(),
                size: Size.infinite,
              ),
            ),

            // Layer 3: Scrollable pyramid tree of high-contrast homework plaques
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                24,
                16,
                24,
                AppConstants.dockHeight + 36,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      // Glowing Topper Star & Date Crown
                      _TreeTopperBadge(
                        activeDate: activeDate,
                        subjectCount: nodes.length,
                        totalCount: totalCount,
                      ),
                      const SizedBox(height: 18),

                      if (nodes.isEmpty)
                        _ChristmasEmptyNotice(
                          activeDate: activeDate,
                          hasYesterday:
                              db.totalCountForDate(
                                ZuoyetieDateUtils.shiftKey(activeDate, -1),
                              ) >
                              0,
                          onOpenRingPicker: onOpenRingPicker,
                          onCopyYesterday: onCopyYesterday,
                        )
                      else ...<Widget>[
                        for (
                          var tierIdx = 0;
                          tierIdx < tiers.length;
                          tierIdx++
                        ) ...<Widget>[
                          _buildTierRow(
                            context: context,
                            tier: tiers[tierIdx],
                            tierIndex: tierIdx,
                            totalTiers: tiers.length,
                            maxWidth: math.min(width - 48, 1440),
                            fontPx: fontPx,
                          ),
                          if (tierIdx < tiers.length - 1)
                            const SizedBox(height: 16),
                        ],
                      ],

                      const SizedBox(height: 22),
                      // Grounded tree trunk + gift accent footer
                      const _ChristmasTrunkFooter(),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTierRow({
    required BuildContext context,
    required List<ChristmasTreeNode> tier,
    required int tierIndex,
    required int totalTiers,
    required double maxWidth,
    required double fontPx,
  }) {
    // Progressive pyramid width factor: narrow at crown, wider toward base.
    final progress = totalTiers <= 1 ? 0.65 : tierIndex / (totalTiers - 1);
    final baseFraction = tier.length == 1
        ? (0.44 + progress * 0.16)
        : (0.62 + progress * 0.36);
    final tierWidth = (maxWidth * baseFraction.clamp(0.42, 0.98)).clamp(
      320.0,
      maxWidth,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: tierWidth),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          for (var i = 0; i < tier.length; i++) ...<Widget>[
            Expanded(
              child: _ChristmasOrnamentPlaque(
                node: tier[i],
                fontPx: fontPx,
                isHot: hotSubjectId == tier[i].subject.id,
                ribbonColor: (tierIndex + i).isEven
                    ? const Color(0xFFD9383A)
                    : const Color(0xFFF5C451),
                onTap: () => onOpenSubject(tier[i].subject.id),
              ),
            ),
            if (i < tier.length - 1) const SizedBox(width: 16),
          ],
        ],
      ),
    );
  }
}

class _TreeTopperBadge extends StatelessWidget {
  const _TreeTopperBadge({
    required this.activeDate,
    required this.subjectCount,
    required this.totalCount,
  });

  final String activeDate;
  final int subjectCount;
  final int totalCount;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(
              colors: <Color>[
                Color(0xFFFFF0A8),
                Color(0xFFF5C451),
                Color(0x00F5C451),
              ],
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: const Color(0xFFF5C451).withValues(alpha: 0.48),
                blurRadius: 24,
                spreadRadius: 4,
              ),
            ],
          ),
          child: const Icon(
            Icons.star_rounded,
            size: 36,
            color: Color(0xFFFFF7D1),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xE8132B22),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: const Color(0xFFF5C451).withValues(alpha: 0.65),
              width: 1.2,
            ),
          ),
          child: Text(
            totalCount > 0
                ? '${ZuoyetieDateUtils.formatDisplay(activeDate)}  ·  $subjectCount 科共 $totalCount 项作业'
                : '${ZuoyetieDateUtils.formatDisplay(activeDate)}  ·  圣诞作业树',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFFFFF2C6),
              letterSpacing: 0.3,
            ),
          ),
        ),
      ],
    );
  }
}

/// High-contrast ornament homework plaque hanging from the Christmas tree.
class _ChristmasOrnamentPlaque extends StatelessWidget {
  const _ChristmasOrnamentPlaque({
    required this.node,
    required this.fontPx,
    required this.isHot,
    required this.ribbonColor,
    required this.onTap,
  });

  final ChristmasTreeNode node;
  final double fontPx;
  final bool isHot;
  final Color ribbonColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final subject = node.subject;
    final borderColor = isHot
        ? const Color(0xFFFFDF7A)
        : const Color(0xFFF5C451).withValues(alpha: 0.55);

    return RepaintBoundary(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // Golden ornament hanging ring + cap
          Container(
            width: 14,
            height: 9,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(8),
              ),
              border: Border.all(color: const Color(0xFFF5C451), width: 1.8),
            ),
          ),
          Container(
            width: 26,
            height: 6,
            decoration: BoxDecoration(
              color: ribbonColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(4),
              ),
            ),
          ),
          // High-legibility deep pine glass plaque
          Material(
            color: const Color(0xEF0E221B),
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(
                  fontPx * 0.9,
                  fontPx * 0.72,
                  fontPx * 0.9,
                  fontPx * 0.8,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: borderColor,
                    width: isHot ? 2.2 : 1.35,
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.42),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                    if (isHot)
                      BoxShadow(
                        color: const Color(0xFFF5C451).withValues(alpha: 0.32),
                        blurRadius: 18,
                      ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    // Header row: subject icon + crisp white title + count pill
                    Row(
                      children: <Widget>[
                        Container(
                          width: fontPx * 1.75,
                          height: fontPx * 1.75,
                          decoration: BoxDecoration(
                            color: subject
                                .accentForTheme(t.themeId)
                                .withValues(alpha: 0.24),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: subject
                                  .accentForTheme(t.themeId)
                                  .withValues(alpha: 0.55),
                            ),
                          ),
                          child: Icon(
                            subject.icon,
                            size: fontPx * 1.05,
                            color: const Color(0xFFFFFAF0),
                          ),
                        ),
                        SizedBox(width: fontPx * 0.55),
                        Expanded(
                          child: Text(
                            subject.name,
                            style: TextStyle(
                              fontSize: fontPx * 1.18,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFFFFFFFF),
                              height: 1.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: fontPx * 0.5,
                            vertical: fontPx * 0.16,
                          ),
                          decoration: BoxDecoration(
                            color: ribbonColor.withValues(alpha: 0.24),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: ribbonColor.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Text(
                            '${node.items.length}',
                            style: TextStyle(
                              fontSize: fontPx * 0.78,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFFFFF4D6),
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: fontPx * 0.48),
                    Container(
                      height: 1,
                      color: const Color(0xFFF5C451).withValues(alpha: 0.22),
                    ),
                    SizedBox(height: fontPx * 0.5),

                    // Clear, high-contrast homework rows
                    for (var i = 0; i < node.items.length; i++) ...<Widget>[
                      _ChristmasHomeworkLine(
                        index: i + 1,
                        item: node.items[i],
                        fontPx: fontPx,
                        tokens: t,
                      ),
                      if (i < node.items.length - 1)
                        SizedBox(height: fontPx * 0.45),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChristmasHomeworkLine extends StatelessWidget {
  const _ChristmasHomeworkLine({
    required this.index,
    required this.item,
    required this.fontPx,
    required this.tokens,
  });

  final int index;
  final HomeworkItem item;
  final double fontPx;
  final ZuoyetieTokens tokens;

  @override
  Widget build(BuildContext context) {
    final urgency = DetailParser.classifyDue(item.due);
    final dueColor = tokens.dueColor(urgency);
    final hasDue = item.due.trim().isNotEmpty;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: fontPx * 1.25,
          height: fontPx * 1.25,
          margin: EdgeInsets.only(top: fontPx * 0.14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFF5C451).withValues(alpha: 0.22),
            shape: BoxShape.circle,
            border: Border.all(
              color: const Color(0xFFF5C451).withValues(alpha: 0.55),
            ),
          ),
          child: Text(
            '$index',
            style: TextStyle(
              fontSize: fontPx * 0.72,
              fontWeight: FontWeight.w800,
              color: const Color(0xFFFFEAB0),
            ),
          ),
        ),
        SizedBox(width: fontPx * 0.48),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text.rich(
                TextSpan(
                  children: <InlineSpan>[
                    if (item.book.trim().isNotEmpty)
                      TextSpan(
                        text: '${item.book.trim()} ',
                        style: TextStyle(
                          fontSize: fontPx * 0.98,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFFFFE49E),
                        ),
                      ),
                    TextSpan(
                      text: item.detail.trim(),
                      style: TextStyle(
                        fontSize: fontPx * 0.98,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFFFFFFF),
                      ),
                    ),
                  ],
                ),
                strutStyle: ZuoyetieTokens.cjkStrut,
              ),
              if (item.lessonTitle.trim().isNotEmpty ||
                  item.note.trim().isNotEmpty ||
                  hasDue) ...<Widget>[
                SizedBox(height: fontPx * 0.2),
                Wrap(
                  spacing: fontPx * 0.4,
                  runSpacing: fontPx * 0.2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    if (item.lessonTitle.trim().isNotEmpty)
                      Text(
                        item.lessonTitle.trim(),
                        style: TextStyle(
                          fontSize: fontPx * 0.78,
                          color: const Color(0xFFC8DED2),
                        ),
                      ),
                    if (hasDue)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: fontPx * 0.42,
                          vertical: fontPx * 0.08,
                        ),
                        decoration: BoxDecoration(
                          color: dueColor.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: dueColor.withValues(alpha: 0.65),
                          ),
                        ),
                        child: Text(
                          item.due.trim(),
                          style: TextStyle(
                            fontSize: fontPx * 0.72,
                            fontWeight: FontWeight.w700,
                            color: dueColor == Colors.transparent
                                ? const Color(0xFFEAF3EE)
                                : dueColor,
                          ),
                        ),
                      ),
                    if (item.note.trim().isNotEmpty)
                      Text(
                        item.note.trim(),
                        style: TextStyle(
                          fontSize: fontPx * 0.76,
                          color: const Color(0xFFB5CEC0),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ChristmasEmptyNotice extends StatelessWidget {
  const _ChristmasEmptyNotice({
    required this.activeDate,
    required this.hasYesterday,
    required this.onOpenRingPicker,
    required this.onCopyYesterday,
  });

  final String activeDate;
  final bool hasYesterday;
  final VoidCallback onOpenRingPicker;
  final VoidCallback onCopyYesterday;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 480),
      margin: const EdgeInsets.symmetric(vertical: 28),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xEC0F221B),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFFF5C451).withValues(alpha: 0.55),
          width: 1.4,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.park_rounded, size: 42, color: Color(0xFFF5C451)),
          const SizedBox(height: 10),
          Text(
            activeDate == ZuoyetieDateUtils.todayKey()
                ? '今天还没有布置作业'
                : '这一天还没有布置作业',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '添加各科作业后，它们将自动挂满这棵圣诞树',
            style: TextStyle(fontSize: 13.5, color: Color(0xFFC4D8CD)),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: <Widget>[
              FilledButton.icon(
                onPressed: onOpenRingPicker,
                icon: const Icon(Icons.add_rounded),
                label: const Text('点亮第一科作业'),
              ),
              if (hasYesterday)
                OutlinedButton.icon(
                  onPressed: onCopyYesterday,
                  icon: const Icon(Icons.content_copy_rounded),
                  label: const Text('沿用昨天作业'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChristmasTrunkFooter extends StatelessWidget {
  const _ChristmasTrunkFooter();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        const _GiftBoxChip(
          color: Color(0xFFC7333A),
          ribbon: Color(0xFFF5C451),
          width: 44,
          height: 36,
        ),
        const SizedBox(width: 12),
        Container(
          width: 72,
          height: 46,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[Color(0xFF6B4226), Color(0xFF472916)],
            ),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: const Color(0xFFF5C451).withValues(alpha: 0.35),
            ),
          ),
        ),
        const SizedBox(width: 12),
        const _GiftBoxChip(
          color: Color(0xFF1F6A4A),
          ribbon: Color(0xFFE95656),
          width: 52,
          height: 40,
        ),
      ],
    );
  }
}

class _GiftBoxChip extends StatelessWidget {
  const _GiftBoxChip({
    required this.color,
    required this.ribbon,
    required this.width,
    required this.height,
  });

  final Color color;
  final Color ribbon;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Container(width: 6, height: height, color: ribbon),
          Container(width: width, height: 6, color: ribbon),
        ],
      ),
    );
  }
}

/// Paints the deep winter night sky, subtle aurora glow, snow horizon, and
/// crisp layered snowfall bokeh.
class _ChristmasBackdropPainter extends CustomPainter {
  const _ChristmasBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final skyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(0xFF061114),
          Color(0xFF0A1D1B),
          Color(0xFF102A22),
          Color(0xFF0D201A),
        ],
        stops: <double>[0.0, 0.35, 0.78, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, skyPaint);

    // Warm golden crown glow behind the tree star
    final crownGlow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, -0.78),
        radius: 0.62,
        colors: <Color>[
          const Color(0xFFF5C451).withValues(alpha: 0.18),
          const Color(0xFF1D5C46).withValues(alpha: 0.12),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, crownGlow);

    // Soft snow hill at the bottom
    final hillPath = Path()
      ..moveTo(0, size.height * 0.88)
      ..quadraticBezierTo(
        size.width * 0.28,
        size.height * 0.82,
        size.width * 0.52,
        size.height * 0.87,
      )
      ..quadraticBezierTo(
        size.width * 0.80,
        size.height * 0.92,
        size.width,
        size.height * 0.84,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      hillPath,
      Paint()..color = const Color(0xFFDFF2EC).withValues(alpha: 0.08),
    );

    // Deterministic subtle snow & stars (zero CPU spin, never obscures text)
    final snowPaint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < 64; i++) {
      final fx = ((i * 73 + 19) % 1000) / 1000.0;
      final fy = ((i * 137 + 41) % 920) / 1000.0;
      final radius = (i % 5 == 0) ? 2.6 : ((i % 3 == 0) ? 1.8 : 1.1);
      final alpha = (i % 4 == 0) ? 0.36 : 0.18;
      snowPaint.color = (i % 9 == 0)
          ? const Color(0xFFFFEAB0).withValues(alpha: alpha)
          : Colors.white.withValues(alpha: alpha);
      canvas.drawCircle(
        Offset(fx * size.width, fy * size.height),
        radius,
        snowPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Paints the layered evergreen Christmas tree silhouette, warm golden fairy
/// light garlands, and subtle ornament dots behind the homework plaques.
class _ChristmasTreeSkeletonPainter extends CustomPainter {
  const _ChristmasTreeSkeletonPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    const treeTop = 44.0;
    final treeBottom = size.height - AppConstants.dockHeight - 44.0;
    if (treeBottom <= treeTop + 120) return;

    final treeHeight = treeBottom - treeTop;
    final maxHalfWidth = math.min(size.width * 0.45, 620.0);

    // 4 layered evergreen foliage tiers forming a clear Christmas tree skeleton
    const tierCount = 4;
    for (var i = 0; i < tierCount; i++) {
      final t0 = i / tierCount;
      final t1 = (i + 1) / tierCount;
      final topY = treeTop + treeHeight * (t0 * 0.82);
      final botY = treeTop + treeHeight * (t1 * 0.96 + 0.04);
      final topHalf = maxHalfWidth * (t0 * 0.46);
      final botHalf = maxHalfWidth * (0.30 + t1 * 0.70);

      final path = Path()
        ..moveTo(cx - topHalf, topY)
        ..lineTo(cx + topHalf, topY)
        ..lineTo(cx + botHalf, botY)
        ..quadraticBezierTo(cx, botY + 26, cx - botHalf, botY)
        ..close();

      final foliagePaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            const Color(0xFF1B573F).withValues(alpha: 0.46 - i * 0.04),
            const Color(0xFF103828).withValues(alpha: 0.58 - i * 0.04),
          ],
        ).createShader(Rect.fromLTRB(cx - botHalf, topY, cx + botHalf, botY));
      canvas.drawPath(path, foliagePaint);

      // Subtle snow-frosted pine edge outline
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = const Color(0xFF7FD1AE).withValues(alpha: 0.22),
      );

      // Draped golden fairy-light garland across each tier
      final garlandY = topY + (botY - topY) * 0.68;
      final garlandHalf = topHalf + (botHalf - topHalf) * 0.72;
      final garlandPath = Path()
        ..moveTo(cx - garlandHalf, garlandY - 8)
        ..quadraticBezierTo(cx, garlandY + 28, cx + garlandHalf, garlandY - 8);
      canvas.drawPath(
        garlandPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFFF5C451).withValues(alpha: 0.42),
      );

      // Glowing fairy light bulbs along the garland curve
      const bulbs = 7;
      for (var b = 1; b < bulbs; b++) {
        final u = b / bulbs;
        final x = (cx - garlandHalf) + (garlandHalf * 2) * u;
        final sag = 4 * u * (1 - u);
        final y = (garlandY - 8) + 36 * sag;
        final bulbColor = (b + i) % 3 == 0
            ? const Color(0xFFFF6B6B)
            : ((b + i) % 3 == 1
                  ? const Color(0xFFF5C451)
                  : const Color(0xFF7EE8FA));
        canvas.drawCircle(
          Offset(x, y),
          7.5,
          Paint()..color = bulbColor.withValues(alpha: 0.16),
        );
        canvas.drawCircle(
          Offset(x, y),
          2.6,
          Paint()..color = bulbColor.withValues(alpha: 0.85),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
