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
  });

  final List<List<BoardCardMetric>> columns;
  final double autoFitScale;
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
  /// and analytically solves the auto-fit shrink factor `k` in `[0.75, 1.0]`.
  static BalancedBoardLayout balance({
    required Map<String, List<HomeworkItem>> dayMap,
    required List<String> subjectOrder,
    required double viewportWidth,
    required double availableHeight,
    required double baseFontPx,
    bool includeAiOrderCard = false,
  }) {
    final metrics = <BoardCardMetric>[];
    for (final sid in subjectOrder) {
      final list = dayMap[sid];
      if (list == null || list.isEmpty) continue;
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

    final maxCols = viewportWidth < 760 ? 1 : (viewportWidth < 1120 ? 2 : 3);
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

    // Analytical auto-fit solver (max 5 iterations, clamped to [0.75, 1.0])
    final tallestUnits = colLoads.fold<double>(0.0, math.max);
    var fit = 1.0;
    if (availableHeight > 120 && tallestUnits > 0) {
      final estimatedPxAtOne = tallestUnits * baseFontPx * 1.48;
      if (estimatedPxAtOne > availableHeight * AppConstants.fitSafetyMargin) {
        fit = (availableHeight * AppConstants.fitSafetyMargin) / estimatedPxAtOne;
        fit = fit.clamp(AppConstants.minAutoFit, 1.0);
      }
    }

    return BalancedBoardLayout(
      columns: columns,
      autoFitScale: fit,
    );
  }
}
