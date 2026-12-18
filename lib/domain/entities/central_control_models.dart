/// Complete domain models for Zuoyetie Central Control (MDM) v2.0.
library;

import 'dart:convert';

class CentralPolicy {
  const CentralPolicy({
    this.theme = '',
    this.lockTheme = false,
    this.scale,
    this.lockScale = false,
    this.startupWindow = '',
    this.lockStartupWindow = false,
    this.customTitleBadge = '',
    this.allowCardStudio = true,
    this.allowAiLab = true,
    this.allowVoiceAi = true,
    this.lockSubjects = false,
    this.allowClearDay = true,
    this.allowWipeData = false,
    this.allowMiniMode = true,
    this.allowLocalPlugins = true,
    this.lockSettings = false,
    this.lockUnenroll = false,
    this.readOnlyMode = false,
    this.syncIntervalSec = 30,
    this.seatCount,
    this.excludedSeats,
  });

  final String theme; // '' | 'light' | 'dark' | 'christmas'
  final bool lockTheme;
  final double? scale;
  final bool lockScale;
  final String startupWindow; // '' | 'normal' | 'maximized' | 'fullscreen'
  final bool lockStartupWindow;
  final String customTitleBadge;
  final bool allowCardStudio;
  final bool allowAiLab;
  final bool allowVoiceAi;
  final bool lockSubjects;
  final bool allowClearDay;
  final bool allowWipeData;
  final bool allowMiniMode;
  final bool allowLocalPlugins;
  final bool lockSettings;
  final bool lockUnenroll;
  final bool readOnlyMode;
  final int syncIntervalSec;
  final int? seatCount;
  final List<int>? excludedSeats;

  factory CentralPolicy.fromJson(dynamic raw) {
    if (raw is! Map) return const CentralPolicy();
    final rawScale = raw['scale'];
    final double? scaleVal = rawScale is num
        ? rawScale.toDouble().clamp(0.8, 1.8)
        : null;
    final rawSeat = raw['seatCount'];
    final int? seatVal = rawSeat is num && rawSeat.toInt() >= 1 && rawSeat.toInt() <= 120
        ? rawSeat.toInt()
        : null;
    final rawExcl = raw['excludedSeats'];
    final List<int>? exclVal = rawExcl is List
        ? rawExcl.whereType<num>().map((e) => e.toInt()).where((e) => e >= 1 && e <= 120).toList()
        : null;
    final rawInterval = raw['syncIntervalSec'];
    final interval = rawInterval is num ? rawInterval.toInt().clamp(5, 300) : 30;
    return CentralPolicy(
      theme: (raw['theme'] ?? '').toString().trim(),
      lockTheme: raw['lockTheme'] == true,
      scale: scaleVal,
      lockScale: raw['lockScale'] == true,
      startupWindow: (raw['startupWindow'] ?? '').toString().trim(),
      lockStartupWindow: raw['lockStartupWindow'] == true,
      customTitleBadge: (raw['customTitleBadge'] ?? '').toString().trim(),
      allowCardStudio: raw['allowCardStudio'] != false,
      allowAiLab: raw['allowAiLab'] != false,
      allowVoiceAi: raw['allowVoiceAi'] != false,
      lockSubjects: raw['lockSubjects'] == true,
      allowClearDay: raw['allowClearDay'] != false,
      allowWipeData: raw['allowWipeData'] == true,
      allowMiniMode: raw['allowMiniMode'] != false,
      allowLocalPlugins: raw['allowLocalPlugins'] != false,
      lockSettings: raw['lockSettings'] == true,
      lockUnenroll: raw['lockUnenroll'] == true,
      readOnlyMode: raw['readOnlyMode'] == true,
      syncIntervalSec: interval,
      seatCount: seatVal,
      excludedSeats: exclVal,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'theme': theme,
    'lockTheme': lockTheme,
    if (scale != null) 'scale': scale,
    'lockScale': lockScale,
    'startupWindow': startupWindow,
    'lockStartupWindow': lockStartupWindow,
    'customTitleBadge': customTitleBadge,
    'allowCardStudio': allowCardStudio,
    'allowAiLab': allowAiLab,
    'allowVoiceAi': allowVoiceAi,
    'lockSubjects': lockSubjects,
    'allowClearDay': allowClearDay,
    'allowWipeData': allowWipeData,
    'allowMiniMode': allowMiniMode,
    'allowLocalPlugins': allowLocalPlugins,
    'lockSettings': lockSettings,
    'lockUnenroll': lockUnenroll,
    'readOnlyMode': readOnlyMode,
    'syncIntervalSec': syncIntervalSec,
    if (seatCount != null) 'seatCount': seatCount,
    if (excludedSeats != null) 'excludedSeats': excludedSeats,
  };
}

class CentralAnnouncement {
  const CentralAnnouncement({
    required this.id,
    required this.text,
    this.detail = '',
    this.tone = 'info',
    this.speed = 'normal',
    this.closable = false,
    this.pinned = false,
  });

  final String id;
  final String text;
  final String detail;
  final String tone; // 'info' | 'success' | 'warning' | 'urgent'
  final String speed; // 'slow' | 'normal' | 'fast'
  final bool closable;
  final bool pinned;

  factory CentralAnnouncement.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    return CentralAnnouncement(
      id: (m['id'] ?? '').toString(),
      text: (m['text'] ?? '').toString().trim(),
      detail: (m['detail'] ?? '').toString().trim(),
      tone: (m['tone'] ?? 'info').toString(),
      speed: (m['speed'] ?? 'normal').toString(),
      closable: m['closable'] == true,
      pinned: m['pinned'] == true,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'text': text,
    'detail': detail,
    'tone': tone,
    'speed': speed,
    'closable': closable,
    'pinned': pinned,
  };
}

class CentralCommand {
  const CentralCommand({
    required this.id,
    required this.type,
    this.payload = const <String, dynamic>{},
    this.createdAt = 0,
  });

  final String id;
  final String type;
  final Map<String, dynamic> payload;
  final int createdAt;

  factory CentralCommand.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    final p = m['payload'];
    return CentralCommand(
      id: (m['id'] ?? '').toString(),
      type: (m['type'] ?? '').toString(),
      payload: p is Map ? Map<String, dynamic>.from(p) : const <String, dynamic>{},
      createdAt: m['createdAt'] is num ? (m['createdAt'] as num).toInt() : 0,
    );
  }
}

class ManagedPluginDirective {
  const ManagedPluginDirective({
    required this.id,
    required this.name,
    required this.version,
    required this.sha256,
    required this.mode,
    required this.downloadUrl,
    this.presetSettings = const <String, dynamic>{},
    this.lockSettings = false,
  });

  final String id;
  final String name;
  final String version;
  final String sha256;
  final String mode; // 'required' | 'optional' | 'blocked'
  final String downloadUrl;
  final Map<String, dynamic> presetSettings;
  final bool lockSettings;

  factory ManagedPluginDirective.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    final preset = m['presetSettings'];
    return ManagedPluginDirective(
      id: (m['id'] ?? '').toString().trim(),
      name: (m['name'] ?? '').toString().trim(),
      version: (m['version'] ?? '1.0.0').toString().trim(),
      sha256: (m['sha256'] ?? '').toString().trim(),
      mode: (m['mode'] ?? 'required').toString().trim(),
      downloadUrl: (m['downloadUrl'] ?? '').toString().trim(),
      presetSettings: preset is Map
          ? Map<String, dynamic>.from(preset)
          : const <String, dynamic>{},
      lockSettings: m['lockSettings'] == true,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'version': version,
    'sha256': sha256,
    'mode': mode,
    'downloadUrl': downloadUrl,
    'presetSettings': presetSettings,
    'lockSettings': lockSettings,
  };
}

class CentralReleaseAsset {
  const CentralReleaseAsset({
    required this.id,
    required this.platform,
    required this.name,
    this.size = 0,
    this.sha256 = '',
    this.cached = false,
    this.serverDownloadUrl = '',
    this.upstreamUrl = '',
    this.sha256Url = '',
  });

  final String id;
  final String platform;
  final String name;
  final int size;
  final String sha256;
  final bool cached;
  final String serverDownloadUrl;
  final String upstreamUrl;
  final String sha256Url;

  factory CentralReleaseAsset.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    return CentralReleaseAsset(
      id: (m['id'] ?? '').toString(),
      platform: (m['platform'] ?? '').toString(),
      name: (m['name'] ?? '').toString(),
      size: m['size'] is num ? (m['size'] as num).toInt() : 0,
      sha256: (m['sha256'] ?? '').toString(),
      cached: m['cached'] == true,
      serverDownloadUrl: (m['serverDownloadUrl'] ?? '').toString(),
      upstreamUrl: (m['upstreamUrl'] ?? '').toString(),
      sha256Url: (m['sha256Url'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'platform': platform,
    'name': name,
    'size': size,
    'sha256': sha256,
    'cached': cached,
    'serverDownloadUrl': serverDownloadUrl,
    'upstreamUrl': upstreamUrl,
    'sha256Url': sha256Url,
  };
}

class CentralReleaseInfo {
  const CentralReleaseInfo({
    required this.tagName,
    required this.version,
    this.isPreRelease = false,
    this.notes = '',
    this.htmlUrl = '',
    this.publishedAt = '',
    this.assets = const <CentralReleaseAsset>[],
  });

  final String tagName;
  final String version;
  final bool isPreRelease;
  final String notes;
  final String htmlUrl;
  final String publishedAt;
  final List<CentralReleaseAsset> assets;

  factory CentralReleaseInfo.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    final rawAssets = m['assets'];
    return CentralReleaseInfo(
      tagName: (m['tagName'] ?? '').toString(),
      version: (m['version'] ?? '').toString(),
      isPreRelease: m['isPreRelease'] == true,
      notes: (m['notes'] ?? '').toString(),
      htmlUrl: (m['htmlUrl'] ?? '').toString(),
      publishedAt: (m['publishedAt'] ?? '').toString(),
      assets: rawAssets is List
          ? rawAssets.map(CentralReleaseAsset.fromJson).toList()
          : const <CentralReleaseAsset>[],
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'tagName': tagName,
    'version': version,
    'isPreRelease': isPreRelease,
    'notes': notes,
    'htmlUrl': htmlUrl,
    'publishedAt': publishedAt,
    'assets': assets.map((a) => a.toJson()).toList(),
  };
}

class CentralUpdateDirective {
  const CentralUpdateDirective({
    this.mode = 'off',
    this.targetVersion = '',
    this.targetTag = '',
    this.preferServerDownload = true,
    this.allowSkip = false,
    this.message = '',
    this.release,
  });

  final String mode; // 'off' | 'latest' | 'pinned'
  final String targetVersion;
  final String targetTag;
  final bool preferServerDownload;
  final bool allowSkip;
  final String message;
  final CentralReleaseInfo? release;

  bool get isForced => mode == 'latest' || mode == 'pinned';

  factory CentralUpdateDirective.fromJson(dynamic raw) {
    if (raw is! Map) return const CentralUpdateDirective();
    return CentralUpdateDirective(
      mode: (raw['mode'] ?? 'off').toString(),
      targetVersion: (raw['targetVersion'] ?? '').toString(),
      targetTag: (raw['targetTag'] ?? '').toString(),
      preferServerDownload: raw['preferServerDownload'] != false,
      allowSkip: raw['allowSkip'] == true,
      message: (raw['message'] ?? '').toString(),
      release: raw['release'] is Map
          ? CentralReleaseInfo.fromJson(raw['release'])
          : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'mode': mode,
    'targetVersion': targetVersion,
    'targetTag': targetTag,
    'preferServerDownload': preferServerDownload,
    'allowSkip': allowSkip,
    'message': message,
    if (release != null) 'release': release!.toJson(),
  };
}

class CentralAiStatus {
  const CentralAiStatus({
    this.enabled = false,
    this.llmReady = false,
    this.asrReady = false,
    this.llmModel = '',
    this.asrModel = '',
    this.allowAiLab = true,
    this.allowVoiceAi = true,
  });

  final bool enabled;
  final bool llmReady;
  final bool asrReady;
  final String llmModel;
  final String asrModel;
  final bool allowAiLab;
  final bool allowVoiceAi;

  factory CentralAiStatus.fromJson(dynamic raw) {
    if (raw is! Map) return const CentralAiStatus();
    return CentralAiStatus(
      enabled: raw['enabled'] == true,
      llmReady: raw['llmReady'] == true,
      asrReady: raw['asrReady'] == true,
      llmModel: (raw['llmModel'] ?? '').toString(),
      asrModel: (raw['asrModel'] ?? '').toString(),
      allowAiLab: raw['allowAiLab'] != false,
      allowVoiceAi: raw['allowVoiceAi'] != false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'enabled': enabled,
    'llmReady': llmReady,
    'asrReady': asrReady,
    'llmModel': llmModel,
    'asrModel': asrModel,
    'allowAiLab': allowAiLab,
    'allowVoiceAi': allowVoiceAi,
  };
}

/// Persisted Central Control enrollment & latest cached policy snapshot.
class CentralControlConfig {
  const CentralControlConfig({
    this.enrolled = false,
    this.serverUrl = '',
    this.deviceId = '',
    this.deviceToken = '',
    this.deviceName = '',
    this.orgName = '',
    this.orgSubtitle = '',
    this.classId = '',
    this.className = '',
    this.classGrade = '',
    this.policyVersion = 0,
    this.lastSyncedAt = 0,
    this.effectivePolicy = const CentralPolicy(),
    this.announcements = const <CentralAnnouncement>[],
    this.managedPlugins = const <ManagedPluginDirective>[],
    this.updateDirective = const CentralUpdateDirective(),
    this.aiStatus = const CentralAiStatus(),
  });

  final bool enrolled;
  final String serverUrl;
  final String deviceId;
  final String deviceToken;
  final String deviceName;
  final String orgName;
  final String orgSubtitle;
  final String classId;
  final String className;
  final String classGrade;
  final int policyVersion;
  final int lastSyncedAt;
  final CentralPolicy effectivePolicy;
  final List<CentralAnnouncement> announcements;
  final List<ManagedPluginDirective> managedPlugins;
  final CentralUpdateDirective updateDirective;
  final CentralAiStatus aiStatus;

  String get normalizedServerUrl =>
      serverUrl.trim().replaceAll(RegExp(r'/+$'), '');

  bool get isActive =>
      enrolled &&
      normalizedServerUrl.isNotEmpty &&
      deviceToken.trim().isNotEmpty;

  String get displayServiceTitle {
    final org = orgName.trim().isNotEmpty ? orgName.trim() : '集控服务';
    final cls = className.trim();
    return cls.isNotEmpty ? '$org · $cls' : org;
  }

  CentralControlConfig copyWith({
    bool? enrolled,
    String? serverUrl,
    String? deviceId,
    String? deviceToken,
    String? deviceName,
    String? orgName,
    String? orgSubtitle,
    String? classId,
    String? className,
    String? classGrade,
    int? policyVersion,
    int? lastSyncedAt,
    CentralPolicy? effectivePolicy,
    List<CentralAnnouncement>? announcements,
    List<ManagedPluginDirective>? managedPlugins,
    CentralUpdateDirective? updateDirective,
    CentralAiStatus? aiStatus,
  }) {
    return CentralControlConfig(
      enrolled: enrolled ?? this.enrolled,
      serverUrl: serverUrl ?? this.serverUrl,
      deviceId: deviceId ?? this.deviceId,
      deviceToken: deviceToken ?? this.deviceToken,
      deviceName: deviceName ?? this.deviceName,
      orgName: orgName ?? this.orgName,
      orgSubtitle: orgSubtitle ?? this.orgSubtitle,
      classId: classId ?? this.classId,
      className: className ?? this.className,
      classGrade: classGrade ?? this.classGrade,
      policyVersion: policyVersion ?? this.policyVersion,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      effectivePolicy: effectivePolicy ?? this.effectivePolicy,
      announcements: announcements ?? this.announcements,
      managedPlugins: managedPlugins ?? this.managedPlugins,
      updateDirective: updateDirective ?? this.updateDirective,
      aiStatus: aiStatus ?? this.aiStatus,
    );
  }

  factory CentralControlConfig.fromJson(dynamic raw) {
    if (raw is! Map) return const CentralControlConfig();
    final rawAnns = raw['announcements'];
    final rawPlugs = raw['managedPlugins'];
    return CentralControlConfig(
      enrolled: raw['enrolled'] == true,
      serverUrl: (raw['serverUrl'] ?? '').toString().trim().replaceAll(RegExp(r'/+$'), ''),
      deviceId: (raw['deviceId'] ?? '').toString().trim(),
      deviceToken: (raw['deviceToken'] ?? '').toString().trim(),
      deviceName: (raw['deviceName'] ?? '').toString().trim(),
      orgName: (raw['orgName'] ?? '').toString().trim(),
      orgSubtitle: (raw['orgSubtitle'] ?? '').toString().trim(),
      classId: (raw['classId'] ?? '').toString().trim(),
      className: (raw['className'] ?? '').toString().trim(),
      classGrade: (raw['classGrade'] ?? '').toString().trim(),
      policyVersion: raw['policyVersion'] is num ? (raw['policyVersion'] as num).toInt() : 0,
      lastSyncedAt: raw['lastSyncedAt'] is num ? (raw['lastSyncedAt'] as num).toInt() : 0,
      effectivePolicy: CentralPolicy.fromJson(raw['effectivePolicy']),
      announcements: rawAnns is List
          ? rawAnns.map(CentralAnnouncement.fromJson).where((a) => a.text.isNotEmpty).toList()
          : const <CentralAnnouncement>[],
      managedPlugins: rawPlugs is List
          ? rawPlugs.map(ManagedPluginDirective.fromJson).where((p) => p.id.isNotEmpty).toList()
          : const <ManagedPluginDirective>[],
      updateDirective: CentralUpdateDirective.fromJson(raw['updateDirective']),
      aiStatus: CentralAiStatus.fromJson(raw['aiStatus']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'enrolled': enrolled,
    'serverUrl': normalizedServerUrl,
    'deviceId': deviceId,
    'deviceToken': deviceToken,
    'deviceName': deviceName,
    'orgName': orgName,
    'orgSubtitle': orgSubtitle,
    'classId': classId,
    'className': className,
    'classGrade': classGrade,
    'policyVersion': policyVersion,
    'lastSyncedAt': lastSyncedAt,
    'effectivePolicy': effectivePolicy.toJson(),
    'announcements': announcements.map((a) => a.toJson()).toList(),
    'managedPlugins': managedPlugins.map((p) => p.toJson()).toList(),
    'updateDirective': updateDirective.toJson(),
    'aiStatus': aiStatus.toJson(),
  };
}

class CentralClassSummary {
  const CentralClassSummary({
    required this.id,
    required this.slug,
    required this.name,
    this.grade = '',
    this.publicRead = true,
    this.deviceCount = 0,
  });

  final String id;
  final String slug;
  final String name;
  final String grade;
  final bool publicRead;
  final int deviceCount;

  factory CentralClassSummary.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    return CentralClassSummary(
      id: (m['id'] ?? '').toString(),
      slug: (m['slug'] ?? '').toString(),
      name: (m['name'] ?? '').toString(),
      grade: (m['grade'] ?? '').toString(),
      publicRead: m['publicRead'] != false,
      deviceCount: m['deviceCount'] is num ? (m['deviceCount'] as num).toInt() : 0,
    );
  }
}

class CentralBootstrapInfo {
  const CentralBootstrapInfo({
    required this.serverUrl,
    required this.initialized,
    required this.orgName,
    this.orgSubtitle = '',
    this.allowPairingCode = true,
    this.allowClassJoinCode = true,
    this.allowOpenRequest = true,
    this.autoApprove = false,
    this.classes = const <CentralClassSummary>[],
  });

  final String serverUrl;
  final bool initialized;
  final String orgName;
  final String orgSubtitle;
  final bool allowPairingCode;
  final bool allowClassJoinCode;
  final bool allowOpenRequest;
  final bool autoApprove;
  final List<CentralClassSummary> classes;

  factory CentralBootstrapInfo.fromJson(String serverUrl, Map<String, dynamic> m) {
    final enroll = m['enrollment'] is Map<dynamic, dynamic>
        ? m['enrollment'] as Map<dynamic, dynamic>
        : const <String, dynamic>{};
    final rawCls = m['classes'];
    return CentralBootstrapInfo(
      serverUrl: serverUrl.trim().replaceAll(RegExp(r'/+$'), ''),
      initialized: m['initialized'] == true,
      orgName: (m['orgName'] ?? '作业帖集控中心').toString(),
      orgSubtitle: (m['orgSubtitle'] ?? '').toString(),
      allowPairingCode: enroll['allowPairingCode'] != false,
      allowClassJoinCode: enroll['allowClassJoinCode'] != false,
      allowOpenRequest: enroll['allowOpenRequest'] != false,
      autoApprove: enroll['autoApprove'] == true,
      classes: rawCls is List
          ? rawCls.map(CentralClassSummary.fromJson).where((c) => c.id.isNotEmpty).toList()
          : const <CentralClassSummary>[],
    );
  }
}

class PairingSessionInfo {
  const PairingSessionInfo({
    required this.serverUrl,
    required this.pairingId,
    required this.code,
    required this.displayCode,
    required this.expiresAt,
    this.orgName = '',
    this.className = '',
  });

  final String serverUrl;
  final String pairingId;
  final String code;
  final String displayCode;
  final int expiresAt;
  final String orgName;
  final String className;
}

/// Parses compact `ZYT1:<base64url>`, `zuoyetie://enroll?...`, or raw `enrollment.json`.
class ParsedJoinBundle {
  const ParsedJoinBundle({
    required this.serverUrl,
    required this.inviteCode,
    this.classId = '',
    this.orgName = '',
  });

  final String serverUrl;
  final String inviteCode;
  final String classId;
  final String orgName;

  static ParsedJoinBundle? tryParse(String rawInput) {
    final s = rawInput.trim();
    if (s.isEmpty) return null;

    // Format 1: ZYT1:<base64url>
    if (s.startsWith('ZYT1:')) {
      try {
        final b64 = s.substring(5).trim();
        final normalized = base64Url.normalize(b64);
        final decoded = jsonDecode(utf8.decode(base64Url.decode(normalized)));
        if (decoded is Map) {
          final url = (decoded['s'] ?? decoded['serverUrl'] ?? '').toString().trim().replaceAll(RegExp(r'/+$'), '');
          final inv = (decoded['i'] ?? decoded['inviteCode'] ?? '').toString().trim();
          if (url.isNotEmpty && inv.isNotEmpty) {
            return ParsedJoinBundle(
              serverUrl: url,
              inviteCode: inv,
              classId: (decoded['c'] ?? decoded['classId'] ?? '').toString().trim(),
              orgName: (decoded['o'] ?? decoded['orgName'] ?? '').toString().trim(),
            );
          }
        }
      } catch (_) {
        return null;
      }
    }

    // Format 2: zuoyetie://enroll?server=...&invite=...&class=...
    if (s.startsWith('zuoyetie://')) {
      final uri = Uri.tryParse(s);
      if (uri != null) {
        final url = (uri.queryParameters['server'] ?? uri.queryParameters['serverUrl'] ?? '')
            .trim()
            .replaceAll(RegExp(r'/+$'), '');
        final inv = (uri.queryParameters['invite'] ?? uri.queryParameters['inviteCode'] ?? '').trim();
        if (url.isNotEmpty && inv.isNotEmpty) {
          return ParsedJoinBundle(
            serverUrl: url,
            inviteCode: inv,
            classId: (uri.queryParameters['class'] ?? uri.queryParameters['classId'] ?? '').trim(),
            orgName: (uri.queryParameters['org'] ?? '').trim(),
          );
        }
      }
    }

    // Format 3: enrollment.json
    if (s.startsWith('{')) {
      try {
        final decoded = jsonDecode(s);
        if (decoded is Map) {
          final url = (decoded['serverUrl'] ?? '').toString().trim().replaceAll(RegExp(r'/+$'), '');
          final inv = (decoded['inviteCode'] ?? '').toString().trim();
          if (url.isNotEmpty && inv.isNotEmpty) {
            return ParsedJoinBundle(
              serverUrl: url,
              inviteCode: inv,
              classId: (decoded['classId'] ?? '').toString().trim(),
              orgName: (decoded['orgName'] ?? '').toString().trim(),
            );
          }
        }
      } catch (_) {
        return null;
      }
    }
    return null;
  }
}
