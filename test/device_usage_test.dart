import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:zuoyetie/application/providers/device_usage.dart';
import 'package:zuoyetie/core/constants/subjects.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';

void main() {
  test('logs are opt-in, local and erased on withdrawal', () async {
    final dir = await Directory.systemTemp.createTemp('zuoyetie_local_test_');
    final file = File(p.join(dir.path, 'local-usage.json'));
    addTearDown(() async {
      if (await file.exists()) await file.delete();
      await dir.delete();
    });
    final fresh = await DeviceUsage.open(dir.path);
    expect(fresh.finished, isFalse);
    fresh.record(UsageEvent.launch);
    await fresh.settled;
    expect(await file.exists(), isFalse);
    await fresh.configure(enabled: false, finish: true);
    final skipped = await DeviceUsage.open(dir.path);
    expect(skipped.finished, isTrue);
    expect(skipped.enabled, isFalse);
    await skipped.configure(enabled: true);
    skipped.record(UsageEvent.manual);
    skipped.record(UsageEvent.manual);
    await skipped.settled;
    final decoded = jsonDecode(await file.readAsString());
    expect(decoded['events'], hasLength(2));
    expect(
      decoded['events'][0].keys,
      unorderedEquals(['event', 'at', 'version']),
    );
    expect(decoded['events'][0]['event'], 'manual');
    final reopened = await DeviceUsage.open(dir.path);
    expect(reopened.total, 2);
    expect(reopened.events.last.event, UsageEvent.manual);
    await reopened.clear();
    expect(reopened.total, 0);
    reopened.record(UsageEvent.style);
    await reopened.configure(enabled: false);
    expect((await DeviceUsage.open(dir.path)).total, 0);
    await file.writeAsString('invalid');
    expect((await DeviceUsage.open(dir.path)).enabled, isFalse);
    expect(
      HomeworkDb.blank().toSafeExportJson().containsKey('events'),
      isFalse,
    );
  });
  test('pre-existing board skips automatic guide on upgrade', () async {
    final dir = await Directory.systemTemp.createTemp('zuoyetie_upgrade_test_');
    final db = File(p.join(dir.path, 'data.json'));
    addTearDown(() async {
      await db.delete();
      await dir.delete();
    });
    await db.writeAsString('{}');
    final device = await DeviceUsage.open(dir.path);
    expect(device.finished, isTrue);
    expect(device.enabled, isFalse);
  });
  test(
    'manual books and homework round trip, legacy books default to page',
    () {
      const b = BookEntry(name: '摘抄本', kind: BookKind.manual);
      expect(BookEntry.fromJson(b.toJson())?.kind, BookKind.manual);
      expect(BookEntry.fromJson({'name': '旧作业本'})?.kind, BookKind.page);
      const item = HomeworkItem(
        id: '1',
        book: '摘抄本',
        detail: '选读一篇',
        manual: true,
        ts: 1,
      );
      expect(HomeworkItem.fromJson(item.toJson())?.manual, isTrue);
      expect(
        item.copyWith(manual: false).toJson().containsKey('manual'),
        isFalse,
      );
    },
  );
}
