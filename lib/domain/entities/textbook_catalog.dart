/// Textbook catalog & lesson models matching `assets/books/books-*.json`.
library;

class LessonEntry {
  const LessonEntry({
    required this.seq,
    required this.no,
    required this.title,
    required this.chapter,
  });

  final int seq;
  final String no;
  final String title;
  final String chapter;

  String get displayLabel => title.isEmpty ? no : '$no $title';

  factory LessonEntry.fromJson(Map<String, dynamic> json) {
    final chapter = (json['chapter'] ?? '').toString().trim();
    return LessonEntry(
      seq: (json['seq'] as num?)?.toInt() ?? 0,
      no: (json['no'] ?? '').toString().trim(),
      title: (json['title'] ?? '').toString().trim(),
      chapter: chapter.isEmpty ? '未分章' : chapter,
    );
  }
}

class TextbookCatalog {
  const TextbookCatalog({
    required this.subject,
    required this.subjectName,
    required this.book,
    required this.publisher,
    required this.structure,
    required this.lessons,
  });

  final String subject;
  final String subjectName;
  final String book;
  final String publisher;
  final String structure;
  final List<LessonEntry> lessons;

  List<String> get chapters {
    final out = <String>[];
    for (final l in lessons) {
      if (!out.contains(l.chapter)) out.add(l.chapter);
    }
    return out;
  }

  /// Finds the index of the lesson matching a previous homework detail/lessonTitle.
  int findLessonIndex({String? detail, String? lessonTitle}) {
    final d = (detail ?? '').trim();
    final t = (lessonTitle ?? '').trim();
    if (d.isEmpty && t.isEmpty) return -1;
    for (var i = 0; i < lessons.length; i++) {
      final l = lessons[i];
      if (t.isNotEmpty && l.title.isNotEmpty && l.title == t) return i;
      if (d.isNotEmpty && l.no.isNotEmpty && (d == l.no || d.startsWith('${l.no} '))) {
        return i;
      }
    }
    return -1;
  }

  factory TextbookCatalog.fromJson(Map<String, dynamic> json) {
    final rawLessons = json['lessons'] is List ? json['lessons'] as List<dynamic> : const <dynamic>[];
    final lessons = rawLessons
        .whereType<Map<String, dynamic>>()
        .map(LessonEntry.fromJson)
        .toList()
      ..sort((a, b) => a.seq.compareTo(b.seq));
    return TextbookCatalog(
      subject: (json['subject'] ?? '').toString(),
      subjectName: (json['subjectName'] ?? '').toString(),
      book: (json['book'] ?? '').toString(),
      publisher: (json['publisher'] ?? '').toString(),
      structure: (json['structure'] ?? '').toString(),
      lessons: lessons,
    );
  }
}
