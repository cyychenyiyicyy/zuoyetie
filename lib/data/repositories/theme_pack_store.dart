import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/theme/theme_pack.dart';

class ThemePackStore {
  ThemePackStore(String dataDirectory)
    : directory = Directory(p.join(dataDirectory, 'themes'));
  final Directory directory;
  static const limit = 16;

  File _file(String id) => File(p.join(directory.path, 'theme-$id.zytheme'));

  Future<List<ThemePack>> load() async {
    final packs = <ThemePack>[];
    try {
      if (!await directory.exists()) return packs;
      await for (final entry in directory.list(followLinks: false)) {
        if (entry is! File || !entry.path.endsWith('.zytheme')) continue;
        try {
          if (await entry.length() > ThemePack.maxBytes) continue;
          final pack = await ThemePack.decode(await entry.readAsBytes());
          if (entry.path == _file(pack.id).path) packs.add(pack);
          if (packs.length >= limit) break;
        } on FormatException {
          // Skip a damaged manifest without blocking the rest of the library.
        } on FileSystemException {
          // A file may disappear during startup.
        }
      }
    } on FileSystemException {
      // The built-ins are always available, even on a read-only volume.
    }
    return packs..sort((a, b) => a.id.compareTo(b.id));
  }

  Future<void> save(ThemePack pack) async {
    if (pack.builtIn) throw ArgumentError('不能替换内置主题');
    await directory.create(recursive: true);
    final target = _file(pack.id);
    final tmp = File(
      '${target.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    await tmp.create(exclusive: true);
    try {
      await tmp.writeAsBytes(pack.encode(), flush: true);
      await tmp.rename(target.path);
    } finally {
      if (await tmp.exists()) await tmp.delete();
    }
  }

  Future<void> remove(ThemePack pack) async {
    if (pack.builtIn) throw ArgumentError('不能删除内置主题');
    final file = _file(pack.id);
    if (await file.exists()) await file.delete();
  }
}
