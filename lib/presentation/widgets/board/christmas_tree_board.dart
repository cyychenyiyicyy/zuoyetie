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
/// heavier subjects on the wider lower tiers.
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

/// Splits subjects cleanly into balanced Left and Right wings hugging the
/// comic Christmas tree silhouette (lighter subjects near the narrow upper
/// crown, heavier subjects toward the wide lower boughs) so the centerpiece
/// comic tree remains 100% unobstructed from topper star to gift boxes.
(List<ChristmasTreeNode>, List<ChristmasTreeNode>) splitChristmasTreeWings(
  List<ChristmasTreeNode> nodes,
) {
  if (nodes.isEmpty) {
    return (const <ChristmasTreeNode>[], const <ChristmasTreeNode>[]);
  }
  final sorted = List<ChristmasTreeNode>.from(nodes)
    ..sort((a, b) => a.contentWeight.compareTo(b.contentWeight));

  final left = <ChristmasTreeNode>[];
  final right = <ChristmasTreeNode>[];
  var leftWeight = 0.0;
  var rightWeight = 0.0;

  // Greedily assign from lightest (top) to heaviest (bottom) so both wings
  // keep balanced vertical height and mirror the tree's triangular contour.
  for (final node in sorted) {
    if (leftWeight <= rightWeight) {
      left.add(node);
      leftWeight += node.contentWeight;
    } else {
      right.add(node);
      rightWeight += node.contentWeight;
    }
  }
  return (left, right);
}

/// Comic-illustration Christmas Tree Homework Board:
/// - Full-bleed Studio-Ghibli/comic-style Christmas tree & winter night artwork
///   centered cleanly from glowing topper star down to wrapped gifts.
/// - Homework items hang as crisp, ultra-readable warm-ivory comic wish-tag
///   cards hugging the left and right contours of the Christmas tree with
///   golden ribbon ties connecting each card to the pine branches.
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
    final totalCount = db.totalCountForDate(activeDate);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final screenScale = ZuoyetieTokens.screenScaleForWidth(width);
        final fontPx = (15.5 * screenScale * previewScale).clamp(13.0, 32.0);
        final wideWingLayout = width >= 940;
        final (leftWing, rightWing) = splitChristmasTreeWings(nodes);
        final centerGap = (width * 0.25).clamp(250.0, 410.0);

        return Stack(
          key: const ValueKey('christmas-tree-board'),
          fit: StackFit.expand,
          children: <Widget>[
            // Layer 1: Crisp comic-style Christmas tree winter night illustration
            RepaintBoundary(
              child: Image.asset(
                'assets/themes/christmas_tree_bg.jpg',
                fit: BoxFit.cover,
                alignment: const Alignment(0, -0.08),
                errorBuilder: (_, _, _) => const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[Color(0xFF0A1D2B), Color(0xFF102A24)],
                    ),
                  ),
                ),
              ),
            ),

            // Subtle top/bottom vignette so title bar and dock stay crisp
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      const Color(0xFF07131D).withValues(alpha: 0.34),
                      Colors.transparent,
                      Colors.transparent,
                      const Color(0xFF06111A).withValues(alpha: 0.42),
                    ],
                    stops: const <double>[0.0, 0.14, 0.80, 1.0],
                  ),
                ),
              ),
            ),

            // Layer 2: Golden comic ribbon connectors linking wings to tree boughs
            if (wideWingLayout && nodes.isNotEmpty)
              IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _TreeWingConnectorPainter(
                      leftCount: leftWing.length,
                      rightCount: rightWing.length,
                      centerGap: centerGap,
                    ),
                    size: Size.infinite,
                  ),
                ),
              ),

            // Layer 3: Date Ribbon + Homework Wish-Tag Wings hugging the tree
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Compact top-left comic date & homework summary badge
                // (positioned off-center so the glowing star topper stays 100% uncovered!)
                Padding(
                  padding: const EdgeInsets.fromLTRB(26, 10, 26, 4),
                  child: Row(
                    children: <Widget>[
                      _ComicHeaderRibbon(
                        activeDate: activeDate,
                        subjectCount: nodes.length,
                        totalCount: totalCount,
                      ),
                      const Spacer(),
                    ],
                  ),
                ),

                Expanded(
                  child: nodes.isEmpty
                      ? Align(
                          alignment: const Alignment(0, 0.72),
                          child: Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppConstants.dockHeight + 26,
                            ),
                            child: _ChristmasEmptyNotice(
                              activeDate: activeDate,
                              hasYesterday:
                                  db.totalCountForDate(
                                    ZuoyetieDateUtils.shiftKey(activeDate, -1),
                                  ) >
                                  0,
                              onOpenRingPicker: onOpenRingPicker,
                              onCopyYesterday: onCopyYesterday,
                            ),
                          ),
                        )
                      : SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(
                            24,
                            6,
                            24,
                            AppConstants.dockHeight + 34,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1520),
                              child: wideWingLayout
                                  ? Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        // Left stepped wing hugging left pine slope
                                        Expanded(
                                          child: _TreeWingColumn(
                                            nodes: leftWing,
                                            isLeft: true,
                                            fontPx: fontPx,
                                            hotSubjectId: hotSubjectId,
                                            onOpenSubject: onOpenSubject,
                                          ),
                                        ),

                                        // Clear central corridor showcasing the full comic Christmas tree!
                                        SizedBox(width: centerGap),

                                        // Right stepped wing hugging right pine slope
                                        Expanded(
                                          child: _TreeWingColumn(
                                            nodes: rightWing,
                                            isLeft: false,
                                            fontPx: fontPx,
                                            hotSubjectId: hotSubjectId,
                                            onOpenSubject: onOpenSubject,
                                          ),
                                        ),
                                      ],
                                    )
                                  : Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: <Widget>[
                                        for (
                                          var i = 0;
                                          i < nodes.length;
                                          i++
                                        ) ...<Widget>[
                                          _ComicWishTagCard(
                                            node: nodes[i],
                                            fontPx: fontPx,
                                            isHot:
                                                hotSubjectId ==
                                                nodes[i].subject.id,
                                            accentRibbon: i.isEven
                                                ? const Color(0xFFD63B3B)
                                                : const Color(0xFF1F7A4C),
                                            onTap: () => onOpenSubject(
                                              nodes[i].subject.id,
                                            ),
                                          ),
                                          if (i < nodes.length - 1)
                                            const SizedBox(height: 14),
                                        ],
                                      ],
                                    ),
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _TreeWingColumn extends StatelessWidget {
  const _TreeWingColumn({
    required this.nodes,
    required this.isLeft,
    required this.fontPx,
    required this.hotSubjectId,
    required this.onOpenSubject,
  });

  final List<ChristmasTreeNode> nodes;
  final bool isLeft;
  final double fontPx;
  final String? hotSubjectId;
  final ValueChanged<String> onOpenSubject;

  @override
  Widget build(BuildContext context) {
    final count = nodes.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Offset top card slightly downward so the crescent moon & star breathe
        SizedBox(height: count <= 2 ? 42 : 12),
        for (var i = 0; i < count; i++) ...<Widget>[
          Builder(
            builder: (_) {
              // Stepped contour hugging the tree: upper cards indent closer to
              // the upper pine crown; lower cards expand outward with the boughs.
              final step = count <= 1 ? 0.0 : (1.0 - i / (count - 1));
              final outerIndent = (step * 54.0).clamp(0.0, 56.0);
              return Padding(
                padding: EdgeInsets.only(
                  left: isLeft ? outerIndent : 0,
                  right: isLeft ? 0 : outerIndent,
                ),
                child: _ComicWishTagCard(
                  node: nodes[i],
                  fontPx: fontPx,
                  isHot: hotSubjectId == nodes[i].subject.id,
                  accentRibbon: (i + (isLeft ? 0 : 1)).isEven
                      ? const Color(0xFFD63B3B)
                      : const Color(0xFF1E7B4E),
                  onTap: () => onOpenSubject(nodes[i].subject.id),
                ),
              );
            },
          ),
          if (i < count - 1) const SizedBox(height: 16),
        ],
      ],
    );
  }
}

class _ComicHeaderRibbon extends StatelessWidget {
  const _ComicHeaderRibbon({
    required this.activeDate,
    required this.subjectCount,
    required this.totalCount,
  });

  final String activeDate;
  final int subjectCount;
  final int totalCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xF5FFFDF5),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFF1B352A), width: 2.0),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x45000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 24,
            height: 24,
            decoration: const BoxDecoration(
              color: Color(0xFFD63B3B),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.park_rounded,
              size: 15,
              color: Color(0xFFFFF4D2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            totalCount > 0
                ? '${ZuoyetieDateUtils.formatDisplay(activeDate)}  ·  $subjectCount 科共 $totalCount 项作业'
                : '${ZuoyetieDateUtils.formatDisplay(activeDate)}  ·  圣诞作业树',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: Color(0xFF142820),
            ),
          ),
        ],
      ),
    );
  }
}

/// High-contrast warm-ivory comic wish-tag homework plaque.
/// Pairs crisp ink borders and dark-forest text on snow-cream paper so every
/// character pops effortlessly against the lush illustrated Christmas tree.
class _ComicWishTagCard extends StatelessWidget {
  const _ComicWishTagCard({
    required this.node,
    required this.fontPx,
    required this.isHot,
    required this.accentRibbon,
    required this.onTap,
  });

  final ChristmasTreeNode node;
  final double fontPx;
  final bool isHot;
  final Color accentRibbon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subject = node.subject;
    final subjectColor = subject.lightAccent;

    return RepaintBoundary(
      child: Material(
        color: const Color(0xF6FFFDF7),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: isHot ? const Color(0xFFE5A41F) : const Color(0xFF1A352A),
            width: isHot ? 3.0 : 2.2,
          ),
        ),
        elevation: 6,
        shadowColor: Colors.black.withValues(alpha: 0.38),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              // Crisp festive ribbon top bar
              Container(
                height: 6,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: <Color>[
                      accentRibbon,
                      const Color(0xFFF2B93B),
                      accentRibbon,
                    ],
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  fontPx * 0.92,
                  fontPx * 0.68,
                  fontPx * 0.92,
                  fontPx * 0.82,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    // Subject header
                    Row(
                      children: <Widget>[
                        Container(
                          width: fontPx * 1.85,
                          height: fontPx * 1.85,
                          decoration: BoxDecoration(
                            color: subjectColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: subjectColor.withValues(alpha: 0.45),
                              width: 1.4,
                            ),
                          ),
                          child: Icon(
                            subject.icon,
                            size: fontPx * 1.1,
                            color: subjectColor,
                          ),
                        ),
                        SizedBox(width: fontPx * 0.55),
                        Expanded(
                          child: Text(
                            subject.name,
                            style: TextStyle(
                              fontSize: fontPx * 1.22,
                              fontWeight: FontWeight.w900,
                              color: const Color(0xFF11231C),
                              height: 1.18,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: fontPx * 0.52,
                            vertical: fontPx * 0.16,
                          ),
                          decoration: BoxDecoration(
                            color: accentRibbon,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${node.items.length} 项',
                            style: TextStyle(
                              fontSize: fontPx * 0.74,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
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
                      height: 1.2,
                      color: const Color(0xFF1A352A).withValues(alpha: 0.12),
                    ),
                    SizedBox(height: fontPx * 0.5),

                    // High-contrast ink-on-cream homework lines
                    for (var i = 0; i < node.items.length; i++) ...<Widget>[
                      _ComicHomeworkRow(
                        index: i + 1,
                        item: node.items[i],
                        fontPx: fontPx,
                        badgeColor: accentRibbon,
                      ),
                      if (i < node.items.length - 1)
                        SizedBox(height: fontPx * 0.48),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ComicHomeworkRow extends StatelessWidget {
  const _ComicHomeworkRow({
    required this.index,
    required this.item,
    required this.fontPx,
    required this.badgeColor,
  });

  final int index;
  final HomeworkItem item;
  final double fontPx;
  final Color badgeColor;

  @override
  Widget build(BuildContext context) {
    final urgency = DetailParser.classifyDue(item.due);
    final dueColor = ZuoyetieTokens.light.dueColor(urgency);
    final hasDue = item.due.trim().isNotEmpty;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: fontPx * 1.28,
          height: fontPx * 1.28,
          margin: EdgeInsets.only(top: fontPx * 0.14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: badgeColor.withValues(alpha: 0.14),
            shape: BoxShape.circle,
            border: Border.all(
              color: badgeColor.withValues(alpha: 0.55),
              width: 1.3,
            ),
          ),
          child: Text(
            '$index',
            style: TextStyle(
              fontSize: fontPx * 0.72,
              fontWeight: FontWeight.w900,
              color: badgeColor,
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
                          fontSize: fontPx * 1.0,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFF0E3D2A),
                        ),
                      ),
                    TextSpan(
                      text: item.detail.trim(),
                      style: TextStyle(
                        fontSize: fontPx * 1.0,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF141E19),
                      ),
                    ),
                  ],
                ),
                strutStyle: ZuoyetieTokens.cjkStrut,
              ),
              if (item.lessonTitle.trim().isNotEmpty ||
                  item.note.trim().isNotEmpty ||
                  hasDue) ...<Widget>[
                SizedBox(height: fontPx * 0.22),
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
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF3E5248),
                        ),
                      ),
                    if (hasDue)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: fontPx * 0.46,
                          vertical: fontPx * 0.09,
                        ),
                        decoration: BoxDecoration(
                          color: dueColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: dueColor.withValues(alpha: 0.65),
                          ),
                        ),
                        child: Text(
                          item.due.trim(),
                          style: TextStyle(
                            fontSize: fontPx * 0.72,
                            fontWeight: FontWeight.w800,
                            color: dueColor == Colors.transparent
                                ? const Color(0xFF2B3D34)
                                : dueColor,
                          ),
                        ),
                      ),
                    if (item.note.trim().isNotEmpty)
                      Text(
                        item.note.trim(),
                        style: TextStyle(
                          fontSize: fontPx * 0.76,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF4B5E54),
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
      constraints: const BoxConstraints(maxWidth: 460),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
      decoration: BoxDecoration(
        color: const Color(0xF2FFFDF7),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFF1A352A), width: 2.2),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            activeDate == ZuoyetieDateUtils.todayKey()
                ? '今天还没有布置作业'
                : '这一天还没有布置作业',
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w900,
              color: Color(0xFF13261E),
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            '添加作业后，心愿挂牌将沿着圣诞树两侧挂起',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF4A6055),
            ),
          ),
          const SizedBox(height: 14),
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

/// Draws warm golden hanging ribbons visually connecting the Left and Right
/// homework wings onto the comic Christmas tree's branches.
class _TreeWingConnectorPainter extends CustomPainter {
  const _TreeWingConnectorPainter({
    required this.leftCount,
    required this.rightCount,
    required this.centerGap,
  });

  final int leftCount;
  final int rightCount;
  final double centerGap;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final leftEdge = cx - centerGap * 0.52;
    final rightEdge = cx + centerGap * 0.52;
    final ribbonPaint = Paint()
      ..color = const Color(0xFFF5C451).withValues(alpha: 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    final dotPaint = Paint()..color = const Color(0xFFFFE9A3);

    void drawForWing(int count, {required bool isLeft}) {
      if (count <= 0) return;
      for (var i = 0; i < count; i++) {
        final t = (i + 0.5) / math.max(count, 2);
        final y = size.height * (0.20 + t * 0.54);
        final cardAnchorX = isLeft ? leftEdge : rightEdge;
        final treeReach = centerGap * (0.14 + t * 0.24);
        final branchAnchorX = isLeft ? (cx - treeReach) : (cx + treeReach);
        final midX = (cardAnchorX + branchAnchorX) * 0.5;
        final path = Path()
          ..moveTo(cardAnchorX, y)
          ..quadraticBezierTo(midX, y + 18, branchAnchorX, y - 6);
        canvas.drawPath(path, ribbonPaint);
        canvas.drawCircle(Offset(branchAnchorX, y - 6), 4.0, dotPaint);
      }
    }

    drawForWing(leftCount, isLeft: true);
    drawForWing(rightCount, isLeft: false);
  }

  @override
  bool shouldRepaint(covariant _TreeWingConnectorPainter oldDelegate) =>
      oldDelegate.leftCount != leftCount ||
      oldDelegate.rightCount != rightCount ||
      oldDelegate.centerGap != centerGap;
}
