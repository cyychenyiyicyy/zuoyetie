import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/entities/homework_db.dart';
import '../../domain/repositories/cloud_sync_repository.dart';
import 'server_cloud_sync_repository.dart';

/// Standard RFC 4918 WebDAV cloud sync repository compatible with Nutstore (坚果云),
/// Nextcloud, OwnCloud, AList, Synology NAS, and Nginx/Caddy WebDAV servers.
class WebDavSyncRepository {
  WebDavSyncRepository({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  void close() => _client.close();

  static String normalizeRemotePath(String rawPath) {
    var clean = rawPath.trim().replaceAll('\\', '/');
    if (clean.isEmpty) return '/zuoyetie/homework.json';
    if (!clean.startsWith('/')) clean = '/$clean';
    if (clean.endsWith('/')) clean = '${clean}homework.json';
    return clean;
  }

  static Uri resolveFileUri(String baseUrl, String remotePath) {
    final cleanBase = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final normPath = normalizeRemotePath(remotePath);
    return Uri.parse('$cleanBase$normPath');
  }

  static Map<String, String> _authHeaders(SyncConfig config) {
    final headers = <String, String>{'Cache-Control': 'no-store'};
    final user = config.webdavUsername.trim();
    final pass = config.webdavPassword;
    if (user.isNotEmpty || pass.isNotEmpty) {
      final token = base64Encode(utf8.encode('$user:$pass'));
      headers['Authorization'] = 'Basic $token';
    }
    return headers;
  }

  Future<({bool ok, String message})> testConnection(SyncConfig config) async {
    if (!config.isWebDavConfigured) {
      return (ok: false, message: '请填写有效的 WebDAV 服务器地址');
    }
    try {
      final baseUri = Uri.parse(config.normalizedWebDavUrl);
      final req = http.Request('PROPFIND', baseUri)
        ..headers.addAll(_authHeaders(config))
        ..headers['Depth'] = '0';
      final res = await _client
          .send(req)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 207 || res.statusCode == 200 || res.statusCode == 204) {
        return (ok: true, message: 'WebDAV 连接成功（HTTP ${res.statusCode}）');
      }
      if (res.statusCode == 401 || res.statusCode == 403) {
        return (ok: false, message: 'WebDAV 认证失败，请核对用户名与应用专用密码');
      }
      // Fallback check via GET on target file for minimal WebDAV servers
      final fileRes = await _client
          .get(
            resolveFileUri(config.normalizedWebDavUrl, config.webdavPath),
            headers: _authHeaders(config),
          )
          .timeout(const Duration(seconds: 12));
      if (fileRes.statusCode == 200 || fileRes.statusCode == 404) {
        return (ok: true, message: 'WebDAV 服务可达（状态 ${fileRes.statusCode}）');
      }
      return (ok: false, message: 'WebDAV 测试失败（HTTP ${res.statusCode}）');
    } catch (_) {
      return (ok: false, message: '无法连接 WebDAV 服务器，请检查地址与网络');
    }
  }

  Future<void> _ensureParentDirectories(SyncConfig config) async {
    final normPath = normalizeRemotePath(config.webdavPath);
    final segments = normPath.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.length <= 1) return;
    final cleanBase = config.normalizedWebDavUrl;
    var acc = '';
    for (var i = 0; i < segments.length - 1; i++) {
      acc = '$acc/${segments[i]}';
      try {
        final req = http.Request('MKCOL', Uri.parse('$cleanBase$acc/'))
          ..headers.addAll(_authHeaders(config));
        final streamed = await _client.send(req).timeout(const Duration(seconds: 10));
        await streamed.stream.drain<void>();
      } catch (_) {
        // Ignore if directory already exists (405) or server auto-creates paths
      }
    }
  }

  Future<CloudSyncResult> synchronize(HomeworkDb db) async {
    final config = db.sync;
    if (!config.isWebDavConfigured) {
      return const CloudSyncResult(ok: false, message: '请先填写完整的 WebDAV 地址与同步路径');
    }

    final fileUri = resolveFileUri(config.normalizedWebDavUrl, config.webdavPath);
    final headers = _authHeaders(config);

    try {
      final previous = HomeworkDb.fromJson(config.baseline);
      final getRes = await _client
          .get(fileUri, headers: headers)
          .timeout(const Duration(seconds: 15));

      HomeworkDb remote;
      var remoteExisted = false;
      var remoteWasEmpty = false;
      if (getRes.statusCode == 200) {
        final text = utf8.decode(getRes.bodyBytes).trim();
        if (text.isEmpty) {
          remote = HomeworkDb.blank();
          remoteWasEmpty = true;
        } else {
          remoteExisted = true;
          final decoded = jsonDecode(text);
          if (decoded is! Map<String, dynamic>) {
            return const CloudSyncResult(ok: false, message: 'WebDAV 远端文件格式无效');
          }
          remote = HomeworkDb.fromJson(decoded);
        }
      } else if (getRes.statusCode == 404) {
        remote = HomeworkDb.blank();
        remoteWasEmpty = true;
      } else if (getRes.statusCode == 401 || getRes.statusCode == 403) {
        return const CloudSyncResult(ok: false, message: 'WebDAV 认证失败，请检查账号密码');
      } else {
        return CloudSyncResult(ok: false, message: 'WebDAV 读取失败（HTTP ${getRes.statusCode}）');
      }

      // H1: When remote is missing (404) or empty, NEVER run 3-way deletion against
      // previous baseline (which would wipe local homework!) and NEVER upload an empty
      // file when local is also empty.
      final HomeworkDb merged;
      final int added;
      final int conflicts;
      if (remoteWasEmpty) {
        final localHasData = db.days.isNotEmpty ||
            db.profiles.isNotEmpty ||
            !db.checkin.isDefaultEmpty;
        if (!localHasData) {
          return const CloudSyncResult(
            ok: true,
            message: 'WebDAV 远端与本地均为空，未执行覆盖写入',
          );
        }
        merged = db;
        added = 0;
        conflicts = 0;
      } else {
        final (m, a, c) = ServerCloudSyncRepository.mergeRemoteDaysWithStats(
          db,
          remote,
          previous: previous,
        );
        merged = m;
        added = a;
        conflicts = c;
      }
      final nextPayload = ServerCloudSyncRepository.payload(merged);
      final nextJson = jsonEncode(<String, dynamic>{
        ...nextPayload,
        'webdavUpdatedAt': DateTime.now().millisecondsSinceEpoch,
      });

      final remoteHash = jsonEncode(ServerCloudSyncRepository.payload(remote));
      final nextHash = jsonEncode(nextPayload);

      if (!remoteExisted || remoteHash != nextHash) {
        var putRes = await _client
            .put(
              fileUri,
              headers: <String, String>{
                ...headers,
                'Content-Type': 'application/json; charset=utf-8',
              },
              body: utf8.encode(nextJson),
            )
            .timeout(const Duration(seconds: 18));

        if (putRes.statusCode == 404 || putRes.statusCode == 409) {
          await _ensureParentDirectories(config);
          putRes = await _client
              .put(
                fileUri,
                headers: <String, String>{
                  ...headers,
                  'Content-Type': 'application/json; charset=utf-8',
                },
                body: utf8.encode(nextJson),
              )
              .timeout(const Duration(seconds: 18));
        }

        if (putRes.statusCode != 200 &&
            putRes.statusCode != 201 &&
            putRes.statusCode != 204) {
          if (putRes.statusCode == 401 || putRes.statusCode == 403) {
            return const CloudSyncResult(ok: false, message: 'WebDAV 写入无权限，请检查凭据');
          }
          return CloudSyncResult(
            ok: false,
            message: 'WebDAV 写入失败（HTTP ${putRes.statusCode}）',
          );
        }
      }

      final msgParts = <String>[
        if (remoteWasEmpty) 'WebDAV 已初始化同步' else 'WebDAV 已同步',
        if (added > 0) '新增 $added 条作业',
        if (conflicts > 0) '保留 $conflicts 条冲突副本',
      ];
      return CloudSyncResult(
        ok: true,
        message: msgParts.join('，'),
        mergedDb: merged.copyWith(sync: config.copyWith(baseline: nextPayload)),
        addedCount: added,
        conflictCount: conflicts,
      );
    } catch (_) {
      return const CloudSyncResult(ok: false, message: 'WebDAV 同步失败，请检查网络与服务器地址');
    }
  }
}
