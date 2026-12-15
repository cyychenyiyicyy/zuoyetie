import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/checkin_models.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/homework_item.dart';
import '../../common/zuoyetie_snackbar.dart';

class _IndexedHomework {
  const _IndexedHomework({required this.subject, required this.item});
  final SubjectConfig subject;
  final HomeworkItem item;
}

class _SubjectGroup {
  const _SubjectGroup({required this.subject, required this.items});
  final SubjectConfig subject;
  final List<HomeworkItem> items;
}

/// Builds a plain-text daily check-in report suitable for pasting into class chat.
String buildCheckinSummaryText(HomeworkDb db, String dateKey) {
  final checkin = db.checkin;
  final display = ZuoyetieDateUtils.formatDisplay(dateKey);
  final activeCount = checkin.seatConfig.activeSeats.length;
  final leave = checkin.effectiveLeaveSeats(dateKey);
  final expected = (activeCount - leave.length).clamp(0, activeCount);
  final dayMap = db.dayMap(dateKey);

  final buf = StringBuffer('【$display 作业提交情况】\n');
  buf.writeln('应交 $expected 人（实到 $expected / $activeCount，请假 ${leave.length} 人）');
  if (leave.isNotEmpty) {
    buf.writeln('请假：${leave.map((s) => '$s号').join('、')}');
  }

  var hasItems = false;
  for (final s in db.allSubjects) {
    final list = dayMap[s.id];
    if (list == null || list.isEmpty) continue;
    if (!hasItems) {
      buf.writeln();
      hasItems = true;
    }
    for (final item in list) {
      final missing = checkin.effectiveMissingSeats(dateKey, item.id);
      final title =
          '${s.name} · ${item.book}${item.detail.isNotEmpty ? ' ${item.detail}' : ''}';
      if (missing.isEmpty) {
        buf.writeln('[已齐] $title：全员已交');
      } else {
        buf.writeln(
          '[缺交] $title：缺交 ${missing.length} 人（${missing.map((n) => '$n号').join('、')}）',
        );
      }
    }
  }
  if (!hasItems) {
    buf.writeln('当日暂无作业项');
  }
  return buf.toString().trimRight();
}

/// Classroom big-screen Check-In Workspace:
/// - Default view: clean, high-contrast full-screen Overview readable from the back row,
///   with ZERO buttons at the unreachable top edge.
/// - Registration panel: anchored strictly to the lower reachable half of the screen,
///   with target switching tabs and actions along the bottom-most edge.
class CheckinBoard extends ConsumerStatefulWidget {
  const CheckinBoard({
    super.key,
    required this.editing,
    required this.onEditingChanged,
    required this.onOpenSeatSettings,
    required this.onSwitchToBoard,
    required this.readOnly,
  });

  final bool editing;
  final ValueChanged<bool> onEditingChanged;
  final VoidCallback onOpenSeatSettings;
  final VoidCallback onSwitchToBoard;
  final bool readOnly;

  @override
  ConsumerState<CheckinBoard> createState() => _CheckinBoardState();
}

class _CheckinBoardState extends ConsumerState<CheckinBoard> {
  /// `null` means editing Leave seats; otherwise the active homework itemId.
  String? _activeItemId;
  bool _pickingLeave = false;

  List<_SubjectGroup> _groupItems(HomeworkDb db, String dateKey) {
    final dayMap = db.dayMap(dateKey);
    final groups = <_SubjectGroup>[];
    for (final s in db.allSubjects) {
      final list = dayMap[s.id];
      if (list == null || list.isEmpty) continue;
      groups.add(_SubjectGroup(subject: s, items: list));
    }
    return groups;
  }

  List<_IndexedHomework> _flattenGroups(List<_SubjectGroup> groups) => [
    for (final g in groups)
      for (final item in g.items)
        _IndexedHomework(subject: g.subject, item: item),
  ];

  void _openItemEditor(String itemId) {
    if (widget.readOnly) return;
    setState(() {
      _pickingLeave = false;
      _activeItemId = itemId;
    });
    if (!widget.editing) widget.onEditingChanged(true);
  }

  void _openLeaveEditor() {
    if (widget.readOnly) return;
    setState(() => _pickingLeave = true);
    if (!widget.editing) widget.onEditingChanged(true);
  }

  @override
  Widget build(BuildContext context) {
    final hw = ref.watch(homeworkControllerProvider);
    final t = ZuoyetieTokens.of(context);
    final db = hw.db;
    final dateKey = hw.activeDate;
    final checkin = db.checkin;
    final cfg = checkin.seatConfig;
    final activeSeats = cfg.activeSeats;
    final leaveSeats = checkin.effectiveLeaveSeats(dateKey);
    final leaveSet = leaveSeats.toSet();
    final groups = _groupItems(db, dateKey);
    final flatItems = _flattenGroups(groups);

    // Ensure active target stays valid when date changes
    _IndexedHomework? activeEntry;
    if (flatItems.isNotEmpty) {
      final idx = flatItems.indexWhere((e) => e.item.id == _activeItemId);
      activeEntry = idx >= 0 ? flatItems[idx] : flatItems.first;
    }
    final isEditingLeave = _pickingLeave || activeEntry == null;

    var totalMissing = 0;
    var allDoneCount = 0;
    for (final entry in flatItems) {
      final m = checkin.effectiveMissingSeats(dateKey, entry.item.id);
      if (m.isEmpty) {
        allDoneCount++;
      } else {
        totalMissing += m.length;
      }
    }
    final expectedCount = (activeSeats.length - leaveSeats.length).clamp(
      0,
      activeSeats.length,
    );
    final showPanel = widget.editing && !widget.readOnly;

    return Stack(
      children: <Widget>[
        // Layer 1: Full-Screen Classroom Big-Screen Viewing Overview
        // (Zero interactive buttons in the top header; comfortable big typography!)
        Positioned.fill(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              10,
              24,
              showPanel ? 24 : AppConstants.dockHeight + 28,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Pure Display Header (No unreachable top buttons!)
                RepaintBoundary(
                  child: _DisplayHeader(
                    dateKey: dateKey,
                    expectedCount: expectedCount,
                    activeCount: activeSeats.length,
                    leaveSeats: leaveSeats,
                    totalMissing: totalMissing,
                    itemCount: flatItems.length,
                    allDoneCount: allDoneCount,
                  ),
                ),
                const SizedBox(height: 16),

                // Main Spacious Multi-Column Classroom Overview Cards
                Expanded(
                  child: flatItems.isEmpty
                      ? _EmptyCheckinOverview(
                          dateKey: dateKey,
                          leaveSeats: leaveSeats,
                          onSwitchToBoard: widget.onSwitchToBoard,
                          onOpenLeave: widget.readOnly
                              ? null
                              : _openLeaveEditor,
                        )
                      : LayoutBuilder(
                          builder: (context, bounds) {
                            final cols = bounds.maxWidth >= 1120
                                ? math.min(3, groups.length)
                                : bounds.maxWidth >= 700
                                ? math.min(2, groups.length)
                                : 1;
                            final columns = List<List<_SubjectGroup>>.generate(
                              cols,
                              (_) => <_SubjectGroup>[],
                            );
                            final heights = List<int>.filled(cols, 0);
                            for (final g in groups) {
                              var best = 0;
                              for (var i = 1; i < cols; i++) {
                                if (heights[i] < heights[best]) best = i;
                              }
                              columns[best].add(g);
                              heights[best] += g.items.length + 1;
                            }

                            return SingleChildScrollView(
                              padding: EdgeInsets.only(
                                bottom: showPanel ? 420 : 12,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  for (var c = 0; c < cols; c++) ...[
                                    if (c > 0) const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: <Widget>[
                                          for (final g in columns[c]) ...[
                                            _SubjectOverviewCard(
                                              group: g,
                                              dateKey: dateKey,
                                              checkin: checkin,
                                              activeItemId: showPanel &&
                                                      !isEditingLeave
                                                  ? activeEntry?.item.id
                                                  : null,
                                              readOnly: widget.readOnly,
                                              onTapItem: _openItemEditor,
                                            ),
                                            const SizedBox(height: 16),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),

        // Layer 2: Soft Tap-Outside Backdrop when Lower Registration Panel is Open
        if (showPanel)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => widget.onEditingChanged(false),
              child: ColoredBox(
                color: Colors.black.withValues(alpha: t.isDark ? 0.36 : 0.16),
              ),
            ),
          ),

        // Layer 3: Lower-Half Reachable Touch Registration Drawer
        // Anchored right above the bottom dock so EVERYTHING is within easy hand reach!
        if (showPanel)
          Positioned(
            left: 24,
            right: 24,
            bottom: AppConstants.dockHeight + 24,
            child: _LowerReachRegistrationPanel(
              dateKey: dateKey,
              flatItems: flatItems,
              activeEntry: activeEntry,
              isEditingLeave: isEditingLeave,
              checkin: checkin,
              activeSeats: activeSeats,
              excludedCount: cfg.excludedSeats.length,
              leaveSeats: leaveSeats,
              leaveSet: leaveSet,
              onSelectLeave: () => setState(() => _pickingLeave = true),
              onSelectItem: (id) => setState(() {
                _pickingLeave = false;
                _activeItemId = id;
              }),
              onClose: () => widget.onEditingChanged(false),
              onOpenSeatSettings: widget.onOpenSeatSettings,
            ),
          ),
      ],
    );
  }
}

/// Pure Display Header at the top of the screen: high-readability for back-row students,
/// intentionally containing ZERO buttons so nobody has to stretch to the top of the whiteboard.
class _DisplayHeader extends StatelessWidget {
  const _DisplayHeader({
    required this.dateKey,
    required this.expectedCount,
    required this.activeCount,
    required this.leaveSeats,
    required this.totalMissing,
    required this.itemCount,
    required this.allDoneCount,
  });

  final String dateKey;
  final int expectedCount;
  final int activeCount;
  final List<int> leaveSeats;
  final int totalMissing;
  final int itemCount;
  final int allDoneCount;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final rel = ZuoyetieDateUtils.relativeBadge(dateKey);
    final allClear = itemCount > 0 && totalMissing == 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
      decoration: BoxDecoration(
        color: t.surfaceContainer,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: t.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 16,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              // Big readable date + title
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: t.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      rel,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: t.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${ZuoyetieDateUtils.formatDisplay(dateKey)}  ·  作业提交情况',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: t.onSurface,
                    ),
                  ),
                ],
              ),

              // Big high-contrast summary metrics
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: <Widget>[
                  _MetricChip(
                    label: '应交',
                    value: '$expectedCount/$activeCount',
                    color: t.primary,
                  ),
                  _MetricChip(
                    label: '请假',
                    value: '${leaveSeats.length} 人',
                    color: const Color(0xFFC47A00),
                  ),
                  _MetricChip(
                    label: allClear ? '状态' : '缺交',
                    value: allClear ? '全班交齐' : '$totalMissing 人次',
                    color: allClear || totalMissing == 0
                        ? const Color(0xFF2E9E5B)
                        : t.error,
                  ),
                ],
              ),
            ],
          ),

          // Prominent Leave Strip (readable from back row when anyone is on leave)
          if (leaveSeats.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFD48806).withValues(
                  alpha: t.isDark ? 0.22 : 0.11,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.event_busy_rounded,
                    size: 18,
                    color: Color(0xFFC47A00),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    '请假人员：',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFB06D00),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: <Widget>[
                        for (final seat in leaveSeats)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFD48806).withValues(
                                alpha: t.isDark ? 0.35 : 0.20,
                              ),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '$seat号',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: t.isDark
                                    ? const Color(0xFFFFDA91)
                                    : const Color(0xFF8A5300),
                                fontFeatures: const <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Large, spacious subject card designed for back-row legibility on a classroom screen.
class _SubjectOverviewCard extends StatelessWidget {
  const _SubjectOverviewCard({
    required this.group,
    required this.dateKey,
    required this.checkin,
    required this.activeItemId,
    required this.readOnly,
    required this.onTapItem,
  });

  final _SubjectGroup group;
  final String dateKey;
  final CheckinData checkin;
  final String? activeItemId;
  final bool readOnly;
  final ValueChanged<String> onTapItem;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final accent = group.subject.accentForTheme(t.themeId);
    var subjectMissingTotal = 0;
    for (final item in group.items) {
      subjectMissingTotal +=
          checkin.effectiveMissingSeats(dateKey, item.id).length;
    }

    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: t.surfaceContainer,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: t.outlineVariant.withValues(alpha: 0.7)),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: t.isDark ? 0.22 : 0.05),
              blurRadius: 14,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Subject Header
            Row(
              children: <Widget>[
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(group.subject.icon, color: accent, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    group.subject.name,
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      color: accent,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: subjectMissingTotal == 0
                        ? const Color(0xFF2E9E5B).withValues(alpha: 0.14)
                        : t.error.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    subjectMissingTotal == 0
                        ? '已交齐'
                        : '缺交 $subjectMissingTotal 人次',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: subjectMissingTotal == 0
                          ? const Color(0xFF2E9E5B)
                          : t.error,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 14),

            // Homework Items inside this Subject
            for (var i = 0; i < group.items.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              Builder(
                builder: (context) {
                  final item = group.items[i];
                  final missing = checkin.effectiveMissingSeats(
                    dateKey,
                    item.id,
                  );
                  final selected = activeItemId == item.id;
                  return Material(
                    color: selected
                        ? accent.withValues(alpha: t.isDark ? 0.22 : 0.11)
                        : t.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      key: ValueKey('checkin-overview-item-${item.id}'),
                      onTap: readOnly ? null : () => onTapItem(item.id),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: selected
                                ? accent
                                : t.outlineVariant.withValues(alpha: 0.45),
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    '${item.book}${item.detail.isNotEmpty ? '  ${item.detail}' : ''}',
                                    style: TextStyle(
                                      fontSize: 17.5,
                                      fontWeight: FontWeight.w800,
                                      color: t.onSurface,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (missing.isEmpty)
                                  const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Icon(
                                        Icons.check_circle_rounded,
                                        size: 18,
                                        color: Color(0xFF2E9E5B),
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        '全员已交',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF2E9E5B),
                                        ),
                                      ),
                                    ],
                                  )
                                else
                                  Text(
                                    '缺 ${missing.length} 人',
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w900,
                                      color: t.error,
                                    ),
                                  ),
                              ],
                            ),
                            if (missing.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: <Widget>[
                                  for (final seat in missing)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: t.error.withValues(
                                          alpha: t.isDark ? 0.28 : 0.13,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '$seat号',
                                        style: TextStyle(
                                          fontSize: 16.5,
                                          fontWeight: FontWeight.w900,
                                          color: t.isDark
                                              ? const Color(0xFFFFB4AB)
                                              : t.error,
                                          fontFeatures: const <FontFeature>[
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Lower-Half Reachable Touch Registration Drawer:
/// - Positioned at the lower 55-60% of the screen (comfortable reach on wall-mounted whiteboards).
/// - All switching pills (请假 / 各科作业) and Clear/Done buttons sit along the VERY BOTTOM row!
class _LowerReachRegistrationPanel extends ConsumerWidget {
  const _LowerReachRegistrationPanel({
    required this.dateKey,
    required this.flatItems,
    required this.activeEntry,
    required this.isEditingLeave,
    required this.checkin,
    required this.activeSeats,
    required this.excludedCount,
    required this.leaveSeats,
    required this.leaveSet,
    required this.onSelectLeave,
    required this.onSelectItem,
    required this.onClose,
    required this.onOpenSeatSettings,
  });

  final String dateKey;
  final List<_IndexedHomework> flatItems;
  final _IndexedHomework? activeEntry;
  final bool isEditingLeave;
  final CheckinData checkin;
  final List<int> activeSeats;
  final int excludedCount;
  final List<int> leaveSeats;
  final Set<int> leaveSet;
  final VoidCallback onSelectLeave;
  final ValueChanged<String> onSelectItem;
  final VoidCallback onClose;
  final VoidCallback onOpenSeatSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final t = ZuoyetieTokens.of(context);
    final screenH = MediaQuery.sizeOf(context).height;
    final panelHeight = (screenH * 0.56).clamp(360.0, 520.0);

    final activeItem = activeEntry?.item;
    final missingSeats = activeItem != null
        ? checkin.effectiveMissingSeats(dateKey, activeItem.id)
        : const <int>[];
    final missingSet = missingSeats.toSet();

    return RepaintBoundary(
      child: Material(
        key: const ValueKey('checkin-lower-panel'),
        color: t.surface,
        elevation: 20,
        shadowColor: Colors.black.withValues(alpha: t.isDark ? 0.55 : 0.24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(color: t.outlineVariant.withValues(alpha: 0.8)),
        ),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: panelHeight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Top Info Strip of Lower Panel (read-only status + legend, no buttons!)
                Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isEditingLeave
                            ? const Color(0xFFD48806).withValues(alpha: 0.16)
                            : t.error.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        isEditingLeave ? '正在登记请假' : '正在登记缺交',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: isEditingLeave
                              ? const Color(0xFFB57104)
                              : t.error,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isEditingLeave
                            ? (leaveSeats.isEmpty
                                  ? '点击下方座位号标记今日请假'
                                  : '已请假 ${leaveSeats.length} 人：${leaveSeats.map((s) => '$s号').join('、')}')
                            : '${activeEntry!.subject.name} · ${activeItem!.book}${activeItem.detail.isNotEmpty ? ' ${activeItem.detail}' : ''}'
                                  '${missingSeats.isEmpty ? '（全员已交）' : ' · 缺 ${missingSeats.length} 人：${missingSeats.map((s) => '$s号').join('、')}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: t.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    _MiniLegend(
                      color: t.error,
                      label: '缺交',
                    ),
                    const SizedBox(width: 10),
                    const _MiniLegend(
                      color: Color(0xFFD48806),
                      label: '请假',
                    ),
                    if (excludedCount > 0) ...[
                      const SizedBox(width: 10),
                      Text(
                        '已跳过 $excludedCount 座',
                        style: TextStyle(
                          fontSize: 12,
                          color: t.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 12),

                // Big Touch-Friendly Seat Number Grid (middle of lower half)
                Expanded(
                  child: activeSeats.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              const Text('当前所有座位均已排除，请先调整座位设置'),
                              const SizedBox(height: 10),
                              FilledButton.tonal(
                                onPressed: onOpenSeatSettings,
                                child: const Text('打开座位设置'),
                              ),
                            ],
                          ),
                        )
                      : LayoutBuilder(
                          builder: (context, gridBounds) {
                            final cols = (gridBounds.maxWidth / 92)
                                .floor()
                                .clamp(6, 12);
                            return GridView.builder(
                              itemCount: activeSeats.length,
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: cols,
                                    mainAxisSpacing: 8,
                                    crossAxisSpacing: 8,
                                    childAspectRatio: 1.55,
                                  ),
                              itemBuilder: (context, idx) {
                                final seat = activeSeats[idx];
                                final isLeave = leaveSet.contains(seat);
                                final isMissing =
                                    !isEditingLeave &&
                                    !isLeave &&
                                    missingSet.contains(seat);
                                return _TouchSeatTile(
                                  key: ValueKey('seat-tile-$seat'),
                                  seat: seat,
                                  isLeave: isLeave,
                                  isMissing: isMissing,
                                  onTap: () {
                                    if (isEditingLeave) {
                                      ctrl.toggleLeaveSeat(dateKey, seat);
                                    } else if (isLeave) {
                                      showZuoyetieSnackBar(
                                        context,
                                        '$seat号已请假，点左下角「请假」可修改',
                                        duration: const Duration(seconds: 2),
                                      );
                                    } else if (activeItem != null) {
                                      ctrl.toggleMissingSeat(
                                        dateKey,
                                        activeItem.id,
                                        seat,
                                      );
                                    }
                                  },
                                );
                              },
                            );
                          },
                        ),
                ),

                const SizedBox(height: 12),

                // Bottom-Most Reachable Strip: Target Switcher Pills + Clear + Done
                SizedBox(
                  height: 48,
                  child: Row(
                    children: <Widget>[
                      // Scrollable target pills (请假 + every homework item)
                      Expanded(
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: <Widget>[
                            _BottomTargetPill(
                              key: const ValueKey('checkin-leave-tab'),
                              label: leaveSeats.isEmpty
                                  ? '请假登记'
                                  : '请假 (${leaveSeats.length})',
                              icon: Icons.event_busy_rounded,
                              accent: const Color(0xFFD48806),
                              selected: isEditingLeave,
                              onTap: onSelectLeave,
                            ),
                            for (final entry in flatItems) ...[
                              const SizedBox(width: 8),
                              Builder(
                                builder: (context) {
                                  final m = checkin.effectiveMissingSeats(
                                    dateKey,
                                    entry.item.id,
                                  );
                                  final accent = entry.subject.accentForTheme(
                                    t.themeId,
                                  );
                                  return _BottomTargetPill(
                                    key: ValueKey(
                                      'checkin-target-${entry.item.id}',
                                    ),
                                    label:
                                        '${entry.subject.name} · ${entry.item.book}'
                                        '${m.isEmpty ? '' : ' (${m.length})'}',
                                    icon: entry.subject.icon,
                                    accent: accent,
                                    selected:
                                        !isEditingLeave &&
                                        activeItem?.id == entry.item.id,
                                    onTap: () => onSelectItem(entry.item.id),
                                  );
                                },
                              ),
                            ],
                          ],
                        ),
                      ),

                      const SizedBox(width: 12),

                      // Clear current target (only shown when non-empty)
                      if (isEditingLeave && leaveSeats.isNotEmpty)
                        TextButton(
                          onPressed: () => ctrl.clearLeaveForDay(dateKey),
                          child: const Text('清空请假'),
                        )
                      else if (!isEditingLeave &&
                          activeItem != null &&
                          missingSeats.isNotEmpty)
                        TextButton(
                          onPressed: () =>
                              ctrl.clearMissingForItem(dateKey, activeItem.id),
                          child: const Text('标为已齐'),
                        ),

                      const SizedBox(width: 6),

                      // Primary Done button at easiest bottom-right corner
                      FilledButton.icon(
                        key: const ValueKey('checkin-panel-done'),
                        onPressed: onClose,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(106, 46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.check_rounded, size: 19),
                        label: const Text(
                          '完成',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyCheckinOverview extends StatelessWidget {
  const _EmptyCheckinOverview({
    required this.dateKey,
    required this.leaveSeats,
    required this.onSwitchToBoard,
    this.onOpenLeave,
  });

  final String dateKey;
  final List<int> leaveSeats;
  final VoidCallback onSwitchToBoard;
  final VoidCallback? onOpenLeave;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.assignment_turned_in_outlined,
            size: 56,
            color: t.onSurfaceVariant.withValues(alpha: 0.45),
          ),
          const SizedBox(height: 14),
          Text(
            '${ZuoyetieDateUtils.formatDisplay(dateKey)} 暂无作业可登记',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: t.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '可在左下角切换日期，或切回看板添加作业',
            style: TextStyle(fontSize: 14, color: t.onSurfaceVariant),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            children: <Widget>[
              if (onOpenLeave != null)
                OutlinedButton.icon(
                  onPressed: onOpenLeave,
                  icon: const Icon(Icons.event_busy_rounded, size: 18),
                  label: Text(
                    leaveSeats.isEmpty
                        ? '登记请假'
                        : '请假 (${leaveSeats.length})',
                  ),
                ),
              FilledButton.tonalIcon(
                onPressed: onSwitchToBoard,
                icon: const Icon(Icons.dashboard_rounded, size: 18),
                label: const Text('切回看板模式'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TouchSeatTile extends StatelessWidget {
  const _TouchSeatTile({
    super.key,
    required this.seat,
    required this.isLeave,
    required this.isMissing,
    required this.onTap,
  });

  final int seat;
  final bool isLeave;
  final bool isMissing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final Color bg;
    final Color border;
    final Color fg;
    final String? cornerTag;

    if (isLeave) {
      bg = const Color(0xFFD48806).withValues(alpha: t.isDark ? 0.34 : 0.18);
      border = const Color(0xFFD48806);
      fg = t.isDark ? const Color(0xFFFFD584) : const Color(0xFF8C5300);
      cornerTag = '假';
    } else if (isMissing) {
      bg = t.error;
      border = t.error;
      fg = Colors.white;
      cornerTag = '缺';
    } else {
      bg = t.surfaceContainerLow;
      border = t.outlineVariant.withValues(alpha: 0.72);
      fg = t.onSurface;
      cornerTag = null;
    }

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: border,
              width: (isLeave || isMissing) ? 1.8 : 1.0,
            ),
          ),
          child: Stack(
            children: <Widget>[
              Center(
                child: Text(
                  '$seat',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: (isLeave || isMissing)
                        ? FontWeight.w900
                        : FontWeight.w700,
                    color: fg,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
              if (cornerTag != null)
                Positioned(
                  right: 6,
                  top: 3,
                  child: Text(
                    cornerTag,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: isMissing
                          ? Colors.white.withValues(alpha: 0.92)
                          : fg,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomTargetPill extends StatelessWidget {
  const _BottomTargetPill({
    super.key,
    required this.label,
    required this.icon,
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Material(
      color: selected ? accent : t.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? accent : t.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 17,
                color: selected ? Colors.white : accent,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : t.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: color,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniLegend extends StatelessWidget {
  const _MiniLegend({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: t.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
