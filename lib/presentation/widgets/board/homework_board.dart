import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:mortise/mortise.dart';

import '../../../application/layout/board_lpt_balancer.dart';
import '../../../application/providers/plugin_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/theme_pack.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/card_style.dart';
import '../../../domain/entities/homework_db.dart';
import '../plugins/plugin_board_card.dart';
import '../plugins/plugin_extension_host.dart';
import '../plugins/plugin_ui_renderer.dart';
import '../plugins/extension_board.dart';
import 'canvas_board.dart';
import 'theme_backdrop.dart';

import 'subject_card.dart';

/// Main full-bleed 3-column LPT balanced board + Empty State Hero + AI Order card
/// + Plugin custom board cards.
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
    this.onHideAiOrder,
    this.hotSubjectId,
    this.readOnly = false,
    this.pluginBoardCards = const <RegisteredBoardCard>[],
    this.pluginCenterSlots = const <RegisteredUiSlot>[],
    this.registry, this.switchView,
    this.pluginController,
    this.onPluginAction,
    this.renderMortiseTopBottomSlots = true,
  });

  final HomeworkDb db;
  final String activeDate;
  final double previewScale;
  final ValueChanged<String> onOpenSubject;
  final VoidCallback onOpenRingPicker;
  final VoidCallback onCopyYesterday;
  final VoidCallback onOpenOverview;
  final VoidCallback? onHideAiOrder;
  final String? hotSubjectId;
  final bool readOnly;
  final List<RegisteredBoardCard> pluginBoardCards;
  final List<RegisteredUiSlot> pluginCenterSlots;
  final PluginRegistryState? registry;
  final VoidCallback? switchView;
  final PluginController? pluginController;
  final PluginBoardActionCallback? onPluginAction;
  final bool renderMortiseTopBottomSlots;

  List<RegisteredBoardCard> _visiblePluginCards(int subjectCount) {
    if (pluginController == null || pluginBoardCards.isEmpty) {
      return const <RegisteredBoardCard>[];
    }
    return pluginBoardCards
        .where(
          (entry) =>
              entry.card.maxSubjects == 0 ||
              subjectCount <= entry.card.maxSubjects,
        )
        .toList();
  }

  Widget _buildPluginCardWidget(RegisteredBoardCard entry, double fontPx) {
    return PluginBoardCardWidget(
      entry: entry,
      controller: pluginController!,
      db: db,
      activeDate: activeDate,
      fontPx: fontPx,
      onDispatchAction:
          onPluginAction ?? (_, _, _, {String? modalTitle, modalBody}) {},
    );
  }

  ({MortiseView view, bool rawFrame})? _activeMortiseCenterView(
    BuildContext context,
  ) {
    final kernel = context
        .dependOnInheritedWidgetOfExactType<MortiseTheme>()
        ?.notifier;
    if (kernel == null) return null;
    final replaced = kernel.slots('board.center', SlotPosition.replace);
    if (replaced.isNotEmpty) {
      return (view: replaced.first, rawFrame: true);
    }
    for (final pos in const [
      SlotPosition.center,
      SlotPosition.before,
      SlotPosition.after,
    ]) {
      final list = kernel.slots('board.center', pos);
      if (list.isNotEmpty) {
        return (view: list.first, rawFrame: false);
      }
    }
    return null;
  }

  Widget _buildCenterShowcaseCard(
    BuildContext context, {
    required double compactness,
    required double fontPx,
    required String tier,
    ({MortiseView view, bool rawFrame})? mortiseCenter,
  }) {
    if (mortiseCenter != null) {
      final node = KeyedSubtree(
        key: ValueKey<String>(
          'mortise-board-center-${mortiseCenter.view.owner.id}-${mortiseCenter.view.key}',
        ),
        child: MortiseNode(mortiseCenter.view),
      );
      if (mortiseCenter.rawFrame) {
        return RepaintBoundary(
          key: ValueKey<String>('board-center-card-$tier'),
          child: node,
        );
      }
      final padH = 20.0 * compactness;
      final padV = 16.0 * compactness;
      return _BoardCenterShowcaseFrame(
        key: ValueKey<String>('board-center-card-$tier'),
        padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
        child: node,
      );
    }
    final slot = pluginCenterSlots.first;
    final padH = 20.0 * compactness;
    final padV = 16.0 * compactness;
    return _BoardCenterShowcaseFrame(
      key: ValueKey<String>('board-center-card-$tier'),
      padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
      child: PluginUiRenderer(
        node: slot.spec.body,
        plugin: slot.plugin,
        controller: pluginController!,
        db: db,
        activeDate: activeDate,
        baseFontPx: fontPx,
        onAction: (aid, params) =>
            (onPluginAction ?? (_, _, _, {String? modalTitle, modalBody}) {})(
              slot.plugin,
              aid,
              params,
            ),
      ),
    );
  }

  Widget _withMortiseBoardDecor(BuildContext context, Widget board) {
    final kernel = context
        .dependOnInheritedWidgetOfExactType<MortiseTheme>()
        ?.notifier;
    if (kernel == null) return board;
    bool hasAny(String name) =>
        kernel.slots(name, SlotPosition.before).isNotEmpty ||
        kernel.slots(name, SlotPosition.after).isNotEmpty ||
        kernel.slots(name, SlotPosition.center).isNotEmpty ||
        kernel.slots(name, SlotPosition.replace).isNotEmpty;
    final hasTop = renderMortiseTopBottomSlots && hasAny('board.top');
    final hasBottom = renderMortiseTopBottomSlots && hasAny('board.bottom');
    final bg = kernel.slots('board', SlotPosition.background).toList();
    final overlay = kernel.slots('board', SlotPosition.overlay).toList();
    final fg = kernel.slots('board', SlotPosition.foreground).toList();

    Widget result = board;
    if (hasTop || hasBottom) {
      result = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (hasTop)
            Padding(
              key: const ValueKey<String>('mortise-slot-board-top'),
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: const MortiseSlot('board.top'),
              ),
            ),
          Expanded(child: result),
          if (hasBottom)
            Padding(
              key: const ValueKey<String>('mortise-slot-board-bottom'),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: const MortiseSlot('board.bottom'),
              ),
            ),
        ],
      );
    }
    if (bg.isEmpty && overlay.isEmpty && fg.isEmpty) return result;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        for (final v in bg.reversed) Positioned.fill(child: MortiseNode(v)),
        result,
        for (final v in overlay.reversed)
          Positioned.fill(child: IgnorePointer(child: MortiseNode(v))),
        for (final v in fg.reversed) Positioned.fill(child: MortiseNode(v)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget standard(HomeworkBoard current) =>
        ZuoyetieTokens.of(context).pack.canvas?.placesCards == true
            ? current._canvas(context)
            : current._buildStandardBoard(context);
    final base = _withMortiseBoardDecor(context, standard(this));
    final extensions = registry?.activeExtensions ?? [];
    return ThemeBackdrop(
      bindings: {
        'date': ZuoyetieDateUtils.formatDisplay(activeDate),
        'subjects': db.dayMap(activeDate).length.toString(),
        'total': db.totalCountForDate(activeDate).toString(),
      },
      child: PluginOverrideHost(
        target: 'boardView',
        fallback: pluginController == null || !extensions.any(
          (p) => p.extension!.views.isNotEmpty || p.extension!.layouts.isNotEmpty,
        ) ? base : Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, AppConstants.dockHeight + 20),
          child: ExtensionBoard(
            registry: registry!,
            controller: pluginController!,
            db: db,
            date: activeDate,
            scale: previewScale,
            open: onOpenSubject,
            hot: hotSubjectId,
            readOnly: readOnly,
            switchView: switchView,
            fallback: base,
            filtered: (updated, hot) => standard(HomeworkBoard(
              db: updated,
              activeDate: activeDate,
              previewScale: previewScale,
              onOpenSubject: onOpenSubject,
              onOpenRingPicker: onOpenRingPicker,
              onCopyYesterday: onCopyYesterday,
              onOpenOverview: onOpenOverview,
              onHideAiOrder: onHideAiOrder,
              hotSubjectId: hot ?? hotSubjectId,
              readOnly: readOnly,
              pluginBoardCards: pluginBoardCards,
              pluginCenterSlots: pluginCenterSlots,
              pluginController: pluginController,
              onPluginAction: onPluginAction,
            )),
          ),
        ),
      ),
    );
  }

  Widget _canvas(BuildContext context) {
    final order = db.aiOrder[activeDate];
    final dayMap = db.dayMap(activeDate);
    final activePluginCards = _visiblePluginCards(dayMap.length);
    final emptyCards = activePluginCards
        .where((entry) => entry.card.showWhenEmpty)
        .toList();
    return CanvasBoard(
      db: db,
      date: activeDate,
      scale: previewScale,
      open: onOpenSubject,
      hot: hotSubjectId,
      extraCards: <Widget>[
        for (final entry in activePluginCards)
          _buildPluginCardWidget(
            entry,
            (18.0 * previewScale).clamp(13.0, 28.0),
          ),
      ],
      suggestion:
          db.prefs.showAiOrder &&
              order != null &&
              dayMap.length <= 5 &&
              db.totalCountForDate(activeDate) >= 2
          ? _AiOrderSuggestionCard(order: order, fontPx: 18, compact: false)
          : null,
      empty: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            constraints: const BoxConstraints(maxWidth: 640),
            decoration: BoxDecoration(
              color: ZuoyetieTokens.of(context).surfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
            ),
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(
                  '还没有布置作业',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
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
          if (emptyCards.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  alignment: WrapAlignment.center,
                  children: <Widget>[
                    for (final entry in emptyCards)
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: 280,
                          maxWidth: 420,
                        ),
                        child: _buildPluginCardWidget(
                          entry,
                          (16.0 * previewScale).clamp(13.0, 26.0),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStandardBoard(BuildContext context) {
    final dayMap = db.dayMap(activeDate);
    final activePluginCards = _visiblePluginCards(dayMap.length);
    final mortiseCenter = _activeMortiseCenterView(context);
    final hasCenterSlot =
        mortiseCenter != null ||
        (pluginController != null && pluginCenterSlots.isNotEmpty);
    if (dayMap.isEmpty) {
      final emptyCards = activePluginCards
          .where((entry) => entry.card.showWhenEmpty)
          .toList();
      return PluginOverrideHost(
        target: 'boardEmpty',
        fallback: _EmptyBoardHero(
          db: db,
          activeDate: activeDate,
          readOnly:
              readOnly || (kIsWeb && !db.sync.enabled && !db.control.isActive),
          onOpenSubject: onOpenSubject,
          onOpenRingPicker: onOpenRingPicker,
          onCopyYesterday: onCopyYesterday,
          onOpenOverview: onOpenOverview,
          extraCards: <Widget>[
            if (hasCenterSlot)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: _buildCenterShowcaseCard(
                  context,
                  compactness: 0.92,
                  fontPx: (16.0 * previewScale).clamp(13.0, 24.0),
                  tier: 'relaxed',
                  mortiseCenter: mortiseCenter,
                ),
              ),
            for (final entry in emptyCards)
              _buildPluginCardWidget(
                entry,
                (16.0 * previewScale).clamp(13.0, 26.0),
              ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final screenScale = ZuoyetieTokens.screenScaleForWidth(width);
        final rawFontPx = 16.0 * screenScale * previewScale;
        final gutter = ZuoyetieTokens.of(context).pack
            .number('board', 'gutter', 16);

        Widget buildDefaultLayout() {
          // Match the two middle bands exactly so item counts cannot push
          // the showcase away from the geometric center of the board.
          if (hasCenterSlot && width >= 920) {
          final availH = math.max(0.0, height - AppConstants.dockHeight - 38);
          final gap = math.min(gutter,availH < 700 ? 12.0 : 20.0);
          final centered = BoardLptBalancer.balanceAroundCenter(
            dayMap: dayMap,
            subjectOrder: db.allSubjects.map((s) => s.id).toList(),
            viewportWidth: width,
            availableHeight: availH,
            baseFontPx: rawFontPx,
          );
          final effFont = (rawFontPx * centered.autoFitScale).clamp(10.0,38.0);
          final tightCards = availH < 700 || centered.totalItems >= 15;
          final centerH = availH * centered.centerMaxHeightRatio;
          final aiOrder = db.aiOrder[activeDate];
          final showAi =
              db.prefs.showAiOrder &&
              aiOrder != null &&
              dayMap.length <= 4 &&
              db.totalCountForDate(activeDate) >= 2 &&
              centered.autoFitScale >= 0.78;
          final hasRight = centered.rightColumn.isNotEmpty;
          final aiOnRight = hasRight &&
              centered.rightColumn.length <= centered.leftColumn.length;
          final pack = ZuoyetieTokens.of(context).pack;
          Widget column(int index, List<BoardCardMetric> cards) {
            final band = index >= 2;
            final units = cards.fold<double>(0, (sum, m) => sum + m.estimatedWeight);
            final bandHeight = (availH - centerH) / 2 - gap * cards.length;
            final bandFont = bandHeight / math.max(1.0, units * (tightCards ? 1.05 : 1.24));
            return _buildColumnCards(
              columnIndex: index,
              subjectMetrics: cards,
              effectiveFontPx: band ? math.min(effFont,math.max(10.0,bandFont)) : effFont,
              gutter: gap,
              tightCards: tightCards || (band && bandFont < effFont),
              fitContent: true,
              themePack: pack,
              aiOrder: showAi && index == (aiOnRight ? 1 : 0) ? aiOrder : null,
              compactAiOrder: centered.autoFitScale < 0.85,
              pluginCards: index == (hasRight ? 1 : 0) ? activePluginCards : const [],
            );
          }
          final showcase = _buildCenterShowcaseCard(
            context,
            compactness: centered.centerCompactness,
            fontPx: effFont,
            tier: centered.tier,
            mortiseCenter: mortiseCenter,
          );
          final middle = centered.above.isEmpty ? showcase : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: column(2,centered.above)),
              SizedBox(height: gap),
              SizedBox(height: centerH,child: showcase),
              SizedBox(height: gap),
              Expanded(child: column(3,centered.below)),
            ],
          );
          return Padding(
            padding: const EdgeInsets.fromLTRB(20,8,20,AppConstants.dockHeight + 30),
            child: Center(
              child: ConstrainedBox(
                key: const ValueKey('board-content-frame'),
                constraints: BoxConstraints(maxWidth: centered.maxContentWidth),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (centered.leftColumn.isNotEmpty) ...[
                      Expanded(flex: centered.sideFlex, child: column(0,centered.leftColumn)),
                      SizedBox(width: gap),
                    ],
                    Expanded(flex: centered.centerFlex,child: middle),
                    if (hasRight) ...[
                      SizedBox(width: gap),
                      Expanded(flex: centered.sideFlex,child: column(1,centered.rightColumn)),
                    ],
                  ],
                ),
              ),
            ),
          );
        }

        final aiOrder = db.aiOrder[activeDate];
        final showAiOrder =
            db.prefs.showAiOrder &&
            aiOrder != null &&
            dayMap.length <= 5 &&
            db.totalCountForDate(activeDate) >= 2;

        final layout = BoardLptBalancer.balance(
          dayMap: dayMap,
          subjectOrder: db.allSubjects.map((s) => s.id).toList(),
          viewportWidth: width,
          availableHeight: height - AppConstants.dockHeight - 40,
          baseFontPx: rawFontPx,
          includeAiOrderCard: showAiOrder,
          extraCards: <BoardExtraCardSpec>[
            for (final entry in activePluginCards)
              BoardExtraCardSpec(
                weight: entry.card.weight,
                placement: entry.card.placement,
              ),
          ],
        );

        final effectiveFontPx =
            (rawFontPx * layout.autoFitScale * layout.sparseBoost).clamp(
              12.0,
              44.0,
            );
        final compactAiOrder = layout.autoFitScale < 0.82;
        final canRenderAiOrder = showAiOrder && layout.autoFitScale >= 0.72;

        // Place AI order card in balancer-assigned lightest column
        final aiColIdx =
            layout.aiOrderColumn ?? _findLightestColumn(layout.columns);

        // Mobile / narrow viewport: exact same SubjectCard & theme visual language,
        // rendered in a natural-height scrollable single column so phones never clip!
        if (width < 680 || (hasCenterSlot && width < 920)) {
          final mobileFontPx = (15.5 * previewScale).clamp(13.0, 26.0);
          final bottomInset = MediaQuery.paddingOf(context).bottom;
          final orderedSubjects = <BoardCardMetric>[
            for (final col in layout.columns) ...col,
          ];
          final orderMap = <String, int>{
            for (var i = 0; i < db.allSubjects.length; i++)
              db.allSubjects[i].id: i,
          };
          orderedSubjects.sort(
            (a, b) => (orderMap[a.subjectId] ?? 999).compareTo(
              orderMap[b.subjectId] ?? 999,
            ),
          );
          return ListView(
            key: const ValueKey('board-content-frame'),
            padding: EdgeInsets.fromLTRB(
              12,
              6,
              12,
              AppConstants.dockHeight + bottomInset + 28,
            ),
            children: <Widget>[
              if (hasCenterSlot) ...<Widget>[
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: _buildCenterShowcaseCard(
                      context,
                      compactness: 0.76,
                      fontPx: mobileFontPx,
                      tier: 'compact',
                      mortiseCenter: mortiseCenter,
                    ),
                  ),
                ),
                SizedBox(height: gutter * 0.8),
              ],
              for (final metric in orderedSubjects) ...<Widget>[
                SubjectCard(
                  subject: db.subject(metric.subjectId)!,
                  items: metric.items,
                  fontPx: mobileFontPx,
                  style: db.displayStyle(metric.subjectId),
                  managedStyle: db.hasManagedCard(metric.subjectId),
                  bgConfig: db.displayBackground(metric.subjectId),
                  isHot: hotSubjectId == metric.subjectId,
                  showStickers: db.prefs.showCardStickers,
                  smartAvoidance: db.prefs.stickerSmartAvoidance,
                  highlightUrgentDue: db.prefs.highlightUrgentDue,
                  onTap: () => onOpenSubject(metric.subjectId),
                ),
                SizedBox(height: gutter * 0.8),
              ],
              if (canRenderAiOrder) ...<Widget>[
                PluginOverrideHost(
                  target: 'aiOrderCard',
                  fallback: _AiOrderSuggestionCard(
                    order: aiOrder,
                    fontPx: mobileFontPx,
                    compact: true,
                  ),
                ),
                SizedBox(height: gutter * 0.8),
              ],
              for (final entry in activePluginCards) ...<Widget>[
                _buildPluginCardWidget(entry, mobileFontPx),
                SizedBox(height: gutter * 0.8),
              ],
            ],
          );
        }

        if (kIsWeb) {
          return ListView(
            key: const ValueKey('board-content-frame'),
            padding: const EdgeInsets.fromLTRB(
              24,
              20,
              24,
              AppConstants.dockHeight + 40,
            ),
            children: [
              Text(
                ZuoyetieDateUtils.formatDisplay(activeDate),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: ZuoyetieTokens.of(context).onSurface,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < layout.columns.length; i++) ...[
                    if (i > 0) SizedBox(width: gutter),
                    Expanded(
                      child: Column(
                        children: [
                          for (final metric in layout.columns[i]) ...[
                            SubjectCard(
                              subject: db.subject(metric.subjectId)!,
                              items: metric.items,
                              fontPx: effectiveFontPx,
                              style: db.displayStyle(metric.subjectId),
                              managedStyle: db.hasManagedCard(metric.subjectId),
                              bgConfig: db.displayBackground(metric.subjectId),
                              isHot: hotSubjectId == metric.subjectId,
                              showStickers: db.prefs.showCardStickers,
                              smartAvoidance: db.prefs.stickerSmartAvoidance,
                              highlightUrgentDue: db.prefs.highlightUrgentDue,
                              onTap: () => onOpenSubject(metric.subjectId),
                            ),
                            SizedBox(height: gutter),
                          ],
                          if (canRenderAiOrder && aiColIdx == i)
                            _AiOrderSuggestionCard(
                              order: aiOrder,
                              fontPx: effectiveFontPx,
                              compact: compactAiOrder,
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              for (final entry in activePluginCards)
                _buildPluginCardWidget(entry, effectiveFontPx),
            ],
          );
        }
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
                      child: _buildColumnCards(
                        columnIndex: c,
                        subjectMetrics: layout.columns[c],
                        effectiveFontPx: effectiveFontPx,
                        gutter: gutter,
                        aiOrder: canRenderAiOrder && c == aiColIdx
                            ? aiOrder
                            : null,
                        compactAiOrder: compactAiOrder,
                        pluginCards: <RegisteredBoardCard>[
                          for (
                            var pIdx = 0;
                            pIdx < activePluginCards.length &&
                                pIdx < layout.extraCardColumns.length;
                            pIdx++
                          )
                            if (layout.extraCardColumns[pIdx] == c)
                              activePluginCards[pIdx],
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
        }

        final mortiseKernel = context
            .dependOnInheritedWidgetOfExactType<MortiseTheme>()
            ?.notifier;
        if (mortiseKernel != null &&
            mortiseKernel.layout('board.layout') != null) {
          final orderMap = <String, int>{
            for (var i = 0; i < db.allSubjects.length; i++)
              db.allSubjects[i].id: i,
          };
          final sortedIds = dayMap.keys.toList()
            ..sort(
              (a, b) => (orderMap[a] ?? 999).compareTo(orderMap[b] ?? 999),
            );
          final layoutFontPx = (rawFontPx * 0.92).clamp(11.0, 32.0);
          final layoutChildren = <Widget>[
            for (final sid in sortedIds)
              SubjectCard(
                subject: db.subject(sid)!,
                items: dayMap[sid]!,
                fontPx: layoutFontPx,
                style: db.displayStyle(sid),
                managedStyle: db.hasManagedCard(sid),
                bgConfig: db.displayBackground(sid),
                isHot: hotSubjectId == sid,
                fitContent: true,
                showStickers: db.prefs.showCardStickers,
                smartAvoidance: db.prefs.stickerSmartAvoidance,
                highlightUrgentDue: db.prefs.highlightUrgentDue,
                onTap: () => onOpenSubject(sid),
              ),
            if (hasCenterSlot)
              _buildCenterShowcaseCard(
                context,
                compactness: 0.88,
                fontPx: layoutFontPx,
                tier: 'relaxed',
                mortiseCenter: mortiseCenter,
              ),
          ];
          return Padding(
            padding: const EdgeInsets.fromLTRB(
              20,
              8,
              20,
              AppConstants.dockHeight + 30,
            ),
            child: MortiseLayoutHost(
              'board.layout',
              children: layoutChildren,
              fallback: (_) => buildDefaultLayout(),
            ),
          );
        }
        return buildDefaultLayout();
      },
    );
  }

  Widget _buildColumnCards({
    required int columnIndex,
    required List<BoardCardMetric> subjectMetrics,
    required double effectiveFontPx,
    required double gutter,
    required AiOrderCache? aiOrder,
    required bool compactAiOrder,
    required List<RegisteredBoardCard> pluginCards,
    bool tightCards = false,
    bool fitContent = false,
    ThemePack? themePack,
  }) {
    CardStyle resolveStyle(String subjectId) {
      final raw = db.displayStyle(subjectId) ?? CardStyle.defaultStyle;
      if (!tightCards) return raw;
      final themed = (!db.hasManagedCard(subjectId) && themePack != null)
          ? themePack.styleFor(subjectId, raw)
          : raw;
      return themed.compactLayout(
        maxPadding: 0.70,
        maxGap: 0.56,
        maxHeading: 2.0,
      );
    }

    final entries = <({int flex, Widget child})>[
      for (final metric in subjectMetrics)
        (
          flex: metric.flexWeight,
          child: SubjectCard(
            subject: db.subject(metric.subjectId)!,
            items: metric.items,
            fontPx: effectiveFontPx,
            style: resolveStyle(metric.subjectId),
            fitContent: fitContent,
            managedStyle: tightCards || db.hasManagedCard(metric.subjectId),
            bgConfig: db.displayBackground(metric.subjectId),
            isHot: hotSubjectId == metric.subjectId,
            showStickers: db.prefs.showCardStickers,
            smartAvoidance: db.prefs.stickerSmartAvoidance,
            highlightUrgentDue: db.prefs.highlightUrgentDue,
            onTap: () => onOpenSubject(metric.subjectId),
          ),
        ),
      if (aiOrder != null)
        (
          flex: 55,
          child: PluginOverrideHost(
            target: 'aiOrderCard',
            fallback: _AiOrderSuggestionCard(
              order: aiOrder,
              fontPx: effectiveFontPx,
              compact: compactAiOrder,
            ),
          ),
        ),
      for (final entry in pluginCards)
        (
          flex: entry.card.flexWeight,
          child: _buildPluginCardWidget(entry, effectiveFontPx),
        ),
    ];

    return Column(
      key: ValueKey<String>('board-col-$columnIndex'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var i = 0; i < entries.length; i++) ...<Widget>[
          Expanded(flex: entries[i].flex, child: entries[i].child),
          if (i < entries.length - 1) SizedBox(height: gutter),
        ],
      ],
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
  });

  final AiOrderCache order;
  final double fontPx;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);

    return RepaintBoundary(
      child: Container(
        padding: EdgeInsets.all(fontPx * 0.85),
        decoration: BoxDecoration(
          gradient: null,
          color: Color.alphaBlend(
            t.primary.withValues(alpha: .065),
            t.isDark ? const Color(0xff1d2927) : Colors.white,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: t.primary.withValues(alpha: 0.13),
            width: 1.0,
          ),
          boxShadow: null,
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
                        color: (t.isDark ? t.surfaceContainer : Colors.white),
                        borderRadius: BorderRadius.circular(12),
                        border: null,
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
    required this.readOnly,
    required this.onOpenSubject,
    required this.onOpenRingPicker,
    required this.onCopyYesterday,
    required this.onOpenOverview,
    this.extraCards = const <Widget>[],
  });

  final HomeworkDb db;
  final String activeDate;
  final bool readOnly;
  final ValueChanged<String> onOpenSubject;
  final VoidCallback onOpenRingPicker;
  final VoidCallback onCopyYesterday;
  final VoidCallback onOpenOverview;
  final List<Widget> extraCards;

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
                readOnly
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
                  if (!readOnly)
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
                  if (yesterdayCount > 0 && !readOnly)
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
                  if (!readOnly)
                    for (final s in db.subjects)
                      _QuickSubjectTile(
                        subject: s,
                        bookCount: db.booksOf(s.id).length,
                        onTap: () => onOpenSubject(s.id),
                      ),
                ],
              ),
              if (extraCards.isNotEmpty) ...<Widget>[
                const SizedBox(height: 26),
                Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  alignment: WrapAlignment.center,
                  children: <Widget>[
                    for (final card in extraCards)
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: 280,
                          maxWidth: 440,
                        ),
                        child: card,
                      ),
                  ],
                ),
              ],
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

/// Shared subject-card visual frame for `board.center` plugin showcase cards.
/// Mirrors `DesignedCard`'s exact radius, porcelain fill, border, and soft
/// floating shadow from the active theme pack, adding only a restrained
/// champagne-gold & warm-crimson top hairline sheen so it belongs natively
/// beside the surrounding subject cards.
class _BoardCenterShowcaseFrame extends StatelessWidget {
  const _BoardCenterShowcaseFrame({
    super.key,
    required this.padding,
    required this.child,
  });

  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final style = t.pack.styleFor('', CardStyle.defaultStyle);
    final base = style.fill == null
        ? (t.isDark ? const Color(0xff1d2927) : Colors.white)
        : Color(style.fill!);
    final radius = BorderRadius.circular(style.radius);
    final borderWidth = style.border > 0 ? style.border : 1.0;

    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          color: base,
          borderRadius: radius,
          boxShadow: <BoxShadow>[
            if (style.shadow > 0)
              BoxShadow(
                color: Colors.black.withValues(alpha: t.isDark ? 0.25 : 0.055),
                blurRadius: style.shadow,
                offset: Offset(0, style.shadow * 0.25),
              ),
          ],
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: t.outlineVariant.withValues(alpha: 0.56),
            width: borderWidth,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            // Subtle champagne-crimson festive hairline highlight along top edge
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 3.5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: <Color>[
                      Colors.transparent,
                      const Color(0xFFDFB46C).withValues(alpha: 0.68),
                      t.primary.withValues(alpha: 0.72),
                      const Color(0xFFDFB46C).withValues(alpha: 0.68),
                      Colors.transparent,
                    ],
                    stops: const <double>[0.0, 0.22, 0.50, 0.78, 1.0],
                  ),
                ),
              ),
            ),
            Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: const Alignment(0,-.68),
                colors: [t.primary.withValues(alpha: 0.095),t.primary.withValues(alpha: 0)]),
            ))),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}
