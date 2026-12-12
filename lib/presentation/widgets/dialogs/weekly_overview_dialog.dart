import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/homework_db.dart';

/// Mon–Sun Weekly Overview dialog with 4 KPI cards, 7-day vertical bars,
/// and per-subject horizontal breakdown.
class WeeklyOverviewDialog extends StatelessWidget {
  const WeeklyOverviewDialog({
    super.key,
    required this.db,
    required this.activeDate,
    required this.onJumpDate,
  });

  final HomeworkDb db;
  final String activeDate;
  final ValueChanged<String> onJumpDate;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final today = ZuoyetieDateUtils.todayKey();
    final monday = ZuoyetieDateUtils.workWeekKeys(activeDate).first;
    final weekKeys = List<String>.generate(
      7,
      (i) => ZuoyetieDateUtils.shiftKey(monday, i),
    );

    final dayCounts = <int>[];
    final subjectCounts = <String, int>{};
    var total = 0;
    var activeDays = 0;
    var maxDayIdx = 0;
    var maxDayVal = 0;

    for (var i = 0; i < weekKeys.length; i++) {
      final map = db.dayMap(weekKeys[i]);
      var c = 0;
      for (final entry in map.entries) {
        c += entry.value.length;
        subjectCounts[entry.key] =
            (subjectCounts[entry.key] ?? 0) + entry.value.length;
      }
      dayCounts.add(c);
      total += c;
      if (c > 0) activeDays++;
      if (c > maxDayVal) {
        maxDayVal = c;
        maxDayIdx = i;
      }
    }

    final avg = activeDays == 0 ? 0.0 : total / activeDays;
    final busiestLabel = maxDayVal == 0
        ? '—'
        : '${ZuoyetieDateUtils.weekdayLabels[maxDayIdx]} ($maxDayVal)';

    final sortedSubjects = subjectCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maxSubjectCount = sortedSubjects.isEmpty
        ? 1
        : math.max(1, sortedSubjects.first.value);

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.bar_chart_rounded, color: t.primary, size: 26),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '本周作业总览',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: t.onSurface,
                          ),
                        ),
                        Text(
                          '${weekKeys.first} ~ ${weekKeys.last}（周一至周日）',
                          style: TextStyle(
                            fontSize: 13,
                            color: t.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // 4 KPI Cards
              Row(
                children: <Widget>[
                  _KpiTile(label: '本周总条数', value: '$total'),
                  const SizedBox(width: 10),
                  _KpiTile(label: '有作业日均', value: avg.toStringAsFixed(1)),
                  const SizedBox(width: 10),
                  _KpiTile(label: '最多的一天', value: busiestLabel),
                  const SizedBox(width: 10),
                  _KpiTile(label: '涉及科目', value: '${sortedSubjects.length} 科'),
                ],
              ),
              const SizedBox(height: 20),

              // 5-day vertical bar chart (BAR_MAX_PX = 110)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: t.surfaceContainer,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    for (var i = 0; i < weekKeys.length; i++)
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            onJumpDate(weekKeys[i]);
                            Navigator.of(context).pop();
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  '${dayCounts[i]}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: weekKeys[i] == today
                                        ? t.primary
                                        : t.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                SizedBox(
                                  height:
                                      MediaQuery.sizeOf(context).height < 700
                                      ? 70
                                      : 110,
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 280,
                                      ),
                                      width: 34,
                                      height: maxDayVal == 0
                                          ? 6
                                          : math.max(
                                              6,
                                              (MediaQuery.sizeOf(context)
                                                              .height <
                                                          700
                                                      ? 70
                                                      : 110) *
                                                  (dayCounts[i] / maxDayVal),
                                            ),
                                      decoration: BoxDecoration(
                                        color: weekKeys[i] == today
                                            ? t.primary
                                            : t.primary.withValues(alpha: 0.42),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  ZuoyetieDateUtils.weekdayLabels[i],
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: weekKeys[i] == today
                                        ? FontWeight.w800
                                        : FontWeight.w500,
                                    color: weekKeys[i] == today
                                        ? t.primary
                                        : t.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Subject breakdown
              Text(
                '各科作业分布',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: t.onSurface,
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: sortedSubjects.isEmpty
                    ? Center(
                        child: Text(
                          '本周暂无作业统计数据',
                          style: TextStyle(color: t.onSurfaceVariant),
                        ),
                      )
                    : ListView.separated(
                        itemCount: sortedSubjects.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, idx) {
                          final e = sortedSubjects[idx];
                          final sub = db.subject(e.key);
                          if (sub == null) return const SizedBox.shrink();
                          final accent = sub.accentForTheme(t.themeId);
                          final ratio = e.value / maxSubjectCount;

                          return Row(
                            children: <Widget>[
                              SizedBox(
                                width: 64,
                                child: Text(
                                  sub.name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    value: ratio,
                                    minHeight: 14,
                                    backgroundColor: t.surfaceContainerHigh,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      accent,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              SizedBox(
                                width: 48,
                                child: Text(
                                  '${e.value} 条',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: t.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: t.surfaceContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: t.onSurface,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
