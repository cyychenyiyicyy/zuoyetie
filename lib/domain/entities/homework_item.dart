import '../../core/utils/id_generator.dart';

/// A single homework entry matching data.json `days[date][subjectId][]`.
class HomeworkItem {
  const HomeworkItem({
    required this.id,
    required this.book,
    this.detail = '',
    this.due = '',
    this.note = '',
    this.lessonTitle = '',
    required this.ts,
    this.source,
    this.manual = false,
  });

  final bool manual;
  final String id;
  final String book;
  final String detail;
  final String due;
  final String note;
  final String lessonTitle;
  final int ts;

  /// Only `'ai-lab'` when auto-added by AI Lab; otherwise null.
  final String? source;

  bool get isFromAiLab => source == 'ai-lab';

  HomeworkItem copyWith({
    String? id,
    String? book,
    String? detail,
    String? due,
    String? note,
    String? lessonTitle,
    int? ts,
    String? source,
    bool clearSource = false,
    bool? manual,
  }) {
    return HomeworkItem(
      id: id ?? this.id,
      manual: manual ?? this.manual,
      book: book ?? this.book,
      detail: detail ?? this.detail,
      due: due ?? this.due,
      note: note ?? this.note,
      lessonTitle: lessonTitle ?? this.lessonTitle,
      ts: ts ?? this.ts,
      source: clearSource ? null : (source ?? this.source),
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'id': id,
      'book': book,
      'detail': detail,
      'due': due,
      'note': note,
      'lessonTitle': lessonTitle,
      'ts': ts,
      if (manual) 'manual': true,
    };
    if (source == 'ai-lab') {
      map['source'] = 'ai-lab';
    }
    return map;
  }

  static HomeworkItem? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final book = (raw['book'] ?? '').toString().trim();
    if (book.isEmpty) return null;
    final rawId = (raw['id'] ?? '').toString().trim();
    final rawTs = raw['ts'];
    final ts = rawTs is num
        ? rawTs.toInt()
        : (int.tryParse(rawTs?.toString() ?? '') ??
              DateTime.now().millisecondsSinceEpoch);
    final src = raw['source']?.toString();
    return HomeworkItem(
      id: rawId.isEmpty ? IdGenerator.next() : rawId,
      book: book,
      manual: raw['manual'] == true,
      detail: (raw['detail'] ?? '').toString().trim(),
      due: (raw['due'] ?? '').toString().trim(),
      note: (raw['note'] ?? '').toString().trim(),
      lessonTitle: (raw['lessonTitle'] ?? '').toString().trim(),
      ts: ts,
      source: src == 'ai-lab' ? 'ai-lab' : null,
    );
  }
}
