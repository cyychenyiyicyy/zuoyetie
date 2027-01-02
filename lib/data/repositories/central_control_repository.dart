import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

import '../../domain/entities/central_control_models.dart';

class CentralSseEvent {
  const CentralSseEvent({required this.event, required this.data});
  final String event;
  final Map<String, dynamic> data;
}

class ClockSkewException implements Exception {
  const ClockSkewException(this.message, this.offsetMs);
  final String message;
  final int offsetMs;
  @override
  String toString() => message;
}

class CentralDeviceStateSnapshot {
  const CentralDeviceStateSnapshot({
    required this.config,
    required this.pendingCommands,
    this.rejections = const <String>[],
    this.rejectedPluginIds = const <String>{},
  });

  final CentralControlConfig config;
  final List<CentralCommand> pendingCommands;
  final List<String> rejections;
  final Set<String> rejectedPluginIds;
}

class EnrollmentResult {
  const EnrollmentResult({
    required this.status, // 'approved' | 'pending' | 'rejected' | 'expired' | 'error'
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

class MobileAccessQrInfo {
  const MobileAccessQrInfo({
    required this.ticketId,
    required this.qrUrl,
    required this.role,
    required this.readOnlyForced,
    required this.classId,
    required this.className,
    required this.expiresAt,
    required this.ttlSec,
    required this.serverTime,
  });

  final String ticketId;
  final String qrUrl;
  final String role; // 'edit' | 'read'
  final bool readOnlyForced;
  final String classId;
  final String className;
  final int expiresAt;
  final int ttlSec;
  final int serverTime;
}

class MobileAccessQrStatus {
  const MobileAccessQrStatus({
    required this.ticketId,
    required this.status, // 'pending' | 'claimed' | 'expired' | 'revoked'
    required this.role,
    required this.expiresAt,
    required this.claimedAt,
    required this.canRevokeSession,
  });

  final String ticketId;
  final String status;
  final String role;
  final int expiresAt;
  final int claimedAt;
  final bool canRevokeSession;
}

class CentralControlRepository {
  CentralControlRepository({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;
  static final Ed25519 _ed25519 = Ed25519();

  void close() => _client.close();

  static String normalizeUrl(String raw) =>
      raw.trim().replaceAll(RegExp(r'/+$'), '');

  /// F3: Verifies a raw 32-byte Ed25519 Base64 signature over UTF-8 [payload].
  static Future<bool> verifyEd25519Signature({
    required String publicKeyBase64,
    required String payload,
    required String signatureBase64,
  }) async {
    final pkStr = publicKeyBase64.trim();
    final sigStr = signatureBase64.trim();
    if (pkStr.isEmpty || sigStr.isEmpty) return false;
    try {
      final pkBytes = base64Decode(pkStr);
      if (pkBytes.length != 32) return false;
      final sigBytes = base64Decode(sigStr);
      if (sigBytes.length != 64) return false;
      final publicKey = SimplePublicKey(pkBytes, type: KeyPairType.ed25519);
      return await _ed25519.verify(
        utf8.encode(payload),
        signature: Signature(sigBytes, publicKey: publicKey),
      );
    } catch (_) {
      return false;
    }
  }

  /// H24 / M5: Cross-platform offline verification for PBKDF2-HMAC-SHA256 PINs
  /// formatted as `pbkdf2$<iterations>$<salt>$<hashHex>`.
  static Future<bool> verifyPbkdf2Pin(
    String plainPin,
    String storedHash,
  ) async {
    final cleanPin = plainPin.trim();
    final cleanHash = storedHash.trim();
    if (cleanPin.isEmpty || cleanHash.isEmpty) return false;
    final parts = cleanHash.split(r'$');
    if (parts.length != 4 || parts[0] != 'pbkdf2') return false;
    final iterations = int.tryParse(parts[1]);
    if (iterations == null || iterations < 10000 || iterations > 600000) {
      return false;
    }
    final salt = parts[2];
    final expectedHex = parts[3].toLowerCase();
    if (salt.isEmpty || expectedHex.length != 64) return false;
    try {
      final pbkdf2 = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: iterations,
        bits: 256,
      );
      final secretKey = await pbkdf2.deriveKeyFromPassword(
        password: cleanPin,
        nonce: utf8.encode(salt),
      );
      final derivedBytes = await secretKey.extractBytes();
      final derivedHex = derivedBytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      // Constant-time comparison
      if (derivedHex.length != expectedHex.length) return false;
      var diff = 0;
      for (var i = 0; i < derivedHex.length; i++) {
        diff |= derivedHex.codeUnitAt(i) ^ expectedHex.codeUnitAt(i);
      }
      return diff == 0;
    } catch (_) {
      return false;
    }
  }

  static Map<String, String> _deviceHeaders(
    CentralControlConfig config, {
    String machineId = '',
    String macAddress = '',
  }) => <String, String>{
    'Authorization': 'Bearer ${config.deviceToken.trim()}',
    'X-Zyt-Scene': '1',
    'X-Zyt-Mortise': '1',
    'Cache-Control': 'no-store',
    if (machineId.trim().isNotEmpty) 'x-machine-id': machineId.trim(),
    if (macAddress.trim().isNotEmpty) 'x-mac-address': macAddress.trim(),
  };

  static Future<CentralDeviceStateSnapshot> parseDeviceStatePayload({
    required String serverUrl,
    required String deviceToken,
    required Map<String, dynamic> raw,
    String fallbackDeviceId = '',
    String pinnedSigningPublicKey = '',
    String skippedUpdateVersion = '',
    int previousServerTime = 0,
    Map<String, String> installedManagedPluginShas = const <String, String>{},
    Map<String, String> installedManagedThemeShas = const <String, String>{},
  }) async {
    final signed = raw['signedState'] as String? ?? '';
    final key = pinnedSigningPublicKey.isNotEmpty
        ? pinnedSigningPublicKey
        : (raw['signingPublicKey'] as String? ?? '');
    if (!await verifyEd25519Signature(
      publicKeyBase64: key,
      payload: 'state:v2:$signed',
      signatureBase64: raw['stateSignature'] as String? ?? '',
    )) {
      throw Exception('集控状态签名无效，已拒绝应用策略和公告');
    }
    final verified = jsonDecode(signed) as Map<String, dynamic>;
    final tokenHash = (await Sha256().hash(utf8.encode(deviceToken))).bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    if (verified['tokenHash'] != tokenHash ||
        verified['signingPublicKey'] != key ||
        (fallbackDeviceId.isNotEmpty &&
            verified['device']?['id'] != fallbackDeviceId)) {
      throw Exception('集控身份与当前设备不符');
    }
    raw = verified;
    if (pinnedSigningPublicKey.isEmpty) {
      debugPrint('首次信任集控服务器 ${Uri.parse(serverUrl).origin} · Ed25519 $key');
    }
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
    final rawThemes = raw['themes'];
    final rawCmds = raw['pendingCommands'];
    final incomingPubKey = (raw['signingPublicKey'] ?? '').toString().trim();
    // F3 TOFU: Preserve already-pinned server public key; only learn on first enrollment!
    final effectivePubKey = pinnedSigningPublicKey.trim().isNotEmpty
        ? pinnedSigningPublicKey.trim()
        : incomingPubKey;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final serverTimeMs = raw['serverTime'] is num
        ? (raw['serverTime'] as num).toInt()
        : 0;
    final clockOffsetMs = serverTimeMs - nowMs;
    if (clockOffsetMs.abs() > const Duration(minutes: 10).inMilliseconds) {
      throw ClockSkewException(
        '集控状态时间偏差超过 10 分钟，请核对服务器和设备时钟（NTP）',
        clockOffsetMs,
      );
    }
    if (serverTimeMs <= previousServerTime) {
      throw Exception('拒绝重复或过期的集控状态');
    }
    final rejected = <String>[];
    final rejectedPluginIds = <String>{};

    var cfg = CentralControlConfig(
      enrolled: true,
      explicitlyUnenrolled: false,
      serverUrl: normalizeUrl(serverUrl),
      serverSigningPublicKey: effectivePubKey,
      serverClockOffsetMs: clockOffsetMs,
      deviceId: (raw['deviceId'] ?? dev['id'] ?? fallbackDeviceId)
          .toString()
          .trim(),
      deviceToken: (raw['deviceToken'] ?? deviceToken).toString().trim(),
      deviceName: (dev['name'] ?? '').toString().trim(),
      orgName: (org['name'] ?? '').toString().trim(),
      orgSubtitle: (org['subtitle'] ?? '').toString().trim(),
      classId: (cls['id'] ?? '').toString().trim(),
      className: (cls['name'] ?? '').toString().trim(),
      classGrade: (cls['grade'] ?? '').toString().trim(),
      policyVersion: raw['policyVersion'] is num
          ? (raw['policyVersion'] as num).toInt()
          : 0,
      lastSyncedAt: nowMs,
      skippedUpdateVersion: skippedUpdateVersion,
      installedManagedPluginShas: installedManagedPluginShas,
      installedManagedThemeShas: installedManagedThemeShas,
      effectivePolicy: CentralPolicy.fromJson(raw['policy']),
      announcements: rawAnns is List<dynamic>
          ? rawAnns
                .map(CentralAnnouncement.fromJson)
                .where((a) => a.text.isNotEmpty)
                .toList()
          : const <CentralAnnouncement>[],
      managedPlugins: rawPlugs is List<dynamic>
          ? rawPlugs
                .map(ManagedPluginDirective.fromJson)
                .where((p) => p.id.isNotEmpty)
                .toList()
          : const <ManagedPluginDirective>[],
      managedThemes: rawThemes is List<dynamic>
          ? rawThemes
                .map(ManagedThemeDirective.fromJson)
                .where((t) => t.id.isNotEmpty)
                .toList()
          : const <ManagedThemeDirective>[],
      updateDirective: CentralUpdateDirective.fromJson(raw['update']),
      aiStatus: CentralAiStatus.fromJson(raw['ai']),
    );

    final update = cfg.updateDirective;
    if (!await verifyEd25519Signature(
      publicKeyBase64: key,
      payload: update.canonicalSignPayload(),
      signatureBase64: update.signature,
    )) {
      rejected.add('更新指令签名无效');
      cfg = cfg.copyWith(updateDirective: const CentralUpdateDirective());
    } else {
      // Keep the signed payload intact. Only usableAssets may be installed.
      for (final asset
          in update.release?.assets ?? const <CentralReleaseAsset>[]) {
        if (!asset.usable) rejected.add('安装包 ${asset.name} 大小或 SHA-256 无效');
      }
    }
    final accepted = <ManagedPluginDirective>[];
    for (final plugin in cfg.managedPlugins) {
      if (!RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(plugin.sha256) ||
          !await verifyEd25519Signature(
            publicKeyBase64: key,
            payload: plugin.canonicalSignPayload(),
            signatureBase64: plugin.signature,
          )) {
        rejected.add('插件 ${plugin.id} 签名或摘要无效');
        rejectedPluginIds.add(plugin.id);
      } else {
        accepted.add(plugin);
      }
    }
    cfg = cfg.copyWith(managedPlugins: accepted);
    final acceptedThemes = <ManagedThemeDirective>[];
    for (final theme in cfg.managedThemes) {
      if (!RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(theme.sha256) ||
          !await verifyEd25519Signature(
            publicKeyBase64: key,
            payload: theme.canonicalSignPayload(),
            signatureBase64: theme.signature,
          )) {
        rejected.add('主题包 ${theme.id} 签名或摘要无效');
      } else {
        acceptedThemes.add(theme);
      }
    }
    cfg = cfg.copyWith(managedThemes: acceptedThemes);
    final cmds = rawCmds is List<dynamic>
        ? rawCmds
              .map(CentralCommand.fromJson)
              .where((c) => c.id.isNotEmpty)
              .toList()
        : const <CentralCommand>[];

    return CentralDeviceStateSnapshot(
      config: cfg,
      pendingCommands: cmds,
      rejections: rejected,
      rejectedPluginIds: rejectedPluginIds,
    );
  }

  Future<CentralBootstrapInfo> fetchBootstrap(String serverUrl) async {
    final base = normalizeUrl(serverUrl);
    if (base.isEmpty ||
        !(base.startsWith('http://') || base.startsWith('https://'))) {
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

  /// Fetches full class list using a valid invite code (for servers where classes are private by default — H7).
  Future<CentralBootstrapInfo> discoverWithInvite({
    required String serverUrl,
    required String inviteCode,
  }) async {
    final base = normalizeUrl(serverUrl);
    final res = await _client
        .post(
          Uri.parse('$base/api/v1/enroll/discover'),
          headers: const <String, String>{
            'Content-Type': 'application/json',
            'X-Zyt-Scene': '1',
            'X-Zyt-Mortise': '1',
          },
          body: jsonEncode(<String, String>{'inviteCode': inviteCode.trim()}),
        )
        .timeout(const Duration(seconds: 12));
    final body = _decodeJsonMap(res.bodyBytes);
    if (res.statusCode != 200) {
      throw Exception(
        (body['error'] ?? '邀请码探测失败（HTTP ${res.statusCode}）').toString(),
      );
    }
    return CentralBootstrapInfo.fromJson(base, body);
  }

  /// H2: True zero-touch automatic provisioning by MAC / IP / Hostname rules.
  Future<EnrollmentResult> enrollAuto({
    required String inviteCode,
    required String serverUrl,
    required String deviceName,
    required String platform,
    required String osVersion,
    required String appVersion,
    String machineId = '',
    String macAddress = '',
    String hostname = '',
    String pinnedSigningPublicKey = '',
  }) async {
    final base = normalizeUrl(serverUrl);
    final res = await _client
        .post(
          Uri.parse('$base/api/v1/enroll/auto'),
          headers: const <String, String>{
            'Content-Type': 'application/json',
            'X-Zyt-Scene': '1',
            'X-Zyt-Mortise': '1',
          },
          body: jsonEncode(<String, dynamic>{
            'inviteCode': inviteCode,
            'deviceName': deviceName,
            'platform': platform,
            'osVersion': osVersion,
            'appVersion': appVersion,
            'machineId': machineId,
            'macAddress': macAddress,
            'hostname': hostname,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final body = _decodeJsonMap(res.bodyBytes);
    if (res.statusCode != 200) {
      throw Exception(
        (body['error'] ?? '自动分班未匹配或不可用（HTTP ${res.statusCode}）').toString(),
      );
    }
    final tok = (body['deviceToken'] ?? '').toString().trim();
    if (tok.isEmpty) {
      throw Exception('服务端未颁发有效设备令牌');
    }
    final snap = await parseDeviceStatePayload(
      serverUrl: base,
      deviceToken: tok,
      raw: body,
      pinnedSigningPublicKey: pinnedSigningPublicKey,
    );
    return EnrollmentResult(
      status: 'approved',
      config: snap.config,
      pendingCommands: snap.pendingCommands,
    );
  }

  Future<PairingSessionInfo> requestPairingCode({
    required String serverUrl,
    required String deviceName,
    required String platform,
    required String osVersion,
    required String appVersion,
    String machineId = '',
    String macAddress = '',
    String? preferredClassId,
  }) async {
    final base = normalizeUrl(serverUrl);
    final res = await _client
        .post(
          Uri.parse('$base/api/v1/enroll/pair/request'),
          headers: const <String, String>{
            'Content-Type': 'application/json',
            'X-Zyt-Scene': '1',
            'X-Zyt-Mortise': '1',
          },
          body: jsonEncode(<String, dynamic>{
            'deviceName': deviceName,
            'platform': platform,
            'osVersion': osVersion,
            'appVersion': appVersion,
            'machineId': machineId,
            'macAddress': macAddress,
            if (preferredClassId != null && preferredClassId.isNotEmpty)
              'preferredClassId': preferredClassId,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final body = _decodeJsonMap(res.bodyBytes);
    if (res.statusCode != 200) {
      throw Exception(
        (body['error'] ?? '无法生成配对码（HTTP ${res.statusCode}）').toString(),
      );
    }
    return PairingSessionInfo(
      serverUrl: base,
      pairingId: (body['pairingId'] ?? '').toString(),
      code: (body['code'] ?? '').toString(),
      displayCode: (body['displayCode'] ?? body['code'] ?? '').toString(),
      expiresAt: body['expiresAt'] is num
          ? (body['expiresAt'] as num).toInt()
          : 0,
      orgName: (body['orgName'] ?? '').toString(),
      signingPublicKey: (body['signingPublicKey'] ?? '').toString().trim(),
    );
  }

  Future<EnrollmentResult> pollPairing({
    required String serverUrl,
    required String pairingId,
    String pinnedSigningPublicKey = '',
  }) async {
    final base = normalizeUrl(serverUrl);
    final res = await _client
        .get(
          Uri.parse(
            '$base/api/v1/enroll/pair/poll/${Uri.encodeComponent(pairingId)}',
          ),
        )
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
      final tok = (body['deviceToken'] ?? '').toString().trim();
      // H25: Reject empty device tokens caused by race/re-claim!
      if (tok.isEmpty) {
        return const EnrollmentResult(
          status: 'error',
          error: '配对凭证已领取或无效，请重新生成配对码',
        );
      }
      final snap = await parseDeviceStatePayload(
        serverUrl: base,
        deviceToken: tok,
        raw: body,
        pinnedSigningPublicKey: pinnedSigningPublicKey,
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
    String machineId = '',
    String macAddress = '',
    String hostname = '',
    String? classId,
    String pinnedSigningPublicKey = '',
  }) async {
    final base = normalizeUrl(serverUrl);
    final res = await _client
        .post(
          Uri.parse('$base/api/v1/enroll/invite'),
          headers: const <String, String>{
            'Content-Type': 'application/json',
            'X-Zyt-Scene': '1',
            'X-Zyt-Mortise': '1',
          },
          body: jsonEncode(<String, dynamic>{
            'inviteCode': inviteCode.trim(),
            if (classId != null && classId.isNotEmpty) 'classId': classId,
            'deviceName': deviceName,
            'platform': platform,
            'osVersion': osVersion,
            'appVersion': appVersion,
            'machineId': machineId,
            'macAddress': macAddress,
            'hostname': hostname,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final body = _decodeJsonMap(res.bodyBytes);
    if (res.statusCode != 200) {
      throw Exception(
        (body['error'] ?? '邀请码接入失败（HTTP ${res.statusCode}）').toString(),
      );
    }
    final tok = (body['deviceToken'] ?? '').toString().trim();
    if (tok.isEmpty) {
      throw Exception('服务端未颁发有效设备令牌');
    }
    final snap = await parseDeviceStatePayload(
      serverUrl: base,
      deviceToken: tok,
      raw: body,
      pinnedSigningPublicKey: pinnedSigningPublicKey,
    );
    return EnrollmentResult(
      status: 'approved',
      config: snap.config,
      pendingCommands: snap.pendingCommands,
    );
  }

  Future<EnrollmentResult> enrollWithClass({
    required String serverUrl,
    String classId = '',
    required String deviceName,
    required String platform,
    required String osVersion,
    required String appVersion,
    String machineId = '',
    String macAddress = '',
    String hostname = '',
    String enrollCode = '',
    String pinnedSigningPublicKey = '',
  }) async {
    final base = normalizeUrl(serverUrl);
    final cleanCode = enrollCode.trim();
    final res = await _client
        .post(
          Uri.parse('$base/api/v1/enroll/class'),
          headers: const <String, String>{
            'Content-Type': 'application/json',
            'X-Zyt-Scene': '1',
            'X-Zyt-Mortise': '1',
          },
          body: jsonEncode(<String, dynamic>{
            if (classId.trim().isNotEmpty) 'classId': classId.trim(),
            if (cleanCode.isNotEmpty) 'enrollCode': cleanCode,
            if (cleanCode.isNotEmpty) 'joinCode': cleanCode,
            'deviceName': deviceName,
            'platform': platform,
            'osVersion': osVersion,
            'appVersion': appVersion,
            'machineId': machineId,
            'macAddress': macAddress,
            'hostname': hostname,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final body = _decodeJsonMap(res.bodyBytes);
    if (res.statusCode != 200) {
      throw Exception(
        (body['error'] ?? '班级绑定失败（HTTP ${res.statusCode}）').toString(),
      );
    }
    final status = (body['status'] ?? '').toString();
    if (status == 'approved') {
      final tok = (body['deviceToken'] ?? '').toString().trim();
      if (tok.isEmpty) {
        throw Exception('服务端未颁发有效设备令牌');
      }
      final snap = await parseDeviceStatePayload(
        serverUrl: base,
        deviceToken: tok,
        raw: body,
        pinnedSigningPublicKey: pinnedSigningPublicKey,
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
        expiresAt: body['expiresAt'] is num
            ? (body['expiresAt'] as num).toInt()
            : 0,
        orgName: (body['orgName'] ?? '').toString(),
        className: (body['className'] ?? '').toString(),
        signingPublicKey: (body['signingPublicKey'] ?? '').toString().trim(),
      ),
    );
  }

  Future<CentralDeviceStateSnapshot> fetchDeviceState(
    CentralControlConfig config, {
    String machineId = '',
    String macAddress = '',
  }) async {
    final res = await _client
        .get(
          Uri.parse('${config.normalizedServerUrl}/api/v1/device/state'),
          headers: _deviceHeaders(
            config,
            machineId: machineId,
            macAddress: macAddress,
          ),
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
      pinnedSigningPublicKey: config.serverSigningPublicKey,
      skippedUpdateVersion: config.skippedUpdateVersion,
      previousServerTime: config.lastSyncedAt > 0
          ? config.lastSyncedAt + config.serverClockOffsetMs
          : 0,
      installedManagedPluginShas: config.installedManagedPluginShas,
      installedManagedThemeShas: config.installedManagedThemeShas,
      raw: body,
    );
  }

  Future<void> sendAppearance(
    CentralControlConfig config,
    String snapshot,
  ) async {
    final response = await _client
        .put(
          Uri.parse('${config.normalizedServerUrl}/api/v1/device/appearance'),
          headers: {
            ..._deviceHeaders(config),
            'Content-Type': 'application/json; charset=utf-8',
          },
          body: utf8.encode(snapshot),
        )
        .timeout(const Duration(seconds: 45));
    if (response.statusCode != 200) throw Exception('同步外观失败');
  }

  Future<Map<String, dynamic>> sendHeartbeat(
    CentralControlConfig config,
    Map<String, dynamic> telemetry, {
    String machineId = '',
    String macAddress = '',
  }) async {
    final res = await _client
        .post(
          Uri.parse('${config.normalizedServerUrl}/api/v1/device/heartbeat'),
          headers: <String, String>{
            ..._deviceHeaders(
              config,
              machineId: machineId,
              macAddress: macAddress,
            ),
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
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 403) {
      final body = _decodeJsonMap(res.bodyBytes);
      throw UnenrollDeniedException(
        (body['error'] ?? '需要管理员解除口令才能退出集控').toString(),
      );
    }
    if (res.statusCode != 200 && res.statusCode != 401) {
      throw Exception('退出集控失败（HTTP ${res.statusCode}）');
    }
  }

  /// Creates a short-lived, single-use mobile QR handoff ticket for this device's class.
  Future<MobileAccessQrInfo> createMobileAccessQr(
    CentralControlConfig config, {
    String role = 'edit',
    int ttlSec = 120,
  }) async {
    final res = await _client
        .post(
          Uri.parse(
            '${config.normalizedServerUrl}/api/v1/device/mobile-access',
          ),
          headers: <String, String>{
            ..._deviceHeaders(config),
            'Content-Type': 'application/json',
          },
          body: jsonEncode(<String, dynamic>{'role': role, 'ttlSec': ttlSec}),
        )
        .timeout(const Duration(seconds: 12));
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw const DeviceRevokedException();
    }
    final body = _decodeJsonMap(res.bodyBytes);
    if (res.statusCode != 200) {
      throw Exception(
        (body['error'] ?? '生成手机访问二维码失败（HTTP ${res.statusCode}）').toString(),
      );
    }
    final qrUrl = (body['qrUrl'] ?? '').toString().trim();
    final ticketId = (body['ticketId'] ?? '').toString().trim();
    if (qrUrl.isEmpty || ticketId.isEmpty) {
      throw Exception('集控服务器返回了空的二维码数据，请确认服务端已升级');
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    return MobileAccessQrInfo(
      ticketId: ticketId,
      qrUrl: qrUrl,
      role: (body['role'] ?? 'read').toString(),
      readOnlyForced: body['readOnlyForced'] == true,
      classId: (body['classId'] ?? config.classId).toString(),
      className: (body['className'] ?? config.className).toString(),
      expiresAt: body['expiresAt'] is num
          ? (body['expiresAt'] as num).toInt()
          : now + ttlSec * 1000,
      ttlSec: body['ttlSec'] is num ? (body['ttlSec'] as num).toInt() : ttlSec,
      serverTime: body['serverTime'] is num
          ? (body['serverTime'] as num).toInt()
          : now,
    );
  }

  Future<MobileAccessQrStatus> pollMobileAccessQr(
    CentralControlConfig config,
    String ticketId,
  ) async {
    final res = await _client
        .get(
          Uri.parse(
            '${config.normalizedServerUrl}/api/v1/device/mobile-access/${Uri.encodeComponent(ticketId)}',
          ),
          headers: _deviceHeaders(config),
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw const DeviceRevokedException();
    }
    final body = _decodeJsonMap(res.bodyBytes);
    if (res.statusCode != 200) {
      throw Exception((body['error'] ?? '查询扫码状态失败').toString());
    }
    return MobileAccessQrStatus(
      ticketId: (body['ticketId'] ?? ticketId).toString(),
      status: (body['status'] ?? 'expired').toString(),
      role: (body['role'] ?? 'read').toString(),
      expiresAt: body['expiresAt'] is num
          ? (body['expiresAt'] as num).toInt()
          : 0,
      claimedAt: body['claimedAt'] is num
          ? (body['claimedAt'] as num).toInt()
          : 0,
      canRevokeSession: body['canRevokeSession'] == true,
    );
  }

  Future<void> revokeMobileAccessQr(
    CentralControlConfig config,
    String ticketId, {
    bool revokeSession = false,
  }) async {
    final query = revokeSession ? '?revokeSession=1' : '';
    final res = await _client
        .delete(
          Uri.parse(
            '${config.normalizedServerUrl}/api/v1/device/mobile-access/${Uri.encodeComponent(ticketId)}$query',
          ),
          headers: _deviceHeaders(config),
        )
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200 && res.statusCode != 404) {
      final body = _decodeJsonMap(res.bodyBytes);
      throw Exception((body['error'] ?? '撤销二维码授权失败').toString());
    }
  }

  Future<Map<String, dynamic>> downloadPluginBundle(
    CentralControlConfig config,
    String downloadUrl,
  ) async {
    final uri =
        downloadUrl.startsWith('http://') || downloadUrl.startsWith('https://')
        ? Uri.parse(downloadUrl)
        : Uri.parse('${config.normalizedServerUrl}$downloadUrl');
    final base = Uri.parse(config.normalizedServerUrl);
    final prefix = '${base.path}/api/v1/device/plugins/';
    if (uri.origin != base.origin ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !uri.path.startsWith(prefix) ||
        !RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]{2,64}/bundle$')
            .hasMatch(uri.path.substring(prefix.length))) {
      throw Exception('插件下载地址不属于当前集控服务器');
    }
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers.addAll(_deviceHeaders(config));
    final res = await _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) {
      throw Exception('下载远程插件包失败（HTTP ${res.statusCode}）');
    }
    return _decodeJsonMap(res.bodyBytes);
  }

  Future<Uint8List> downloadThemePackBytes(
    CentralControlConfig config,
    String downloadUrl,
  ) async {
    final uri =
        downloadUrl.startsWith('http://') || downloadUrl.startsWith('https://')
        ? Uri.parse(downloadUrl)
        : Uri.parse('${config.normalizedServerUrl}$downloadUrl');
    final base = Uri.parse(config.normalizedServerUrl);
    final prefix = '${base.path}/api/v1/device/themes/';
    if (uri.origin != base.origin ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !uri.path.startsWith(prefix) ||
        !RegExp(r'^[a-z][a-z0-9_-]{0,47}/pack$')
            .hasMatch(uri.path.substring(prefix.length))) {
      throw Exception('主题包下载地址不属于当前集控服务器');
    }
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers.addAll(_deviceHeaders(config));
    final res = await _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception('下载远程主题包失败（HTTP ${res.statusCode}）');
    }
    return res.bodyBytes;
  }

  /// Opens a real-time Server-Sent Events stream using a dedicated [http.Client]
  /// with a 65s idle timeout to detect half-open TCP drops promptly (M2).
  Stream<CentralSseEvent> openEventStream(
    CentralControlConfig config,
    http.Client streamClient,
  ) async* {
    final req =
        http.Request(
            'GET',
            Uri.parse('${config.normalizedServerUrl}/api/v1/device/events'),
          )
          ..headers.addAll(<String, String>{
            ..._deviceHeaders(config),
            'Accept': 'text/event-stream',
          });
    final resp = await streamClient
        .send(req)
        .timeout(const Duration(seconds: 20));
    if (resp.statusCode == 401 || resp.statusCode == 403) {
      throw const DeviceRevokedException();
    }
    if (resp.statusCode != 200) {
      throw Exception('SSE 连接失败（HTTP ${resp.statusCode}）');
    }

    var currentEvent = 'message';
    final dataLines = <String>[];
    final lineStream = resp.stream
        .timeout(const Duration(seconds: 65))
        .transform(utf8.decoder)
        .transform(const LineSplitter());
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

class UnenrollDeniedException implements Exception {
  const UnenrollDeniedException(this.message);
  final String message;
  @override
  String toString() => message;
}
