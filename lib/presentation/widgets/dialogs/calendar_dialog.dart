import 'package:material_ui/material_ui.dart';

import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/homework_db.dart';

/// Month calendar dialog with homework count dots and Go Today action.
class CalendarDialog extends StatefulWidget {
  const CalendarDialog({
    super.key,
    required this.db,
    required this.activeDate,
    required this.onSelectDate,
  });

  final HomeworkDb db;
  final String activeDate;
  final ValueChanged<String> onSelectDate;

  @override
  State<CalendarDialog> createState() => _CalendarDialogState();
}

class _CalendarDialogState extends State<CalendarDialog> {
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final dt = ZuoyetieDateUtils.parseKey(widget.activeDate) ?? DateTime.now();
    _month = DateTime(dt.year, dt.month, 1);
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final todayKey = ZuoyetieDateUtils.todayKey();
    final firstWeekdaySun0 = _month.weekday % 7; // Sun=0..Sat=6
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;

    var monthTotal = 0;
    for (var d = 1; d <= daysInMonth; d++) {
      final k = ZuoyetieDateUtils.formatKey(
        DateTime(_month.year, _month.month, d),
      );
      monthTotal += widget.db.totalCountForDate(k);
    }

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  IconButton(
                    onPressed: () => setState(
                      () => _month = DateTime(_month.year, _month.month - 1, 1),
                    ),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Text(
                      '${_month.year} 年 ${_month.month} 月',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: t.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(
                      () => _month = DateTime(_month.year, _month.month + 1, 1),
                    ),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: const <String>['日', '一', '二', '三', '四', '五', '六']
                    .map(
                      (w) => Expanded(
                        child: Center(
                          child: Text(
                            w,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey,
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const ClampingScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                  ),
                  itemCount: firstWeekdaySun0 + daysInMonth,
                  itemBuilder: (context, index) {
                    if (index < firstWeekdaySun0) {
                      return const SizedBox.shrink();
                    }
                    final day = index - firstWeekdaySun0 + 1;
                    final dateKey = ZuoyetieDateUtils.formatKey(
                      DateTime(_month.year, _month.month, day),
                    );
                    final count = widget.db.totalCountForDate(dateKey);
                    final isActive = dateKey == widget.activeDate;
                    final isToday = dateKey == todayKey;

                    return InkWell(
                      onTap: () {
                        widget.onSelectDate(dateKey);
                        Navigator.of(context).pop();
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        decoration: BoxDecoration(
                          color: isActive
                              ? t.primary
                              : (isToday
                                    ? t.primaryContainer
                                    : Colors.transparent),
                          borderRadius: BorderRadius.circular(14),
                          border: isToday && !isActive
                              ? Border.all(color: t.primary, width: 1.5)
                              : null,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            Text(
                              '$day',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: isActive || isToday
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isActive
                                    ? t.onPrimary
                                    : (isToday
                                          ? t.onPrimaryContainer
                                          : t.onSurface),
                              ),
                            ),
                            if (count > 0) ...<Widget>[
                              Text(
                                '$count 项',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: isActive ? t.onPrimary : t.primary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Text(
                    '本月共记录 $monthTotal 条作业',
                    style: TextStyle(fontSize: 13, color: t.onSurfaceVariant),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      widget.onSelectDate(todayKey);
                      Navigator.of(context).pop();
                    },
                    child: const Text('回到今天'),
                  ),
                  const SizedBox(width: 6),
                  FilledButton.tonal(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('关闭'),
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
