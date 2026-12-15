import 'package:flutter/services.dart';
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

enum _CheckinPaneTarget { leave, item }

class _IndexedHomework {
  const _IndexedHomework({required this.subject, required this.item});
  final SubjectConfig subject;
  final HomeworkItem item;
}

/// High-FPS Master-Detail Homework Submission & Missing Check-In Workspace.
class CheckinBoard extends ConsumerStatefulWidget {
  const CheckinBoard({
    super.key,
    required this.onOpenSeatSettings,
    required this.onSwitchToBoard,
    required this.readOnly,
  });

  final VoidCallback onOpenSeatSettings;
  final VoidCallback onSwitchToBoard;
  final bool readOnly;

  @override
  ConsumerState<CheckinBoard> createState() => _CheckinBoardState();
}

class _CheckinBoardState extends ConsumerState<CheckinBoard> {
  _CheckinPaneTarget _target = _CheckinPaneTarget.item;
  String? _selectedItemId;

  /// When editing an item, teacher can still quick-toggle between marking missing vs leave.
  bool _quickLeaveBrush = false;

  List<_IndexedHomework> _collectItems(HomeworkDb db, String dateKey) {
    final dayMap = db.dayMap(dateKey);
    final out = <_IndexedHomework>[];
    for (final s in db.allSubjects) {
      final list = dayMap[s.id];
      if (list == null || list.isEmpty) continue;
      for (final item in list) {
        out.add(_IndexedHomework(subject: s, item: item));
      }
    }
    return out;
  }

  String _buildSummaryReport(
    HomeworkDb db,
    String dateKey,
    List<_IndexedHomework> items,
  ) {
    final checkin = db.checkin;
    final display = ZuoyetieDateUtils.formatDisplay(dateKey);
    final activeCount = checkin.seatConfig.activeSeats.length;
    final leave = checkin.effectiveLeaveSeats(dateKey);
    final expected = (activeCount - leave.length).clamp(0, activeCount);

    final buf = StringBuffer('【$display 作业提交登记】\n');
    buf.writeln(
      '应交 $expected 人（参与登记 $activeCount 人，请假 ${leave.length} 人）',
    );
    if (leave.isNotEmpty) {
      buf.writeln('请假：${leave.map((s) => '$s号').join('、')}');
    }
    if (items.isEmpty) {
      buf.writeln('当日暂无作业项');
    } else {
      buf.writeln();
      for (final entry in items) {
        final missing = checkin.effectiveMissingSeats(dateKey, entry.item.id);
        final title =
            '${entry.subject.name} · ${entry.item.book}${entry.item.detail.isNotEmpty ? ' ${entry.item.detail}' : ''}';
        if (missing.isEmpty) {
          buf.writeln('[已齐] $title：全员已交');
        } else {
          buf.writeln(
            '[缺交] $title：缺交 ${missing.length} 人（${missing.map((s) => '$s号').join('、')}）',
          );
        }
      }
    }
    return buf.toString().trimRight();
  }

  @override
  Widget build(BuildContext context) {
    final hw = ref.watch(homeworkControllerProvider);
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final t = ZuoyetieTokens.of(context);
    final db = hw.db;
    final dateKey = hw.activeDate;
    final checkin = db.checkin;
    final cfg = checkin.seatConfig;
    final activeSeats = cfg.activeSeats;
    final leaveSeats = checkin.effectiveLeaveSeats(dateKey);
    final leaveSet = leaveSeats.toSet();
    final items = _collectItems(db, dateKey);

    // Keep selected item valid when date changes
    _IndexedHomework? selectedEntry;
    if (items.isNotEmpty) {
      final foundIdx = items.indexWhere((e) => e.item.id == _selectedItemId);
      selectedEntry = foundIdx >= 0 ? items[foundIdx] : items.first;
    }
    final isLeaveMode =
        _target == _CheckinPaneTarget.leave || selectedEntry == null;

    var totalMissingEntries = 0;
    var completedItemCount = 0;
    for (final entry in items) {
      final m = checkin.effectiveMissingSeats(dateKey, entry.item.id);
      if (m.isEmpty) {
        completedItemCount++;
      } else {
        totalMissingEntries += m.length;
      }
    }

    final defaultDateKey = ZuoyetieDateUtils.defaultCheckinDateKey();
    final defaultDateLabel = ZuoyetieDateUtils.defaultCheckinDateLabel();
    final todayKey = ZuoyetieDateUtils.todayKey();
    final twoDaysAgoKey = ZuoyetieDateUtils.shiftKey(todayKey, -2);
    final expectedCount = (activeSeats.length - leaveSeats.length).clamp(
      0,
      activeSeats.length,
    );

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
          // Top Summary & Quick Date Switch Bar
          RepaintBoundary(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                color: t.surfaceContainer,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: t.outlineVariant),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: <Widget>[
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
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
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.fact_check_rounded,
                              size: 16,
                              color: t.onPrimaryContainer,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '作业缺交登记',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: t.onPrimaryContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        ZuoyetieDateUtils.formatDisplay(dateKey),
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: t.onSurface,
                        ),
                      ),
                      const SizedBox(width: 4),
                      _QuickDateChip(
                        label: '$defaultDateLabel（默认）',
                        selected: dateKey == defaultDateKey,
                        onTap: () => ctrl.setDate(defaultDateKey),
                      ),
                      _QuickDateChip(
                        label: '今天',
                        selected: dateKey == todayKey,
                        onTap: () => ctrl.setDate(todayKey),
                      ),
                      if (twoDaysAgoKey != defaultDateKey)
                        _QuickDateChip(
                          label: '前天',
                          selected: dateKey == twoDaysAgoKey,
                          onTap: () => ctrl.setDate(twoDaysAgoKey),
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      _StatBadge(
                        label: '应交',
                        value: '$expectedCount',
                        color: t.primary,
                      ),
                      _StatBadge(
                        label: '请假',
                        value: '${leaveSeats.length}',
                        color: const Color(0xFFD48806),
                        onTap: () => setState(() {
                          _target = _CheckinPaneTarget.leave;
                        }),
                      ),
                      _StatBadge(
                        label: '缺交人次',
                        value: '$totalMissingEntries',
                        color: totalMissingEntries > 0
                            ? t.error
                            : const Color(0xFF2E9E5B),
                      ),
                      if (items.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: () {
                            final text = _buildSummaryReport(
                              db,
                              dateKey,
                              items,
                            );
                            Clipboard.setData(ClipboardData(text: text));
                            showZuoyetieSnackBar(
                              context,
                              '已复制当日作业缺交汇总到剪贴板',
                              icon: Icons.check_circle_outline_rounded,
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('复制汇总'),
                        ),
                      if (!widget.readOnly)
                        FilledButton.tonalIcon(
                          onPressed: widget.onOpenSeatSettings,
                          icon: const Icon(Icons.tune_rounded, size: 16),
                          label: Text('座位设置 (${activeSeats.length})'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Main Content Area
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 820;
                final leftPane = _buildLeftPane(
                  context: context,
                  t: t,
                  dateKey: dateKey,
                  items: items,
                  checkin: checkin,
                  leaveSeats: leaveSeats,
                  isLeaveMode: isLeaveMode,
                  selectedEntry: selectedEntry,
                  completedItemCount: completedItemCount,
                );
                final rightPane = _buildRightPane(
                  context: context,
                  t: t,
                  dateKey: dateKey,
                  items: items,
                  checkin: checkin,
                  activeSeats: activeSeats,
                  excludedCount: cfg.excludedSeats.length,
                  leaveSeats: leaveSeats,
                  leaveSet: leaveSet,
                  isLeaveMode: isLeaveMode,
                  selectedEntry: selectedEntry,
                );

                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      SizedBox(
                        width: (constraints.maxWidth * 0.39).clamp(340.0, 460.0),
                        child: leftPane,
                      ),
                      const SizedBox(width: 14),
                      Expanded(child: rightPane),
                    ],
                  );
                }

                return Column(
                  children: <Widget>[
                    SizedBox(height: 230, child: leftPane),
                    const SizedBox(height: 12),
                    Expanded(child: rightPane),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeftPane({
    required BuildContext context,
    required ZuoyetieTokens t,
    required String dateKey,
    required List<_IndexedHomework> items,
    required CheckinData checkin,
    required List<int> leaveSeats,
    required bool isLeaveMode,
    required _IndexedHomework? selectedEntry,
    required int completedItemCount,
  }) {
    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: t.surfaceContainer,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: t.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Pinned Leave Card
            Material(
              color: isLeaveMode
                  ? const Color(0xFFD48806).withValues(alpha: t.isDark ? 0.24 : 0.14)
                  : t.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                key: const ValueKey('checkin-leave-card'),
                onTap: () => setState(() {
                  _target = _CheckinPaneTarget.leave;
                }),
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isLeaveMode
                          ? const Color(0xFFD48806)
                          : t.outlineVariant.withValues(alpha: 0.7),
                      width: isLeaveMode ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          const Icon(
                            Icons.event_busy_rounded,
                            size: 18,
                            color: Color(0xFFD48806),
                          ),
                          const SizedBox(width: 7),
                          const Expanded(
                            child: Text(
                              '请假人员登记',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFD48806).withValues(
                                alpha: 0.16,
                              ),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              leaveSeats.isEmpty
                                  ? '无人请假'
                                  : '请假 ${leaveSeats.length} 人',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFB57104),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (leaveSeats.isEmpty)
                        Text(
                          '点击此处在右侧快速勾选请假座位号',
                          style: TextStyle(
                            fontSize: 12,
                            color: t.onSurfaceVariant,
                          ),
                        )
                      else
                        Wrap(
                          spacing: 5,
                          runSpacing: 5,
                          children: <Widget>[
                            for (final seat in leaveSeats)
                              _SeatPill(
                                label: '$seat号',
                                color: const Color(0xFFD48806),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 12),

            Row(
              children: <Widget>[
                Text(
                  '当日作业（${items.length} 项）',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: t.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                if (items.isNotEmpty)
                  Text(
                    '已齐 $completedItemCount/${items.length}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF2E9E5B),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.assignment_outlined,
                              size: 42,
                              color: t.onSurfaceVariant.withValues(alpha: 0.55),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              '${ZuoyetieDateUtils.formatDisplay(dateKey)} 暂无作业',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: t.onSurface,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '可在上方或底部日期栏切换日期，\n或切回看板添加作业',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: t.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 12),
                            FilledButton.tonalIcon(
                              onPressed: widget.onSwitchToBoard,
                              icon: const Icon(
                                Icons.dashboard_rounded,
                                size: 16,
                              ),
                              label: const Text('切回看板模式'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, idx) {
                        final entry = items[idx];
                        final item = entry.item;
                        final accent = entry.subject.accentForTheme(t.themeId);
                        final missing = checkin.effectiveMissingSeats(
                          dateKey,
                          item.id,
                        );
                        final isSelected =
                            !isLeaveMode && selectedEntry?.item.id == item.id;
                        return Material(
                          color: isSelected
                              ? accent.withValues(alpha: t.isDark ? 0.20 : 0.12)
                              : t.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            key: ValueKey('checkin-item-${item.id}'),
                            onTap: () => setState(() {
                              _target = _CheckinPaneTarget.item;
                              _selectedItemId = item.id;
                              _quickLeaveBrush = false;
                            }),
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isSelected
                                      ? accent
                                      : t.outlineVariant.withValues(alpha: 0.65),
                                  width: isSelected ? 2 : 1,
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
                                            Icon(
                                              entry.subject.icon,
                                              size: 13,
                                              color: accent,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              entry.subject.name,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                                color: accent,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${item.book}${item.detail.isNotEmpty ? '  ${item.detail}' : ''}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700,
                                            color: t.onSurface,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: missing.isEmpty
                                              ? const Color(
                                                  0xFF2E9E5B,
                                                ).withValues(alpha: 0.15)
                                              : t.error.withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: Text(
                                          missing.isEmpty
                                              ? '已齐'
                                              : '缺交 ${missing.length}',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w800,
                                            color: missing.isEmpty
                                                ? const Color(0xFF2E9E5B)
                                                : t.error,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (item.lessonTitle.isNotEmpty ||
                                      item.due.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        <String>[
                                          if (item.lessonTitle.isNotEmpty)
                                            item.lessonTitle,
                                          if (item.due.isNotEmpty) item.due,
                                        ].join(' · '),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: t.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  if (missing.isNotEmpty) ...[
                                    const SizedBox(height: 7),
                                    Wrap(
                                      spacing: 5,
                                      runSpacing: 5,
                                      children: <Widget>[
                                        for (final seat in missing)
                                          _SeatPill(
                                            label: '$seat号',
                                            color: t.error,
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
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRightPane({
    required BuildContext context,
    required ZuoyetieTokens t,
    required String dateKey,
    required List<_IndexedHomework> items,
    required CheckinData checkin,
    required List<int> activeSeats,
    required int excludedCount,
    required List<int> leaveSeats,
    required Set<int> leaveSet,
    required bool isLeaveMode,
    required _IndexedHomework? selectedEntry,
  }) {
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final editingLeave = isLeaveMode || _quickLeaveBrush;
    final activeItem = selectedEntry?.item;
    final missingSeats = activeItem != null
        ? checkin.effectiveMissingSeats(dateKey, activeItem.id)
        : const <int>[];
    final missingSet = missingSeats.toSet();
    final currentIdx = activeItem == null
        ? -1
        : items.indexWhere((e) => e.item.id == activeItem.id);

    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: t.surfaceContainer,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: t.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Pane Header
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        isLeaveMode
                            ? '请假人员登记'
                            : '${selectedEntry!.subject.name} · ${activeItem!.book}${activeItem.detail.isNotEmpty ? ' ${activeItem.detail}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: t.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        editingLeave
                            ? '点击座位号切换「请假」状态，已请假人员不会计入各科缺交'
                            : '点击座位号快速登记或取消「缺交」 · 琥珀色为当日已请假人员',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: t.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (!isLeaveMode && !widget.readOnly) ...[
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const <ButtonSegment<bool>>[
                      ButtonSegment<bool>(
                        value: false,
                        icon: Icon(Icons.assignment_late_outlined, size: 16),
                        label: Text('点选缺交'),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        icon: Icon(Icons.event_busy_rounded, size: 16),
                        label: Text('点选请假'),
                      ),
                    ],
                    selected: <bool>{_quickLeaveBrush},
                    onSelectionChanged: (v) =>
                        setState(() => _quickLeaveBrush = v.first),
                  ),
                  const SizedBox(width: 8),
                ],
                if (!widget.readOnly)
                  if (isLeaveMode && leaveSeats.isNotEmpty)
                    TextButton(
                      onPressed: () => ctrl.clearLeaveForDay(dateKey),
                      child: const Text('清空请假'),
                    )
                  else if (!isLeaveMode &&
                      activeItem != null &&
                      missingSeats.isNotEmpty)
                    TextButton(
                      onPressed: () =>
                          ctrl.clearMissingForItem(dateKey, activeItem.id),
                      child: const Text('标为已齐'),
                    ),
              ],
            ),

            const SizedBox(height: 10),

            // Legend Row
            Wrap(
              spacing: 14,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                _LegendDot(
                  color: t.surfaceContainerHigh,
                  borderColor: t.outlineVariant,
                  label: isLeaveMode ? '在校' : '已交',
                ),
                if (!isLeaveMode)
                  _LegendDot(
                    color: t.error,
                    borderColor: t.error,
                    label: '缺交 (${missingSeats.length})',
                  ),
                _LegendDot(
                  color: const Color(0xFFD48806),
                  borderColor: const Color(0xFFD48806),
                  label: '请假 (${leaveSeats.length})',
                ),
                if (excludedCount > 0)
                  Text(
                    '已自动隐藏 $excludedCount 个无需登记座位',
                    style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
                  ),
              ],
            ),

            const SizedBox(height: 12),

            // Fast Touch Seat Matrix
            Expanded(
              child: activeSeats.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Text('当前所有座位均已排除，请在座位设置中调整'),
                          const SizedBox(height: 10),
                          FilledButton.tonal(
                            onPressed: widget.onOpenSeatSettings,
                            child: const Text('打开座位设置'),
                          ),
                        ],
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, gridBounds) {
                        final cols = (gridBounds.maxWidth / 74)
                            .floor()
                            .clamp(5, 10);
                        return GridView.builder(
                          itemCount: activeSeats.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                mainAxisSpacing: 8,
                                crossAxisSpacing: 8,
                                childAspectRatio: 1.22,
                              ),
                          itemBuilder: (context, idx) {
                            final seat = activeSeats[idx];
                            final isLeave = leaveSet.contains(seat);
                            final isMissing =
                                !isLeaveMode &&
                                !isLeave &&
                                missingSet.contains(seat);
                            return _SeatGridTile(
                              key: ValueKey('seat-tile-$seat'),
                              seat: seat,
                              isLeave: isLeave,
                              isMissing: isMissing,
                              readOnly: widget.readOnly,
                              onTap: () {
                                if (widget.readOnly) return;
                                if (editingLeave) {
                                  ctrl.toggleLeaveSeat(dateKey, seat);
                                } else if (isLeave) {
                                  showZuoyetieSnackBar(
                                    context,
                                    '$seat号已标记请假；如需取消请先切至「点选请假」',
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

            const SizedBox(height: 10),

            // Bottom Selection Summary + Next/Prev Homework Nav
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: t.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      isLeaveMode
                          ? (leaveSeats.isEmpty
                                ? '当前无请假人员'
                                : '请假 ${leaveSeats.length} 人：${leaveSeats.map((s) => '$s号').join('、')}')
                          : (missingSeats.isEmpty
                                ? '本项作业全员已交'
                                : '缺交 ${missingSeats.length} 人：${missingSeats.map((s) => '$s号').join('、')}'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isLeaveMode
                            ? const Color(0xFFB57104)
                            : (missingSeats.isEmpty
                                  ? const Color(0xFF2E9E5B)
                                  : t.error),
                      ),
                    ),
                  ),
                  if (items.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    if (!isLeaveMode && currentIdx > 0)
                      TextButton(
                        onPressed: () => setState(() {
                          _selectedItemId = items[currentIdx - 1].item.id;
                          _quickLeaveBrush = false;
                        }),
                        child: const Text('上一项'),
                      ),
                    if (isLeaveMode)
                      FilledButton.tonal(
                        onPressed: () => setState(() {
                          _target = _CheckinPaneTarget.item;
                          _selectedItemId = items.first.item.id;
                          _quickLeaveBrush = false;
                        }),
                        child: const Text('开始登记作业 →'),
                      )
                    else if (currentIdx >= 0 && currentIdx < items.length - 1)
                      FilledButton.tonal(
                        onPressed: () => setState(() {
                          _selectedItemId = items[currentIdx + 1].item.id;
                          _quickLeaveBrush = false;
                        }),
                        child: const Text('下一项作业 →'),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeatGridTile extends StatelessWidget {
  const _SeatGridTile({
    super.key,
    required this.seat,
    required this.isLeave,
    required this.isMissing,
    required this.readOnly,
    required this.onTap,
  });

  final int seat;
  final bool isLeave;
  final bool isMissing;
  final bool readOnly;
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
      border = t.outlineVariant.withValues(alpha: 0.75);
      fg = t.onSurface;
      cornerTag = null;
    }

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: readOnly ? null : onTap,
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
                    fontSize: 19,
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
                  right: 5,
                  top: 3,
                  child: Text(
                    cornerTag,
                    style: TextStyle(
                      fontSize: 10.5,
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

class _QuickDateChip extends StatelessWidget {
  const _QuickDateChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Material(
      color: selected ? t.primary : t.surfaceContainerLow,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : t.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  const _StatBadge({
    required this.label,
    required this.value,
    required this.color,
    this.onTap,
  });

  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final child = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: color,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return child;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: child,
    );
  }
}

class _SeatPill extends StatelessWidget {
  const _SeatPill({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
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
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: borderColor),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: t.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
