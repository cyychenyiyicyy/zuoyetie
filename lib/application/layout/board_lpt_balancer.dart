import 'dart:math' as math;

import '../../core/constants/app_constants.dart';
import '../../domain/entities/homework_item.dart';

class BoardCardMetric {
  const BoardCardMetric({
    required this.subjectId,
    required this.items,
    required this.estimatedWeight,
  });

  final String subjectId;
  final List<HomeworkItem> items;
  final double estimatedWeight;

  /// Integer flex weight mirroring original ClassTool's `flexGrow = round(hF[i])`
  /// so taller cards receive proportionally more vertical height in each column.
  int get flexWeight => math.max(10, (estimatedWeight * 10).round());
}

class BoardExtraCardSpec {
  const BoardExtraCardSpec({
    required this.weight,
    this.placement = 'lightest',
  });

  final double weight;
  final String placement;
}

class BalancedBoardLayout {
  const BalancedBoardLayout({
    required this.columns,
    required this.autoFitScale,
    this.sparseBoost = 1.0,
    this.maxContentWidth = double.infinity,
    this.isSparse = false,
    this.aiOrderColumn,
    this.extraCardColumns = const <int>[],
  });

  final List<List<BoardCardMetric>> columns;
  final double autoFitScale;

  /// Gentle font boost (> 1.0) applied when only 1-2 cards exist and generous
  /// vertical height is available, so full-height cards feel crisp and legible.
  final double sparseBoost;

  /// Responsive max inner width so single-card boards stay well-proportioned
  /// while multi-column boards fill the display cleanly edge-to-edge.
  final double maxContentWidth;

  /// Whether the board has <= 2 visual cards.
  final bool isSparse;

  /// Column index assigned to the AI completion order card when included.
  final int? aiOrderColumn;

  /// Column index assigned to each entry in `extraCards` in matching order.
  final List<int> extraCardColumns;
}

/// Pure-Dart LPT (Longest Processing Time first) 3-column balancer and analytical
/// auto-fit font shrink solver, directly migrated from ClassTool's `balanceColumns`
/// + `autoFit` full-height equal-column layout.
class BoardLptBalancer {
  const BoardLptBalancer._();

  /// Estimates the relative visual height weight of a subject card (in base units).
  static double estimateCardWeight(List<HomeworkItem> items) {
    // Card header ~ 2.4 units; each item row ~ 2.0 units + extra for note/detail/due
    var weight = 2.4;
    for (final item in items) {
      weight += 2.0;
      if (item.detail.length > 20 || item.lessonTitle.isNotEmpty) {
        weight += 0.65;
      }
      if (item.note.isNotEmpty) {
        weight += 0.85 + (item.note.length / 36.0).clamp(0.0, 1.5);
      }
      if (item.due.isNotEmpty) {
        weight += 0.3;
      }
      if (item.isFromAiLab) {
        weight += 0.45;
      }
    }
    return weight;
  }

  /// Balances active subject cards into 1..3 equal-height columns using LPT greedy
  /// bin packing, solves the bounded auto-fit shrink factor `k` in `[0.75, 1.0]`,
  /// and computes responsive max width & gentle boost for 1-2 card boards.
  static BalancedBoardLayout balance({
    required Map<String, List<HomeworkItem>> dayMap,
    required List<String> subjectOrder,
    required double viewportWidth,
    required double availableHeight,
    required double baseFontPx,
    bool includeAiOrderCard = false,
    List<BoardExtraCardSpec> extraCards = const <BoardExtraCardSpec>[],
  }) {
    final metrics = <BoardCardMetric>[];
    var totalItems = 0;
    for (final sid in subjectOrder) {
      final list = dayMap[sid];
      if (list == null || list.isEmpty) continue;
      totalItems += list.length;
      metrics.add(BoardCardMetric(
        subjectId: sid,
        items: list,
        estimatedWeight: estimateCardWeight(list),
      ));
    }

    if (metrics.isEmpty) {
      return const BalancedBoardLayout(
        columns: <List<BoardCardMetric>>[],
        autoFitScale: 1.0,
      );
    }

    // Sort tallest/heaviest first (LPT rule)
    metrics.sort((a, b) {
      final cmp = b.estimatedWeight.compareTo(a.estimatedWeight);
      if (cmp != 0) return cmp;
      return b.items.length.compareTo(a.items.length);
    });

    // Guard minimum card width (~340px) so columns never become cramped.
    final maxCols = viewportWidth < 740 ? 1 : (viewportWidth < 1100 ? 2 : 3);
    final totalCards =
        metrics.length + (includeAiOrderCard ? 1 : 0) + extraCards.length;
    final colCount = math.min(maxCols, totalCards);

    final columns = List<List<BoardCardMetric>>.generate(
      colCount,
      (_) => <BoardCardMetric>[],
    );
    final colLoads = List<double>.filled(colCount, 0.0);

    int lightestColumn() {
      var minIdx = 0;
      for (var i = 1; i < colCount; i++) {
        if (colLoads[i] < colLoads[minIdx]) minIdx = i;
      }
      return minIdx;
    }

    for (final m in metrics) {
      final minIdx = lightestColumn();
      columns[minIdx].add(m);
      colLoads[minIdx] += m.estimatedWeight + 0.8; // card gap
    }

    // Reserve space for AI order card in the lightest column
    int? aiOrderColumn;
    if (includeAiOrderCard && colCount > 0) {
      final minIdx = lightestColumn();
      aiOrderColumn = minIdx;
      colLoads[minIdx] += 5.5 + 0.8;
    }

    // Place plugin custom board cards according to their requested placement
    final extraCardColumns = <int>[];
    if (extraCards.isNotEmpty && colCount > 0) {
      for (final card in extraCards) {
        final target = switch (card.placement) {
          'first' => 0,
          'last' => colCount - 1,
          _ => lightestColumn(),
        };
        extraCardColumns.add(target);
        colLoads[target] += card.weight.clamp(2.0, 24.0) + 0.8;
      }
    }

    // Analytical auto-fit solver (clamped strictly to [0.75, 1.0])
    final tallestUnits = colLoads.fold<double>(0.0, math.max);
    final estimatedPxAtOne = tallestUnits * baseFontPx * 1.48;
    var fit = 1.0;
    if (availableHeight > 120 && tallestUnits > 0) {
      if (estimatedPxAtOne > availableHeight * AppConstants.fitSafetyMargin) {
        fit = (availableHeight * AppConstants.fitSafetyMargin) / estimatedPxAtOne;
        fit = fit.clamp(AppConstants.minAutoFit, 1.0);
      }
    }

    // Full-bleed width for 2-3 columns; comfortably capped for single card on ultra-wide displays
    final innerAvail = math.max(320.0, viewportWidth - 40.0);
    final double maxContentWidth;
    if (colCount == 1) {
      maxContentWidth = math.min(innerAvail, 960.0);
    } else if (colCount == 2) {
      maxContentWidth = math.min(innerAvail, 1480.0);
    } else {
      maxContentWidth = math.min(innerAvail, 1920.0);
    }

    // Gentle font boost when only 1-2 cards fill the full vertical board height
    var sparseBoost = 1.0;
    final isSparse = totalCards <= 2;
    if (fit >= 0.999 &&
        isSparse &&
        availableHeight > 220 &&
        estimatedPxAtOne > 0) {
      final double targetBoost;
      if (totalCards == 1) {
        targetBoost = totalItems <= 2 ? 1.26 : (totalItems <= 4 ? 1.18 : 1.08);
      } else {
        targetBoost = totalItems <= 4 ? 1.16 : (totalItems <= 6 ? 1.08 : 1.04);
      }
      final headroomBoost = (availableHeight * 0.92) / estimatedPxAtOne;
      if (headroomBoost > 1.0) {
        sparseBoost = math.min(targetBoost, headroomBoost).clamp(1.0, 1.28);
      }
    }

    return BalancedBoardLayout(
      columns: columns,
      autoFitScale: fit,
      sparseBoost: sparseBoost,
      maxContentWidth: maxContentWidth,
      isSparse: isSparse,
      aiOrderColumn: aiOrderColumn,
      extraCardColumns: extraCardColumns,
    );
  }

  /// Reserve the shortest matched pairs above and below the showcase.
  /// The two sides get the longer cards first, with equal capacity for
  /// even subject counts. Never reserve an empty band on a sparse board.
  static CenteredBoardLayout balanceAroundCenter({
    required Map<String, List<HomeworkItem>> dayMap,
    required List<String> subjectOrder,
    required double viewportWidth,
    required double availableHeight,
    required double baseFontPx,
  }) {
    final metrics = <BoardCardMetric>[];
    var totalItems = 0;
    for (final sid in subjectOrder) {
      final list = dayMap[sid];
      if (list == null || list.isEmpty) continue;
      totalItems += list.length;
      metrics.add(
        BoardCardMetric(
          subjectId: sid,
          items: list,
          estimatedWeight: estimateCardWeight(list),
        ),
      );
    }

    // LPT sort heaviest first, then greedily assign to the lighter of Left/Right.
    // Tie-break alternates Left -> Right so equal-weight pairs stay symmetrical.
    metrics.sort((a, b) {
      final cmp = b.estimatedWeight.compareTo(a.estimatedWeight);
      if (cmp != 0) return cmp;
      return b.items.length.compareTo(a.items.length);
    });

    final n = metrics.length;
    final pairs = n < 4 ? 0 : math.max(1, (n + 1) ~/ 6);
    final sideCount = n - 2 * pairs;
    final top = <BoardCardMetric>[];
    final bottom = <BoardCardMetric>[];
    for (var i = sideCount; i < n; i += 2) {
      final reverse = top.length.isOdd;
      top.add(metrics[reverse ? i + 1 : i]);
      bottom.add(metrics[reverse ? i : i + 1]);
    }
    final left = <BoardCardMetric>[];
    final right = <BoardCardMetric>[];
    final capacity = (sideCount + 1) ~/ 2;
    var leftLoad = 0.0;
    var rightLoad = 0.0;
    for (final m in metrics.take(sideCount)) {
      if (right.length == capacity ||
          (left.length < capacity && leftLoad <= rightLoad)) {
        left.add(m);
        leftLoad += m.estimatedWeight + 0.8;
      } else {
        right.add(m);
        rightLoad += m.estimatedWeight + 0.8;
      }
    }

    final compact = totalItems >= 15 || n >= 8 ||
        viewportWidth < 1260 || availableHeight < 680;
    final balanced = totalItems >= 11 || viewportWidth < 1480 ||
        availableHeight < 800;
    final tier = compact ? 'compact' : balanced ? 'balanced' : 'relaxed';
    final centerFlex = compact ? 32 : balanced ? 34 : 36;
    final sideFlex = (100 - centerFlex) ~/ 2;
    final centerCompactness = compact ? 0.64 : balanced ? 0.83 : 1.0;
    final centerMaxHeightRatio = pairs == 0 ? 1.0 :
        compact ? 0.30 : balanced ? 0.37 : 0.43;
    final sideHeight = math.max(100.0, availableHeight -
        (math.max(left.length,right.length) - 1) * 20);
    final estimated = math.max(leftLoad,rightLoad) * baseFontPx * 1.24;
    final fit = (sideHeight / math.max(1.0, estimated)).clamp(0.60,1.0);

    final innerAvail = math.max(320.0, viewportWidth - 40.0);
    final maxContentWidth = math.min(innerAvail, 1920.0);

    return CenteredBoardLayout(
      above: top,
      below: bottom,
      leftColumn: left,
      rightColumn: right,
      sideFlex: sideFlex,
      centerFlex: centerFlex,
      centerCompactness: centerCompactness,
      centerMaxHeightRatio: centerMaxHeightRatio,
      tier: tier,
      autoFitScale: fit,
      maxContentWidth: maxContentWidth,
      totalItems: totalItems,
    );
  }
}

class CenteredBoardLayout {
  const CenteredBoardLayout({
    required this.above,
    required this.below,
    required this.leftColumn,
    required this.rightColumn,
    required this.sideFlex,
    required this.centerFlex,
    required this.centerCompactness,
    required this.centerMaxHeightRatio,
    required this.tier,
    required this.autoFitScale,
    required this.maxContentWidth,
    required this.totalItems,
  });

  final List<BoardCardMetric> above;
  final List<BoardCardMetric> below;
  final List<BoardCardMetric> leftColumn;
  final List<BoardCardMetric> rightColumn;
  final int sideFlex;
  final int centerFlex;
  final double centerCompactness;
  final double centerMaxHeightRatio;
  final String tier;
  final double autoFitScale;
  final double maxContentWidth;
  final int totalItems;
}
