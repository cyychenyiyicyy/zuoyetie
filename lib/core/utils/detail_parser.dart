/// Smart page/serial/section parser, due-urgency classifier, and book alias normalizer.
library;

enum DueUrgency {
  none,
  today,
  night,
  tomorrow,
  later,
  custom,
}

enum ParsedDetailKind {
  page,
  serial,
  section,
  unknown,
}

class ParsedDetail {
  const ParsedDetail({
    required this.kind,
    required this.start,
    required this.end,
    this.prefix = '',
    this.sectionPrefix = '',
  });

  final ParsedDetailKind kind;
  final int start;
  final int end;
  final String prefix;
  final String sectionPrefix;

  int get span => (end - start + 1).clamp(1, 20);
}

class PageSuggestion {
  const PageSuggestion({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;
}

class DetailParser {
  const DetailParser._();

  static final RegExp _reNotDue = RegExp(r'不交');
  static final RegExp _reToday = RegExp(r'^今天|放学前');
  static final RegExp _reNight = RegExp(r'晚自习');
  static final RegExp _reTomorrow = RegExp(r'^明天');
  static final RegExp _reLater =
      RegExp(r'^(后天|大后天|本周|这周|下周|周[一二三四五六日天])');

  static final RegExp _reSection = RegExp(r'^(\d+(?:\.\d+)+)\b');
  static final RegExp _rePage = RegExp(r'^[Pp]\s*(\d+)(?:\s*[-~—–至到]\s*[Pp]?(\d+))?');
  static final RegExp _reSerial =
      RegExp(r'^(?:第\s*)?(\d+)(?:\s*[-~—–至到]\s*(\d+))?(?:\s*(?:号|套|张|份|次|课|讲|练|题))?$');

  /// Exact urgency classification order matching yitie's `dueUrgency()`.
  static DueUrgency classifyDue(String due) {
    final s = due.trim();
    if (s.isEmpty) return DueUrgency.none;
    if (_reNotDue.hasMatch(s)) return DueUrgency.custom;
    if (_reToday.hasMatch(s)) return DueUrgency.today;
    if (_reNight.hasMatch(s)) return DueUrgency.night;
    if (_reTomorrow.hasMatch(s)) return DueUrgency.tomorrow;
    if (_reLater.hasMatch(s)) return DueUrgency.later;
    return DueUrgency.custom;
  }

  static ParsedDetail? parseDetail(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;

    final sec = _reSection.firstMatch(s);
    if (sec != null) {
      final parts = sec.group(1)!.split('.');
      final last = int.tryParse(parts.last);
      if (last != null) {
        final pref = parts.sublist(0, parts.length - 1).join('.');
        return ParsedDetail(
          kind: ParsedDetailKind.section,
          start: last,
          end: last,
          sectionPrefix: '$pref.',
        );
      }
    }

    final page = _rePage.firstMatch(s);
    if (page != null) {
      final a = int.tryParse(page.group(1)!);
      final b = page.group(2) != null ? int.tryParse(page.group(2)!) : a;
      if (a != null && b != null) {
        return ParsedDetail(
          kind: ParsedDetailKind.page,
          start: a,
          end: b >= a ? b : a,
          prefix: 'P',
        );
      }
    }

    final ser = _reSerial.firstMatch(s);
    if (ser != null) {
      final a = int.tryParse(ser.group(1)!);
      final b = ser.group(2) != null ? int.tryParse(ser.group(2)!) : a;
      if (a != null && b != null) {
        return ParsedDetail(
          kind: ParsedDetailKind.serial,
          start: a,
          end: b >= a ? b : a,
        );
      }
    }

    return null;
  }

  /// Generates smart continuation chips for Mode A (page/serial keypad).
  static List<PageSuggestion> buildNextSuggestions(String? lastDetail) {
    if (lastDetail == null || lastDetail.trim().isEmpty) {
      return const <PageSuggestion>[];
    }
    final parsed = parseDetail(lastDetail);
    if (parsed == null) return const <PageSuggestion>[];

    final out = <PageSuggestion>[];
    switch (parsed.kind) {
      case ParsedDetailKind.page:
        final nextStart = parsed.end + 1;
        final span = parsed.span;
        if (span > 1) {
          final nextEnd = nextStart + span - 1;
          out.add(PageSuggestion(
            label: '接着写 P$nextStart-$nextEnd',
            value: 'P$nextStart-$nextEnd',
          ));
        }
        out.add(PageSuggestion(label: '就一页 P$nextStart', value: 'P$nextStart'));
        out.add(PageSuggestion(
          label: '两页 P$nextStart-${nextStart + 1}',
          value: 'P$nextStart-${nextStart + 1}',
        ));
        out.add(PageSuggestion(label: '同上次 ${lastDetail.trim()}', value: lastDetail.trim()));
      case ParsedDetailKind.serial:
        final next = parsed.end + 1;
        out.add(PageSuggestion(label: '下一号 $next', value: '$next'));
        out.add(PageSuggestion(label: '下两号 $next-${next + 1}', value: '$next-${next + 1}'));
        out.add(PageSuggestion(label: '同上次 ${lastDetail.trim()}', value: lastDetail.trim()));
      case ParsedDetailKind.section:
        final next = parsed.end + 1;
        out.add(PageSuggestion(
          label: '下一节 ${parsed.sectionPrefix}$next',
          value: '${parsed.sectionPrefix}$next',
        ));
        out.add(PageSuggestion(label: '同上次 ${lastDetail.trim()}', value: lastDetail.trim()));
      case ParsedDetailKind.unknown:
        break;
    }
    return out;
  }

  /// Normalizes common book aliases for frequency grouping.
  static String canonicalBookName(String raw) {
    var s = raw.trim();
    s = s.replaceAll('（', '(').replaceAll('）', ')');
    s = s.replaceAll(RegExp(r'\s+'), '');
    if (s == '大本' || s == '练习册大本') return '练习册（大本）';
    if (s == '小本' || s == '练习册小本') return '练习册（小本）';
    if (s == '校本') return '校本作业';
    return raw.trim();
  }

  /// Whether a book defaults to serial number prefix instead of "P".
  static bool preferSerialPrefix(String subjectId, String bookName) {
    if (subjectId == 'chemistry' &&
        (bookName.contains('校本') || bookName.contains('课时'))) {
      return true;
    }
    if (bookName.contains('卷') ||
        bookName.contains('周练') ||
        bookName.contains('套')) {
      return true;
    }
    return false;
  }

  /// Formats note clauses (e.g. "第3、5题不用写" + "家长签字") joined by `；`.
  static String buildNoteClause(String typeLabel, List<int> numbers) {
    if (numbers.isEmpty) return typeLabel;
    final sorted = List<int>.from(numbers)..sort();
    return '第${sorted.join('、')}题$typeLabel';
  }

  /// Combines due day + due period from the extended due picker.
  static String combineDue(String day, String period) {
    final d = day == '不设' ? '' : day;
    final p = period == '不限' ? '' : period;
    if (d.isEmpty && p.isEmpty) return '';
    if (d.isNotEmpty && p.isNotEmpty) return '$d$p交';
    if (d.isNotEmpty) return '$d交';
    return '$p交';
  }
}
