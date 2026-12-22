import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../../application/layout/board_lpt_balancer.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/homework_db.dart';
import 'christmas_tree.dart';
import 'theme_backdrop.dart';
import '../christmas/christmas_card_themes.dart';
import '../christmas/christmas_comic_ui.dart';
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
    return ThemeBackdrop(
      child: ZuoyetieTokens.of(context).pack.tree
          ? _tree(context)
          : _buildStandardBoard(context),
    );
  }

  Widget _tree(BuildContext context) {
    final order = db.aiOrder[activeDate];
    return ChristmasTree(
      db: db,
      date: activeDate,
      scale: previewScale,
      open: onOpenSubject,
      hot: hotSubjectId,
      suggestion:
          order != null &&
              db.dayMap(activeDate).length <= 5 &&
              db.totalCountForDate(activeDate) >= 2 &&
              db.aiHidden?.date != activeDate
          ? _AiOrderSuggestionCard(
              order: order,
              fontPx: 18,
              compact: false,
              onDismissToday: () {
                Navigator.of(context, rootNavigator: true).pop();
                onHideAiOrder();
              },
            )
          : null,
      empty: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 36),
        constraints: const BoxConstraints(maxWidth: 640),
        decoration: BoxDecoration(
          color: ZuoyetieTokens.of(context).surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text('还没有挂上作业', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: onOpenRingPicker,
                  icon: const Icon(Icons.add),
                  label: const Text('添加作业'),
                ),
                OutlinedButton(
                  onPressed: onCopyYesterday,
                  child: const Text('沿用昨天'),
                ),
                TextButton(
                  onPressed: onOpenOverview,
                  child: const Text('本周总览'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (final s in db.subjects)
                  TextButton(
                    onPressed: () => onOpenSubject(s.id),
                    child: Text(s.name),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStandardBoard(BuildContext context) {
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

        // Place AI order card in the lightest column
        final lightestColIdx = _findLightestColumn(layout.columns);
        final gutter = ZuoyetieTokens.of(context).pack
            .number('board', 'gutter', 16);

        // Full-height ClassTool column-balance layout:
        // Every column stretches to fill 100% of the board height, and every card
        // receives Expanded(flex: flexWeight) proportional to its content weight.
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            20,
            6,
            20,
            AppConstants.dockHeight + 30,
          ),
          child: Center(
            child: ConstrainedBox(
              key: const ValueKey('board-content-frame'),
              constraints: BoxConstraints(maxWidth: layout.maxContentWidth),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (var c = 0; c < layout.columns.length; c++) ...<Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          for (
                            var idx = 0;
                            idx < layout.columns[c].length;
                            idx++
                          ) ...<Widget>[
                            Expanded(
                              flex: layout.columns[c][idx].flexWeight,
                              child: SubjectCard(
                                subject: db.subject(
                                  layout.columns[c][idx].subjectId,
                                )!,
                                items: layout.columns[c][idx].items,
                                fontPx: effectiveFontPx,
                                style:
                                    db.styles[layout.columns[c][idx].subjectId],
                                bgConfig:
                                    db.cardBg[layout.columns[c][idx].subjectId],
                                isHot:
                                    hotSubjectId ==
                                    layout.columns[c][idx].subjectId,
                                onTap: () => onOpenSubject(
                                  layout.columns[c][idx].subjectId,
                                ),
                              ),
                            ),
                            if (idx < layout.columns[c].length - 1 ||
                                (canRenderAiOrder && c == lightestColIdx))
                              SizedBox(height: gutter),
                          ],
                          if (canRenderAiOrder && c == lightestColIdx)
                            Expanded(
                              flex: 55,
                              child: _AiOrderSuggestionCard(
                                order: aiOrder,
                                fontPx: effectiveFontPx,
                                compact: compactAiOrder,
                                onDismissToday: onHideAiOrder,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (c < layout.columns.length - 1) SizedBox(width: gutter),
                  ],
                ],
              ),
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
    final isChristmas = t.isChristmas;
    return RepaintBoundary(
      child: Container(
        padding: EdgeInsets.all(fontPx * 0.85),
        decoration: BoxDecoration(
          gradient: isChristmas
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[Color(0xFFFFFBF4), Color(0xFFFDF0DC)],
                )
              : null,
          color: isChristmas
              ? null
              : Color.alphaBlend(
                  t.primary.withValues(alpha: .065),
                  t.isDark ? const Color(0xff1d2927) : Colors.white,
                ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isChristmas
                ? const Color(0xFFE6CBA5)
                : t.primary.withValues(alpha: 0.13),
            width: isChristmas ? 1.45 : 1.0,
          ),
          boxShadow: isChristmas
              ? <BoxShadow>[
                  BoxShadow(
                    color: ChristmasComicPalette.warmShadow.withValues(
                      alpha: 0.10,
                    ),
                    offset: const Offset(0, 6),
                    blurRadius: 16,
                  ),
                ]
              : null,
        ),
        child: SingleChildScrollView(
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
                        fontWeight: FontWeight.w800,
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
                        color: t.primary.withValues(alpha: 0.85),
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
                        color: isChristmas
                            ? ChristmasComicPalette.snowCream
                            : (t.isDark ? t.surfaceContainer : Colors.white),
                        borderRadius: BorderRadius.circular(12),
                        border: isChristmas
                            ? Border.all(
                                color: const Color(0xFFE6CFAF),
                                width: 1.15,
                              )
                            : null,
                      ),
                      child: Text(
                        compact || order.order[i].why.isEmpty
                            ? '${i + 1}. ${order.order[i].subject}'
                            : '${i + 1}. ${order.order[i].subject} · ${order.order[i].why}',
                        style: TextStyle(
                          fontSize: fontPx * 0.84,
                          fontWeight: FontWeight.w700,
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
              if (t.isChristmas)
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    ChristmasMascotBadge(
                      mascot: ChristmasCardMascot.gingerbread,
                      size: 62,
                    ),
                    SizedBox(width: 10),
                    ChristmasMascotBadge(
                      mascot: ChristmasCardMascot.pineTree,
                      size: 74,
                    ),
                    SizedBox(width: 10),
                    ChristmasMascotBadge(
                      mascot: ChristmasCardMascot.snowman,
                      size: 62,
                    ),
                  ],
                )
              else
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
                kIsWeb && !db.sync.enabled
                    ? '作业更新后会自动显示'
                    : weekTotal > 0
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
                  if (!kIsWeb || db.sync.enabled)
                    t.isChristmas
                        ? ComicChristmasSurface(
                            backgroundColor: ChristmasComicPalette.crimson,
                            gradientColors: const <Color>[
                              Color(0xFFD9443F),
                              Color(0xFFB52622),
                            ],
                            borderColor: ChristmasComicPalette.goldBorder,
                            borderRadius: 999,
                            borderWidth: 1.5,
                            shadowOffset: const Offset(0, 5),
                            shadowColor: ChristmasComicPalette.crimsonDark,
                            showSnowCap: true,
                            showCandyRibbon: true,
                            showHolly: true,
                            onTap: onOpenRingPicker,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 26,
                              vertical: 14,
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  Icons.add_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  '开始添加作业',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : FilledButton.icon(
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
                  if (yesterdayCount > 0 && (!kIsWeb || db.sync.enabled))
                    t.isChristmas
                        ? ComicChristmasSurface(
                            backgroundColor: ChristmasComicPalette.hollySoft,
                            borderColor: ChristmasComicPalette.keyMintBorder,
                            borderRadius: 999,
                            borderWidth: 1.3,
                            shadowOffset: const Offset(0, 4),
                            onTap: onCopyYesterday,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 14,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                const Icon(
                                  Icons.content_copy_rounded,
                                  color: ChristmasComicPalette.keyMintFg,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '沿用昨天作业（$yesterdayCount 项）',
                                  style: const TextStyle(
                                    color: ChristmasComicPalette.ink,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : FilledButton.tonalIcon(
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
                    t.isChristmas
                        ? ComicChristmasSurface(
                            backgroundColor: ChristmasComicPalette.goldSoft,
                            borderColor: ChristmasComicPalette.keyGoldBorder,
                            borderRadius: 999,
                            borderWidth: 1.3,
                            shadowOffset: const Offset(0, 4),
                            onTap: onOpenOverview,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 14,
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  Icons.bar_chart_rounded,
                                  color: ChristmasComicPalette.goldDeep,
                                  size: 18,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  '查看本周总览',
                                  style: TextStyle(
                                    color: ChristmasComicPalette.ink,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : OutlinedButton.icon(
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
                  if (!kIsWeb || db.sync.enabled)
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
    final accent = t.accent(subject);
    if (t.isChristmas) {
      final spec = christmasThemeForSubject(subject.id);
      return ComicChristmasSurface(
        width: 170,
        backgroundColor: spec.bgTop,
        gradientColors: <Color>[spec.bgTop, spec.bgBottom],
        borderColor: spec.borderColor,
        borderRadius: 18,
        borderWidth: 1.35,
        shadowOffset: const Offset(0, 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        onTap: onTap,
        child: Row(
          children: <Widget>[
            Container(
              width: 38,
              height: 38,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: spec.badgeBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: ChristmasMascotBadge(mascot: spec.mascot, size: 32),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    subject.name,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: spec.accentColor,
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
      );
    }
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
