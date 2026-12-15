import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/bubble_themes.dart';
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

class _StudentMissingSummary {
  const _StudentMissingSummary({required this.seat, required this.subjects});
  final int seat;
  final List<String> subjects;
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

/// Classroom Big-Screen Check-In Workspace:
/// - Default view (`!editing`): Editorial Bento Dashboard (deep-emerald progress hero +
///   leave attendance card + subject-tinted progress cards + per-student missing summary).
///   Zero top buttons so back-row viewing is calm and uncluttered.
/// - Registration view (`editing`): Native full-page two-column studio matching the app's
///   Material 3 design language, with balanced left selector rail and right tactile seat keycaps.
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

  List<_StudentMissingSummary> _aggregateByStudent(
    List<_IndexedHomework> flatItems,
    CheckinData checkin,
    String dateKey,
  ) {
    final map = <int, List<String>>{};
    for (final entry in flatItems) {
      final missing = checkin.effectiveMissingSeats(dateKey, entry.item.id);
      for (final seat in missing) {
        final list = map.putIfAbsent(seat, () => <String>[]);
        if (!list.contains(entry.subject.name)) {
          list.add(entry.subject.name);
        }
      }
    }
    final seats = map.keys.toList()..sort();
    return [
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
    final groups = _groupItems(db, dateKey);
    final flatItems = _flattenGroups(groups);

    _IndexedHomework? activeEntry;
    if (flatItems.isNotEmpty) {
      final idx = flatItems.indexWhere((e) => e.item.id == _activeItemId);
      activeEntry = idx >= 0 ? flatItems[idx] : flatItems.first;
    }
    final isEditingLeave = _pickingLeave || activeEntry == null;

    var totalMissing = 0;
    for (final entry in flatItems) {
      totalMissing += checkin.effectiveMissingSeats(dateKey, entry.item.id).length;
    }
    final expectedCount = (activeSeats.length - leaveSeats.length).clamp(
      0,
      activeSeats.length,
    );
    final totalExpectedSlots = expectedCount * flatItems.length;
    final completionRate = totalExpectedSlots == 0
        ? 1.0
        : ((totalExpectedSlots - totalMissing) / totalExpectedSlots).clamp(
            0.0,
            1.0,
          );
    final showRegisterPage = widget.editing && !widget.readOnly;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        24,
        12,
        24,
        AppConstants.dockHeight + 28,
      ),
      child: showRegisterPage
          ? _FullPageRegisterView(
              key: const ValueKey('checkin-register-page'),
              db: db,
              dateKey: dateKey,
              flatItems: flatItems,
              activeEntry: activeEntry,
              isEditingLeave: isEditingLeave,
              checkin: checkin,
              activeSeats: activeSeats,
              expectedCount: expectedCount,
              completionRate: completionRate,
              totalMissing: totalMissing,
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
          : _BentoOverviewPage(
              db: db,
              dateKey: dateKey,
              groups: groups,
              flatItems: flatItems,
              studentSummaries: _aggregateByStudent(
                flatItems,
                checkin,
                dateKey,
              ),
              checkin: checkin,
              activeCount: activeSeats.length,
              expectedCount: expectedCount,
              leaveSeats: leaveSeats,
              totalMissing: totalMissing,
              completionRate: completionRate,
              readOnly: widget.readOnly,
              onTapItem: _openItemEditor,
              onOpenLeave: widget.readOnly ? null : _openLeaveEditor,
              onSwitchToBoard: widget.onSwitchToBoard,
            ),
    );
  }
}

// ============================================================================
// VIEW 1: Classroom Big-Screen Bento Overview Dashboard
// ============================================================================

class _BentoOverviewPage extends StatelessWidget {
  const _BentoOverviewPage({
    required this.db,
    required this.dateKey,
    required this.groups,
    required this.flatItems,
    required this.studentSummaries,
    required this.checkin,
    required this.activeCount,
    required this.expectedCount,
    required this.leaveSeats,
    required this.totalMissing,
    required this.completionRate,
    required this.readOnly,
    required this.onTapItem,
    required this.onOpenLeave,
    required this.onSwitchToBoard,
  });

  final HomeworkDb db;
  final String dateKey;
  final List<_SubjectGroup> groups;
  final List<_IndexedHomework> flatItems;
  final List<_StudentMissingSummary> studentSummaries;
  final CheckinData checkin;
  final int activeCount;
  final int expectedCount;
  final List<int> leaveSeats;
  final int totalMissing;
  final double completionRate;
  final bool readOnly;
  final ValueChanged<String> onTapItem;
  final VoidCallback? onOpenLeave;
  final VoidCallback onSwitchToBoard;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Top Bento Hero Row (Pure Display — ZERO top buttons!)
        RepaintBoundary(
          child: LayoutBuilder(
            builder: (context, bounds) {
              final wide = bounds.maxWidth >= 820;
              final heroCard = _EmeraldHeroCard(
                dateKey: dateKey,
                subjectCount: groups.length,
                itemCount: flatItems.length,
                expectedCount: expectedCount,
                activeCount: activeCount,
                leaveCount: leaveSeats.length,
                totalMissing: totalMissing,
                completionRate: completionRate,
              );
              final leaveCard = _LeaveBentoCard(
                leaveSeats: leaveSeats,
                activeCount: activeCount,
                expectedCount: expectedCount,
              );
              if (wide) {
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(flex: 13, child: heroCard),
                      const SizedBox(width: 16),
                      Expanded(flex: 6, child: leaveCard),
                    ],
                  ),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  heroCard,
                  const SizedBox(height: 12),
                  leaveCard,
                ],
              );
            },
          ),
        ),

        const SizedBox(height: 18),

        // Main Bento Subject Grid + Bottom Student Missing Roll-up
        Expanded(
          child: flatItems.isEmpty
              ? _EmptyCheckinOverview(
                  dateKey: dateKey,
                  leaveSeats: leaveSeats,
                  onSwitchToBoard: onSwitchToBoard,
                  onOpenLeave: onOpenLeave,
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      LayoutBuilder(
                        builder: (context, bounds) {
                          final cols = bounds.maxWidth >= 1060
                              ? math.min(3, groups.length)
                              : bounds.maxWidth >= 680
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
                          return Row(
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
                                        _SubjectBentoCard(
                                          db: db,
                                          group: g,
                                          dateKey: dateKey,
                                          checkin: checkin,
                                          expectedCount: expectedCount,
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
                          );
                        },
                      ),

                      // Per-student missing digest card (fills visual rhythm + super practical!)
                      if (studentSummaries.isNotEmpty)
                        _StudentRollupCard(
                          t: t,
                          summaries: studentSummaries,
                        )
                      else
                        _AllClearCelebrationBanner(t: t, itemCount: flatItems.length),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// Deep-emerald signature Hero Card with self-drawn circular submission ring.
class _EmeraldHeroCard extends StatelessWidget {
  const _EmeraldHeroCard({
    required this.dateKey,
    required this.subjectCount,
    required this.itemCount,
    required this.expectedCount,
    required this.activeCount,
    required this.leaveCount,
    required this.totalMissing,
    required this.completionRate,
  });

  final String dateKey;
  final int subjectCount;
  final int itemCount;
  final int expectedCount;
  final int activeCount;
  final int leaveCount;
  final int totalMissing;
  final double completionRate;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final rel = ZuoyetieDateUtils.relativeBadge(dateKey);
    final pct = (completionRate * 100).round();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: t.isDark
              ? const <Color>[Color(0xFF15372D), Color(0xFF1E4C3E)]
              : const <Color>[Color(0xFF123F33), Color(0xFF1B5D4A)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Colors.white.withValues(alpha: t.isDark ? 0.10 : 0.06),
        ),
      ),
      child: Row(
        children: <Widget>[
          // Circular Completion Ring
          SizedBox(
            width: 82,
            height: 82,
            child: CustomPaint(
              painter: _RingGaugePainter(
                progress: completionRate,
                trackColor: Colors.white.withValues(alpha: 0.16),
                progressColor: const Color(0xFF8EF5BF),
                strokeWidth: 8.5,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      '$pct%',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.05,
                        fontFeatures: <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                    Text(
                      '提交率',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(width: 22),

          // Title & Subtitle
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF8EF5BF).withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        rel,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF9CF8C8),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '作业提交总览',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  ZuoyetieDateUtils.formatDisplay(dateKey),
                  style: const TextStyle(
                    fontSize: 27,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  itemCount == 0
                      ? '当日暂无登记作业'
                      : '共 $subjectCount 科 · $itemCount 项作业 · 参与登记 $activeCount 人',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha: 0.74),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 16),

          // Right-Side Editorial Metric Trio
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _HeroStatColumn(
                value: '$expectedCount',
                label: '应交人数',
                valueColor: Colors.white,
              ),
              _HeroDivider(),
              _HeroStatColumn(
                value: '$leaveCount',
                label: '请假人数',
                valueColor: const Color(0xFFFFD685),
              ),
              _HeroDivider(),
              _HeroStatColumn(
                value: '$totalMissing',
                label: '缺交人次',
                valueColor: totalMissing > 0
                    ? const Color(0xFFFFA8A1)
                    : const Color(0xFF8EF5BF),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroStatColumn extends StatelessWidget {
  const _HeroStatColumn({
    required this.value,
    required this.label,
    required this.valueColor,
  });

  final String value;
  final String label;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Text(
            value,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w900,
              color: valueColor,
              height: 1.05,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.72),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 40,
      color: Colors.white.withValues(alpha: 0.16),
    );
  }
}

/// Companion Attendance / Leave Bento Card next to the Emerald Hero.
class _LeaveBentoCard extends StatelessWidget {
  const _LeaveBentoCard({
    required this.leaveSeats,
    required this.activeCount,
    required this.expectedCount,
  });

  final List<int> leaveSeats;
  final int activeCount;
  final int expectedCount;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final hasLeave = leaveSeats.isNotEmpty;
    final bgGradient = hasLeave
        ? (t.isDark
              ? const <Color>[Color(0xFF332916), Color(0xFF2B2214)]
              : const <Color>[Color(0xFFFFFBF0), Color(0xFFFFF3D6)])
        : (t.isDark
              ? const <Color>[Color(0xFF1B2B23), Color(0xFF17251E)]
              : const <Color>[Color(0xFFF3FBF6), Color(0xFFE5F6EC)]);
    final borderColor = hasLeave
        ? const Color(0xFFD48806).withValues(alpha: t.isDark ? 0.45 : 0.35)
        : t.primary.withValues(alpha: t.isDark ? 0.4 : 0.25);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: bgGradient,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: hasLeave
                      ? const Color(0xFFD48806).withValues(alpha: 0.18)
                      : t.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  hasLeave
                      ? Icons.event_busy_rounded
                      : Icons.verified_user_rounded,
                  size: 19,
                  color: hasLeave ? const Color(0xFFC47A00) : t.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      hasLeave ? '当日请假' : '全员出勤',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: hasLeave
                            ? (t.isDark
                                  ? const Color(0xFFFFDA91)
                                  : const Color(0xFF8A5300))
                            : t.primary,
                      ),
                    ),
                    Text(
                      hasLeave
                          ? '共 ${leaveSeats.length} 人请假，不计入缺交'
                          : '实到 $expectedCount / $activeCount 人，无请假',
                      style: TextStyle(
                        fontSize: 12,
                        color: t.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (hasLeave) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final seat in leaveSeats)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD48806).withValues(
                        alpha: t.isDark ? 0.34 : 0.18,
                      ),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: const Color(0xFFD48806).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      '$seat号',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w900,
                        color: t.isDark
                            ? const Color(0xFFFFDE9E)
                            : const Color(0xFF7D4900),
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
    );
  }
}

/// Subject Bento Card with subtle subject-color gradient wash, top accent bar,
/// per-item submission progress bar, and large back-row-readable seat pills.
class _SubjectBentoCard extends StatelessWidget {
  const _SubjectBentoCard({
    required this.db,
    required this.group,
    required this.dateKey,
    required this.checkin,
    required this.expectedCount,
    required this.readOnly,
    required this.onTapItem,
  });

  final HomeworkDb db;
  final _SubjectGroup group;
  final String dateKey;
  final CheckinData checkin;
  final int expectedCount;
  final bool readOnly;
  final ValueChanged<String> onTapItem;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final accent = group.subject.accentForTheme(t.themeId);
    final bgCfg = db.cardBg[group.subject.id];
    final themeSpec = bgCfg != null && bgCfg.enabled
        ? kBubbleThemeMap[bgCfg.theme]
        : null;
    final tintBase = themeSpec?.bgForTheme(t.themeId) ?? accent;
    final cardSurface = t.isDark
        ? const Color(0xFF1C231E)
        : Colors.white;

    var subjectMissingTotal = 0;
    for (final item in group.items) {
      subjectMissingTotal +=
          checkin.effectiveMissingSeats(dateKey, item.id).length;
    }

    return RepaintBoundary(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: const Alignment(-0.2, 0.7),
            colors: <Color>[
              Color.alphaBlend(
                tintBase.withValues(
                  alpha: themeSpec != null
                      ? (t.isDark ? 0.20 : 0.55)
                      : (t.isDark ? 0.14 : 0.08),
                ),
                cardSurface,
              ),
              cardSurface,
            ],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: accent.withValues(alpha: t.isDark ? 0.28 : 0.18),
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: t.isDark ? 0.24 : 0.045),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Delicate top subject accent bar
            Container(
              height: 4,
              color: accent.withValues(alpha: t.isDark ? 0.75 : 0.65),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // Subject Header
                  Row(
                    children: <Widget>[
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: t.subjectIconBackground(accent),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Icon(
                          group.subject.icon,
                          color: t.subjectIconForeground(accent),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              group.subject.name,
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w900,
                                color: accent,
                              ),
                            ),
                            Text(
                              '${group.items.length} 项作业',
                              style: TextStyle(
                                fontSize: 12,
                                color: t.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: subjectMissingTotal == 0
                              ? const Color(0xFF2E9E5B).withValues(alpha: 0.14)
                              : t.error.withValues(alpha: 0.12),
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

                  const SizedBox(height: 16),

                  for (var i = 0; i < group.items.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    _SubjectHomeworkTile(
                      item: group.items[i],
                      missing: checkin.effectiveMissingSeats(
                        dateKey,
                        group.items[i].id,
                      ),
                      expectedCount: expectedCount,
                      accent: accent,
                      readOnly: readOnly,
                      onTap: () => onTapItem(group.items[i].id),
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

class _SubjectHomeworkTile extends StatelessWidget {
  const _SubjectHomeworkTile({
    required this.item,
    required this.missing,
    required this.expectedCount,
    required this.accent,
    required this.readOnly,
    required this.onTap,
  });

  final HomeworkItem item;
  final List<int> missing;
  final int expectedCount;
  final Color accent;
  final bool readOnly;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final submitted = (expectedCount - missing.length).clamp(0, expectedCount);
    final ratio = expectedCount == 0 ? 1.0 : submitted / expectedCount;
    final allDone = missing.isEmpty;

    return Material(
      color: t.isDark
          ? Colors.white.withValues(alpha: 0.045)
          : t.surface.withValues(alpha: 0.82),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: ValueKey('checkin-overview-item-${item.id}'),
        onTap: readOnly ? null : onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: allDone
                  ? const Color(0xFF2E9E5B).withValues(alpha: 0.25)
                  : t.outlineVariant.withValues(alpha: 0.45),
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
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: t.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (item.due.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        item.due,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                ],
              ),

              const SizedBox(height: 10),

              // Visual Submission Progress Bar
              Row(
                children: <Widget>[
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 7,
                        backgroundColor: t.outlineVariant.withValues(
                          alpha: t.isDark ? 0.35 : 0.30,
                        ),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          allDone ? const Color(0xFF2E9E5B) : accent,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    allDone
                        ? '全员已交 ($submitted/$expectedCount)'
                        : '已交 $submitted/$expectedCount · 缺 ${missing.length} 人',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: allDone
                          ? const Color(0xFF2E9E5B)
                          : t.onSurfaceVariant,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              if (allDone)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2E9E5B).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.check_circle_rounded,
                        size: 18,
                        color: Color(0xFF2E9E5B),
                      ),
                      SizedBox(width: 6),
                      Text(
                        '本项作业已全部交齐',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF2E9E5B),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final seat in missing)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: t.error.withValues(
                            alpha: t.isDark ? 0.28 : 0.12,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: t.error.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Text(
                          '$seat号',
                          style: TextStyle(
                            fontSize: 17,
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
          ),
        ),
      ),
    );
  }
}

/// Bottom per-student roll-up strip so any student can instantly spot their seat number across subjects.
class _StudentRollupCard extends StatelessWidget {
  const _StudentRollupCard({required this.t, required this.summaries});

  final ZuoyetieTokens t;
  final List<_StudentMissingSummary> summaries;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        decoration: BoxDecoration(
          color: t.surfaceContainerLow,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: t.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: t.error.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    Icons.notifications_active_outlined,
                    size: 17,
                    color: t.error,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '待补交同学速览（共 ${summaries.length} 人）',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: t.onSurface,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '按座号汇总，请以下同学尽快补交',
                  style: TextStyle(fontSize: 12.5, color: t.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                for (final entry in summaries)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: t.surfaceContainer,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: entry.subjects.length > 1
                            ? t.error.withValues(alpha: 0.45)
                            : t.outlineVariant.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: t.error,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${entry.seat}号',
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              fontFeatures: <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          entry.subjects.join(' · '),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: t.onSurface,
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

class _AllClearCelebrationBanner extends StatelessWidget {
  const _AllClearCelebrationBanner({required this.t, required this.itemCount});
  final ZuoyetieTokens t;
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: t.isDark
              ? const <Color>[Color(0xFF163327), Color(0xFF1A3B2D)]
              : const <Color>[Color(0xFFECFBF2), Color(0xFFE0F6E9)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xFF2E9E5B).withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.workspace_premium_rounded,
            size: 28,
            color: Color(0xFF2E9E5B),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '太棒了！今日全部 $itemCount 项作业均已全员交齐',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: t.isDark
                    ? const Color(0xFF9CF8C8)
                    : const Color(0xFF145A32),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// VIEW 2: Full-Page Tactile Registration Workbench (Balanced Two-Column M3)
// ============================================================================

class _FullPageRegisterView extends ConsumerWidget {
  const _FullPageRegisterView({
    super.key,
    required this.db,
    required this.dateKey,
    required this.flatItems,
    required this.activeEntry,
    required this.isEditingLeave,
    required this.checkin,
    required this.activeSeats,
    required this.expectedCount,
    required this.completionRate,
    required this.totalMissing,
    required this.excludedCount,
    required this.leaveSeats,
    required this.leaveSet,
    required this.onSelectLeave,
    required this.onSelectItem,
    required this.onFinish,
    required this.onOpenSeatSettings,
  });

  final HomeworkDb db;
  final String dateKey;
  final List<_IndexedHomework> flatItems;
  final _IndexedHomework? activeEntry;
  final bool isEditingLeave;
  final CheckinData checkin;
  final List<int> activeSeats;
  final int expectedCount;
  final double completionRate;
  final int totalMissing;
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
    final activeAccent = isEditingLeave
        ? const Color(0xFFD48806)
        : activeEntry!.subject.accentForTheme(t.themeId);
    final itemSubmitted = (expectedCount - missingSeats.length).clamp(
      0,
      expectedCount,
    );

    return LayoutBuilder(
      builder: (context, bounds) {
        final wide = bounds.maxWidth >= 860;

        // Left Rail: Compact Emerald Progress Mini-Card + Clean Target Selector List
        final selectorRail = RepaintBoundary(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: t.surfaceContainer,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: t.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Mini Deep-Emerald Summary Card (Pure display, zero buttons)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: t.isDark
                          ? const <Color>[Color(0xFF15372D), Color(0xFF1E4C3E)]
                          : const <Color>[Color(0xFF123F33), Color(0xFF1B5D4A)],
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: CustomPaint(
                          painter: _RingGaugePainter(
                            progress: completionRate,
                            trackColor: Colors.white.withValues(alpha: 0.18),
                            progressColor: const Color(0xFF8EF5BF),
                            strokeWidth: 5.5,
                          ),
                          child: Center(
                            child: Text(
                              '${(completionRate * 100).round()}%',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                fontFeatures: <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              ZuoyetieDateUtils.formatDisplay(dateKey),
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '应交 $expectedCount · 请假 ${leaveSeats.length} · 缺交 $totalMissing',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: 0.78),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                Expanded(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: <Widget>[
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

        // Right Workbench: Pure Display Header + Full Balanced Tactile Seat Matrix + Bottom Bar
        final seatWorkbench = RepaintBoundary(
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
            decoration: BoxDecoration(
              color: t.surfaceContainer,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: t.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Context Header (pure display, zero unreachable top buttons!)
                Row(
                  children: <Widget>[
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: activeAccent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        isEditingLeave
                            ? Icons.event_busy_rounded
                            : activeEntry!.subject.icon,
                        color: activeAccent,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            isEditingLeave
                                ? '请假人员登记'
                                : '${activeEntry!.subject.name} · ${activeItem!.book}'
                                      '${activeItem.detail.isNotEmpty ? '  ${activeItem.detail}' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: t.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isEditingLeave
                                ? '点选下方座号标记今日请假（不计入各科缺交）'
                                : '点选下方座号快速登记或取消缺交 · 实交 $itemSubmitted / $expectedCount',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: t.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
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
                        '跳过 $excludedCount 座',
                        style: TextStyle(
                          fontSize: 12,
                          color: t.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 16),

                // Balanced Tactile Seat Keycap Grid (fills space evenly without awkward top gap!)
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
                            final cols = activeSeats.length <= 40
                                ? 8
                                : (gridBounds.maxWidth / 90).floor().clamp(
                                    6,
                                    10,
                                  );
                            final rows = (activeSeats.length / cols).ceil();
                            final cellW =
                                (gridBounds.maxWidth - (cols - 1) * 10) / cols;
                            final naturalCellH =
                                (gridBounds.maxHeight - (rows - 1) * 10) /
                                math.max(1, rows);
                            final targetH = naturalCellH.clamp(54.0, 82.0);
                            final aspect = (cellW / targetH).clamp(1.05, 1.75);

                            return Center(
                              child: GridView.builder(
                                shrinkWrap: true,
                                itemCount: activeSeats.length,
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: cols,
                                      mainAxisSpacing: 10,
                                      crossAxisSpacing: 10,
                                      childAspectRatio: aspect,
                                    ),
                                itemBuilder: (context, idx) {
                                  final seat = activeSeats[idx];
                                  final isLeave = leaveSet.contains(seat);
                                  final isMissing =
                                      !isEditingLeave &&
                                      !isLeave &&
                                      missingSet.contains(seat);
                                  return _TactileSeatKeycap(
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
                              ),
                            );
                          },
                        ),
                ),

                const SizedBox(height: 16),

                // Bottom Integrated Reachable Action Bar with Live Colored Seat Chips
                Container(
                  key: const ValueKey('checkin-bottom-actions'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: t.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: t.outlineVariant.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: _LiveSelectedChipsBar(
                          isLeave: isEditingLeave,
                          seats: isEditingLeave ? leaveSeats : missingSeats,
                        ),
                      ),
                      const SizedBox(width: 12),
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
                width: (bounds.maxWidth * 0.27).clamp(290.0, 360.0),
                child: selectorRail,
              ),
              const SizedBox(width: 16),
              Expanded(child: seatWorkbench),
            ],
          );
        }

        return Column(
          children: <Widget>[
            Expanded(flex: 3, child: seatWorkbench),
            const SizedBox(height: 12),
            SizedBox(height: 190, child: selectorRail),
          ],
        );
      },
    );
  }
}

class _LiveSelectedChipsBar extends StatelessWidget {
  const _LiveSelectedChipsBar({required this.isLeave, required this.seats});

  final bool isLeave;
  final List<int> seats;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    if (seats.isEmpty) {
      return Row(
        children: <Widget>[
          Icon(
            isLeave ? Icons.verified_user_outlined : Icons.check_circle_rounded,
            size: 18,
            color: isLeave ? t.onSurfaceVariant : const Color(0xFF2E9E5B),
          ),
          const SizedBox(width: 7),
          Text(
            isLeave ? '当前无人请假' : '本项作业全员已交',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: isLeave ? t.onSurfaceVariant : const Color(0xFF2E9E5B),
            ),
          ),
        ],
      );
    }

    final chipColor = isLeave ? const Color(0xFFC47A00) : t.error;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          Text(
            isLeave ? '已请假 ${seats.length} 人：' : '缺交 ${seats.length} 人：',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: chipColor,
            ),
          ),
          const SizedBox(width: 6),
          for (final s in seats)
            Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: chipColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$s号',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: chipColor,
                ),
              ),
            ),
        ],
      ),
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
    final selectedBg = Color.alphaBlend(
      accent.withValues(alpha: t.isDark ? 0.16 : 0.055),
      t.surfaceContainerLow,
    );
    return Material(
      color: selected ? selectedBg : t.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? accent
                  : t.outlineVariant.withValues(alpha: 0.5),
              width: selected ? 1.8 : 1,
            ),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Crisp left accent indicator bar when selected
                Container(
                  width: 4,
                  color: selected ? accent : Colors.transparent,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 12, 12, 12),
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
                        const SizedBox(height: 7),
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
                                    borderRadius: BorderRadius.circular(7),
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tactile Keycap Seat Button with refined elevation, crisp tabular typography,
/// and instant state feedback (no heavy filters or blur).
class _TactileSeatKeycap extends StatelessWidget {
  const _TactileSeatKeycap({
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
    final Color fg;
    final Color border;
    final Gradient? gradient;
    final Color? solidBg;
    final List<BoxShadow> shadow;
    final String? tag;

    if (isLeave) {
      gradient = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: t.isDark
            ? const <Color>[Color(0xFF473719), Color(0xFF3A2C14)]
            : const <Color>[Color(0xFFFFF8E6), Color(0xFFFFECC2)],
      );
      solidBg = null;
      border = const Color(0xFFD48806);
      fg = t.isDark ? const Color(0xFFFFDE9E) : const Color(0xFF8A5300);
      shadow = <BoxShadow>[
        BoxShadow(
          color: const Color(0xFFD48806).withValues(alpha: 0.18),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ];
      tag = '假';
    } else if (isMissing) {
      gradient = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[Color(0xFFD32F2F), Color(0xFFB71C1C)],
      );
      solidBg = null;
      border = const Color(0xFFB71C1C);
      fg = Colors.white;
      shadow = <BoxShadow>[
        BoxShadow(
          color: const Color(0xFFD32F2F).withValues(alpha: 0.30),
          blurRadius: 10,
          offset: const Offset(0, 3),
        ),
      ];
      tag = '缺';
    } else {
      gradient = null;
      solidBg = t.surfaceContainerLow;
      border = t.outlineVariant.withValues(alpha: t.isDark ? 0.65 : 0.72);
      fg = t.onSurface;
      shadow = <BoxShadow>[
        BoxShadow(
          color: Colors.black.withValues(alpha: t.isDark ? 0.22 : 0.045),
          blurRadius: 4,
          offset: const Offset(0, 2),
        ),
      ];
      tag = null;
    }

    return Container(
      decoration: BoxDecoration(
        color: solidBg,
        gradient: gradient,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: border,
          width: (isLeave || isMissing) ? 1.8 : 1.0,
        ),
        boxShadow: shadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(15),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(15),
          child: Stack(
            children: <Widget>[
              Center(
                child: Text(
                  '$seat',
                  style: TextStyle(
                    fontSize: 21,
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
              if (tag != null)
                Positioned(
                  right: 7,
                  top: 4,
                  child: Text(
                    tag,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: isMissing
                          ? Colors.white.withValues(alpha: 0.90)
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

/// Lightweight custom painter for the circular submission-rate ring gauge.
class _RingGaugePainter extends CustomPainter {
  const _RingGaugePainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color trackColor;
  final Color progressColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);

    final sweep = (progress.clamp(0.0, 1.0)) * math.pi * 2;
    if (sweep > 0.001) {
      final progressPaint = Paint()
        ..color = progressColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, -math.pi / 2, sweep, false, progressPaint);
    }
  }

  @override
  bool shouldRepaint(_RingGaugePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.progressColor != progressColor ||
      oldDelegate.strokeWidth != strokeWidth;
}
