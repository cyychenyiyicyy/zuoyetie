/// Calendar & date key utilities matching yitie's YYYY-MM-DD conventions.
library;

class ZuoyetieDateUtils {
  const ZuoyetieDateUtils._();

  static final RegExp _dateKeyRe = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  static const List<String> weekdayLabels = <String>[
    '周一',
    '周二',
    '周三',
    '周四',
    '周五',
    '周六',
    '周日',
  ];

  static String formatKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String todayKey([DateTime? now]) => formatKey(now ?? DateTime.now());

  /// Validates real calendar date in range 1970..2999.
  static DateTime? parseKey(String? key) {
    if (key == null) return null;
    final match = _dateKeyRe.firstMatch(key.trim());
    if (match == null) return null;
    final y = int.parse(match.group(1)!);
    final m = int.parse(match.group(2)!);
    final d = int.parse(match.group(3)!);
    if (y < 1970 || y > 2999 || m < 1 || m > 12 || d < 1 || d > 31) {
      return null;
    }
    final dt = DateTime(y, m, d);
    if (dt.year != y || dt.month != m || dt.day != d) {
      return null;
    }
    return dt;
  }

  static bool isValidDateKey(String? key) => parseKey(key) != null;

  static String shiftKey(String dateKey, int deltaDays) {
    final base = parseKey(dateKey) ?? DateTime.now();
    return formatKey(DateTime(base.year, base.month, base.day + deltaDays));
  }

  static int daysBetween(String olderKey, String newerKey) {
    final a = parseKey(olderKey);
    final b = parseKey(newerKey);
    if (a == null || b == null) return 0;
    return b.difference(a).inDays;
  }

  /// Strictly Monday–Friday of the week containing [anchorKey].
  static List<String> workWeekKeys(String anchorKey) {
    final dt = parseKey(anchorKey) ?? DateTime.now();
    final monday = DateTime(dt.year, dt.month, dt.day - (dt.weekday - 1));
    return List<String>.generate(
      5,
      (i) => formatKey(DateTime(monday.year, monday.month, monday.day + i)),
    );
  }

  static bool isWeekendSoon([DateTime? now]) {
    final dt = now ?? DateTime.now();
    return dt.weekday == DateTime.thursday || dt.weekday == DateTime.friday;
  }

  /// Friendly Chinese display label, e.g. "12月12日 周六".
  static String formatDisplay(String dateKey) {
    final dt = parseKey(dateKey);
    if (dt == null) return dateKey;
    final wd = weekdayLabels[dt.weekday - 1];
    return '${dt.month}月${dt.day}日 $wd';
  }

  static String relativeBadge(String dateKey, [DateTime? now]) {
    final today = todayKey(now);
    final diff = daysBetween(today, dateKey);
    if (diff == 0) return '今天';
    if (diff == -1) return '昨天';
    if (diff == -2) return '前天';
    if (diff == 1) return '明天';
    if (diff == 2) return '后天';
    final dt = parseKey(dateKey);
    if (dt == null) return dateKey;
    return '${dt.month}/${dt.day}';
  }

  /// Default homework date for check-in mode (L2):
  /// - When [populatedDateKeys] is supplied, selects the most recent past date
  ///   that actually has homework (naturally handling Saturday makeup classes).
  /// - Fallback: Monday -> last Friday (3 days ago), Tuesday..Sunday -> yesterday.
  static String defaultCheckinDateKey([
    DateTime? now,
    Iterable<String>? populatedDateKeys,
  ]) {
    final dt = now ?? DateTime.now();
    final today = formatKey(dt);
    if (populatedDateKeys != null) {
      final past = populatedDateKeys
          .where((k) => isValidDateKey(k) && k.compareTo(today) < 0)
          .toList()
        ..sort();
      if (past.isNotEmpty) {
        return past.last;
      }
    }
    final delta = dt.weekday == DateTime.monday ? -3 : -1;
    return formatKey(DateTime(dt.year, dt.month, dt.day + delta));
  }

  /// Human-friendly label for the default check-in date.
  static String defaultCheckinDateLabel([
    DateTime? now,
    Iterable<String>? populatedDateKeys,
  ]) {
    final dt = now ?? DateTime.now();
    final target = defaultCheckinDateKey(dt, populatedDateKeys);
    final diff = daysBetween(formatKey(dt), target);
    if (diff == -1) return '昨天';
    if (diff == -2) return '前天';
    if (diff == -3 && dt.weekday == DateTime.monday) return '上周五';
    return relativeBadge(target, dt);
  }

  static bool isBirthdayEasterEgg([DateTime? now]) {
    final dt = now ?? DateTime.now();
    return dt.month == 10 && dt.day == 27;
  }
}
