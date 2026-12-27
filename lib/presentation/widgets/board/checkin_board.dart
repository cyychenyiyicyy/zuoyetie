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

class _StudentMissingSummary {
  const _StudentMissingSummary({required this.seat, required this.subjects});
  final int seat;
  final List<String> subjects;
}

/// Builds a plain-text daily check-in report (only explicitly registered items).
String buildCheckinSummaryText(HomeworkDb db, String dateKey) {
  final checkin = db.checkin;
  final display = ZuoyetieDateUtils.formatDisplay(dateKey);
  final stats = db.checkinSummary(dateKey);
  final activeCount = stats.active;
  final leave = checkin.effectiveLeaveSeats(dateKey);
  final expected = stats.expected;
  final dayMap = db.dayMap(dateKey);

  final buf = StringBuffer('【$display 作业提交情况】\n');
  buf.writeln('应交 $expected 人（实到 $expected / $activeCount，请假 ${leave.length} 人）');
  if (stats.registered > 0) {
    buf.writeln('缺交 ${stats.missingStudents} 人，合计 ${stats.missingSubmissions} 人次');
  }
  if (leave.isNotEmpty) {
    buf.writeln('请假：${leave.map((s) => '$s号').join('、')}');
  }

  var hasItems = false;
  for (final s in db.allSubjects) {
    final list = dayMap[s.id];
    if (list == null || list.isEmpty) continue;
    for (final item in list) {
      if (!checkin.isItemRegistered(dateKey, item.id)) continue;
      if (!hasItems) {
        buf.writeln();
        hasItems = true;
      }
      final missing = checkin.effectiveMissingSeats(dateKey, item.id);
      final title =
          '${s.name} · ${item.book}${item.detail.isNotEmpty ? ' ${item.detail}' : ''}';
      if (missing.isEmpty) {
        buf.writeln(expected == 0 ? '[无需提交] $title' : '[已齐] $title：全员已交');
      } else {
        buf.writeln(
          '[缺交] $title：缺交 ${missing.length} 人（${missing.map((n) => '$n号').join('、')}）',
        );
      }
    }
  }
  if (!hasItems) {
    buf.writeln('当日暂无已登记作业项');
  }
  return buf.toString().trimRight();
}

/// Material Design 3 Classroom Big-Screen Check-In Workspace:
/// - Overview (`!editing`): Shows ONLY homework items explicitly confirmed for
///   registration (unregistered items such as reading/memorization never clutter
///   the board). All typography follows the unified `previewScale` + screen scale.
/// - Registration (`editing`): Click bottom-right "开始登记" -> pick homework
///   item(s) on the left rail -> tap missing/leave seat keycaps -> click "确定登记"
///   to publish the card onto the overview.
class CheckinBoard extends ConsumerStatefulWidget {
  const CheckinBoard({
    super.key,
    required this.editing,
    required this.onEditingChanged,
    required this.onOpenSeatSettings,
    required this.onSwitchToBoard,
    required this.readOnly,
    this.previewScale = AppConstants.defaultScale,
  });

  final bool editing;
  final ValueChanged<bool> onEditingChanged;
  final VoidCallback onOpenSeatSettings;
  final VoidCallback onSwitchToBoard;
  final bool readOnly;
  final double previewScale;

  @override
  ConsumerState<CheckinBoard> createState() => _CheckinBoardState();
}

class _CheckinBoardState extends ConsumerState<CheckinBoard> {
  String? _activeItemId;
  bool _pickingLeave = false;

  List<_IndexedHomework> _allItems(HomeworkDb db, String dateKey) {
    final dayMap = db.dayMap(dateKey);
    return <_IndexedHomework>[
      for (final s in db.allSubjects)
        for (final item in (dayMap[s.id] ?? const <HomeworkItem>[]))
          _IndexedHomework(subject: s, item: item),
    ];
  }

  List<_StudentMissingSummary> _aggregateByStudent(
    List<_IndexedHomework> registeredItems,
    CheckinData checkin,
    String dateKey,
  ) {
    final map = <int, List<String>>{};
    for (final entry in registeredItems) {
      final missing = checkin.effectiveMissingSeats(dateKey, entry.item.id);
      for (final seat in missing) {
        final list = map.putIfAbsent(seat, () => <String>[]);
        if (!list.contains(entry.subject.name)) {
          list.add(entry.subject.name);
        }
      }
    }
    final seats = map.keys.toList()..sort();
    return <_StudentMissingSummary>[
      for (final s in seats) _StudentMissingSummary(seat: s, subjects: map[s]!),
    ];
  }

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
    final allItems = _allItems(db, dateKey);
    final registeredItems = allItems
        .where((e) => checkin.isItemRegistered(dateKey, e.item.id))
        .toList();

    _IndexedHomework? activeEntry;
    if (allItems.isNotEmpty) {
      final idx = allItems.indexWhere((e) => e.item.id == _activeItemId);
      activeEntry = idx >= 0 ? allItems[idx] : allItems.first;
    }
    final isEditingLeave = _pickingLeave || activeEntry == null;

    final stats = db.checkinSummary(dateKey);
    final totalMissing = stats.missingSubmissions;
    final expectedCount = stats.expected;
    final totalExpectedSlots = expectedCount * stats.registered;
    final completionRate = totalExpectedSlots == 0
        ? 0.0
        : ((totalExpectedSlots - totalMissing) / totalExpectedSlots).clamp(
            0.0,
            1.0,
          );
    final showRegisterPage = widget.editing && !widget.readOnly;

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenScale = ZuoyetieTokens.screenScaleForWidth(
          constraints.maxWidth,
        );
        final uiScale = (screenScale * widget.previewScale).clamp(0.85, 2.0);
        final fontPx = (15.5 * uiScale).clamp(13.0, 30.0);

        return Padding(
          padding: const EdgeInsets.fromLTRB(
            24,
            10,
            24,
            AppConstants.dockHeight + 28,
          ),
          child: showRegisterPage
              ? _Md3RegisterWorkbench(
                  key: const ValueKey('checkin-register-page'),
                  dateKey: dateKey,
                  allItems: allItems,
                  registeredCount: registeredItems.length,
                  activeEntry: activeEntry,
                  isEditingLeave: isEditingLeave,
                  checkin: checkin,
                  activeSeats: activeSeats,
                  expectedCount: expectedCount,
                  totalMissing: totalMissing,
                  excludedCount: cfg.excludedSeats.length,
                  leaveSeats: leaveSeats,
                  leaveSet: leaveSet,
                  fontPx: fontPx,
                  onSelectLeave: () => setState(() => _pickingLeave = true),
                  onSelectItem: (id) => setState(() {
                    _pickingLeave = false;
                    _activeItemId = id;
                  }),
                  onFinish: () => widget.onEditingChanged(false),
                  onOpenSeatSettings: widget.onOpenSeatSettings,
                )
              : _Md3OverviewDashboard(
                  dateKey: dateKey,
                  allItemsCount: allItems.length,
                  registeredItems: registeredItems,
                  studentSummaries: _aggregateByStudent(
                    registeredItems,
                    checkin,
                    dateKey,
                  ),
                  checkin: checkin,
                  activeCount: activeSeats.length,
                  expectedCount: expectedCount,
                  leaveSeats: leaveSeats,
                  totalMissing: totalMissing,
                  completionRate: completionRate,
                  fontPx: fontPx,
                  readOnly: widget.readOnly,
                  onStartRegister: () {
                    if (!widget.readOnly) widget.onEditingChanged(true);
                  },
                  onTapItem: _openItemEditor,
                  onOpenLeave: widget.readOnly ? null : _openLeaveEditor,
                  onSwitchToBoard: widget.onSwitchToBoard,
                ),
        );
      },
    );
  }
}

// ============================================================================
// VIEW 1: Material Design 3 Overview Dashboard (Only Registered Cards Shown)
// ============================================================================

class _Md3OverviewDashboard extends StatelessWidget {
  const _Md3OverviewDashboard({
    required this.dateKey,
    required this.allItemsCount,
    required this.registeredItems,
    required this.studentSummaries,
    required this.checkin,
    required this.activeCount,
    required this.expectedCount,
    required this.leaveSeats,
    required this.totalMissing,
    required this.completionRate,
    required this.fontPx,
    required this.readOnly,
    required this.onStartRegister,
    required this.onTapItem,
    required this.onOpenLeave,
    required this.onSwitchToBoard,
  });

  final String dateKey;
  final int allItemsCount;
  final List<_IndexedHomework> registeredItems;
  final List<_StudentMissingSummary> studentSummaries;
  final CheckinData checkin;
  final int activeCount;
  final int expectedCount;
  final List<int> leaveSeats;
  final int totalMissing;
  final double completionRate;
  final double fontPx;
  final bool readOnly;
  final VoidCallback onStartRegister;
  final ValueChanged<String> onTapItem;
  final VoidCallback? onOpenLeave;
  final VoidCallback onSwitchToBoard;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = ZuoyetieTokens.of(context);
    final pct = (completionRate * 100).round();

    if (allItemsCount == 0) {
      return Center(
        child: Card(
          elevation: 0,
          color: cs.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
            side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.65)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 36),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: cs.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(
                    Icons.fact_check_outlined,
                    size: 34,
                    color: cs.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '${ZuoyetieDateUtils.formatDisplay(dateKey)} 暂无可登记作业',
                  style: TextStyle(
                    fontSize: fontPx * 1.25,
                    fontWeight: FontWeight.w800,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '请先在「看板」中布置作业，或切换日期查看其他日期的提交记录。',
                  style: TextStyle(
                    fontSize: fontPx * 0.9,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.tonalIcon(
                  onPressed: onSwitchToBoard,
                  icon: const Icon(Icons.dashboard_rounded),
                  label: const Text('返回作业看板'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (registeredItems.isEmpty && leaveSeats.isEmpty) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: Card(
            elevation: 0,
            color: cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
              side: BorderSide(
                color: cs.outlineVariant.withValues(alpha: 0.65),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 38, vertical: 34),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 66,
                    height: 66,
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Icon(
                      Icons.assignment_turned_in_rounded,
                      size: 34,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '${ZuoyetieDateUtils.formatDisplay(dateKey)} 尚未登记提交情况',
                    style: TextStyle(
                      fontSize: fontPx * 1.25,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '当日共有 $allItemsCount 项作业。点击右下角「开始登记」，勾选需要收齐的作业并确认后，卡片才会显示在这里；无需收交的背诵/预习项不会干扰大屏。',
                    style: TextStyle(
                      fontSize: fontPx * 0.88,
                      color: cs.onSurfaceVariant,
                      height: 1.5,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (!readOnly) ...<Widget>[
                    const SizedBox(height: 22),
                    FilledButton.icon(
                      onPressed: onStartRegister,
                      icon: const Icon(Icons.edit_note_rounded),
                      label: const Text('立即开始登记'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 1180
            ? 3
            : (constraints.maxWidth >= 760 ? 2 : 1);
        final rows = <List<_IndexedHomework>>[];
        for (var i = 0; i < registeredItems.length; i += cols) {
          rows.add(
            registeredItems.sublist(
              i,
              math.min(i + cols, registeredItems.length),
            ),
          );
        }

        return SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // Row 1: MD3 Summary Header + Leave Attendance Card
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Expanded(
                          flex: 7,
                          child: _Md3SummaryHeroCard(
                            dateKey: dateKey,
                            registeredCount: registeredItems.length,
                            allItemsCount: allItemsCount,
                            activeCount: activeCount,
                            expectedCount: expectedCount,
                            leaveCount: leaveSeats.length,
                            missingStudents: studentSummaries.length,
                            totalMissing: totalMissing,
                            completionPct: pct,
                            completionRate: completionRate,
                            fontPx: fontPx,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 4,
                          child: _Md3LeaveCard(
                            leaveSeats: leaveSeats,
                            fontPx: fontPx,
                            onTap: onOpenLeave,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Row 2: Registered Homework Cards Grid (ONLY confirmed items!)
                  if (registeredItems.isEmpty)
                    Card(
                      elevation: 0,
                      margin: EdgeInsets.zero,
                      color: cs.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                        side: BorderSide(
                          color: cs.outlineVariant.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              Icons.info_outline_rounded,
                              color: cs.primary,
                              size: fontPx * 1.2,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                '已登记当日请假人员，尚未添加需要收交的作业卡片。点击右下角「开始登记」选择作业项。',
                                style: TextStyle(
                                  fontSize: fontPx * 0.92,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    for (var r = 0; r < rows.length; r++) ...<Widget>[
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            for (
                              var c = 0;
                              c < rows[r].length;
                              c++
                            ) ...<Widget>[
                              Expanded(
                                child: _Md3HomeworkCheckinCard(
                                  entry: rows[r][c],
                                  missingSeats: checkin.effectiveMissingSeats(
                                    dateKey,
                                    rows[r][c].item.id,
                                  ),
                                  expectedCount: expectedCount,
                                  fontPx: fontPx,
                                  tokens: t,
                                  onTap: readOnly
                                      ? null
                                      : () => onTapItem(rows[r][c].item.id),
                                ),
                              ),
                              if (c < cols - 1) const SizedBox(width: 16),
                            ],
                            for (var pad = rows[r].length; pad < cols; pad++) ...<Widget>[
                              const Expanded(child: SizedBox.shrink()),
                              if (pad < cols - 1) const SizedBox(width: 16),
                            ],
                          ],
                        ),
                      ),
                      if (r < rows.length - 1) const SizedBox(height: 16),
                    ],

                  // Row 3: Per-Student Missing Quick Summary
                  if (studentSummaries.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 16),
                    _Md3MissingStudentStrip(
                      summaries: studentSummaries,
                      fontPx: fontPx,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Md3SummaryHeroCard extends StatelessWidget {
  const _Md3SummaryHeroCard({
    required this.dateKey,
    required this.registeredCount,
    required this.allItemsCount,
    required this.activeCount,
    required this.expectedCount,
    required this.leaveCount,
    required this.missingStudents,
    required this.totalMissing,
    required this.completionPct,
    required this.completionRate,
    required this.fontPx,
  });

  final String dateKey;
  final int registeredCount;
  final int allItemsCount;
  final int activeCount;
  final int expectedCount;
  final int leaveCount;
  final int missingStudents;
  final int totalMissing;
  final int completionPct;
  final double completionRate;
  final double fontPx;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rel = ZuoyetieDateUtils.relativeBadge(dateKey);

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.65)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: fontPx * 1.25,
          vertical: fontPx * 0.95,
        ),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: fontPx * 3.8,
              height: fontPx * 3.8,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: completionRate,
                      strokeWidth: 7,
                      backgroundColor: cs.surfaceContainerHighest,
                      valueColor: AlwaysStoppedAnimation<Color>(cs.primary),
                      strokeCap: StrokeCap.round,
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        expectedCount == 0 || registeredCount == 0 ? '—' : '$completionPct%',
                        style: TextStyle(
                          fontSize: fontPx * 1.05,
                          fontWeight: FontWeight.w900,
                          color: cs.onSurface,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                      Text(
                        '提交率',
                        style: TextStyle(
                          fontSize: fontPx * 0.62,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(width: fontPx * 1.1),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          rel.isNotEmpty ? '$rel · 作业登记' : '作业登记',
                          style: TextStyle(
                            fontSize: fontPx * 0.72,
                            fontWeight: FontWeight.w800,
                            color: cs.onPrimaryContainer,
                          ),
                        ),
                      ),
                      Text(
                        '全班 $activeCount 人 · 已登记 $registeredCount / $allItemsCount 项 · 缺交 $totalMissing 人次',
                        style: TextStyle(
                          fontSize: fontPx * 0.78,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    ZuoyetieDateUtils.formatDisplay(dateKey),
                    style: TextStyle(
                      fontSize: fontPx * 1.45,
                      fontWeight: FontWeight.w900,
                      color: cs.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            _StatNumberCol(
              value: '$expectedCount',
              label: '应交人数',
              color: cs.onSurface,
              fontPx: fontPx,
            ),
            SizedBox(width: fontPx * 1.1),
            _StatNumberCol(
              value: '$leaveCount',
              label: '请假人数',
              color: cs.tertiary,
              fontPx: fontPx,
            ),
            SizedBox(width: fontPx * 1.1),
            _StatNumberCol(
              value: '$missingStudents',
              label: '缺交人数',
              color: totalMissing > 0 ? cs.error : cs.primary,
              fontPx: fontPx,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatNumberCol extends StatelessWidget {
  const _StatNumberCol({
    required this.value,
    required this.label,
    required this.color,
    required this.fontPx,
  });

  final String value;
  final String label;
  final Color color;
  final double fontPx;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          value,
          style: TextStyle(
            fontSize: fontPx * 1.55,
            fontWeight: FontWeight.w900,
            color: color,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: fontPx * 0.72,
            fontWeight: FontWeight.w600,
            color: cs.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _Md3LeaveCard extends StatelessWidget {
  const _Md3LeaveCard({
    required this.leaveSeats,
    required this.fontPx,
    this.onTap,
  });

  final List<int> leaveSeats;
  final double fontPx;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: leaveSeats.isEmpty
          ? cs.surfaceContainerLow
          : cs.tertiaryContainer.withValues(alpha: 0.55),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.65)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: fontPx * 1.1,
            vertical: fontPx * 0.9,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    Icons.event_busy_rounded,
                    size: fontPx * 1.15,
                    color: cs.onTertiaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '当日请假',
                    style: TextStyle(
                      fontSize: fontPx * 1.0,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    leaveSeats.isEmpty ? '全员到齐' : '${leaveSeats.length} 人',
                    style: TextStyle(
                      fontSize: fontPx * 0.8,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              SizedBox(height: fontPx * 0.5),
              if (leaveSeats.isEmpty)
                Text(
                  '点击可登记请假座号，请假同学不计入缺交',
                  style: TextStyle(
                    fontSize: fontPx * 0.8,
                    color: cs.onSurfaceVariant,
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final s in leaveSeats)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: fontPx * 0.65,
                          vertical: fontPx * 0.22,
                        ),
                        decoration: BoxDecoration(
                          color: cs.tertiaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '$s号',
                          style: TextStyle(
                            fontSize: fontPx * 0.95,
                            fontWeight: FontWeight.w800,
                            color: cs.onTertiaryContainer,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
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

class _Md3HomeworkCheckinCard extends StatelessWidget {
  const _Md3HomeworkCheckinCard({
    required this.entry,
    required this.missingSeats,
    required this.expectedCount,
    required this.fontPx,
    required this.tokens,
    this.onTap,
  });

  final _IndexedHomework entry;
  final List<int> missingSeats;
  final int expectedCount;
  final double fontPx;
  final ZuoyetieTokens tokens;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = entry.subject;
    final item = entry.item;
    final submitted = (expectedCount - missingSeats.length).clamp(
      0,
      expectedCount,
    );
    final ratio = expectedCount == 0 ? 1.0 : submitted / expectedCount;
    final isComplete = missingSeats.isEmpty;
    final accent = tokens.accent(s);

    return Material(
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
          color: isComplete
              ? cs.outlineVariant.withValues(alpha: 0.7)
              : cs.error.withValues(alpha: 0.45),
          width: isComplete ? 1.0 : 1.4,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(fontPx * 1.05),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: fontPx * 2.1,
                    height: fontPx * 2.1,
                    decoration: BoxDecoration(
                      color: tokens.subjectIconBackground(accent),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      s.icon,
                      size: fontPx * 1.15,
                      color: tokens.subjectIconForeground(accent),
                    ),
                  ),
                  SizedBox(width: fontPx * 0.6),
                  Expanded(
                    child: Text(
                      s.name,
                      style: TextStyle(
                        fontSize: fontPx * 1.15,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: fontPx * 0.65,
                      vertical: fontPx * 0.22,
                    ),
                    decoration: BoxDecoration(
                      color: isComplete
                          ? cs.secondaryContainer
                          : cs.errorContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      isComplete ? '已交齐' : '缺交 ${missingSeats.length} 人',
                      style: TextStyle(
                        fontSize: fontPx * 0.78,
                        fontWeight: FontWeight.w800,
                        color: isComplete
                            ? cs.onSecondaryContainer
                            : cs.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: fontPx * 0.65),
              Text(
                '${item.book}${item.detail.isNotEmpty ? ' ${item.detail}' : ''}',
                style: TextStyle(
                  fontSize: fontPx * 1.05,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                  height: 1.35,
                ),
              ),
              SizedBox(height: fontPx * 0.65),
              Row(
                children: <Widget>[
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 7,
                        backgroundColor: cs.surfaceContainerHighest,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          isComplete ? cs.primary : cs.error,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: fontPx * 0.6),
                  Text(
                    '实交 $submitted / $expectedCount',
                    style: TextStyle(
                      fontSize: fontPx * 0.78,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurfaceVariant,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: fontPx * 0.75),
              if (isComplete)
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: fontPx * 0.7,
                    vertical: fontPx * 0.4,
                  ),
                  decoration: BoxDecoration(
                    color: cs.secondaryContainer.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.check_circle_rounded,
                        size: fontPx * 1.0,
                        color: cs.onSecondaryContainer,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '本项作业已全部交齐',
                        style: TextStyle(
                          fontSize: fontPx * 0.88,
                          fontWeight: FontWeight.w700,
                          color: cs.onSecondaryContainer,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Wrap(
                  spacing: fontPx * 0.45,
                  runSpacing: fontPx * 0.45,
                  children: <Widget>[
                    for (final seat in missingSeats)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: fontPx * 0.7,
                          vertical: fontPx * 0.28,
                        ),
                        decoration: BoxDecoration(
                          color: cs.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$seat号',
                          style: TextStyle(
                            fontSize: fontPx * 1.05,
                            fontWeight: FontWeight.w900,
                            color: cs.onErrorContainer,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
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

class _Md3MissingStudentStrip extends StatelessWidget {
  const _Md3MissingStudentStrip({
    required this.summaries,
    required this.fontPx,
  });

  final List<_StudentMissingSummary> summaries;
  final double fontPx;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.65)),
      ),
      child: Padding(
        padding: EdgeInsets.all(fontPx * 1.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.notifications_active_outlined,
                  size: fontPx * 1.1,
                  color: cs.error,
                ),
                const SizedBox(width: 8),
                Text(
                  '待补交同学速览（共 ${summaries.length} 人）',
                  style: TextStyle(
                    fontSize: fontPx * 0.98,
                    fontWeight: FontWeight.w800,
                    color: cs.onSurface,
                  ),
                ),
              ],
            ),
            SizedBox(height: fontPx * 0.65),
            Wrap(
              spacing: fontPx * 0.55,
              runSpacing: fontPx * 0.5,
              children: <Widget>[
                for (final s in summaries)
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: fontPx * 0.55,
                      vertical: fontPx * 0.3,
                    ),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainer,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: cs.outlineVariant.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: fontPx * 0.5,
                            vertical: fontPx * 0.14,
                          ),
                          decoration: BoxDecoration(
                            color: cs.error,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${s.seat}号',
                            style: TextStyle(
                              fontSize: fontPx * 0.88,
                              fontWeight: FontWeight.w900,
                              color: cs.onError,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          s.subjects.join(' · '),
                          style: TextStyle(
                            fontSize: fontPx * 0.88,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// VIEW 2: Material Design 3 Registration Workbench
// ============================================================================

class _Md3RegisterWorkbench extends ConsumerWidget {
  const _Md3RegisterWorkbench({
    super.key,
    required this.dateKey,
    required this.allItems,
    required this.registeredCount,
    required this.activeEntry,
    required this.isEditingLeave,
    required this.checkin,
    required this.activeSeats,
    required this.expectedCount,
    required this.totalMissing,
    required this.excludedCount,
    required this.leaveSeats,
    required this.leaveSet,
    required this.fontPx,
    required this.onSelectLeave,
    required this.onSelectItem,
    required this.onFinish,
    required this.onOpenSeatSettings,
  });

  final String dateKey;
  final List<_IndexedHomework> allItems;
  final int registeredCount;
  final _IndexedHomework? activeEntry;
  final bool isEditingLeave;
  final CheckinData checkin;
  final List<int> activeSeats;
  final int expectedCount;
  final int totalMissing;
  final int excludedCount;
  final List<int> leaveSeats;
  final Set<int> leaveSet;
  final double fontPx;
  final VoidCallback onSelectLeave;
  final ValueChanged<String> onSelectItem;
  final VoidCallback onFinish;
  final VoidCallback onOpenSeatSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final t = ZuoyetieTokens.of(context);
    final ctrl = ref.read(homeworkControllerProvider.notifier);

    final activeItemId = activeEntry?.item.id;
    final isCurrentRegistered =
        activeItemId != null && checkin.isItemRegistered(dateKey, activeItemId);
    final activeMissing = activeItemId == null
        ? const <int>[]
        : checkin.effectiveMissingSeats(dateKey, activeItemId);
    final activeMissingSet = activeMissing.toSet();

    final viewportWidth = MediaQuery.sizeOf(context).width;
    final isNarrow = viewportWidth < 720;
    final railWidth = viewportWidth < 1040 ? 248.0 : 310.0;

    final leftRail = Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: EdgeInsets.all(isNarrow ? 10 : 14),
        child: isNarrow
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '${ZuoyetieDateUtils.formatDisplay(dateKey)} · 已登记 $registeredCount/${allItems.length} 项',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: onFinish,
                        child: const Text('完成'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text('请假 (${leaveSeats.length})'),
                            selected: isEditingLeave,
                            onSelected: (_) => onSelectLeave(),
                          ),
                        ),
                        for (final e in allItems)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text('${e.subject.name}·${e.item.book}'),
                              selected: !isEditingLeave &&
                                  activeEntry?.item.id == e.item.id,
                              onSelected: (_) => onSelectItem(e.item.id),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          ZuoyetieDateUtils.formatDisplay(dateKey),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: cs.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '已登记 $registeredCount/${allItems.length} 项 · 应交 $expectedCount 人 · 缺交 $totalMissing 人次',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: cs.onPrimaryContainer.withValues(
                              alpha: 0.85,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Leave selector
                  _RailSelectorItem(
                    key: const ValueKey('checkin-leave-tab'),
                    selected: isEditingLeave,
                    icon: Icons.event_busy_rounded,
                    title: '请假人员登记',
                    subtitle: leaveSeats.isEmpty
                        ? '标记请假座号（不计入缺交）'
                        : leaveSeats.map((s) => '$s号').join('、'),
                    badgeText: leaveSeats.isEmpty
                        ? '0 人'
                        : '请假 ${leaveSeats.length} 人',
                    badgeBg: cs.tertiaryContainer,
                    badgeFg: cs.onTertiaryContainer,
                    onTap: onSelectLeave,
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text(
                      '选择需要登记的作业项',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  Expanded(
                    child: ListView.separated(
                      itemCount: allItems.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, idx) {
                        final e = allItems[idx];
                        final registered = checkin.isItemRegistered(
                          dateKey,
                          e.item.id,
                        );
                        final missing = checkin.effectiveMissingSeats(
                          dateKey,
                          e.item.id,
                        );
                        final selected =
                            !isEditingLeave && e.item.id == activeItemId;
                        final String badgeText;
                        final Color badgeBg;
                        final Color badgeFg;
                        if (!registered) {
                          badgeText = '未登记';
                          badgeBg = cs.surfaceContainerHighest;
                          badgeFg = cs.onSurfaceVariant;
                        } else if (missing.isEmpty) {
                          badgeText = '已登记 · 已齐';
                          badgeBg = cs.secondaryContainer;
                          badgeFg = cs.onSecondaryContainer;
                        } else {
                          badgeText = '缺 ${missing.length} 人';
                          badgeBg = cs.errorContainer;
                          badgeFg = cs.onErrorContainer;
                        }
                        return _RailSelectorItem(
                          selected: selected,
                          icon: e.subject.icon,
                          title: '${e.subject.name} · ${e.item.book}',
                          subtitle: e.item.detail,
                          badgeText: badgeText,
                          badgeBg: badgeBg,
                          badgeFg: badgeFg,
                          onTap: () => onSelectItem(e.item.id),
                        );
                      },
                    ),
                  ),
                ],
              ),
      ),
    );

    final rightPanel = Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: EdgeInsets.all(isNarrow ? 12 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Top header + Legend
            Row(
              children: <Widget>[
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: isEditingLeave
                        ? cs.tertiaryContainer
                        : cs.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    isEditingLeave
                        ? Icons.event_busy_rounded
                        : activeEntry!.subject.icon,
                    color: isEditingLeave
                        ? cs.onTertiaryContainer
                        : cs.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        isEditingLeave
                            ? '请假人员登记'
                            : '${activeEntry!.subject.name} · ${activeEntry!.item.book} ${activeEntry!.item.detail}',
                        style: TextStyle(
                          fontSize: (fontPx * 1.1).clamp(15.0, 24.0),
                          fontWeight: FontWeight.w800,
                          color: cs.onSurface,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isEditingLeave
                            ? '点选座号标记请假，请假同学在所有作业中自动免交'
                            : isCurrentRegistered
                            ? '本项已加入总览看板 · 点选座号标记缺交，或点击下方「移出登记」'
                            : '尚未加入总览看板 · 标完缺交座号或点击下方「确定登记此项」后即在总览展示卡片',
                        style: TextStyle(
                                fontSize: 12.5,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: onOpenSeatSettings,
                        icon: const Icon(Icons.groups_rounded, size: 18),
                        label: Text(
                          excludedCount > 0
                              ? '共 ${activeSeats.length} 座（跳过 $excludedCount）'
                              : '共 ${activeSeats.length} 座',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Seat Grid
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final cols = math.max(
                          5,
                          math.min(10, (box.maxWidth / 92).floor()),
                        );
                        return GridView.builder(
                          itemCount: activeSeats.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                childAspectRatio: 1.32,
                              ),
                          itemBuilder: (context, idx) {
                            final seat = activeSeats[idx];
                            final isLeave = leaveSet.contains(seat);
                            final isMissing =
                                !isEditingLeave &&
                                activeMissingSet.contains(seat);
                            final Color bg;
                            final Color fg;
                            final Color border;
                            String? tag;
                            if (isEditingLeave) {
                              bg = isLeave
                                  ? cs.tertiaryContainer
                                  : cs.surfaceContainer;
                              fg = isLeave
                                  ? cs.onTertiaryContainer
                                  : cs.onSurface;
                              border = isLeave
                                  ? cs.tertiary
                                  : cs.outlineVariant.withValues(alpha: 0.55);
                              if (isLeave) tag = '假';
                            } else if (isLeave) {
                              bg = cs.tertiaryContainer.withValues(alpha: 0.55);
                              fg = cs.onTertiaryContainer;
                              border = cs.tertiary.withValues(alpha: 0.6);
                              tag = '假';
                            } else if (isMissing) {
                              bg = cs.error;
                              fg = cs.onError;
                              border = cs.error;
                              tag = '缺';
                            } else {
                              bg = cs.surfaceContainer;
                              fg = cs.onSurface;
                              border = cs.outlineVariant.withValues(
                                alpha: 0.55,
                              );
                            }

                            return Material(
                              color: bg,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(
                                  color: border,
                                  width: isMissing || isLeave ? 1.8 : 1.0,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                key: ValueKey('seat-tile-$seat'),
                                onTap: () {
                                  if (isEditingLeave) {
                                    ctrl.toggleLeaveSeat(dateKey, seat);
                                  } else if (isLeave) {
                                    showZuoyetieSnackBar(
                                      context,
                                      '$seat号已登记请假，不计入缺交',
                                    );
                                  } else if (activeItemId != null) {
                                    ctrl.toggleMissingSeat(
                                      dateKey,
                                      activeItemId,
                                      seat,
                                    );
                                  }
                                },
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: <Widget>[
                                    Text(
                                      '$seat',
                                      style: TextStyle(
                                        fontSize: (fontPx * 1.15).clamp(
                                          16.0,
                                          26.0,
                                        ),
                                        fontWeight: FontWeight.w800,
                                        color: fg,
                                        fontFeatures: const <FontFeature>[
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    if (tag != null)
                                      Positioned(
                                        top: 4,
                                        right: 6,
                                        child: Text(
                                          tag,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            color: fg,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Bottom-anchored reachable MD3 action bar
                  Container(
                    key: const ValueKey('checkin-bottom-actions'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainer,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: cs.outlineVariant.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: isEditingLeave
                              ? Text(
                                  leaveSeats.isEmpty
                                      ? '当前未标记请假同学'
                                      : '已请假 ${leaveSeats.length} 人：${leaveSeats.map((s) => '$s号').join('、')}',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: t.onSurface,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                )
                              : Text(
                                  activeMissing.isEmpty
                                      ? (isCurrentRegistered
                                            ? '已登记 · 本项全员已交'
                                            : '未发现缺交，点击右侧「确定登记此项」即在总览展示')
                                      : '缺交 ${activeMissing.length} 人：${activeMissing.map((s) => '$s号').join('、')}',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: activeMissing.isNotEmpty
                                        ? cs.error
                                        : t.onSurface,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                        ),
                        const SizedBox(width: 10),
                        if (isEditingLeave) ...<Widget>[
                          if (leaveSeats.isNotEmpty)
                            TextButton(
                              onPressed: () => ctrl.clearLeaveForDay(dateKey),
                              child: const Text('清空请假'),
                            ),
                          const SizedBox(width: 6),
                          FilledButton.tonal(
                            onPressed: allItems.isNotEmpty
                                ? () => onSelectItem(allItems.first.item.id)
                                : onFinish,
                            child: Text(
                              allItems.isNotEmpty ? '去选作业项' : '完成登记',
                            ),
                          ),
                        ] else if (activeItemId != null) ...<Widget>[
                          if (isCurrentRegistered)
                            OutlinedButton(
                              onPressed: () {
                                ctrl.unregisterCheckinItem(
                                  dateKey,
                                  activeItemId,
                                );
                                showZuoyetieSnackBar(context, '已从登记总览移除该作业卡片');
                              },
                              child: const Text('移出登记'),
                            ),
                          if (activeMissing.isNotEmpty) ...<Widget>[
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: () => ctrl.clearMissingForItem(
                                dateKey,
                                activeItemId,
                              ),
                              child: const Text('标为已齐'),
                            ),
                          ],
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            key: const ValueKey('checkin-confirm-item'),
                            onPressed: () {
                              ctrl.registerCheckinItem(dateKey, activeItemId);
                              final idx = allItems.indexWhere(
                                (e) => e.item.id == activeItemId,
                              );
                              if (!isCurrentRegistered) {
                                showZuoyetieSnackBar(
                                  context,
                                  '已确定登记「${activeEntry!.subject.name} · ${activeEntry!.item.book}」',
                                  icon: Icons.check_circle_outline_rounded,
                                );
                              }
                              if (idx >= 0 && idx + 1 < allItems.length) {
                                onSelectItem(allItems[idx + 1].item.id);
                              } else {
                                onFinish();
                              }
                            },
                            icon: Icon(
                              isCurrentRegistered
                                  ? Icons.arrow_forward_rounded
                                  : Icons.check_rounded,
                              size: 18,
                            ),
                            label: Text(
                              isCurrentRegistered ? '确定 · 下一项' : '确定登记此项',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );

    if (isNarrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          leftRail,
          const SizedBox(height: 10),
          Expanded(child: rightPanel),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(width: railWidth, child: leftRail),
        const SizedBox(width: 16),
        Expanded(child: rightPanel),
      ],
    );
  }
}

class _RailSelectorItem extends StatelessWidget {
  const _RailSelectorItem({
    super.key,
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badgeText,
    required this.badgeBg,
    required this.badgeFg,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final String badgeText;
  final Color badgeBg;
  final Color badgeFg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: selected
          ? cs.secondaryContainer.withValues(alpha: 0.7)
          : cs.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected
              ? cs.primary
              : cs.outlineVariant.withValues(alpha: 0.5),
          width: selected ? 1.8 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    icon,
                    size: 17,
                    color: selected ? cs.primary : cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: badgeFg,
                      ),
                    ),
                  ),
                ],
              ),
              if (subtitle.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
