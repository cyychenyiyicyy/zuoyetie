import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/id_generator.dart';
import '../../domain/entities/homework_db.dart';
import '../../domain/entities/homework_item.dart';
import '../../domain/repositories/homework_repository.dart';

/// Atomic local JSON persistence (`data.json` + `data.json.bak`), plus automatic
/// non-destructive migration from legacy ClassTool / 作业贴 data directories.
class LocalHomeworkRepository implements HomeworkRepository {
  LocalHomeworkRepository({this.overrideDataDir});

  final Directory? overrideDataDir;
  String? _cachedDataDir;

  @override
  Future<String> getDataDirectoryPath() async {
    if (_cachedDataDir != null) return _cachedDataDir!;
    if (overrideDataDir != null) {
      await overrideDataDir!.create(recursive: true);
      _cachedDataDir = overrideDataDir!.path;
      return _cachedDataDir!;
    }
    final base = await _resolveUserConfigRoot();
    final dataDir = Directory(p.join(base, AppConstants.dataDirName, 'data'));
    await dataDir.create(recursive: true);
    _cachedDataDir = dataDir.path;
    return _cachedDataDir!;
  }

  Future<String> _resolveUserConfigRoot() async {
    if (Platform.isLinux) {
      final xdg = Platform.environment['XDG_CONFIG_HOME'];
      if (xdg != null && xdg.trim().isNotEmpty) {
        return xdg.trim();
      }
      final home = Platform.environment['HOME'];
      if (home != null && home.trim().isNotEmpty) {
        return p.join(home.trim(), '.config');
      }
    } else if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.trim().isNotEmpty) {
        return appData.trim();
      }
    }
    final dir = await getApplicationSupportDirectory();
    return dir.parent.path;
  }

  Future<File?> _findLegacyDataFile() async {
    if (overrideDataDir != null) return null;
    final root = await _resolveUserConfigRoot();
    for (final legacyName in AppConstants.legacyDataDirNames) {
      final candidate = File(p.join(root, legacyName, 'data', 'data.json'));
      if (await candidate.exists() && await candidate.length() > 2) {
        return candidate;
      }
      final bak = File(p.join(root, legacyName, 'data', 'data.json.bak'));
      if (await bak.exists() && await bak.length() > 2) {
        return bak;
      }
    }
    return null;
  }

  @override
  Future<HomeworkDb> load() async {
    final dir = await getDataDirectoryPath();
    final mainFile = File(p.join(dir, 'data.json'));
    final bakFile = File(p.join(dir, 'data.json.bak'));

    final fromMain = await _tryReadDb(mainFile);
    if (fromMain != null) return fromMain;

    final fromBak = await _tryReadDb(bakFile);
    if (fromBak != null) return fromBak;

    // One-time non-destructive migration from legacy Class Tool / 作业贴
    final legacy = await _findLegacyDataFile();
    if (legacy != null) {
      final migrated = await _tryReadDb(legacy);
      if (migrated != null) {
        await save(migrated);
        return migrated;
      }
    }

    return HomeworkDb.blank();
  }

  Future<HomeworkDb?> _tryReadDb(File file) async {
    try {
      if (!await file.exists()) return null;
      final text = await file.readAsString();
      if (text.trim().isEmpty) return null;
      final decoded = jsonDecode(text);
      return HomeworkDb.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(HomeworkDb db) {
    final next = _writes.then((_) => _save(db));
    _writes = next.catchError((Object _) {});
    return next;
  }

  Future<void> _writes = Future<void>.value();

  Future<void> _save(HomeworkDb db) async {
    final dir = await getDataDirectoryPath();
    final mainPath = p.join(dir, 'data.json');
    final bakPath = p.join(dir, 'data.json.bak');
    final tmpPath = p.join(dir, 'data.json.tmp');
    final jsonMap = db.toJson();

    await Isolate.run(
      () => _writeAtomicJsonFile(jsonMap, mainPath, bakPath, tmpPath),
    );
  }

  @override
  String exportJsonString(HomeworkDb db) {
    return const JsonEncoder.withIndent('  ').convert(db.toSafeExportJson());
  }

  @override
  String exportMarkdown(HomeworkDb db, String dateKey) {
    final display = ZuoyetieDateUtils.formatDisplay(dateKey);
    final buf = StringBuffer('# $display 作业\n\n');
    final map = db.dayMap(dateKey);
    var total = 0;

    for (final s in db.allSubjects) {
      final list = map[s.id];
      if (list == null || list.isEmpty) continue;
      buf.writeln('## ${s.name}（${list.length} 项）');
      for (var i = 0; i < list.length; i++) {
        final item = list[i];
        total++;
        final parts = <String>[item.book];
        if (item.detail.isNotEmpty) parts.add(item.detail);
        if (item.lessonTitle.isNotEmpty &&
            !item.detail.contains(item.lessonTitle)) {
          parts.add(item.lessonTitle);
        }
        final tail = <String>[];
        if (item.due.isNotEmpty) tail.add('交：${item.due}');
        if (item.note.isNotEmpty) tail.add('注：${item.note}');
        final suffix = tail.isEmpty ? '' : '（${tail.join('；')}）';
        buf.writeln('${i + 1}. ${parts.join(' ')}$suffix');
      }
      buf.writeln();
    }

    if (total == 0) {
      buf.writeln('_本日暂无作业记录_');
    }
    return buf.toString();
  }

  @override
  HomeworkDb mergeImportedJson(HomeworkDb current, String rawJson) {
    final decoded = jsonDecode(rawJson);
    final incoming = HomeworkDb.fromJson(decoded);

    final mergedDays = <String, Map<String, List<HomeworkItem>>>{
      for (final d in current.days.entries)
        d.key: <String, List<HomeworkItem>>{
          for (final s in d.value.entries)
            s.key: List<HomeworkItem>.from(s.value),
        },
    };

    for (final d in incoming.days.entries) {
      final targetDay = mergedDays.putIfAbsent(
        d.key,
        () => <String, List<HomeworkItem>>{},
      );
      for (final s in d.value.entries) {
        final list = targetDay.putIfAbsent(s.key, () => <HomeworkItem>[]);
        for (final item in s.value) {
          final duplicate = list.any(
            (e) =>
                e.book == item.book &&
                e.detail == item.detail &&
                e.due == item.due &&
                e.note == item.note,
          );
          if (!duplicate) {
            list.add(item.copyWith(id: IdGenerator.next()));
          }
        }
      }
    }

    return current.mergeSettings(incoming).copyWith(days: mergedDays);
  }
}

void _writeAtomicJsonFile(
  Map<String, dynamic> data,
  String mainPath,
  String bakPath,
  String tmpPath,
) {
  final mainFile = File(mainPath);
  final bakFile = File(bakPath);
  final tmpFile = File(tmpPath);
  final payload = const JsonEncoder.withIndent('  ').convert(data);
  tmpFile.writeAsStringSync(payload, flush: true);

  if (mainFile.existsSync()) {
    try {
      mainFile.copySync(bakFile.path);
    } catch (_) {
      // Best-effort backup copy
    }
  }

  try {
    tmpFile.renameSync(mainFile.path);
  } catch (_) {
    // Fallback for Windows cross-volume or locked rename edge cases
    mainFile.writeAsStringSync(payload, flush: true);
    if (tmpFile.existsSync()) {
      tmpFile.deleteSync();
    }
  }
}
