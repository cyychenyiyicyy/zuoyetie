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

/// Classroom big-screen Check-In Workspace (native full-page design, no floating popup overlay):
/// - Default view (`!editing`): clean, high-contrast full-screen Overview readable from the back row,
///   with ZERO buttons at the unreachable top edge.
/// - Registration view (`editing`): full-page clean M3 workspace matching the rest of the app,
///   with a pure display-only top banner (zero top buttons) and all interactive controls
///   positioned in the lower reachable zone of a classroom whiteboard.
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
    final db = hw.db;
    final dateKey = hw.activeDate;
    final checkin = db.checkin;
    final cfg = checkin.seatConfig;
    final activeSeats = cfg.activeSeats;
    final leaveSeats = checkin.effectiveLeaveSeats(dateKey);
    final leaveSet = leaveSeats.toSet();
    final groups = _groupItems(db, dateKey);
    final flatItems = _flattenGroups(groups);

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
    final showRegisterPage = widget.editing && !widget.readOnly;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        24,
        10,
        24,
        AppConstants.dockHeight + 28,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Pure Display Header (shared calm top bar, ZERO unreachable top buttons!)
          RepaintBoundary(
            child: _DisplayHeader(
              dateKey: dateKey,
              expectedCount: expectedCount,
              activeCount: activeSeats.length,
              leaveSeats: leaveSeats,
              totalMissing: totalMissing,
              itemCount: flatItems.length,
              allDoneCount: allDoneCount,
              registeringTitle: showRegisterPage
                  ? (isEditingLeave
                        ? '请假人员登记'
                        : '${activeEntry.subject.name} · ${activeEntry.item.book}'
                              '${activeEntry.item.detail.isNotEmpty ? ' ${activeEntry.item.detail}' : ''}')
                  : null,
            ),
          ),
          const SizedBox(height: 16),

          Expanded(
            child: showRegisterPage
                ? _FullPageRegisterView(
                    key: const ValueKey('checkin-register-page'),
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
                    onFinish: () => widget.onEditingChanged(false),
                    onOpenSeatSettings: widget.onOpenSeatSettings,
                  )
                : flatItems.isEmpty
                ? _EmptyCheckinOverview(
                    dateKey: dateKey,
                    leaveSeats: leaveSeats,
                    onSwitchToBoard: widget.onSwitchToBoard,
                    onOpenLeave: widget.readOnly ? null : _openLeaveEditor,
                  )
                : _OverviewGrid(
                    groups: groups,
                    dateKey: dateKey,
                    checkin: checkin,
                    readOnly: widget.readOnly,
                    onTapItem: _openItemEditor,
                  ),
          ),
        ],
      ),
    );
  }
}

/// Pure Display Header at the top of the screen: high-readability for back-row students,
/// intentionally containing ZERO buttons so nobody has to stretch to the top edge.
class _DisplayHeader extends StatelessWidget {
  const _DisplayHeader({
    required this.dateKey,
    required this.expectedCount,
    required this.activeCount,
    required this.leaveSeats,
    required this.totalMissing,
    required this.itemCount,
    required this.allDoneCount,
    this.registeringTitle,
  });

  final String dateKey;
  final int expectedCount;
  final int activeCount;
  final List<int> leaveSeats;
  final int totalMissing;
  final int itemCount;
  final int allDoneCount;
  final String? registeringTitle;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final rel = ZuoyetieDateUtils.relativeBadge(dateKey);
    final allClear = itemCount > 0 && totalMissing == 0;
    final isRegistering = registeringTitle != null;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 22,
        vertical: isRegistering ? 12 : 16,
      ),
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
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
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
                      isRegistering ? '登记中' : rel,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: t.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    isRegistering
                        ? '${ZuoyetieDateUtils.formatDisplay(dateKey)}  ·  $registeringTitle'
                        : '${ZuoyetieDateUtils.formatDisplay(dateKey)}  ·  作业提交情况',
                    style: TextStyle(
                      fontSize: isRegistering ? 19 : 22,
                      fontWeight: FontWeight.w900,
                      color: t.onSurface,
                    ),
                  ),
                ],
              ),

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

          if (!isRegistering && leaveSeats.isNotEmpty) ...[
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

/// Multi-column classroom overview grid (default view).
class _OverviewGrid extends StatelessWidget {
  const _OverviewGrid({
    required this.groups,
    required this.dateKey,
    required this.checkin,
    required this.readOnly,
    required this.onTapItem,
  });

  final List<_SubjectGroup> groups;
  final String dateKey;
  final CheckinData checkin;
  final bool readOnly;
  final ValueChanged<String> onTapItem;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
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
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (var c = 0; c < cols; c++) ...[
                if (c > 0) const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final g in columns[c]) ...[
                        _SubjectOverviewCard(
                          group: g,
                          dateKey: dateKey,
                          checkin: checkin,
                          readOnly: readOnly,
                          onTapItem: onTapItem,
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
    );
  }
}

/// Native Full-Page Registration Workspace (clean M3 surface, zero modal shadow,
/// with seat grid comfortably centered-low and all action/switching buttons anchored at the bottom).
class _FullPageRegisterView extends ConsumerWidget {
  const _FullPageRegisterView({
    super.key,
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
    required this.onFinish,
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
  final VoidCallback onFinish;
  final VoidCallback onOpenSeatSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final t = ZuoyetieTokens.of(context);
    final activeItem = activeEntry?.item;
    final missingSeats = activeItem != null
        ? checkin.effectiveMissingSeats(dateKey, activeItem.id)
        : const <int>[];
    final missingSet = missingSeats.toSet();
    final currentIdx = activeItem == null
        ? -1
        : flatItems.indexWhere((e) => e.item.id == activeItem.id);

    return LayoutBuilder(
      builder: (context, bounds) {
        final wide = bounds.maxWidth >= 860;

        // Left pane: Clean list of Leave + Homework items, aligned to bottom reach
        final selectorPane = RepaintBoundary(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: t.surfaceContainer,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: t.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Push interactive list comfortably toward the middle/lower half when short
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: <Widget>[
                      // Leave selector card
                      _RegisterListCard(
                        key: const ValueKey('checkin-leave-tab'),
                        icon: Icons.event_busy_rounded,
                        badgeLabel: '请假',
                        title: '请假人员登记',
                        statusText: leaveSeats.isEmpty
                            ? '无人请假'
                            : '请假 ${leaveSeats.length} 人',
                        statusColor: const Color(0xFFB57104),
                        accent: const Color(0xFFD48806),
                        selected: isEditingLeave,
                        seats: leaveSeats,
                        seatColor: const Color(0xFFD48806),
                        onTap: onSelectLeave,
                      ),
                      const SizedBox(height: 10),
                      for (final entry in flatItems) ...[
                        Builder(
                          builder: (context) {
                            final m = checkin.effectiveMissingSeats(
                              dateKey,
                              entry.item.id,
                            );
                            final accent = entry.subject.accentForTheme(
                              t.themeId,
                            );
                            return _RegisterListCard(
                              key: ValueKey('checkin-target-${entry.item.id}'),
                              icon: entry.subject.icon,
                              badgeLabel: entry.subject.name,
                              title:
                                  '${entry.item.book}${entry.item.detail.isNotEmpty ? '  ${entry.item.detail}' : ''}',
                              statusText: m.isEmpty ? '已齐' : '缺交 ${m.length}',
                              statusColor: m.isEmpty
                                  ? const Color(0xFF2E9E5B)
                                  : t.error,
                              accent: accent,
                              selected:
                                  !isEditingLeave &&
                                  activeItem?.id == entry.item.id,
                              seats: m,
                              seatColor: t.error,
                              onTap: () => onSelectItem(entry.item.id),
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

        // Right pane: Spacious Seat Matrix + Bottom-Anchored Reachable Action Bar
        final seatPane = RepaintBoundary(
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
            decoration: BoxDecoration(
              color: t.surfaceContainer,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: t.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Lightweight read-only legend strip (ZERO buttons at top!)
                Row(
                  children: <Widget>[
                    Text(
                      isEditingLeave
                          ? '点选座位号标记今日请假'
                          : '点选座位号登记缺交',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: t.onSurface,
                      ),
                    ),
                    const Spacer(),
                    _MiniLegend(
                      color: t.surfaceContainerLow,
                      borderColor: t.outlineVariant,
                      label: isEditingLeave ? '在校' : '已交',
                    ),
                    if (!isEditingLeave) ...[
                      const SizedBox(width: 12),
                      _MiniLegend(
                        color: t.error,
                        borderColor: t.error,
                        label: '缺交 (${missingSeats.length})',
                      ),
                    ],
                    const SizedBox(width: 12),
                    _MiniLegend(
                      color: const Color(0xFFD48806),
                      borderColor: const Color(0xFFD48806),
                      label: '请假 (${leaveSeats.length})',
                    ),
                    if (excludedCount > 0) ...[
                      const SizedBox(width: 12),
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

                const SizedBox(height: 14),

                // Seat Grid aligned comfortably toward lower-center reach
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
                      : Align(
                          alignment: Alignment.bottomCenter,
                          child: LayoutBuilder(
                            builder: (context, gridBounds) {
                              final cols = (gridBounds.maxWidth / 82)
                                  .floor()
                                  .clamp(5, 10);
                              return GridView.builder(
                                shrinkWrap: true,
                                itemCount: activeSeats.length,
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: cols,
                                      mainAxisSpacing: 9,
                                      crossAxisSpacing: 9,
                                      childAspectRatio: 1.32,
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
                                          '$seat号已标记请假，可在左侧「请假人员登记」调整',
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
                ),

                const SizedBox(height: 14),

                // Bottom-Most Reachable Action Strip (only essential actions!)
                Container(
                  key: const ValueKey('checkin-bottom-actions'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: t.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          isEditingLeave
                              ? (leaveSeats.isEmpty
                                    ? '当前无人请假'
                                    : '已请假 ${leaveSeats.length} 人：${leaveSeats.map((s) => '$s号').join('、')}')
                              : (missingSeats.isEmpty
                                    ? '本项作业全员已交'
                                    : '缺交 ${missingSeats.length} 人：${missingSeats.map((s) => '$s号').join('、')}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: isEditingLeave
                                ? const Color(0xFFB57104)
                                : (missingSeats.isEmpty
                                      ? const Color(0xFF2E9E5B)
                                      : t.error),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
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
                      if (flatItems.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        if (isEditingLeave)
                          FilledButton.tonal(
                            onPressed: () =>
                                onSelectItem(flatItems.first.item.id),
                            child: const Text('登记作业 →'),
                          )
                        else if (currentIdx >= 0 &&
                            currentIdx < flatItems.length - 1)
                          FilledButton.tonal(
                            onPressed: () =>
                                onSelectItem(flatItems[currentIdx + 1].item.id),
                            child: const Text('下一项 →'),
                          )
                        else
                          FilledButton.tonal(
                            key: const ValueKey('checkin-panel-done'),
                            onPressed: onFinish,
                            child: const Text('查看总览'),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                width: (bounds.maxWidth * 0.31).clamp(300.0, 390.0),
                child: selectorPane,
              ),
              const SizedBox(width: 16),
              Expanded(child: seatPane),
            ],
          );
        }

        return Column(
          children: <Widget>[
            Expanded(flex: 3, child: seatPane),
            const SizedBox(height: 12),
            SizedBox(height: 170, child: selectorPane),
          ],
        );
      },
    );
  }
}

class _RegisterListCard extends StatelessWidget {
  const _RegisterListCard({
    super.key,
    required this.icon,
    required this.badgeLabel,
    required this.title,
    required this.statusText,
    required this.statusColor,
    required this.accent,
    required this.selected,
    required this.seats,
    required this.seatColor,
    required this.onTap,
  });

  final IconData icon;
  final String badgeLabel;
  final String title;
  final String statusText;
  final Color statusColor;
  final Color accent;
  final bool selected;
  final List<int> seats;
  final Color seatColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Material(
      color: selected
          ? accent.withValues(alpha: t.isDark ? 0.22 : 0.12)
          : t.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? accent
                  : t.outlineVariant.withValues(alpha: 0.55),
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(icon, size: 13, color: accent),
                        const SizedBox(width: 4),
                        Text(
                          badgeLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: t.onSurface,
                ),
              ),
              if (seats.isNotEmpty) ...[
                const SizedBox(height: 7),
                Wrap(
                  spacing: 5,
                  runSpacing: 5,
                  children: <Widget>[
                    for (final s in seats)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: seatColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$s号',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: seatColor,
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
  }
}

/// Large, spacious subject card designed for back-row legibility on a classroom screen.
class _SubjectOverviewCard extends StatelessWidget {
  const _SubjectOverviewCard({
    required this.group,
    required this.dateKey,
    required this.checkin,
    required this.readOnly,
    required this.onTapItem,
  });

  final _SubjectGroup group;
  final String dateKey;
  final CheckinData checkin;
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
            for (var i = 0; i < group.items.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              Builder(
                builder: (context) {
                  final item = group.items[i];
                  final missing = checkin.effectiveMissingSeats(
                    dateKey,
                    item.id,
                  );
                  return Material(
                    color: t.surfaceContainerLow,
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
                            color: t.outlineVariant.withValues(alpha: 0.45),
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
  const _MiniLegend({
    required this.color,
    required this.borderColor,
    required this.label,
  });

  final Color color;
  final Color borderColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3.5),
            border: Border.all(color: borderColor),
          ),
        ),
        const SizedBox(width: 5),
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
