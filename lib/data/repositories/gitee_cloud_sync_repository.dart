import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/utils/date_utils.dart';
import '../../domain/entities/homework_db.dart';
import '../../domain/entities/homework_item.dart';
import '../../domain/repositories/cloud_sync_repository.dart';

/// Gitee v5 API double-Base64 cloud sync preserving 100% compatibility with
/// `projects/yitie` and `projects/homework-site` (`sync/data.b64`).
class GiteeCloudSyncRepository implements CloudSyncRepository {
  GiteeCloudSyncRepository({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  static String encodeDoubleBase64(Map<String, dynamic> payload) {
    final jsonStr = jsonEncode(payload);
    final innerB64 = base64Encode(utf8.encode(jsonStr));
    return base64Encode(utf8.encode(innerB64));
  }

  static Map<String, dynamic> decodeDoubleBase64(String giteeBase64Content) {
    final cleaned = giteeBase64Content.replaceAll(RegExp(r'\s+'), '');
    final innerB64 = utf8.decode(base64Decode(cleaned)).trim();
    final jsonStr = utf8.decode(base64Decode(innerB64));
    return jsonDecode(jsonStr) as Map<String, dynamic>;
  }

  /// Additive-only merge by `(dateKey, subjectId, item.id)` matching yitie's `mergeRemote`.
  static (HomeworkDb, int) mergeRemoteDays(
    HomeworkDb local,
    HomeworkDb remote,
  ) {
    final mergedDays = <String, Map<String, List<HomeworkItem>>>{
      for (final d in local.days.entries)
        d.key: <String, List<HomeworkItem>>{
          for (final s in d.value.entries)
            s.key: List<HomeworkItem>.from(s.value),
        },
    };

    var added = 0;
    for (final dEntry in remote.days.entries) {
      final targetDay = mergedDays.putIfAbsent(
        dEntry.key,
        () => <String, List<HomeworkItem>>{},
      );
      for (final sEntry in dEntry.value.entries) {
        final targetList = targetDay.putIfAbsent(
          sEntry.key,
          () => <HomeworkItem>[],
        );
        final existingIds = targetList.map((e) => e.id).toSet();
        for (final item in sEntry.value) {
          if (!existingIds.contains(item.id)) {
            targetList.add(item);
            existingIds.add(item.id);
            added++;
          }
        }
      }
    }

    // Run through HomeworkDb.fromJson sanitizer to guarantee invariants
    final sanitized = HomeworkDb.fromJson(
      local.mergeSettings(remote).copyWith(days: mergedDays).toJson(),
    );
    return (sanitized, added);
  }

  @override
  String computeSyncHash(HomeworkDb db) {
    return jsonEncode(db.toSafeExportJson(withImages: false));
  }

  Uri _contentsUri(SyncConfig cfg, String filePath, {bool withQuery = false}) {
    final encodedPath = filePath.split('/').map(Uri.encodeComponent).join('/');
    final base = Uri.parse(
      'https://gitee.com/api/v5/repos/${Uri.encodeComponent(cfg.owner)}/${Uri.encodeComponent(cfg.repo)}/contents/$encodedPath',
    );
    if (!withQuery) return base;
    return base.replace(
      queryParameters: <String, String>{
        'access_token': cfg.token,
        'ref': cfg.branch,
      },
    );
  }

  @override
  Future<CloudSyncResult> upload(
    HomeworkDb db, {
    bool writeDailySnapshot = false,
  }) async {
    final cfg = db.sync;
    if (!cfg.isConfigured) {
      return const CloudSyncResult(ok: false, message: '云同步未配置完整');
    }

    try {
      final content = encodeDoubleBase64(
        db.toSafeExportJson(includeSyncMeta: true, withImages: false),
      );
      final ok = await _upsertFile(
        cfg: cfg,
        filePath: cfg.path,
        content: content,
        message: 'sync ${ZuoyetieDateUtils.todayKey()}',
      );
      if (!ok) {
        return const CloudSyncResult(ok: false, message: '上传失败，请检查令牌或网络');
      }

      if (writeDailySnapshot) {
        final today = ZuoyetieDateUtils.todayKey();
        final snapPath = 'sync/history/$today.b64';
        final existingSha = await _getFileSha(cfg, snapPath);
        if (existingSha == null) {
          await _upsertFile(
            cfg: cfg,
            filePath: snapPath,
            content: content,
            message: 'snapshot $today',
          );
        }
      }

      return const CloudSyncResult(ok: true, message: '已同步至云端');
    } catch (e) {
      return CloudSyncResult(ok: false, message: '上传失败：$e');
    }
  }

  @override
  Future<CloudSyncResult> downloadAndMerge(HomeworkDb currentDb) async {
    final cfg = currentDb.sync;
    if (!cfg.isConfigured) {
      return const CloudSyncResult(ok: false, message: '云同步未配置完整');
    }

    try {
      final res = await _client
          .get(_contentsUri(cfg, cfg.path, withQuery: true))
          .timeout(const Duration(seconds: 25));
      if (res.statusCode != 200) {
        return CloudSyncResult(
          ok: false,
          message: '下载失败（HTTP ${res.statusCode}）',
        );
      }
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final rawContent = (body['content'] ?? '').toString();
      if (rawContent.trim().isEmpty) {
        return const CloudSyncResult(ok: false, message: '云端文件为空');
      }

      final remoteJson = decodeDoubleBase64(rawContent);
      final remoteDb = HomeworkDb.fromJson(remoteJson);
      final (merged, added) = mergeRemoteDays(currentDb, remoteDb);

      return CloudSyncResult(
        ok: true,
        message: added > 0 ? '已从云端合并新增 $added 条作业' : '云端与本地已一致',
        mergedDb: merged,
        addedCount: added,
      );
    } catch (e) {
      return CloudSyncResult(ok: false, message: '恢复失败：$e');
    }
  }

  Future<String?> _getFileSha(SyncConfig cfg, String filePath) async {
    try {
      final res = await _client
          .get(_contentsUri(cfg, filePath, withQuery: true))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      final body = jsonDecode(res.body);
      if (body is Map && body['sha'] != null) {
        return body['sha'].toString();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _upsertFile({
    required SyncConfig cfg,
    required String filePath,
    required String content,
    required String message,
  }) async {
    final sha = await _getFileSha(cfg, filePath);
    final uri = _contentsUri(cfg, filePath);
    final payload = <String, dynamic>{
      'access_token': cfg.token,
      'content': content,
      'message': message,
      'branch': cfg.branch,
      'sha': ?sha,
    };
    const headers = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
    };
    final res = sha != null
        ? await _client
              .put(uri, headers: headers, body: jsonEncode(payload))
              .timeout(const Duration(seconds: 25))
        : await _client
              .post(uri, headers: headers, body: jsonEncode(payload))
              .timeout(const Duration(seconds: 25));
    return res.statusCode >= 200 && res.statusCode < 300;
  }
}
