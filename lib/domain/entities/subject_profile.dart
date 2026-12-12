import 'package:material_ui/material_ui.dart';

import '../../core/constants/subjects.dart';

final subjectIcons = <IconData>[
  for (final s in kSubjects) s.icon,
  Icons.palette_rounded,
  Icons.music_note_rounded,
  Icons.sports_basketball_rounded,
  Icons.computer_rounded,
  Icons.language_rounded,
  Icons.star_rounded,
  Icons.architecture_rounded,
  Icons.psychology_rounded,
  Icons.school_rounded,
];

/// Only the editable identity is stored. Built-in catalogs stay tied to stable ids.
class SubjectProfile {
  const SubjectProfile(
    this.id,
    this.name,
    this.shortName,
    this.iconIndex,
    this.colorIndex,
  );
  final String id, name, shortName;
  final int iconIndex, colorIndex;

  factory SubjectProfile.of(SubjectConfig s) => SubjectProfile(
    s.id,
    s.name,
    s.shortName,
    subjectIcons.indexOf(s.icon),
    kSubjects.indexWhere((v) => v.lightAccent == s.lightAccent),
  );

  SubjectConfig get config {
    final base = subjectById(id);
    final colors = kSubjects[colorIndex];
    return SubjectConfig(
      id: id,
      name: name,
      shortName: shortName,
      icon: subjectIcons[iconIndex],
      lightAccent: colors.lightAccent,
      darkAccent: colors.darkAccent,
      defaultBooks:
          base?.defaultBooks ??
          const [BookEntry(name: '练习册', kind: BookKind.page)],
      defaultWords: base?.defaultWords ?? const ['预习', '复习', '订正'],
      hasCatalogAsset: base?.hasCatalogAsset ?? false,
      hideLessonTitleNotice: base?.hideLessonTitleNotice ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'short': shortName,
    'icon': iconIndex,
    'color': colorIndex,
  };
  static SubjectProfile? parse(dynamic raw) {
    if (raw is! Map) return null;
    final id = raw['id'].toString();
    final name = (raw['name'] ?? '').toString().trim();
    if ((!kSubjectMap.containsKey(id) &&
            !RegExp(r'^custom-[a-z0-9-]{1,60}$').hasMatch(id)) ||
        name.isEmpty ||
        name.characters.length > 12) {
      return null;
    }
    final abbr = (raw['short'] ?? '').toString().trim();
    int index(String key, int length) {
      final n = raw[key];
      return n is int && n >= 0 && n < length ? n : 0;
    }

    return SubjectProfile(
      id,
      name,
      abbr.isEmpty ? name.characters.first : abbr.characters.take(2).toString(),
      index('icon', subjectIcons.length),
      index('color', kSubjects.length),
    );
  }
}
