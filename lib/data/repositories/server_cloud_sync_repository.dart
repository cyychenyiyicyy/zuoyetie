import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/entities/checkin_models.dart';
import '../../domain/entities/homework_db.dart';
import '../../domain/entities/homework_item.dart';
import '../../domain/repositories/cloud_sync_repository.dart';
import 'webdav_sync_repository.dart';

/// A class shares only homework and subject identities. Keep the last agreed
/// snapshot locally so deletion is distinguishable from an offline addition.
class ServerCloudSyncRepository implements CloudSyncRepository {
  ServerCloudSyncRepository({http.Client? client})
    : _client = client ?? http.Client() {
    _webdav = WebDavSyncRepository(client: _client);
  }
  final http.Client _client;
  late final WebDavSyncRepository _webdav;
  void close() => _client.close();

  static Map<String, dynamic> payload(HomeworkDb db) => {
    'subjects': db.profiles.values.map((v) => v.toJson()).toList(),
    'archivedSubjects': db.archived.toList()..sort(),
    'days': {
      for (final day in db.days.keys.toList()..sort())
        day: {
          for (final group in db.days[day]!.keys.toList()..sort())
            group: db
                .itemsFor(day, group)
                .map((item) => item.toJson())
                .toList(),
        },
    },
    if (!db.checkin.isDefaultEmpty) 'checkin': db.checkin.toJson(),
  };

  @override
  String computeSyncHash(HomeworkDb db) => jsonEncode(payload(db));

  static (HomeworkDb, int) mergeRemoteDays(
    HomeworkDb local,
    HomeworkDb remote, {
    HomeworkDb? previous,
  }) {
    final base = previous ?? HomeworkDb.blank();
    final profiles = {...remote.profiles, ...local.profiles};
    for (final id in base.profiles.keys) {
      if (jsonEncode(local.profiles[id]?.toJson()) ==
          jsonEncode(base.profiles[id]?.toJson())) {
        final updated = remote.profiles[id];
        if (updated != null) profiles[id] = updated;
      }
    }
    final archived = {...remote.archived};
    for (final id in {...base.archived, ...local.archived}) {
      if (base.archived.contains(id) != local.archived.contains(id)) {
        local.archived.contains(id) ? archived.add(id) : archived.remove(id);
      }
    }
    final days = <String, Map<String, List<HomeworkItem>>>{};
    var added = 0;
    for (final day in {...local.days.keys, ...remote.days.keys}) {
      for (final id in {
        ...local.dayMap(day).keys,
        ...remote.dayMap(day).keys,
      }) {
        Map<String, HomeworkItem> items(HomeworkDb db) => {
          for (final item in db.itemsFor(day, id)) item.id: item,
        };
        final old = items(base);
        final here = items(local);
        final result = items(remote);
        for (final key in {...old.keys, ...here.keys}) {
          final current = here[key];
          if (jsonEncode(current?.toJson()) == jsonEncode(old[key]?.toJson())) {
            continue;
          }
          if (current == null) {
            result.remove(key);
          } else {
            result[key] = current;
          }
        }
        added += result.keys.where((key) => !here.containsKey(key)).length;
        if (result.isNotEmpty) (days[day] ??= {})[id] = result.values.toList();
      }
    }
    final mergedCheckin = _mergeCheckin(
      local.checkin,
      remote.checkin,
      base.checkin,
    );
    return (
      local.copyWith(
        days: days,
        profiles: profiles,
        archived: archived,
        checkin: mergedCheckin,
      ),
      added,
    );
  }

  static CheckinData _mergeCheckin(
    CheckinData local,
    CheckinData remote,
    CheckinData base,
  ) {
    final localConfigChanged =
        jsonEncode(local.seatConfig.toJson()) !=
        jsonEncode(base.seatConfig.toJson());
    final seatConfig = localConfigChanged
        ? local.seatConfig
        : (remote.seatConfig.isDefault ? local.seatConfig : remote.seatConfig);

    final mergedDays = <String, DayCheckinRecord>{};
    final allDates = <String>{
      ...local.days.keys,
      ...remote.days.keys,
      ...base.days.keys,
    };
    for (final day in allDates) {
      final b = base.recordFor(day);
      final l = local.recordFor(day);
      final r = remote.recordFor(day);

      final leave = _mergeIntSet(b.leaveSeats, l.leaveSeats, r.leaveSeats);
      final missing = <String, List<int>>{};
      final allItems = <String>{
        ...b.missingByItem.keys,
        ...l.missingByItem.keys,
        ...r.missingByItem.keys,
      };
      for (final itemId in allItems) {
        final mergedSeats = _mergeIntSet(
          b.missingFor(itemId),
          l.missingFor(itemId),
          r.missingFor(itemId),
        );
        if (mergedSeats.isNotEmpty) {
          missing[itemId] = mergedSeats;
        }
      }
      final registered = _mergeStringSet(
        b.registeredItems,
        l.registeredItems,
        r.registeredItems,
      );
      final rec = DayCheckinRecord(
        leaveSeats: leave,
        missingByItem: missing,
        registeredItems: registered,
      );
      if (!rec.isEmpty) {
        mergedDays[day] = rec;
      }
    }
    return CheckinData(seatConfig: seatConfig, days: mergedDays);
  }

  static List<int> _mergeIntSet(
    List<int> base,
    List<int> local,
    List<int> remote,
  ) {
    final b = base.toSet();
    final l = local.toSet();
    final r = remote.toSet();
    final out = <int>{...r};
    for (final s in {...b, ...l}) {
      if (b.contains(s) != l.contains(s)) {
        if (l.contains(s)) {
          out.add(s);
        } else {
          out.remove(s);
        }
      }
    }
    final list = out.toList()..sort();
    return List<int>.unmodifiable(list);
  }

  static List<String> _mergeStringSet(
    List<String> base,
    List<String> local,
    List<String> remote,
  ) {
    final b = base.toSet();
    final l = local.toSet();
    final r = remote.toSet();
    final out = <String>{...r};
    for (final s in {...b, ...l}) {
      if (b.contains(s) != l.contains(s)) {
        if (l.contains(s)) {
          out.add(s);
        } else {
          out.remove(s);
        }
      }
    }
    final list = out.toList()..sort();
    return List<String>.unmodifiable(list);
  }

  Future<http.Response> _requestEndpoint({
    required String url,
    required String bearerToken,
    Map<String, dynamic>? body,
  }) {
    final req =
        http.Request(
            body == null ? 'GET' : 'PUT',
            Uri.parse(url),
          )
          ..followRedirects = false
          ..headers['Authorization'] = 'Bearer $bearerToken';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.bodyBytes = utf8.encode(jsonEncode(body));
    }
    return _client
        .send(req)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 15));
  }

  static CloudSyncResult _failure(int status) => CloudSyncResult(
    ok: false,
    message: switch (status) {
      401 || 403 => '凭证无效或已被吊销，请重新连接',
      429 => '授权尝试过多，请稍后再试',
      413 => '班级作业已超过服务端容量',
      409 => '其他设备正在修改，请稍后重试',
      _ => '同步失败（HTTP $status），请核对服务端地址',
    },
  );

  @override
  Future<CloudSyncResult> synchronize(HomeworkDb db) async {
    // 1. Automatic Central Control Takeover
    if (db.control.isActive) {
      return _synchronizeServerEndpoint(
        db: db,
        endpointUrl: '${db.control.normalizedServerUrl}/api/v1/device/homework',
        bearerToken: db.control.deviceToken,
        readOnly: db.control.effectivePolicy.readOnlyMode,
        labelPrefix: '集控已同步',
      );
    }

    // 2. Standalone WebDAV Cloud Sync
    final config = db.sync;
    if (config.isWebDavMode) {
      return _webdav.synchronize(db);
    }

    // 3. Standalone Custom Sync Server
    if (!config.isConfigured) {
      return const CloudSyncResult(ok: false, message: '请填写 HTTPS 地址和授权码');
    }
    return _synchronizeServerEndpoint(
      db: db,
      endpointUrl: '${config.serverUrl}/v1/homework',
      bearerToken: config.authCode,
      readOnly: false,
      labelPrefix: '已同步',
    );
  }

  Future<CloudSyncResult> _synchronizeServerEndpoint({
    required HomeworkDb db,
    required String endpointUrl,
    required String bearerToken,
    required bool readOnly,
    required String labelPrefix,
  }) async {
    final config = db.sync;
    try {
      final previous = HomeworkDb.fromJson(config.baseline);
      for (var attempt = 0; attempt < 3; attempt++) {
        final response = await _requestEndpoint(
          url: endpointUrl,
          bearerToken: bearerToken,
        );
        if (response.statusCode != 200) return _failure(response.statusCode);
        final raw = jsonDecode(utf8.decode(response.bodyBytes));
        if (raw is! Map<String, dynamic> ||
            raw['revision'] is! int ||
            raw['days'] is! Map ||
            raw['subjects'] is! List ||
            raw['archivedSubjects'] is! List) {
          return const CloudSyncResult(ok: false, message: '服务端数据格式不兼容');
        }
        final remote = HomeworkDb.fromJson(raw);
        final (merged, added) = mergeRemoteDays(db, remote, previous: previous);
        final next = payload(merged);
        if (!readOnly && computeSyncHash(remote) != jsonEncode(next)) {
          final result = await _requestEndpoint(
            url: endpointUrl,
            bearerToken: bearerToken,
            body: {...next, 'revision': raw['revision']},
          );
          if (result.statusCode == 409) continue;
          if (result.statusCode != 200) return _failure(result.statusCode);
        }
        return CloudSyncResult(
          ok: true,
          message: added > 0 ? '$labelPrefix，新增 $added 条作业' : labelPrefix,
          mergedDb: merged.copyWith(sync: config.copyWith(baseline: next)),
          addedCount: added,
        );
      }
      return _failure(409);
    } catch (_) {
      return const CloudSyncResult(ok: false, message: '同步失败，请检查网络与服务端地址');
    }
  }
}
