import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';

/// Only predefined events, time and release version. Never accept free text,
/// exception details, identifiers, assignment data or database snapshots.
enum UsageEvent {
  launch('启动应用'),
  keypad('数字点选'),
  lesson('课时目录'),
  manual('自己填写'),
  quick('常用词'),
  style('保存卡片样式'),
  overview('查看周总览'),
  edit('修改作业'),
  remove('删除作业'),
  writeFailed('保存作业数据失败'),
  loadFailed('读取作业数据失败');

  const UsageEvent(this.label);
  final String label;
}

final deviceUsageProvider = Provider<DeviceUsage>(
  (ref) => DeviceUsage.memory(),
);

class DeviceUsage extends ChangeNotifier {
  DeviceUsage.memory({this.finished = true}) : _file = null;
  DeviceUsage._(this._file, this.finished);

  final File? _file;
  bool finished;
  bool _enabled = false;
  bool get enabled => _enabled;
  static const capacity = 500;
  final _events = <UsageEntry>[];
  List<UsageEntry> get events => List.unmodifiable(_events);
  int count(UsageEvent event) => _events.where((e) => e.event == event).length;
  int get total => _events.length;
  bool writeError = false;
  Future<void> _queue = Future.value();
  Future<void> get settled => _queue;

  static Future<DeviceUsage> open(String directory) async {
    final file = File(p.join(directory, 'local-usage.json'));
    final existing =
        await File(p.join(directory, 'data.json')).exists() ||
        await File(p.join(directory, 'data.json.bak')).exists();
    final usage = DeviceUsage._(file, existing);
    try {
      if (!await file.exists()) return usage;
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map) return usage;
      usage.finished = raw['finished'] == true || existing;
      usage._enabled = raw['enabled'] == true;
      final rows = raw['events'];
      if (usage.enabled && rows is List) {
        usage._events.addAll(
          rows
              .skip(rows.length > capacity ? rows.length - capacity : 0)
              .map(UsageEntry.parse)
              .whereType<UsageEntry>(),
        );
      }
    } on FormatException {
      // Corrupt or absent consent always defaults to off.
    } on FileSystemException {
      usage.writeError = true;
    }
    return usage;
  }

  Future<void> configure({required bool enabled, bool finish = false}) {
    if (finish) finished = true;
    _enabled = enabled;
    if (!enabled) _events.clear();
    return _save();
  }

  void record(UsageEvent e) {
    if (!enabled) return;
    _events.add(UsageEntry(e, DateTime.now().toUtc(), AppConstants.appVersion));
    if (_events.length > capacity) _events.removeAt(0);
    unawaited(_save());
  }

  Future<void> clear() {
    _events.clear();
    return _save();
  }

  Future<void> _save() {
    notifyListeners();
    final file = _file;
    if (file == null) return Future.value();
    _queue = _queue.then((_) async {
      try {
        final content = jsonEncode({
          'finished': finished,
          'enabled': enabled,
          'events': [
            if (enabled)
              for (final e in _events) e.toJson(),
          ],
        });
        await file.writeAsString(content, flush: true);
        if (writeError) {
          writeError = false;
          notifyListeners();
        }
      } on FileSystemException {
        writeError = true;
        notifyListeners();
      }
    });
    return _queue;
  }
}

class UsageEntry {
  const UsageEntry(this.event, this.at, this.version);
  final UsageEvent event;
  final DateTime at;
  final String version;
  bool get failed =>
      event == UsageEvent.writeFailed || event == UsageEvent.loadFailed;
  String get time => at.toLocal().toString().split('.').first;
  Map<String, dynamic> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'event': event.name,
    'version': version,
  };
  static UsageEntry? parse(dynamic raw) {
    if (raw is! Map || raw['at'] is! String || raw['version'] is! String) {
      return null;
    }
    final at = DateTime.tryParse(raw['at'] as String);
    final event = UsageEvent.values
        .where((e) => e.name == raw['event'])
        .firstOrNull;
    final version = raw['version'] as String;
    if (at == null ||
        event == null ||
        !RegExp(r'^\d{1,4}\.\d{1,4}\.\d{1,4}$').hasMatch(version)) {
      return null;
    }
    return UsageEntry(event, at, version);
  }
}
