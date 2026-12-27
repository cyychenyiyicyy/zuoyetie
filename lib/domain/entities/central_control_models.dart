/// Complete domain models for Zuoyetie Central Control (MDM) v2.0.
library;

import 'dart:convert';

import 'card_style.dart';

class CentralPolicy {
  const CentralPolicy({
    this.theme = '',
    this.lockTheme = false,
    this.scale,
    this.lockScale = false,
    this.startupWindow = '',
    this.lockStartupWindow = false,
    this.autoStart,
    this.autoStartWindow = 'fullscreen',
    this.customTitleBadge = '',
    this.allowCardStudio = true,
    this.cardStylePreset = '',
    this.cardStyleCustom,
    this.subjectCards = const {},
    this.subjectBackgrounds = const {},
    this.lockCardStyles = false,
    this.allowAiLab = true,
    this.allowVoiceAi = true,
    this.lockSubjects = false,
    this.allowClearDay = true,
    this.allowWipeData = false,
    this.allowMiniMode = true,
    this.allowLocalPlugins = true,
    this.allowNodePlugins = false,
    this.lockSettings = false,
    this.settingsPinHash = '',
    this.hasSettingsPin = false,
    this.lockUnenroll = false,
    this.localExitPinHash = '',
    this.hasLocalExitPin = false,
    this.readOnlyMode = false,
    this.syncIntervalSec = 30,
    this.seatCount,
    this.excludedSeats,
    this.managedSubjects,
    this.managedWords,
  });

  final String theme; // '' | 'light' | 'dark' | 'christmas'
  final bool lockTheme;
  final double? scale;
  final bool lockScale;
  final String startupWindow; // '' | 'normal' | 'maximized' | 'fullscreen'
  final bool lockStartupWindow;
  final bool? autoStart; // H21: foreground OS autostart (null = leave device local setting unchanged)
  final String autoStartWindow; // 'fullscreen' | 'maximized' | 'normal'
  final String customTitleBadge;
  final bool allowCardStudio;
  final String cardStylePreset; // A2/M13: '' | 'holiday_christmas' | 'classic_green' | 'warm_paper' | 'ocean_blue' | 'custom'
  final Map<String, dynamic>? cardStyleCustom;
  final Map<String, CardStyle> subjectCards;
  final Map<String, String> subjectBackgrounds;
  final bool lockCardStyles;
  final bool allowAiLab;
  final bool allowVoiceAi;
  final bool lockSubjects;
  final bool allowClearDay;
  final bool allowWipeData;
  final bool allowMiniMode;
  final bool allowLocalPlugins;
  final bool allowNodePlugins; // Section 6: declarative-only by default
  final bool lockSettings;
  final String settingsPinHash;
  final bool hasSettingsPin;
  final bool lockUnenroll;
  final String localExitPinHash; // H24: offline emergency exit PIN hash
  final bool hasLocalExitPin;
  final bool readOnlyMode;
  final int syncIntervalSec;
  final int? seatCount;
  final List<int>? excludedSeats;
  final List<Map<String, dynamic>>? managedSubjects;
  final Map<String, List<String>>? managedWords;

  factory CentralPolicy.fromJson(dynamic raw) {
    if (raw is! Map) return const CentralPolicy();
    final rawScale = raw['scale'];
    final double? scaleVal = rawScale is num
        ? rawScale.toDouble().clamp(0.8, 1.8)
        : null;
    final rawSeat = raw['seatCount'];
    final int? seatVal =
        rawSeat is num && rawSeat.toInt() >= 1 && rawSeat.toInt() <= 200
        ? rawSeat.toInt()
        : null;
    final rawExcl = raw['excludedSeats'];
    final List<int>? exclVal = rawExcl is List
        ? rawExcl
              .whereType<num>()
              .map((e) => e.toInt())
              .where((e) => e >= 1 && e <= 200)
              .toList()
        : null;
    final rawInterval = raw['syncIntervalSec'];
    final interval = rawInterval is num
        ? rawInterval.toInt().clamp(5, 300)
        : 30;
    final cards = <String, CardStyle>{};
    final backgrounds = <String, String>{};
    final bySubject = raw['subjectCards'];
    if (bySubject is Map) {
      for (final entry in bySubject.entries) {
        final item = entry.value;
        if (item is! Map || item['style'] is! Map) continue;
        final id = entry.key.toString();
        cards[id] = CardStyle.fromJson(item['style']);
        if (item['theme'] is String) backgrounds[id] = item['theme'] as String;
      }
    }
    final rawCustomStyle = raw['cardStyleCustom'];
    final Map<String, dynamic>? customStyle = rawCustomStyle is Map
        ? Map<String, dynamic>.from(rawCustomStyle)
        : null;

    List<Map<String, dynamic>>? managedSubs;
    if (raw['managedSubjects'] is List) {
      managedSubs = <Map<String, dynamic>>[
        for (final item in raw['managedSubjects'] as List<dynamic>)
          if (item is Map) Map<String, dynamic>.from(item),
      ];
    }

    Map<String, List<String>>? managedWds;
    if (raw['managedWords'] is Map) {
      managedWds = <String, List<String>>{};
      for (final e in (raw['managedWords'] as Map<dynamic, dynamic>).entries) {
        if (e.value is List) {
          final list = (e.value as List<dynamic>)
              .map((w) => w.toString().trim())
              .where((w) => w.isNotEmpty)
              .toList();
          managedWds[e.key.toString()] = list;
        }
      }
    }

    final sPinHash = (raw['settingsPinHash'] ?? '').toString().trim();
    final exitPinHash = (raw['localExitPinHash'] ?? '').toString().trim();

    return CentralPolicy(
      theme: (raw['theme'] ?? '').toString().trim(),
      lockTheme: raw['lockTheme'] == true,
      scale: scaleVal,
      lockScale: raw['lockScale'] == true,
      startupWindow: (raw['startupWindow'] ?? '').toString().trim(),
      lockStartupWindow: raw['lockStartupWindow'] == true,
      autoStart: raw['autoStart'] is bool ? raw['autoStart'] as bool : null,
      autoStartWindow: (raw['autoStartWindow'] ?? 'fullscreen')
          .toString()
          .trim(),
      customTitleBadge: (raw['customTitleBadge'] ?? '').toString().trim(),
      allowCardStudio: raw['allowCardStudio'] != false,
      cardStylePreset: (raw['cardStylePreset'] ?? '').toString().trim(),
      cardStyleCustom: customStyle,
      subjectCards: cards,
      subjectBackgrounds: backgrounds,
      lockCardStyles: raw['lockCardStyles'] == true,
      allowAiLab: raw['allowAiLab'] != false,
      allowVoiceAi: raw['allowVoiceAi'] != false,
      lockSubjects: raw['lockSubjects'] == true,
      allowClearDay: raw['allowClearDay'] != false,
      allowWipeData: raw['allowWipeData'] == true,
      allowMiniMode: raw['allowMiniMode'] != false,
      allowLocalPlugins: raw['allowLocalPlugins'] != false,
      allowNodePlugins: raw['allowNodePlugins'] == true,
      lockSettings: raw['lockSettings'] == true,
      settingsPinHash: sPinHash,
      hasSettingsPin: raw['hasSettingsPin'] == true || sPinHash.isNotEmpty,
      lockUnenroll: raw['lockUnenroll'] == true,
      localExitPinHash: exitPinHash,
      hasLocalExitPin: raw['hasLocalExitPin'] == true || exitPinHash.isNotEmpty,
      readOnlyMode: raw['readOnlyMode'] == true,
      syncIntervalSec: interval,
      seatCount: seatVal,
      excludedSeats: exclVal,
      managedSubjects: managedSubs,
      managedWords: managedWds,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'theme': theme,
    'lockTheme': lockTheme,
    if (scale != null) 'scale': scale,
    'lockScale': lockScale,
    'startupWindow': startupWindow,
    'lockStartupWindow': lockStartupWindow,
    if (autoStart != null) 'autoStart': autoStart,
    'autoStartWindow': autoStartWindow,
    'customTitleBadge': customTitleBadge,
    'allowCardStudio': allowCardStudio,
    if (subjectCards.isNotEmpty)
      'subjectCards': {
        for (final e in subjectCards.entries)
          e.key: {
            'style': e.value.toJson(),
            'theme': subjectBackgrounds[e.key],
          },
      },
    'cardStylePreset': cardStylePreset,
    if (cardStyleCustom != null) 'cardStyleCustom': cardStyleCustom,
    'lockCardStyles': lockCardStyles,
    'allowAiLab': allowAiLab,
    'allowVoiceAi': allowVoiceAi,
    'lockSubjects': lockSubjects,
    'allowClearDay': allowClearDay,
    'allowWipeData': allowWipeData,
    'allowMiniMode': allowMiniMode,
    'allowLocalPlugins': allowLocalPlugins,
    'allowNodePlugins': allowNodePlugins,
    'lockSettings': lockSettings,
    if (settingsPinHash.isNotEmpty) 'settingsPinHash': settingsPinHash,
    'hasSettingsPin': hasSettingsPin,
    'lockUnenroll': lockUnenroll,
    if (localExitPinHash.isNotEmpty) 'localExitPinHash': localExitPinHash,
    'hasLocalExitPin': hasLocalExitPin,
    'readOnlyMode': readOnlyMode,
    'syncIntervalSec': syncIntervalSec,
    if (seatCount != null) 'seatCount': seatCount,
    if (excludedSeats != null) 'excludedSeats': excludedSeats,
    if (managedSubjects != null) 'managedSubjects': managedSubjects,
    if (managedWords != null) 'managedWords': managedWords,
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

  String get dismissalKey => jsonEncode(toJson());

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
    this.scope = 'global',
    this.targetId = '',
    this.payload = const <String, dynamic>{},
    this.createdAt = 0,
    this.expiresAt = 0,
    this.signature = '',
  });

  final String id;
  final String type;
  final String scope;
  final String targetId;
  final Map<String, dynamic> payload;
  final int createdAt;
  final int expiresAt;
  final String signature;

  /// Canonical JSON payload signed by server `signCommandObject()` (F3).
  String canonicalSignPayload() => jsonEncode(<String, dynamic>{
    'id': id,
    'scope': scope,
    'targetId': targetId,
    'type': type,
    'payload': payload,
    'createdAt': createdAt,
    'expiresAt': expiresAt,
  });

  factory CentralCommand.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    final p = m['payload'];
    return CentralCommand(
      id: (m['id'] ?? '').toString(),
      scope: (m['scope'] ?? 'global').toString(),
      targetId: (m['targetId'] ?? '').toString(),
      type: (m['type'] ?? '').toString(),
      payload: p is Map
          ? Map<String, dynamic>.from(p)
          : const <String, dynamic>{},
      createdAt: m['createdAt'] is num ? (m['createdAt'] as num).toInt() : 0,
      expiresAt: m['expiresAt'] is num ? (m['expiresAt'] as num).toInt() : 0,
      signature: (m['signature'] ?? '').toString().trim(),
    );
  }
}

class ManagedThemeDirective {
  const ManagedThemeDirective({
    required this.id,
    required this.name,
    required this.version,
    required this.base,
    required this.sha256,
    required this.mode,
    required this.downloadUrl,
    this.signature = '',
  });

  final String id;
  final String name;
  final String version;
  final String base;
  final String sha256;
  final String mode; // 'install' | 'apply' | 'lock'
  final String downloadUrl;
  final String signature;

  String canonicalSignPayload() =>
      'theme:v2:${jsonEncode(<String, dynamic>{'id': id, 'name': name, 'version': version, 'base': base, 'sha256': sha256, 'mode': mode, 'downloadUrl': downloadUrl})}';

  factory ManagedThemeDirective.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    return ManagedThemeDirective(
      id: (m['id'] ?? '').toString().trim(),
      name: (m['name'] ?? '').toString().trim(),
      version: (m['version'] ?? '1.0.0').toString().trim(),
      base: (m['base'] ?? 'light').toString().trim(),
      sha256: (m['sha256'] ?? '').toString().trim(),
      mode: (m['mode'] ?? 'install').toString().trim(),
      downloadUrl: (m['downloadUrl'] ?? '').toString().trim(),
      signature: (m['signature'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'version': version,
    'base': base,
    'sha256': sha256,
    'mode': mode,
    'downloadUrl': downloadUrl,
    if (signature.isNotEmpty) 'signature': signature,
  };
}

class ManagedPluginDirective {
  const ManagedPluginDirective({
    required this.id,
    required this.name,
    required this.version,
    required this.sha256,
    required this.mode,
    required this.downloadUrl,
    this.signature = '',
    this.permissions = const <String>[],
    this.hasNodeRuntime = false,
    this.allowNode = false,
    this.presetSettings = const <String, dynamic>{},
    this.lockSettings = false,
  });

  final String id;
  final String name;
  final String version;
  final String sha256;
  final String mode; // 'required' | 'optional' | 'blocked'
  final String downloadUrl;
  final String signature;
  final List<String> permissions;
  final bool hasNodeRuntime;
  final bool allowNode;
  final Map<String, dynamic> presetSettings;
  final bool lockSettings;

  String canonicalSignPayload() =>
      'plugin:v2:${jsonEncode(toJson()..remove("signature"))}';

  factory ManagedPluginDirective.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    final preset = m['presetSettings'];
    return ManagedPluginDirective(
      id: (m['id'] ?? '').toString().trim(),
      name: (m['name'] ?? '').toString().trim(),
      version: (m['version'] ?? '1.0.0').toString().trim(),
      sha256: (m['sha256'] ?? '').toString().trim(),
      signature: (m['signature'] ?? '').toString().trim(),
      permissions: (m['permissions'] as List?)?.cast<String>() ?? const [],
      hasNodeRuntime: m['hasNodeRuntime'] == true,
      allowNode: m['allowNode'] == true,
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
    if (signature.isNotEmpty) 'signature': signature,
    'permissions': permissions,
    'hasNodeRuntime': hasNodeRuntime,
    'allowNode': allowNode,
    'mode': mode,
    'presetSettings': presetSettings,
    'lockSettings': lockSettings,
    'downloadUrl': downloadUrl,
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

  bool get usable => size > 0 && RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(sha256);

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
  Iterable<CentralReleaseAsset> get usableAssets =>
      assets.where((asset) => asset.usable);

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
    this.timing = 'startup',
    this.windowStart = '18:00',
    this.windowEnd = '07:00',
    this.targetVersion = '',
    this.targetTag = '',
    this.preferServerDownload = true,
    this.allowSkip = false,
    this.allowRollback = true,
    this.message = '',
    this.signature = '',
    this.signingPublicKey = '',
    this.release,
  });

  final String timing, windowStart, windowEnd;
  final String mode; // 'off' | 'latest' | 'pinned' | 'rollback'
  final String targetVersion;
  final String targetTag;
  final bool preferServerDownload;
  final bool allowSkip;
  final bool allowRollback;
  final String message;
  final String signature;
  final String signingPublicKey;
  final CentralReleaseInfo? release;

  bool get isForced =>
      mode == 'latest' || mode == 'pinned' || mode == 'rollback';

  /// Canonical JSON payload signed by server `updates.mjs` (F3).
  String canonicalSignPayload() {
    final payload = toJson()
      ..remove('signature')
      ..remove('signingPublicKey');
    payload['release'] = release?.toJson();
    return 'update:v2:${jsonEncode(payload)}';
  }

  /// Whether this timing mode allows automatic installation at [now]
  /// (idle detection is evaluated separately via [bypassesIdleWait]).
  /// - `immediate`: always allowed (restarts immediately once downloaded, no window/idle wait).
  /// - `idle`: allowed at any time of day once the board is idle.
  /// - `startup`: only during the initial cold startup window.
  /// - `window`: only inside `[windowStart, windowEnd)`.
  /// - `confirm`: never auto-installed silently (uses confirmation dialog).
  bool canInstall(DateTime now, {required bool atStartup}) {
    if (timing == 'immediate' || timing == 'idle') return true;
    if (timing == 'startup') return atStartup;
    if (timing != 'window') return false;
    final time =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final after = time.compareTo(windowStart) >= 0;
    final before = time.compareTo(windowEnd) < 0;
    return windowStart.compareTo(windowEnd) > 0
        ? after || before
        : after && before;
  }

  /// Whether automatic install proceeds immediately after download without waiting for idle.
  bool get bypassesIdleWait => timing == 'immediate';

  factory CentralUpdateDirective.fromJson(dynamic raw) {
    if (raw is! Map) return const CentralUpdateDirective();
    return CentralUpdateDirective(
      mode: (raw['mode'] ?? 'off').toString(),
      timing: (raw['timing'] ?? 'startup').toString(),
      windowStart: (raw['windowStart'] ?? '18:00').toString(),
      windowEnd: (raw['windowEnd'] ?? '07:00').toString(),
      targetVersion: (raw['targetVersion'] ?? '').toString(),
      targetTag: (raw['targetTag'] ?? '').toString(),
      preferServerDownload: raw['preferServerDownload'] != false,
      allowSkip: raw['allowSkip'] == true,
      allowRollback: raw['allowRollback'] != false,
      message: (raw['message'] ?? '').toString(),
      signature: (raw['signature'] ?? '').toString().trim(),
      signingPublicKey: (raw['signingPublicKey'] ?? '').toString().trim(),
      release: raw['release'] is Map
          ? CentralReleaseInfo.fromJson(raw['release'])
          : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'mode': mode,
    'timing': timing,
    'windowStart': windowStart,
    'windowEnd': windowEnd,
    'targetVersion': targetVersion,
    'targetTag': targetTag,
    'preferServerDownload': preferServerDownload,
    'allowSkip': allowSkip,
    'allowRollback': allowRollback,
    'message': message,
    if (signature.isNotEmpty) 'signature': signature,
    if (signingPublicKey.isNotEmpty) 'signingPublicKey': signingPublicKey,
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
    this.explicitlyUnenrolled = false,
    this.serverUrl = '',
    this.serverSigningPublicKey = '',
    this.serverClockOffsetMs = 0,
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
    this.skippedUpdateVersion = '',
    this.installedManagedPluginShas = const <String, String>{},
    this.installedManagedThemeShas = const <String, String>{},
    this.effectivePolicy = const CentralPolicy(),
    this.announcements = const <CentralAnnouncement>[],
    this.managedPlugins = const <ManagedPluginDirective>[],
    this.managedThemes = const <ManagedThemeDirective>[],
    this.updateDirective = const CentralUpdateDirective(),
    this.aiStatus = const CentralAiStatus(),
  });

  final bool enrolled;
  final bool explicitlyUnenrolled; // H2: prevents zero-touch from silently re-enrolling after explicit unenroll
  final String serverUrl;
  final String serverSigningPublicKey; // F3: TOFU-pinned raw 32-byte Ed25519 public key (Base64)
  final int serverClockOffsetMs; // M18: serverTime - localTime in ms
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
  final String
  skippedUpdateVersion; // F1: user-chosen skipped version when allowSkip=true
  final Map<String, String>
  installedManagedPluginShas; // M3: persisted pluginId -> sha256
  final Map<String, String>
  installedManagedThemeShas; // persisted themeId -> sha256
  final CentralPolicy effectivePolicy;
  final List<CentralAnnouncement> announcements;
  final List<ManagedPluginDirective> managedPlugins;
  final List<ManagedThemeDirective> managedThemes;
  final CentralUpdateDirective updateDirective;
  final CentralAiStatus aiStatus;

  String get normalizedServerUrl =>
      serverUrl.trim().replaceAll(RegExp(r'/+$'), '');

  bool get isActive =>
      enrolled &&
      normalizedServerUrl.isNotEmpty &&
      deviceToken.trim().isNotEmpty;

  /// True only for real classroom devices enrolled with a device token—false
  /// for synthetic Web/Android unified viewer sessions (`deviceToken == 'web-view'`).
  bool get isManagedDevice => isActive && deviceToken.trim() != 'web-view';

  String get displayServiceTitle {
    final org = orgName.trim().isNotEmpty ? orgName.trim() : '集控服务';
    final cls = className.trim();
    return cls.isNotEmpty ? '$org · $cls' : org;
  }

  /// Current time adjusted by server clock offset when drift exceeds 2 minutes (M18).
  DateTime adjustedNow([DateTime? localNow]) {
    final base = localNow ?? DateTime.now();
    if (!isActive || serverClockOffsetMs.abs() < 120000) return base;
    return base.add(Duration(milliseconds: serverClockOffsetMs));
  }

  CentralControlConfig copyWith({
    bool? enrolled,
    bool? explicitlyUnenrolled,
    String? serverUrl,
    String? serverSigningPublicKey,
    int? serverClockOffsetMs,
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
    String? skippedUpdateVersion,
    Map<String, String>? installedManagedPluginShas,
    Map<String, String>? installedManagedThemeShas,
    CentralPolicy? effectivePolicy,
    List<CentralAnnouncement>? announcements,
    List<ManagedPluginDirective>? managedPlugins,
    List<ManagedThemeDirective>? managedThemes,
    CentralUpdateDirective? updateDirective,
    CentralAiStatus? aiStatus,
  }) {
    return CentralControlConfig(
      enrolled: enrolled ?? this.enrolled,
      explicitlyUnenrolled: explicitlyUnenrolled ?? this.explicitlyUnenrolled,
      serverUrl: serverUrl ?? this.serverUrl,
      serverSigningPublicKey:
          serverSigningPublicKey ?? this.serverSigningPublicKey,
      serverClockOffsetMs: serverClockOffsetMs ?? this.serverClockOffsetMs,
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
      skippedUpdateVersion: skippedUpdateVersion ?? this.skippedUpdateVersion,
      installedManagedPluginShas:
          installedManagedPluginShas ?? this.installedManagedPluginShas,
      installedManagedThemeShas:
          installedManagedThemeShas ?? this.installedManagedThemeShas,
      effectivePolicy: effectivePolicy ?? this.effectivePolicy,
      announcements: announcements ?? this.announcements,
      managedPlugins: managedPlugins ?? this.managedPlugins,
      managedThemes: managedThemes ?? this.managedThemes,
      updateDirective: updateDirective ?? this.updateDirective,
      aiStatus: aiStatus ?? this.aiStatus,
    );
  }

  factory CentralControlConfig.fromJson(dynamic raw) {
    if (raw is! Map) return const CentralControlConfig();
    final rawAnns = raw['announcements'];
    final rawPlugs = raw['managedPlugins'];
    final rawThemes = raw['managedThemes'];
    final rawShas = raw['installedManagedPluginShas'];
    final rawThemeShas = raw['installedManagedThemeShas'];
    final shas = <String, String>{};
    if (rawShas is Map) {
      for (final e in rawShas.entries) {
        final k = e.key.toString().trim();
        final v = e.value?.toString().trim() ?? '';
        if (k.isNotEmpty && v.isNotEmpty) shas[k] = v;
      }
    }
    final themeShas = <String, String>{};
    if (rawThemeShas is Map) {
      for (final e in rawThemeShas.entries) {
        final k = e.key.toString().trim();
        final v = e.value?.toString().trim() ?? '';
        if (k.isNotEmpty && v.isNotEmpty) themeShas[k] = v;
      }
    }
    return CentralControlConfig(
      enrolled: raw['enrolled'] == true,
      explicitlyUnenrolled: raw['explicitlyUnenrolled'] == true,
      serverUrl: (raw['serverUrl'] ?? '').toString().trim().replaceAll(
        RegExp(r'/+$'),
        '',
      ),
      serverSigningPublicKey: (raw['serverSigningPublicKey'] ?? '')
          .toString()
          .trim(),
      serverClockOffsetMs: raw['serverClockOffsetMs'] is num
          ? (raw['serverClockOffsetMs'] as num).toInt()
          : 0,
      deviceId: (raw['deviceId'] ?? '').toString().trim(),
      deviceToken: (raw['deviceToken'] ?? '').toString().trim(),
      deviceName: (raw['deviceName'] ?? '').toString().trim(),
      orgName: (raw['orgName'] ?? '').toString().trim(),
      orgSubtitle: (raw['orgSubtitle'] ?? '').toString().trim(),
      classId: (raw['classId'] ?? '').toString().trim(),
      className: (raw['className'] ?? '').toString().trim(),
      classGrade: (raw['classGrade'] ?? '').toString().trim(),
      policyVersion: raw['policyVersion'] is num
          ? (raw['policyVersion'] as num).toInt()
          : 0,
      lastSyncedAt: raw['lastSyncedAt'] is num
          ? (raw['lastSyncedAt'] as num).toInt()
          : 0,
      skippedUpdateVersion: (raw['skippedUpdateVersion'] ?? '')
          .toString()
          .trim(),
      installedManagedPluginShas: shas,
      installedManagedThemeShas: themeShas,
      effectivePolicy: CentralPolicy.fromJson(raw['effectivePolicy']),
      announcements: rawAnns is List
          ? rawAnns
                .map(CentralAnnouncement.fromJson)
                .where((a) => a.text.isNotEmpty)
                .toList()
          : const <CentralAnnouncement>[],
      managedPlugins: rawPlugs is List
          ? rawPlugs
                .map(ManagedPluginDirective.fromJson)
                .where((p) => p.id.isNotEmpty)
                .toList()
          : const <ManagedPluginDirective>[],
      managedThemes: rawThemes is List
          ? rawThemes
                .map(ManagedThemeDirective.fromJson)
                .where((t) => t.id.isNotEmpty)
                .toList()
          : const <ManagedThemeDirective>[],
      updateDirective: CentralUpdateDirective.fromJson(raw['updateDirective']),
      aiStatus: CentralAiStatus.fromJson(raw['aiStatus']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'enrolled': enrolled,
    if (explicitlyUnenrolled) 'explicitlyUnenrolled': explicitlyUnenrolled,
    'serverUrl': normalizedServerUrl,
    if (serverSigningPublicKey.isNotEmpty)
      'serverSigningPublicKey': serverSigningPublicKey,
    if (serverClockOffsetMs != 0) 'serverClockOffsetMs': serverClockOffsetMs,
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
    if (skippedUpdateVersion.isNotEmpty)
      'skippedUpdateVersion': skippedUpdateVersion,
    if (installedManagedPluginShas.isNotEmpty)
      'installedManagedPluginShas': installedManagedPluginShas,
    if (installedManagedThemeShas.isNotEmpty)
      'installedManagedThemeShas': installedManagedThemeShas,
    'effectivePolicy': effectivePolicy.toJson(),
    'announcements': announcements.map((a) => a.toJson()).toList(),
    'managedPlugins': managedPlugins.map((p) => p.toJson()).toList(),
    if (managedThemes.isNotEmpty)
      'managedThemes': managedThemes.map((t) => t.toJson()).toList(),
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
    this.publicRead = false,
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
      publicRead: m['publicRead'] == true,
      deviceCount: m['deviceCount'] is num
          ? (m['deviceCount'] as num).toInt()
          : 0,
    );
  }
}

class CentralBootstrapInfo {
  const CentralBootstrapInfo({
    required this.serverUrl,
    required this.initialized,
    required this.orgName,
    this.orgSubtitle = '',
    this.signingPublicKey = '',
    this.allowPairingCode = true,
    this.allowClassJoinCode = true,
    this.allowOpenRequest = true,
    this.allowAutoProvision = true,
    this.autoApprove = false,
    this.classes = const <CentralClassSummary>[],
  });

  final String serverUrl;
  final bool initialized;
  final String orgName;
  final String orgSubtitle;
  final String signingPublicKey;
  final bool allowPairingCode;
  final bool allowClassJoinCode;
  final bool allowOpenRequest;
  final bool allowAutoProvision;
  final bool autoApprove;
  final List<CentralClassSummary> classes;

  factory CentralBootstrapInfo.fromJson(
    String serverUrl,
    Map<String, dynamic> m,
  ) {
    final enroll = m['enrollment'] is Map<dynamic, dynamic>
        ? m['enrollment'] as Map<dynamic, dynamic>
        : const <String, dynamic>{};
    final rawCls = m['classes'];
    return CentralBootstrapInfo(
      serverUrl: serverUrl.trim().replaceAll(RegExp(r'/+$'), ''),
      initialized: m['initialized'] == true,
      orgName: (m['orgName'] ?? '作业帖集控中心').toString(),
      orgSubtitle: (m['orgSubtitle'] ?? '').toString(),
      signingPublicKey: (m['signingPublicKey'] ?? '').toString().trim(),
      allowPairingCode: enroll['allowPairingCode'] != false,
      allowClassJoinCode: enroll['allowClassJoinCode'] != false,
      allowOpenRequest: enroll['allowOpenRequest'] != false,
      allowAutoProvision: enroll['allowAutoProvision'] != false,
      autoApprove: enroll['autoApprove'] == true,
      classes: rawCls is List
          ? rawCls
                .map(CentralClassSummary.fromJson)
                .where((c) => c.id.isNotEmpty)
                .toList()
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
    this.signingPublicKey = '',
  });

  final String serverUrl;
  final String pairingId;
  final String code;
  final String displayCode;
  final int expiresAt;
  final String orgName;
  final String className;
  final String signingPublicKey;
}

/// Parses compact `ZYT1:<base64url>`, `zuoyetie://enroll?...`, or raw `enrollment.json`
/// (including zero-touch `autoProvision: true` files with no inviteCode!).
class ParsedJoinBundle {
  const ParsedJoinBundle({
    required this.serverUrl,
    this.inviteCode = '',
    this.classId = '',
    this.orgName = '',
    this.signingPublicKey = '',
    this.autoProvision = false,
  });

  final String serverUrl;
  final String inviteCode;
  final String classId;
  final String orgName;
  final String signingPublicKey;
  final bool autoProvision;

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
          final url = (decoded['s'] ?? decoded['serverUrl'] ?? '')
              .toString()
              .trim()
              .replaceAll(RegExp(r'/+$'), '');
          final inv = (decoded['i'] ?? decoded['inviteCode'] ?? '')
              .toString()
              .trim();
          final auto = decoded['autoProvision'] == true || decoded['a'] == true;
          if (url.isNotEmpty && (inv.isNotEmpty || auto)) {
            return ParsedJoinBundle(
              serverUrl: url,
              inviteCode: inv,
              classId: (decoded['c'] ?? decoded['classId'] ?? '')
                  .toString()
                  .trim(),
              orgName: (decoded['o'] ?? decoded['orgName'] ?? '')
                  .toString()
                  .trim(),
              signingPublicKey:
                  (decoded['pk'] ?? decoded['signingPublicKey'] ?? '')
                      .toString()
                      .trim(),
              autoProvision: auto,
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
        final url =
            (uri.queryParameters['server'] ??
                    uri.queryParameters['serverUrl'] ??
                    '')
                .trim()
                .replaceAll(RegExp(r'/+$'), '');
        final inv =
            (uri.queryParameters['invite'] ??
                    uri.queryParameters['inviteCode'] ??
                    '')
                .trim();
        final auto =
            uri.queryParameters['autoProvision'] == '1' ||
            uri.queryParameters['autoProvision'] == 'true';
        if (url.isNotEmpty && (inv.isNotEmpty || auto)) {
          return ParsedJoinBundle(
            serverUrl: url,
            inviteCode: inv,
            classId:
                (uri.queryParameters['class'] ??
                        uri.queryParameters['classId'] ??
                        '')
                    .trim(),
            orgName: (uri.queryParameters['org'] ?? '').trim(),
            signingPublicKey: (uri.queryParameters['pk'] ?? '').trim(),
            autoProvision: auto,
          );
        }
      }
    }

    // Format 3: enrollment.json (supports inviteCode OR autoProvision: true)
    if (s.startsWith('{')) {
      try {
        final decoded = jsonDecode(s);
        if (decoded is Map) {
          final url = (decoded['serverUrl'] ?? '').toString().trim().replaceAll(
            RegExp(r'/+$'),
            '',
          );
          final inv = (decoded['inviteCode'] ?? '').toString().trim();
          final auto = decoded['autoProvision'] == true;
          if (url.isNotEmpty && (inv.isNotEmpty || auto)) {
            return ParsedJoinBundle(
              serverUrl: url,
              inviteCode: inv,
              classId: (decoded['classId'] ?? '').toString().trim(),
              orgName: (decoded['orgName'] ?? '').toString().trim(),
              signingPublicKey:
                  (decoded['signingPublicKey'] ?? decoded['pk'] ?? '')
                      .toString()
                      .trim(),
              autoProvision: auto,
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
