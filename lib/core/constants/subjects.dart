import 'package:material_ui/material_ui.dart';

/// Book input mode kind matching data.json `books[].kind`.
enum BookKind {
  page('page'),
  lesson('lesson'),
  manual('manual');

  const BookKind(this.value);
  final String value;

  static BookKind fromString(String? raw) {
    if (raw == 'manual') return BookKind.manual;
    return raw == 'lesson' ? BookKind.lesson : BookKind.page;
  }
}

class BookEntry {
  const BookEntry({required this.name, required this.kind, this.id});

  final String? id;
  final String name;
  final BookKind kind;

  BookEntry copyWith({String? id, String? name, BookKind? kind}) {
    return BookEntry(
      id: id ?? this.id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (id != null) 'id': id,
    'name': name,
    'kind': kind.value,
  };

  static BookEntry? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final name = (raw['name'] ?? '').toString().trim();
    if (name.isEmpty) return null;
    return BookEntry(
      id: raw['id']?.toString(),
      name: name,
      kind: BookKind.fromString(raw['kind']?.toString()),
    );
  }
}

class SubjectConfig {
  const SubjectConfig({
    required this.id,
    required this.name,
    required this.shortName,
    required this.darkAccent,
    required this.lightAccent,
    required this.icon,
    required this.defaultBooks,
    required this.defaultWords,
    this.hasCatalogAsset = true,
    this.hideLessonTitleNotice = false,
  });

  final String id;
  final String name;
  final String shortName;
  final Color darkAccent;
  final Color lightAccent;
  final IconData icon;
  final List<BookEntry> defaultBooks;
  final List<String> defaultWords;
  final bool hasCatalogAsset;
  final bool hideLessonTitleNotice;

  Color accentForTheme(String themeId) =>
      (themeId == 'dark' || themeId == 'christmas') ? darkAccent : lightAccent;
}

/// Exact 10 subjects preserved verbatim from projects/yitie.
const List<SubjectConfig> kSubjects = <SubjectConfig>[
  SubjectConfig(
    id: 'chinese',
    name: '语文',
    shortName: '语',
    darkAccent: Color(0xFFFF8A80),
    lightAccent: Color(0xFFB3261E),
    icon: Icons.menu_book_rounded,
    defaultBooks: <BookEntry>[
      BookEntry(id: 'tbxl', name: '同步学与练', kind: BookKind.page),
      BookEntry(id: 'tbxl_pj', name: '同步学与练·评价作业', kind: BookKind.page),
      BookEntry(id: 'daoxue', name: '导学案', kind: BookKind.lesson),
    ],
    defaultWords: <String>['默写', '背诵', '翻译', '预习', '作文', '小练笔', '周练', '课本思考题'],
  ),
  SubjectConfig(
    id: 'math',
    name: '数学',
    shortName: '数',
    darkAccent: Color(0xFF82B1FF),
    lightAccent: Color(0xFF0B57D0),
    icon: Icons.functions_rounded,
    defaultBooks: <BookEntry>[
      BookEntry(id: 'daoxue', name: '导学案', kind: BookKind.lesson),
      BookEntry(id: 'xiaoben', name: '校本作业', kind: BookKind.page),
      BookEntry(id: 'youhua', name: '优化学案', kind: BookKind.page),
      BookEntry(id: 'lianxi', name: '练习册', kind: BookKind.page),
    ],
    defaultWords: <String>['订正', '试卷', '复习', '临时练习'],
  ),
  SubjectConfig(
    id: 'english',
    name: '英语',
    shortName: '英',
    darkAccent: Color(0xFFFFD180),
    lightAccent: Color(0xFF8F5000),
    icon: Icons.abc_rounded,
    defaultBooks: <BookEntry>[
      BookEntry(id: 'xiaoben', name: '校本作业', kind: BookKind.page),
      BookEntry(id: 'yangguang', name: '阳光课堂', kind: BookKind.page),
      BookEntry(id: 'lianxi_d', name: '练习册（大本）', kind: BookKind.page),
      BookEntry(id: 'daoxue', name: '导学案', kind: BookKind.lesson),
    ],
    defaultWords: <String>['背诵', '周末作业', '试卷', '听写', '作文'],
  ),
  SubjectConfig(
    id: 'physics',
    name: '物理',
    shortName: '物',
    darkAccent: Color(0xFFB388FF),
    lightAccent: Color(0xFF6A3BC4),
    icon: Icons.science_rounded,
    defaultBooks: <BookEntry>[
      BookEntry(id: 'youhua', name: '优化学案', kind: BookKind.page),
      BookEntry(id: 'lianxi', name: '练习', kind: BookKind.page),
      BookEntry(id: 'xiaoben', name: '校本作业', kind: BookKind.page),
      BookEntry(id: 'lianxi_x', name: '练习册（小本）', kind: BookKind.page),
      BookEntry(id: 'daoxue', name: '导学案', kind: BookKind.lesson),
    ],
    defaultWords: <String>['试卷', '订正', '预习', '临时练习'],
  ),
  SubjectConfig(
    id: 'chemistry',
    name: '化学',
    shortName: '化',
    darkAccent: Color(0xFF80CBC4),
    lightAccent: Color(0xFF00695C),
    icon: Icons.biotech_rounded,
    defaultBooks: <BookEntry>[
      BookEntry(id: 'xiaoben', name: '校本作业', kind: BookKind.page),
      BookEntry(id: 'daoxue', name: '导学案', kind: BookKind.lesson),
      BookEntry(id: 'siyi', name: '四翼练习', kind: BookKind.page),
      BookEntry(id: 'lianxi_d', name: '练习册（大本）', kind: BookKind.page),
    ],
    defaultWords: <String>['周练', '订正', '背诵', '试卷'],
  ),
  SubjectConfig(
    id: 'biology',
    name: '生物',
    shortName: '生',
    darkAccent: Color(0xFFA5D6A7),
    lightAccent: Color(0xFF2E6B32),
    icon: Icons.eco_rounded,
    defaultBooks: <BookEntry>[
      BookEntry(id: 'daoxue', name: '导学案', kind: BookKind.lesson),
      BookEntry(id: 'mingxiao', name: '名校学案', kind: BookKind.page),
      BookEntry(id: 'xueli', name: '学历案', kind: BookKind.page),
    ],
    defaultWords: <String>['周练', '错题整理', '订正', '临时练习'],
  ),
  SubjectConfig(
    id: 'politics',
    name: '政治',
    shortName: '政',
    darkAccent: Color(0xFFF48FB1),
    lightAccent: Color(0xFFA61B4A),
    icon: Icons.balance_rounded,
    defaultBooks: <BookEntry>[
      BookEntry(id: 'mingxiao', name: '名校学案', kind: BookKind.page),
      BookEntry(id: 'mingxiao_pj', name: '名校学案·评价作业', kind: BookKind.page),
      BookEntry(id: 'daoxue', name: '导学案', kind: BookKind.lesson),
    ],
    defaultWords: <String>['背诵', '周练', '周末作业', '预习'],
    hideLessonTitleNotice: true,
  ),
  SubjectConfig(
    id: 'history',
    name: '历史',
    shortName: '史',
    darkAccent: Color(0xFFBCAAA4),
    lightAccent: Color(0xFF6D4C41),
    icon: Icons.history_edu_rounded,
    defaultBooks: <BookEntry>[
      BookEntry(id: 'daoxue', name: '导学案', kind: BookKind.lesson),
      BookEntry(id: 'xiaoben', name: '校本作业', kind: BookKind.page),
      BookEntry(id: 'lianxi_d', name: '练习册（大本）', kind: BookKind.page),
    ],
    defaultWords: <String>['试卷', '复习', '背诵', '预习'],
    hideLessonTitleNotice: true,
  ),
  SubjectConfig(
    id: 'geography',
    name: '地理',
    shortName: '地',
    darkAccent: Color(0xFF81D4FA),
    lightAccent: Color(0xFF00618A),
    icon: Icons.public_rounded,
    defaultBooks: <BookEntry>[
      BookEntry(id: 'mingxiao', name: '名校学案', kind: BookKind.page),
      BookEntry(id: 'mingxiao_pj', name: '名校学案·评价作业', kind: BookKind.page),
      BookEntry(id: 'daoxue', name: '导学案', kind: BookKind.lesson),
    ],
    defaultWords: <String>['周练', '试卷', '背诵', '预习'],
  ),
  SubjectConfig(
    id: 'other',
    name: '其他',
    shortName: '其',
    darkAccent: Color(0xFFB0BCB6),
    lightAccent: Color(0xFF58665F),
    icon: Icons.category_rounded,
    defaultBooks: <BookEntry>[
      BookEntry(id: 'other', name: '其他', kind: BookKind.page),
    ],
    defaultWords: <String>['订正', '临时练习'],
    hasCatalogAsset: false,
  ),
];

final Map<String, SubjectConfig> kSubjectMap = <String, SubjectConfig>{
  for (final s in kSubjects) s.id: s,
};

SubjectConfig? subjectById(String id) => kSubjectMap[id];

SubjectConfig? subjectByName(String name) {
  final trimmed = name.trim();
  for (final s in kSubjects) {
    if (s.name == trimmed || s.shortName == trimmed || s.id == trimmed) {
      return s;
    }
  }
  return null;
}
