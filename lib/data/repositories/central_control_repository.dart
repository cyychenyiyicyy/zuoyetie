import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/entities/central_control_models.dart';

class CentralSseEvent {
  const CentralSseEvent({required this.event, required this.data});
  final String event;
  final Map<String, dynamic> data;
}

class CentralDeviceStateSnapshot {
  const CentralDeviceStateSnapshot({
    required this.config,
    required this.pendingCommands,
  });

  final CentralControlConfig config;
  final List<CentralCommand> pendingCommands;
}

class EnrollmentResult {
  const EnrollmentResult({
    required this.status, // 'approved' | 'pending' | 'rejected' | 'expired'
    this.config,
    this.pairing,
    this.pendingCommands = const <CentralCommand>[],
    this.error,
  });

  final String status;
  final CentralControlConfig? config;
  final PairingSessionInfo? pairing;
  final List<CentralCommand> pendingCommands;
  final String? error;
}

class CentralControlRepository {
  CentralControlRepository({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  void close() => _client.close();

  static String normalizeUrl(String raw) =>
      raw.trim().replaceAll(RegExp(r'/+$'), '');

  static Map<String, String> _deviceHeaders(CentralControlConfig config) =>
      <String, String>{
        'Authorization': 'Bearer ${config.deviceToken.trim()}',
        'Cache-Control': 'no-store',
      };

  static CentralDeviceStateSnapshot parseDeviceStatePayload({
    required String serverUrl,
    required String deviceToken,
    required Map<String, dynamic> raw,
    String fallbackDeviceId = '',
  }) {
    final org = raw['org'] is Map<dynamic, dynamic>
        ? raw['org'] as Map<dynamic, dynamic>
        : const <String, dynamic>{};
    final cls = raw['class'] is Map<dynamic, dynamic>
        ? raw['class'] as Map<dynamic, dynamic>
        : const <String, dynamic>{};
    final dev = raw['device'] is Map<dynamic, dynamic>
        ? raw['device'] as Map<dynamic, dynamic>
        : const <String, dynamic>{};
    final rawAnns = raw['announcements'];
    final rawPlugs = raw['plugins'];
    final rawCmds = raw['pendingCommands'];

    final cfg = CentralControlConfig(
      enrolled: true,
      serverUrl: normalizeUrl(serverUrl),
      deviceId: (raw['deviceId'] ?? dev['id'] ?? fallbackDeviceId).toString().trim(),
      deviceToken: (raw['deviceToken'] ?? deviceToken).toString().trim(),
      deviceName: (dev['name'] ?? '').toString().trim(),
      orgName: (org['name'] ?? '').toString().trim(),
      orgSubtitle: (org['subtitle'] ?? '').toString().trim(),
      classId: (cls['id'] ?? '').toString().trim(),
      className: (cls['name'] ?? '').toString().trim(),
      classGrade: (cls['grade'] ?? '').toString().trim(),
      policyVersion: raw['policyVersion'] is num ? (raw['policyVersion'] as num).toInt() : 0,
      lastSyncedAt: DateTime.now().millisecondsSinceEpoch,
      effectivePolicy: CentralPolicy.fromJson(raw['policy']),
      announcements: rawAnns is List<dynamic>
          ? rawAnns.map(CentralAnnouncement.fromJson).where((a) => a.text.isNotEmpty).toList()
          : const <CentralAnnouncement>[],
      managedPlugins: rawPlugs is List<dynamic>
          ? rawPlugs.map(ManagedPluginDirective.fromJson).where((p) => p.id.isNotEmpty).toList()
          : const <ManagedPluginDirective>[],
      updateDirective: CentralUpdateDirective.fromJson(raw['update']),
      aiStatus: CentralAiStatus.fromJson(raw['ai']),
    );

    final cmds = rawCmds is List<dynamic>
        ? rawCmds.map(CentralCommand.fromJson).where((c) => c.id.isNotEmpty).toList()
        : const <CentralCommand>[];

    return CentralDeviceStateSnapshot(config: cfg, pendingCommands: cmds);
  }

  Future<CentralBootstrapInfo> fetchBootstrap(String serverUrl) async {
    final base = normalizeUrl(serverUrl);
    if (base.isEmpty || !(base.startsWith('http://') || base.startsWith('https://'))) {
      throw Exception('请输入以 http:// 或 https:// 开头的集控服务器地址');
    }
    final res = await _client
        .get(Uri.parse('$base/api/v1/bootstrap'))
        .timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      throw Exception('集控服务器响应异常（HTTP ${res.statusCode}）');
    }
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    if (body is! Map<String, dynamic>) {
      throw Exception('集控服务器返回数据格式异常');
    }
    return CentralBootstrapInfo.fromJson(base, body);
  }

  Future<PairingSessionInfo> requestPairingCode({
    required String serverUrl,
    required String deviceName,
    required String platform,
    required String osVersion,
    required String appVersion,
    String? preferredClassId,
  }) async {
    final base = normalizeUrl(serverUrl);
    final res = await _client
        .post(
          Uri.parse('$base/api/v1/enroll/pair/request'),
          headers: const <String, String>{'Content-Type': 'application/json'},
          body: jsonEncode(<String, dynamic>{
            'deviceName': deviceName,
            'platform': platform,
            'osVersion': osVersion,
            'appVersion': appVersion,
            if (preferredClassId != null && preferredClassId.isNotEmpty)
              'preferredClassId': preferredClassId,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final body = _decodeJsonMap(res.bodyBytes);
    if (res.statusCode != 200) {
      throw Exception((body['error'] ?? '无法生成配对码（HTTP ${res.statusCode}）').toString());
    }
    return PairingSessionInfo(
      serverUrl: base,
      pairingId: (body['pairingId'] ?? '').toString(),
      code: (body['code'] ?? '').toString(),
      displayCode: (body['displayCode'] ?? body['code'] ?? '').toString(),
      expiresAt: body['expiresAt'] is num ? (body['expiresAt'] as num).toInt() : 0,
      orgName: (body['orgName'] ?? '').toString(),
    );
  }

  Future<EnrollmentResult> pollPairing({
    required String serverUrl,
    required String pairingId,
  }) async {
    final base = normalizeUrl(serverUrl);
    final res = await _client
        .get(Uri.parse('$base/api/v1/enroll/pair/poll/${Uri.encodeComponent(pairingId)}'))
        .timeout(const Duration(seconds: 12));
    final body = _decodeJsonMap(res.bodyBytes);
    if (res.statusCode != 200) {
      return EnrollmentResult(
        status: 'error',
        error: (body['error'] ?? '查询配对状态失败').toString(),
      );
    }
    final status = (body['status'] ?? 'pending').toString();
    if (status == 'approved') {
      final snap = parseDeviceStatePayload(
        serverUrl: base,
        deviceToken: (body['deviceToken'] ?? '').toString(),
        raw: body,
      );
      return EnrollmentResult(
        status: 'approved',
        config: snap.config,
        pendingCommands: snap.pendingCommands,
      );
    }
    return EnrollmentResult(status: status);
  }

  Future<EnrollmentResult> enrollWithInvite({
    required String serverUrl,
    required String inviteCode,
    required String deviceName,
    required String platform,
    required String osVersion,
    required String appVersion,
    String? classId,
  }) async {
    final base = normalizeUrl(serverUrl);
    final res = await _client
        .post(
          Uri.parse('$base/api/v1/enroll/invite'),
          headers: const <String, String>{'Content-Type': 'application/json'},
          body: jsonEncode(<String, dynamic>{
            'inviteCode': inviteCode.trim(),
            if (classId != null && classId.isNotEmpty) 'classId': classId,
            'deviceName': deviceName,
            'platform': platform,
            'osVersion': osVersion,
            'appVersion': appVersion,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final body = _decodeJsonMap(res.bodyBytes);
    if (res.statusCode != 200) {
      throw Exception((body['error'] ?? '邀请码接入失败（HTTP ${res.statusCode}）').toString());
    }
    final snap = parseDeviceStatePayload(
      serverUrl: base,
      deviceToken: (body['deviceToken'] ?? '').toString(),
      raw: body,
    );
    return EnrollmentResult(
      status: 'approved',
      config: snap.config,
      pendingCommands: snap.pendingCommands,
    );
  }

  Future<EnrollmentResult> enrollWithClass({
    required String serverUrl,
    required String classId,
    required String deviceName,
    required String platform,
    required String osVersion,
    required String appVersion,
    String joinCode = '',
  }) async {
    final base = normalizeUrl(serverUrl);
    final res = await _client
        .post(
          Uri.parse('$base/api/v1/enroll/class'),
          headers: const <String, String>{'Content-Type': 'application/json'},
          body: jsonEncode(<String, dynamic>{
            'classId': classId,
            if (joinCode.trim().isNotEmpty) 'joinCode': joinCode.trim(),
            'deviceName': deviceName,
            'platform': platform,
            'osVersion': osVersion,
            'appVersion': appVersion,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final body = _decodeJsonMap(res.bodyBytes);
    if (res.statusCode != 200) {
      throw Exception((body['error'] ?? '班级绑定失败（HTTP ${res.statusCode}）').toString());
    }
    final status = (body['status'] ?? '').toString();
    if (status == 'approved') {
      final snap = parseDeviceStatePayload(
        serverUrl: base,
        deviceToken: (body['deviceToken'] ?? '').toString(),
        raw: body,
      );
      return EnrollmentResult(
        status: 'approved',
        config: snap.config,
        pendingCommands: snap.pendingCommands,
      );
    }
    return EnrollmentResult(
      status: 'pending',
      pairing: PairingSessionInfo(
        serverUrl: base,
        pairingId: (body['pairingId'] ?? '').toString(),
        code: (body['code'] ?? '').toString(),
        displayCode: (body['displayCode'] ?? body['code'] ?? '').toString(),
        expiresAt: body['expiresAt'] is num ? (body['expiresAt'] as num).toInt() : 0,
        orgName: (body['orgName'] ?? '').toString(),
        className: (body['className'] ?? '').toString(),
      ),
    );
  }

  Future<CentralDeviceStateSnapshot> fetchDeviceState(
    CentralControlConfig config,
  ) async {
    final res = await _client
        .get(
          Uri.parse('${config.normalizedServerUrl}/api/v1/device/state'),
          headers: _deviceHeaders(config),
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw const DeviceRevokedException();
    }
    if (res.statusCode != 200) {
      throw Exception('拉取集控状态失败（HTTP ${res.statusCode}）');
    }
    final body = _decodeJsonMap(res.bodyBytes);
    return parseDeviceStatePayload(
      serverUrl: config.normalizedServerUrl,
      deviceToken: config.deviceToken,
      fallbackDeviceId: config.deviceId,
      raw: body,
    );
  }

  Future<Map<String, dynamic>> sendHeartbeat(
    CentralControlConfig config,
    Map<String, dynamic> telemetry,
  ) async {
    final res = await _client
        .post(
          Uri.parse('${config.normalizedServerUrl}/api/v1/device/heartbeat'),
          headers: <String, String>{
            ..._deviceHeaders(config),
            'Content-Type': 'application/json',
          },
          body: jsonEncode(telemetry),
        )
        .timeout(const Duration(seconds: 12));
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw const DeviceRevokedException();
    }
    if (res.statusCode != 200) {
      throw Exception('心跳上报失败（HTTP ${res.statusCode}）');
    }
    return _decodeJsonMap(res.bodyBytes);
  }

  Future<void> ackCommand(
    CentralControlConfig config,
    String commandId, {
    bool ok = true,
    String message = '',
  }) async {
    await _client
        .post(
          Uri.parse(
            '${config.normalizedServerUrl}/api/v1/device/commands/${Uri.encodeComponent(commandId)}/ack',
          ),
          headers: <String, String>{
            ..._deviceHeaders(config),
            'Content-Type': 'application/json',
          },
          body: jsonEncode(<String, dynamic>{'ok': ok, 'message': message}),
        )
        .timeout(const Duration(seconds: 10));
  }

  Future<void> unenroll(
    CentralControlConfig config, {
    String unlockCode = '',
  }) async {
    final res = await _client
        .post(
          Uri.parse('${config.normalizedServerUrl}/api/v1/device/unenroll'),
          headers: <String, String>{
            ..._deviceHeaders(config),
            'Content-Type': 'application/json',
          },
          body: jsonEncode(<String, dynamic>{
            if (unlockCode.trim().isNotEmpty) 'unlockCode': unlockCode.trim(),
          }),
        )
        .timeout(const Duration(seconds: 12));
    if (res.statusCode == 403) {
      final body = _decodeJsonMap(res.bodyBytes);
      throw Exception((body['error'] ?? '需要管理员解除口令才能退出集控').toString());
    }
    if (res.statusCode != 200 && res.statusCode != 401) {
      throw Exception('退出集控失败（HTTP ${res.statusCode}）');
    }
  }

  Future<Map<String, dynamic>> downloadPluginBundle(
    CentralControlConfig config,
    String downloadUrl,
  ) async {
    final uri = downloadUrl.startsWith('http://') || downloadUrl.startsWith('https://')
        ? Uri.parse(downloadUrl)
        : Uri.parse('${config.normalizedServerUrl}$downloadUrl');
    final res = await _client
        .get(uri, headers: _deviceHeaders(config))
        .timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) {
      throw Exception('下载远程插件包失败（HTTP ${res.statusCode}）');
    }
    return _decodeJsonMap(res.bodyBytes);
  }

  /// Opens a real-time Server-Sent Events stream using a dedicated [http.Client].
  Stream<CentralSseEvent> openEventStream(
    CentralControlConfig config,
    http.Client streamClient,
  ) async* {
    final req = http.Request(
      'GET',
      Uri.parse('${config.normalizedServerUrl}/api/v1/device/events'),
    )..headers.addAll(<String, String>{
        ..._deviceHeaders(config),
        'Accept': 'text/event-stream',
      });
    final resp = await streamClient.send(req).timeout(const Duration(seconds: 20));
    if (resp.statusCode == 401 || resp.statusCode == 403) {
      throw const DeviceRevokedException();
    }
    if (resp.statusCode != 200) {
      throw Exception('SSE 连接失败（HTTP ${resp.statusCode}）');
    }

    var currentEvent = 'message';
    final dataLines = <String>[];
    final lineStream = resp.stream.transform(utf8.decoder).transform(const LineSplitter());
    await for (final line in lineStream) {
      if (line.isEmpty) {
        if (dataLines.isNotEmpty) {
          final raw = dataLines.join('\n');
          dataLines.clear();
          Map<String, dynamic> decoded = const <String, dynamic>{};
          try {
            final parsed = jsonDecode(raw);
            if (parsed is Map<dynamic, dynamic>) {
              decoded = Map<String, dynamic>.from(parsed);
            }
          } catch (_) {}
          yield CentralSseEvent(event: currentEvent, data: decoded);
        }
        currentEvent = 'message';
        continue;
      }
      if (line.startsWith(':')) continue;
      if (line.startsWith('event:')) {
        currentEvent = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        dataLines.add(line.substring(5).trimLeft());
      }
    }
  }

  static Map<String, dynamic> _decodeJsonMap(List<int> bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      return decoded is Map<String, dynamic>
          ? decoded
          : const <String, dynamic>{};
    } catch (_) {
      return const <String, dynamic>{};
    }
  }
}

class DeviceRevokedException implements Exception {
  const DeviceRevokedException();
  @override
  String toString() => '设备集控凭证已被吊销';
}
