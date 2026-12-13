import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zuoyetie/data/repositories/server_cloud_sync_repository.dart';
import 'package:zuoyetie/domain/entities/homework_db.dart';
import 'package:zuoyetie/domain/entities/homework_item.dart';
import 'package:zuoyetie/domain/entities/card_style.dart';

void main() {
  test('window mode persists and falls back safely for legacy data', () {
    for (final mode in StartupWindow.values) {
      final initial = UserPrefs(startupWindow: mode);
      expect(
        UserPrefs.fromJson(initial.copyWith(theme: 'dark').toJson())
            .startupWindow,
        mode,
      );
    }
    expect(
      UserPrefs.fromJson({'startupWindow': 'unexpected'}).startupWindow,
      StartupWindow.normal,
    );
  });
  const date = '2026-12-13';
  const cfg = SyncConfig(
    on: 1,
    serverUrl: 'https://example.org/class',
    authCode: 'test-code',
  );
  const desktop = HomeworkItem(id: 'desktop', book: '导学案', ts: 1);
  const phone = HomeworkItem(id: 'android', book: '订正', ts: 2);
  HomeworkDb db(List<HomeworkItem> items) => HomeworkDb(
    sync: cfg,
    days: {
      date: {'math': items},
    },
  );
  test('phone addition survives conflict and retry', () async {
    var reads = 0;
    final repo = ServerCloudSyncRepository(
      client: MockClient((req) async {
        expect(req.url.path, '/class/v1/homework');
        expect(req.headers['Authorization'], 'Bearer test-code');
        expect(req.url.query, isEmpty);
        if (req.method == 'GET') {
          reads++;
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'revision': reads,
                ...ServerCloudSyncRepository.payload(
                  reads == 1 ? HomeworkDb.blank() : db([phone]),
                ),
              }),
            ),
            200,
          );
        }
        final raw = utf8.decode(req.bodyBytes);
        for (final key in [
          'test-code',
          'authCode',
          'prefs',
          'cardStyles',
          'cloudToken',
        ]) {
          expect(raw, isNot(contains(key)));
        }
        if (reads == 1) return http.Response('', 409);
        final sent = HomeworkDb.fromJson(jsonDecode(raw));
        expect(sent.itemsFor(date, 'math').map((v) => v.book), ['订正', '导学案']);
        return http.Response.bytes(req.bodyBytes, 200);
      }),
    );
    final result = await repo.synchronize(db([desktop]));
    expect(result.ok, isTrue);
    expect(result.addedCount, 1);
    expect(reads, 2);
    expect(result.mergedDb!.sync.baseline, isNotEmpty);
    expect(result.mergedDb!.toSafeExportJson().containsKey('sync'), isFalse);
  });
  test('merge propagates edits and deletes while preserving offline work', () {
    final result = ServerCloudSyncRepository.mergeRemoteDays(
      db([phone]),
      db([desktop]),
      previous: db([desktop]),
    );
    expect(result.$1.itemsFor(date, 'math').single.id, phone.id);
    final edit = ServerCloudSyncRepository.mergeRemoteDays(
      db([desktop]),
      db([desktop.copyWith(book: '更正')]),
      previous: db([desktop]),
    );
    expect(edit.$1.itemsFor(date, 'math').single.book, '更正');
    expect(SyncConfig.fromJson({'token': 'legacy', 'on': 1}).enabled, isFalse);
    expect(
      UserPrefs.fromJson(const UserPrefs(hideVoiceTip: true).toJson())
          .hideVoiceTip,
      isTrue,
    );
  });
  test('theme art becomes an editable, removable sticker exactly once', () {
    final style = CardStyle.fromJson(null).editableTheme('mint');
    final layer = style.stickers.single.move(
      locked: true,
      rotation: 45,
      visible: false,
    );
    final copy = CardStyle.fromJson(style.withStickers([layer]).toJson())
        .editableTheme('mint');
    expect(copy.stickers.single.locked, isTrue);
    expect(copy.stickers.single.visible, isFalse);
    expect(copy.stickers.single.rotation, 45);
    expect(copy.withStickers([]).editableTheme('mint').stickers, isEmpty);
    expect(
      copy.editableTheme('lemon', replace: true).stickers.single.asset,
      'lemon',
    );
  });
}
