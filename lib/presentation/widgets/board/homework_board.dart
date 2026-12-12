import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../application/layout/board_lpt_balancer.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/homework_db.dart';
import 'subject_card.dart';

/// Main full-bleed 3-column LPT balanced board + Empty State Hero + AI Order card.
class HomeworkBoard extends StatelessWidget {
  const HomeworkBoard({
    super.key,
    required this.db,
    required this.activeDate,
    required this.previewScale,
    required this.onOpenSubject,
    required this.onOpenRingPicker,
    required this.onCopyYesterday,
    required this.onOpenOverview,
    required this.onHideAiOrder,
    this.hotSubjectId,
  });

  final HomeworkDb db;
  final String activeDate;
  final double previewScale;
  final ValueChanged<String> onOpenSubject;
  final VoidCallback onOpenRingPicker;
  final VoidCallback onCopyYesterday;
  final VoidCallback onOpenOverview;
  final VoidCallback onHideAiOrder;
  final String? hotSubjectId;

  @override
  Widget build(BuildContext context) {
    final dayMap = db.dayMap(activeDate);
    if (dayMap.isEmpty) {
      return _EmptyBoardHero(
        db: db,
        activeDate: activeDate,
        onOpenSubject: onOpenSubject,
        onOpenRingPicker: onOpenRingPicker,
        onCopyYesterday: onCopyYesterday,
        onOpenOverview: onOpenOverview,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final screenScale = ZuoyetieTokens.screenScaleForWidth(width);
        final rawFontPx = 16.0 * screenScale * previewScale;

        final aiOrder = db.aiOrder[activeDate];
        final showAiOrder =
            aiOrder != null &&
            dayMap.length <= 5 &&
            db.totalCountForDate(activeDate) >= 2 &&
            db.aiHidden?.date != activeDate;

        final layout = BoardLptBalancer.balance(
          dayMap: dayMap,
          subjectOrder: db.allSubjects.map((s) => s.id).toList(),
          viewportWidth: width,
          availableHeight: height - AppConstants.dockHeight - 40,
          baseFontPx: rawFontPx,
          includeAiOrderCard: showAiOrder,
        );

        final effectiveFontPx =
            (rawFontPx * layout.autoFitScale * layout.sparseBoost).clamp(
              12.0,
              44.0,
            );
        final compactAiOrder = layout.autoFitScale < 0.82;
        final canRenderAiOrder = showAiOrder && layout.autoFitScale >= 0.72;
        final totalItems = db.totalCountForDate(activeDate);

        // Place AI order card in the last (lightest) column
        final lightestColIdx = _findLightestColumn(layout.columns);

        final remainingSubjects = layout.isSparse && dayMap.length <= 2
            ? db.subjects
                  .where((s) => !dayMap.containsKey(s.id))
                  .take(5)
                  .toList()
            : const <SubjectConfig>[];

        final colGap = layout.isSparse && layout.columns.length == 2
            ? 22.0
            : (layout.isSparse ? 18.0 : 16.0);

        final boardColumns = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            for (var c = 0; c < layout.columns.length; c++) ...<Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final metric in layout.columns[c]) ...<Widget>[
                      SubjectCard(
                        subject: db.subject(metric.subjectId)!,
                        items: metric.items,
                        fontPx: effectiveFontPx,
                        style: db.styles[metric.subjectId],
                        bgConfig: db.cardBg[metric.subjectId],
                        isHot: hotSubjectId == metric.subjectId,
                        onTap: () => onOpenSubject(metric.subjectId),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (canRenderAiOrder && c == lightestColIdx)
                      _AiOrderSuggestionCard(
                        order: aiOrder,
                        fontPx: effectiveFontPx,
                        compact: compactAiOrder,
                        onDismissToday: onHideAiOrder,
                      ),
                  ],
                ),
              ),
              if (c < layout.columns.length - 1) SizedBox(width: colGap),
            ],
          ],
        );

        final innerContent = ConstrainedBox(
          key: const ValueKey('board-content-frame'),
          constraints: BoxConstraints(maxWidth: layout.maxContentWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (layout.isSparse) ...<Widget>[
                _SparseBoardHeader(
                  activeDate: activeDate,
                  subjectCount: dayMap.length,
                  itemCount: totalItems,
                  onAddMore: onOpenRingPicker,
                ),
                const SizedBox(height: 20),
              ],
              boardColumns,
              if (remainingSubjects.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                _SparseQuickAddStrip(
                  subjects: remainingSubjects,
                  onOpenSubject: onOpenSubject,
                  onOpenRingPicker: onOpenRingPicker,
                ),
              ],
            ],
          ),
        );

        final minCanvasHeight = math.max(
          0.0,
          height - AppConstants.dockHeight - 52,
        );

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            20,
            18,
            20,
            AppConstants.dockHeight + 34,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minCanvasHeight),
            child: Align(
              alignment: layout.isSparse
                  ? const Alignment(0.0, -0.15)
                  : Alignment.topCenter,
              child: innerContent,
            ),
          ),
        );
      },
    );
  }

  int _findLightestColumn(List<List<BoardCardMetric>> columns) {
    if (columns.isEmpty) return 0;
    var best = 0;
    var bestWeight = double.infinity;
    for (var i = 0; i < columns.length; i++) {
      final w = columns[i].fold<double>(0.0, (s, m) => s + m.estimatedWeight);
      if (w < bestWeight) {
        bestWeight = w;
        best = i;
      }
    }
    return best;
  }
}

class _SparseBoardHeader extends StatelessWidget {
  const _SparseBoardHeader({
    required this.activeDate,
    required this.subjectCount,
    required this.itemCount,
    required this.onAddMore,
  });

  final String activeDate;
  final int subjectCount;
  final int itemCount;
  final VoidCallback onAddMore;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final isToday = activeDate == ZuoyetieDateUtils.todayKey();
    final rel = ZuoyetieDateUtils.relativeBadge(activeDate);
    return Padding(
      key: const ValueKey('sparse-board-header'),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: t.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${isToday ? '今天' : rel}  ·  ${ZuoyetieDateUtils.formatDisplay(activeDate)}',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: t.onSurfaceVariant,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      isToday ? '今日作业' : '当日作业',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: t.onSurface,
                        height: 1.15,
                        letterSpacing: 0.4,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: t.primary.withValues(
                          alpha: t.isDark ? 0.20 : 0.10,
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$subjectCount 科 · 共 $itemCount 项',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: t.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          FilledButton.tonalIcon(
            onPressed: onAddMore,
            style: FilledButton.styleFrom(
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            ),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text(
              '添加科目',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _SparseQuickAddStrip extends StatelessWidget {
  const _SparseQuickAddStrip({
    required this.subjects,
    required this.onOpenSubject,
    required this.onOpenRingPicker,
  });

  final List<SubjectConfig> subjects;
  final ValueChanged<String> onOpenSubject;
  final VoidCallback onOpenRingPicker;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Padding(
      key: const ValueKey('sparse-quick-add-strip'),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Text(
            '快速补充',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: t.onSurfaceVariant.withValues(alpha: 0.85),
            ),
          ),
          for (final s in subjects)
            Material(
              color: t.surfaceContainerLow.withValues(
                alpha: t.isDark ? 0.72 : 0.88,
              ),
              shape: const StadiumBorder(),
              child: InkWell(
                onTap: () => onOpenSubject(s.id),
                customBorder: const StadiumBorder(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 7,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        s.icon,
                        size: 15,
                        color: s.accentForTheme(t.themeId),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        s.name,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: t.onSurface.withValues(alpha: 0.88),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          TextButton(
            onPressed: onOpenRingPicker,
            style: TextButton.styleFrom(
              foregroundColor: t.onSurfaceVariant,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              '更多科目 ›',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _AiOrderSuggestionCard extends StatelessWidget {
  const _AiOrderSuggestionCard({
    required this.order,
    required this.fontPx,
    required this.compact,
    required this.onDismissToday,
  });

  final AiOrderCache order;
  final double fontPx;
  final bool compact;
  final VoidCallback onDismissToday;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return RepaintBoundary(
      child: Container(
        padding: EdgeInsets.all(fontPx * 0.85),
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            t.primary.withValues(alpha: .065),
            t.isDark ? const Color(0xff1d2927) : Colors.white,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: t.primary.withValues(alpha: 0.13)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.auto_awesome_rounded,
                  size: fontPx * 1.1,
                  color: t.primary,
                ),
                SizedBox(width: fontPx * 0.4),
                Expanded(
                  child: Text(
                    'AI 推荐完成顺序',
                    style: TextStyle(
                      fontSize: fontPx * 1.05,
                      fontWeight: FontWeight.w700,
                      color: t.primary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: onDismissToday,
                  child: Text(
                    '今天不再显示',
                    style: TextStyle(
                      fontSize: fontPx * 0.72,
                      color: t.primary.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: fontPx * 0.35),
            Wrap(
              spacing: fontPx * 0.5,
              runSpacing: fontPx * 0.35,
              children: <Widget>[
                for (var i = 0; i < order.order.length; i++)
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: fontPx * 0.55,
                      vertical: fontPx * 0.24,
                    ),
                    decoration: BoxDecoration(
                      color: t.isDark ? t.surfaceContainer : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      compact || order.order[i].why.isEmpty
                          ? '${i + 1}. ${order.order[i].subject}'
                          : '${i + 1}. ${order.order[i].subject} · ${order.order[i].why}',
                      style: TextStyle(
                        fontSize: fontPx * 0.84,
                        fontWeight: FontWeight.w600,
                        color: t.onSurface,
                      ),
                    ),
                  ),
              ],
            ),
            if (order.tip.isNotEmpty) ...<Widget>[
              SizedBox(height: fontPx * 0.45),
              Text(
                order.tip,
                style: TextStyle(
                  fontSize: fontPx * 0.82,
                  color: t.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EmptyBoardHero extends StatelessWidget {
  const _EmptyBoardHero({
    required this.db,
    required this.activeDate,
    required this.onOpenSubject,
    required this.onOpenRingPicker,
    required this.onCopyYesterday,
    required this.onOpenOverview,
  });

  final HomeworkDb db;
  final String activeDate;
  final ValueChanged<String> onOpenSubject;
  final VoidCallback onOpenRingPicker;
  final VoidCallback onCopyYesterday;
  final VoidCallback onOpenOverview;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final yesterdayKey = ZuoyetieDateUtils.shiftKey(activeDate, -1);
    final yesterdayCount = db.totalCountForDate(yesterdayKey);
    final weekKeys = ZuoyetieDateUtils.workWeekKeys(activeDate);
    final weekTotal = weekKeys.fold<int>(
      0,
      (sum, dk) => sum + db.totalCountForDate(dk),
    );

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          28,
          28,
          28,
          AppConstants.dockHeight + 42,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Image.asset('assets/icons/icon256.png', width: 76, height: 76),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: t.primaryContainer.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${ZuoyetieDateUtils.formatDisplay(activeDate)}  ·  ${AppConstants.appName}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: t.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                activeDate == ZuoyetieDateUtils.todayKey()
                    ? '今天还没有布置作业'
                    : '这一天还没有布置作业',
                style: TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  color: t.onSurface,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                weekTotal > 0
                    ? '本周已累计布置 $weekTotal 项作业，点击下方科目直接录入'
                    : '选择科目开始录入，或按 N 打开选科轮盘',
                style: TextStyle(fontSize: 16, color: t.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 22),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: onOpenRingPicker,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('开始添加作业'),
                    style: FilledButton.styleFrom(
                      backgroundColor: t.primary,
                      foregroundColor: t.onPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 15,
                      ),
                    ),
                  ),
                  if (yesterdayCount > 0)
                    FilledButton.tonalIcon(
                      onPressed: onCopyYesterday,
                      icon: const Icon(Icons.content_copy_rounded),
                      label: Text('沿用昨天作业（$yesterdayCount 项）'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 15,
                        ),
                      ),
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: onOpenOverview,
                      icon: const Icon(Icons.bar_chart_rounded),
                      label: const Text('查看本周总览'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 15,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 30),

              // 10-subject quick-pick grid
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  for (final s in db.subjects)
                    _QuickSubjectTile(
                      subject: s,
                      bookCount: db.booksOf(s.id).length,
                      onTap: () => onOpenSubject(s.id),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickSubjectTile extends StatelessWidget {
  const _QuickSubjectTile({
    required this.subject,
    required this.bookCount,
    required this.onTap,
  });

  final SubjectConfig subject;
  final int bookCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final accent = subject.accentForTheme(t.themeId);
    return Material(
      color: t.surfaceContainerLow.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: 162,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: accent.withValues(alpha: 0.28)),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: t.subjectIconBackground(accent),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  subject.icon,
                  color: t.subjectIconForeground(accent),
                  size: 21,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      subject.name,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: t.onSurface,
                      ),
                    ),
                    Text(
                      '$bookCount 本作业本',
                      style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
                    ),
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
