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
}

class BalancedBoardLayout {
  const BalancedBoardLayout({
    required this.columns,
    required this.autoFitScale,
    this.sparseBoost = 1.0,
    this.maxContentWidth = double.infinity,
    this.isSparse = false,
  });

  final List<List<BoardCardMetric>> columns;
  final double autoFitScale;

  /// Gentle font/spacing boost (> 1.0) applied when only a few cards/items exist
  /// and generous vertical headroom is available.
  final double sparseBoost;

  /// Responsive max inner width so single/double cards never stretch overly wide
  /// across classroom displays while dense boards remain spacious.
  final double maxContentWidth;

  /// Whether the board is in sparse presentation mode (few cards, optical centering).
  final bool isSparse;
}

/// Pure-Dart LPT (Longest Processing Time first) 3-column balancer and analytical
/// auto-fit font shrink solver, directly migrated from yitie's `balanceColumns` + `autoFit`.
class BoardLptBalancer {
  const BoardLptBalancer._();

  /// Estimates the relative visual height weight of a subject card (in base units).
  static double estimateCardWeight(List<HomeworkItem> items) {
    // Card header ~ 2.4 units; each item row ~ 2.2 units + extra for note/detail/due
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

  /// Balances active subject cards into 1..3 columns using LPT greedy assignment,
  /// solves the bounded auto-fit shrink factor `k` in `[0.75, 1.0]`, and computes
  /// optimal max content width & gentle sparse boost for low-density boards.
  static BalancedBoardLayout balance({
    required Map<String, List<HomeworkItem>> dayMap,
    required List<String> subjectOrder,
    required double viewportWidth,
    required double availableHeight,
    required double baseFontPx,
    bool includeAiOrderCard = false,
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

    // Guard minimum card width (~340px) so columns never become too narrow.
    final maxCols = viewportWidth < 740 ? 1 : (viewportWidth < 1100 ? 2 : 3);
    final totalCards = metrics.length + (includeAiOrderCard ? 1 : 0);
    final colCount = math.min(maxCols, totalCards);

    final columns = List<List<BoardCardMetric>>.generate(
      colCount,
      (_) => <BoardCardMetric>[],
    );
    final colLoads = List<double>.filled(colCount, 0.0);

    for (final m in metrics) {
      var minIdx = 0;
      for (var i = 1; i < colCount; i++) {
        if (colLoads[i] < colLoads[minIdx]) minIdx = i;
      }
      columns[minIdx].add(m);
      colLoads[minIdx] += m.estimatedWeight + 0.8; // card gap
    }

    // Reserve space for AI order card in the lightest column
    if (includeAiOrderCard && colCount > 0) {
      var minIdx = 0;
      for (var i = 1; i < colCount; i++) {
        if (colLoads[i] < colLoads[minIdx]) minIdx = i;
      }
      colLoads[minIdx] += 5.5;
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

    // Responsive max content width to prevent overly stretched cards on wide displays
    final innerAvail = math.max(320.0, viewportWidth - 40.0);
    final double maxContentWidth;
    if (colCount == 1) {
      maxContentWidth = math.min(innerAvail, 860.0);
    } else if (colCount == 2) {
      maxContentWidth = math.min(innerAvail, 1220.0);
    } else if (totalCards <= 3) {
      maxContentWidth = math.min(innerAvail, 1480.0);
    } else {
      maxContentWidth = math.min(innerAvail, 1840.0);
    }

    // Gentle sparse boost & editorial framing when <= 3 cards and generous headroom
    var sparseBoost = 1.0;
    var isSparse = false;
    if (fit >= 0.999 &&
        totalCards <= 3 &&
        availableHeight > 260 &&
        estimatedPxAtOne > 0) {
      final double targetBoost;
      if (totalCards == 1) {
        targetBoost = totalItems <= 2 ? 1.30 : (totalItems <= 4 ? 1.20 : 1.10);
      } else if (totalCards == 2) {
        targetBoost = totalItems <= 4 ? 1.18 : (totalItems <= 6 ? 1.10 : 1.04);
      } else {
        targetBoost = totalItems <= 5 ? 1.10 : 1.0;
      }

      const chromeReserve = 175.0;
      if (availableHeight > chromeReserve + 80) {
        final headroomBoost =
            (availableHeight - chromeReserve) / estimatedPxAtOne;
        if (headroomBoost > 1.0) {
          sparseBoost = math.min(targetBoost, headroomBoost).clamp(1.0, 1.32);
          isSparse =
              (estimatedPxAtOne * sparseBoost) < (availableHeight - 135.0);
        }
      }
    }

    return BalancedBoardLayout(
      columns: columns,
      autoFitScale: fit,
      sparseBoost: sparseBoost,
      maxContentWidth: maxContentWidth,
      isSparse: isSparse,
    );
  }
}
