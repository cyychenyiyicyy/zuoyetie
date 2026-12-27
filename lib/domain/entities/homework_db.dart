import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../core/constants/app_constants.dart';
import '../../core/constants/bubble_themes.dart';
import '../../core/constants/subjects.dart';
import '../../core/theme/theme_pack.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/id_generator.dart';
import 'homework_item.dart';
import 'subject_profile.dart';
import 'card_style.dart';
import 'central_control_models.dart';
import 'checkin_models.dart';

enum StartupWindow { normal, maximized, fullscreen }

class UserPrefs {
  const UserPrefs({
    this.theme = 'light',
    this.startupWindow = StartupWindow.normal,
    this.autoStart = false,
    this.hideVoiceTip = false,
    this.showAiOrder = true,
    this.scale = AppConstants.defaultScale,
    this.miniX,
    this.miniY,
    this.miniWidth,
    this.miniHeight,
    this.customNotePresets,
    this.cardReadabilityCheck = true,
    this.showCardStickers = true,
    this.stickerSmartAvoidance = true,
    this.reduceMotion = false,
    this.showSplashAnimation = true,
    this.keepEditorOpenAfterAdd = false,
    this.rememberRecentPages = true,
    this.highlightUrgentDue = true,
    this.showUndoNotifications = true,
    this.confirmBeforeClearDay = true,
    this.showAnnouncementBar = true,
    this.enableKeyboardShortcuts = true,
    this.miniAlwaysOnTop = true,
    this.autoSyncOnEdit = true,
    this.autoRefreshAiOrder = true,
  });

  final StartupWindow startupWindow;
  final bool autoStart; // H21: foreground OS login autostart
  final bool hideVoiceTip;
  final bool showAiOrder;
  final String theme; // Built-in or locally installed theme ID.
  final double scale; // [0.8, 1.8]
  // U9: Persisted mini-window bounds across restarts
  final double? miniX;
  final double? miniY;
  final double? miniWidth;
  final double? miniHeight;

  /// User-customized quick note presets (`null` uses [AppConstants.notePresets]).
  final List<String>? customNotePresets;

  // User-controllable standardized feature switches
  final bool cardReadabilityCheck;
  final bool showCardStickers;
  final bool stickerSmartAvoidance;
  final bool reduceMotion;
  final bool showSplashAnimation;
  final bool keepEditorOpenAfterAdd;
  final bool rememberRecentPages;
  final bool highlightUrgentDue;
  final bool showUndoNotifications;
  final bool confirmBeforeClearDay;
  final bool showAnnouncementBar;
  final bool enableKeyboardShortcuts;
  final bool miniAlwaysOnTop;
  final bool autoSyncOnEdit;
  final bool autoRefreshAiOrder;

  List<String> get effectiveNotePresets =>
      customNotePresets ?? AppConstants.notePresets;

  static List<String> normalizeNotePresets(Iterable<dynamic> values) {
    final unique = <String>{};
    for (final word in values.whereType<String>()) {
      final trimmed = word.trim();
      if (trimmed.isNotEmpty && trimmed.characters.length <= 40) {
        unique.add(trimmed);
      }
      if (unique.length == 40) break;
    }
    return unique.toList();
  }

  UserPrefs copyWith({
    String? theme,
    double? scale,
    bool? hideVoiceTip,
    bool? showAiOrder,
    StartupWindow? startupWindow,
    bool? autoStart,
    double? miniX,
    double? miniY,
    double? miniWidth,
    double? miniHeight,
    List<String>? customNotePresets,
    bool clearCustomNotePresets = false,
    bool? cardReadabilityCheck,
    bool? showCardStickers,
    bool? stickerSmartAvoidance,
    bool? reduceMotion,
    bool? showSplashAnimation,
    bool? keepEditorOpenAfterAdd,
    bool? rememberRecentPages,
    bool? highlightUrgentDue,
    bool? showUndoNotifications,
    bool? confirmBeforeClearDay,
    bool? showAnnouncementBar,
    bool? enableKeyboardShortcuts,
    bool? miniAlwaysOnTop,
    bool? autoSyncOnEdit,
    bool? autoRefreshAiOrder,
  }) {
    return UserPrefs(
      theme: theme ?? this.theme,
      startupWindow: startupWindow ?? this.startupWindow,
      autoStart: autoStart ?? this.autoStart,
      hideVoiceTip: hideVoiceTip ?? this.hideVoiceTip,
      showAiOrder: showAiOrder ?? this.showAiOrder,
      scale: (scale ?? this.scale).clamp(
        AppConstants.minScale,
        AppConstants.maxScale,
      ),
      miniX: miniX ?? this.miniX,
      miniY: miniY ?? this.miniY,
      miniWidth: miniWidth ?? this.miniWidth,
      miniHeight: miniHeight ?? this.miniHeight,
      customNotePresets: clearCustomNotePresets
          ? null
          : (customNotePresets ?? this.customNotePresets),
      cardReadabilityCheck: cardReadabilityCheck ?? this.cardReadabilityCheck,
      showCardStickers: showCardStickers ?? this.showCardStickers,
      stickerSmartAvoidance:
          stickerSmartAvoidance ?? this.stickerSmartAvoidance,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      showSplashAnimation: showSplashAnimation ?? this.showSplashAnimation,
      keepEditorOpenAfterAdd:
          keepEditorOpenAfterAdd ?? this.keepEditorOpenAfterAdd,
      rememberRecentPages: rememberRecentPages ?? this.rememberRecentPages,
      highlightUrgentDue: highlightUrgentDue ?? this.highlightUrgentDue,
      showUndoNotifications:
          showUndoNotifications ?? this.showUndoNotifications,
      confirmBeforeClearDay:
          confirmBeforeClearDay ?? this.confirmBeforeClearDay,
      showAnnouncementBar: showAnnouncementBar ?? this.showAnnouncementBar,
      enableKeyboardShortcuts:
          enableKeyboardShortcuts ?? this.enableKeyboardShortcuts,
      miniAlwaysOnTop: miniAlwaysOnTop ?? this.miniAlwaysOnTop,
      autoSyncOnEdit: autoSyncOnEdit ?? this.autoSyncOnEdit,
      autoRefreshAiOrder: autoRefreshAiOrder ?? this.autoRefreshAiOrder,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'theme': theme,
    'hideVoiceTip': hideVoiceTip,
    'showAiOrder': showAiOrder,
    'startupWindow': startupWindow.name,
    'autoStart': autoStart,
    'scale': double.parse(scale.toStringAsFixed(2)),
    'cardReadabilityCheck': cardReadabilityCheck,
    'showCardStickers': showCardStickers,
    'stickerSmartAvoidance': stickerSmartAvoidance,
    'reduceMotion': reduceMotion,
    'showSplashAnimation': showSplashAnimation,
    'keepEditorOpenAfterAdd': keepEditorOpenAfterAdd,
    'rememberRecentPages': rememberRecentPages,
    'highlightUrgentDue': highlightUrgentDue,
    'showUndoNotifications': showUndoNotifications,
    'confirmBeforeClearDay': confirmBeforeClearDay,
    'showAnnouncementBar': showAnnouncementBar,
    'enableKeyboardShortcuts': enableKeyboardShortcuts,
    'miniAlwaysOnTop': miniAlwaysOnTop,
    'autoSyncOnEdit': autoSyncOnEdit,
    'autoRefreshAiOrder': autoRefreshAiOrder,
    if (customNotePresets != null) 'notePresets': customNotePresets,
    if (miniX != null &&
        miniY != null &&
        miniWidth != null &&
        miniHeight != null)
      'miniBounds': <String, double>{
        'x': miniX!,
        'y': miniY!,
        'w': miniWidth!,
        'h': miniHeight!,
      },
  };

  static bool _readBool(dynamic value, bool fallback) {
    if (value == null) return fallback;
    if (value is bool) return value;
    if (value is num) return value != 0;
    return fallback;
  }

  factory UserPrefs.fromJson(dynamic raw) {
    if (raw is! Map) return const UserPrefs();
    final t = raw['theme']?.toString();
    // Availability is resolved against this device's library after loading.
    final validTheme = t != null && ThemePack.validId(t) ? t : 'light';
    final rawScale = raw['scale'];
    final scaleVal = rawScale is num
        ? rawScale.toDouble()
        : (double.tryParse(rawScale?.toString() ?? '') ??
              AppConstants.defaultScale);
    final mb = raw['miniBounds'];
    double? mx, my, mw, mh;
    if (mb is Map) {
      if (mb['x'] is num && (mb['x'] as num).isFinite) {
        mx = (mb['x'] as num).toDouble();
      }
      if (mb['y'] is num && (mb['y'] as num).isFinite) {
        my = (mb['y'] as num).toDouble();
      }
      if (mb['w'] is num && (mb['w'] as num).isFinite) {
        mw = (mb['w'] as num).toDouble().clamp(
          AppConstants.miniMinWidth,
          1200.0,
        );
      }
      if (mb['h'] is num && (mb['h'] as num).isFinite) {
        mh = (mb['h'] as num).toDouble().clamp(
          AppConstants.miniMinHeight,
          1200.0,
        );
      }
    }
    final rawNotes = raw['notePresets'];
    final customNotes = rawNotes is List
        ? normalizeNotePresets(rawNotes)
        : null;
    return UserPrefs(
      theme: validTheme,
      startupWindow: StartupWindow.values.firstWhere(
        (v) => v.name == raw['startupWindow'],
        orElse: () => StartupWindow.normal,
      ),
      autoStart: _readBool(raw['autoStart'], false),
      hideVoiceTip: _readBool(raw['hideVoiceTip'], false),
      showAiOrder: _readBool(raw['showAiOrder'], true),
      scale: scaleVal.isFinite
          ? scaleVal.clamp(AppConstants.minScale, AppConstants.maxScale)
          : AppConstants.defaultScale,
      miniX: mx,
      miniY: my,
      miniWidth: mw,
      miniHeight: mh,
      customNotePresets: customNotes,
      cardReadabilityCheck: _readBool(raw['cardReadabilityCheck'], true),
      showCardStickers: _readBool(raw['showCardStickers'], true),
      stickerSmartAvoidance: _readBool(raw['stickerSmartAvoidance'], true),
      reduceMotion: _readBool(raw['reduceMotion'], false),
      showSplashAnimation: _readBool(raw['showSplashAnimation'], true),
      keepEditorOpenAfterAdd: _readBool(raw['keepEditorOpenAfterAdd'], false),
      rememberRecentPages: _readBool(raw['rememberRecentPages'], true),
      highlightUrgentDue: _readBool(raw['highlightUrgentDue'], true),
      showUndoNotifications: _readBool(raw['showUndoNotifications'], true),
      confirmBeforeClearDay: _readBool(raw['confirmBeforeClearDay'], true),
      showAnnouncementBar: _readBool(raw['showAnnouncementBar'], true),
      enableKeyboardShortcuts: _readBool(raw['enableKeyboardShortcuts'], true),
      miniAlwaysOnTop: _readBool(raw['miniAlwaysOnTop'], true),
      autoSyncOnEdit: _readBool(raw['autoSyncOnEdit'], true),
      autoRefreshAiOrder: _readBool(raw['autoRefreshAiOrder'], true),
    );
  }
}

class CardBgConfig {
  const CardBgConfig({required this.on, required this.theme});

  final int on;
  final String theme;

  bool get enabled => on != 0 && kBubbleThemeMap.containsKey(theme);

  Map<String, dynamic> toJson() => <String, dynamic>{'on': on, 'theme': theme};

  static CardBgConfig? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final on = raw['on'] == 1 || raw['on'] == true ? 1 : 0;
    if (on == 0) return null;
    final resolved = resolveBubbleThemeId(
      raw['theme']?.toString(),
      raw['art']?.toString(),
    );
    if (resolved == null) return null;
    return CardBgConfig(on: 1, theme: resolved);
  }
}

class SyncConfig {
  const SyncConfig({
    this.on = 0,
    this.mode = 'server', // 'server' | 'webdav'
    this.serverUrl = '',
    this.authCode = '',
    this.webdavUrl = '',
    this.webdavUsername = '',
    this.webdavPassword = '',
    this.webdavPath = '/zuoyetie/homework.json',
    this.baseline = const {},
    this.lastMsg = '',
  });
  final int on;
  final String mode;
  final String serverUrl, authCode, lastMsg;
  final String webdavUrl, webdavUsername, webdavPassword, webdavPath;
  final Map<String, dynamic> baseline;
  bool get enabled => on == 1;
  bool get isWebDavMode => mode == 'webdav';

  String get normalizedWebDavUrl =>
      webdavUrl.trim().replaceAll(RegExp(r'/+$'), '');

  bool get isWebDavConfigured {
    final uri = Uri.tryParse(normalizedWebDavUrl);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  bool get isServerConfigured {
    final uri = Uri.tryParse(serverUrl);
    return uri != null &&
        (uri.scheme == 'https' ||
            (kIsWeb &&
                uri.scheme == 'http' &&
                (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
                uri.origin == Uri.base.origin)) &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment &&
        authCode.trim().isNotEmpty;
  }

  bool get isConfigured =>
      isWebDavMode ? isWebDavConfigured : isServerConfigured;

  SyncConfig copyWith({
    int? on,
    String? mode,
    String? serverUrl,
    String? authCode,
    String? webdavUrl,
    String? webdavUsername,
    String? webdavPassword,
    String? webdavPath,
    Map<String, dynamic>? baseline,
    String? lastMsg,
  }) => SyncConfig(
    on: on ?? this.on,
    mode: mode ?? this.mode,
    serverUrl: serverUrl ?? this.serverUrl,
    authCode: authCode ?? this.authCode,
    webdavUrl: webdavUrl ?? this.webdavUrl,
    webdavUsername: webdavUsername ?? this.webdavUsername,
    webdavPassword: webdavPassword ?? this.webdavPassword,
    webdavPath: webdavPath ?? this.webdavPath,
    baseline: baseline ?? this.baseline,
    lastMsg: lastMsg ?? this.lastMsg,
  );
  Map<String, dynamic> toJson() => {
    'on': on,
    'mode': mode,
    'serverUrl': serverUrl,
    'authCode': authCode,
    if (webdavUrl.trim().isNotEmpty) 'webdavUrl': normalizedWebDavUrl,
    if (webdavUsername.trim().isNotEmpty)
      'webdavUsername': webdavUsername.trim(),
    if (webdavPassword.isNotEmpty) 'webdavPassword': webdavPassword,
    if (webdavPath.trim().isNotEmpty) 'webdavPath': webdavPath.trim(),
    'baseline': baseline,
    'lastMsg': lastMsg,
  };
  factory SyncConfig.fromJson(dynamic raw) {
    if (raw is! Map) return const SyncConfig();
    final rawMode = (raw['mode'] ?? '').toString().trim().toLowerCase();
    final isWebDav =
        rawMode == 'webdav' ||
        (rawMode.isEmpty &&
            raw['webdavUrl'] is String &&
            (raw['webdavUrl'] as String).trim().isNotEmpty);
    if (!isWebDav && raw['serverUrl'] is! String) return const SyncConfig();
    return SyncConfig(
      on: raw['on'] == 1 ? 1 : 0,
      mode: isWebDav ? 'webdav' : 'server',
      serverUrl: (raw['serverUrl'] ?? '').toString().trim().replaceAll(
        RegExp(r'/+$'),
        '',
      ),
      authCode: (raw['authCode'] ?? '').toString().trim(),
      webdavUrl: (raw['webdavUrl'] ?? '').toString().trim().replaceAll(
        RegExp(r'/+$'),
        '',
      ),
      webdavUsername: (raw['webdavUsername'] ?? '').toString().trim(),
      webdavPassword: (raw['webdavPassword'] ?? '').toString(),
      webdavPath: (raw['webdavPath'] ?? '/zuoyetie/homework.json')
          .toString()
          .trim(),
      baseline: raw['baseline'] is Map<String, dynamic>
          ? raw['baseline'] as Map<String, dynamic>
          : const {},
      lastMsg: (raw['lastMsg'] ?? '').toString(),
    );
  }
}

class AiProviderEntry {
  const AiProviderEntry({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.apiKey,
    required this.model,
    this.endpointPath = '',
    this.enabled = true,
  });

  final String id;
  final String name;
  final String baseUrl;
  final String apiKey;
  final String model;
  final String endpointPath;
  final bool enabled;

  bool get isConfigured =>
      enabled &&
      baseUrl.trim().isNotEmpty &&
      apiKey.trim().isNotEmpty &&
      model.trim().isNotEmpty;

  String get normalizedBaseUrl => baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  AiProviderEntry copyWith({
    String? id,
    String? name,
    String? baseUrl,
    String? apiKey,
    String? model,
    String? endpointPath,
    bool? enabled,
  }) {
    return AiProviderEntry(
      id: id ?? this.id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      endpointPath: endpointPath ?? this.endpointPath,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'baseUrl': normalizedBaseUrl,
    'apiKey': apiKey.trim(),
    'model': model.trim(),
    if (endpointPath.trim().isNotEmpty) 'endpointPath': endpointPath.trim(),
    'enabled': enabled,
  };

  static AiProviderEntry? fromJson(dynamic raw, {int fallbackIndex = 0}) {
    if (raw is! Map) return null;
    final baseUrl =
        (raw['baseUrl'] ?? raw['base_url'] ?? raw['base'] ?? raw['url'] ?? '')
            .toString()
            .trim()
            .replaceAll(RegExp(r'/+$'), '');
    final apiKey =
        (raw['apiKey'] ?? raw['api_key'] ?? raw['key'] ?? raw['token'] ?? '')
            .toString()
            .trim();
    final model = (raw['model'] ?? raw['modelId'] ?? raw['model_id'] ?? '')
        .toString()
        .trim();
    final endpointPath =
        (raw['endpointPath'] ?? raw['endpoint_path'] ?? raw['path'] ?? '')
            .toString()
            .trim();
    final rawName = (raw['name'] ?? raw['label'] ?? '').toString().trim();
    final name = rawName.isNotEmpty
        ? rawName
        : (model.isNotEmpty ? model : '接口 ${fallbackIndex + 1}');
    if (baseUrl.isEmpty && apiKey.isEmpty && model.isEmpty) {
      return null;
    }
    final rawId = (raw['id'] ?? '').toString().trim();
    final enabledRaw = raw['enabled'];
    final enabled = enabledRaw == null
        ? true
        : (enabledRaw == true || enabledRaw == 1 || enabledRaw == 'true');
    return AiProviderEntry(
      id: rawId.isNotEmpty ? rawId : IdGenerator.next(),
      name: name,
      baseUrl: baseUrl,
      apiKey: apiKey,
      model: model,
      endpointPath: endpointPath,
      enabled: enabled,
    );
  }
}

class AiConfig {
  const AiConfig({
    this.mode = 'providers',
    this.llmProviders = const <AiProviderEntry>[],
    this.asrProviders = const <AiProviderEntry>[],
    this.cloudServerUrl = '',
    this.cloudAuthCode = '',
    this.cloudToken = '',
    this.speech = 0,
  });

  /// 'providers' (OpenAI-compatible multi-provider with ordered fallback)
  /// or 'cloud' (self-hosted server URL + auth code).
  final String mode;
  final List<AiProviderEntry> llmProviders;
  final List<AiProviderEntry> asrProviders;
  final String cloudServerUrl;
  final String cloudAuthCode;
  final String cloudToken;
  final int speech; // 0 | 1

  bool get isCloudMode => mode == 'cloud';
  bool get speechEnabled => speech != 0;

  String get normalizedCloudServerUrl =>
      cloudServerUrl.trim().replaceAll(RegExp(r'/+$'), '');

  String get effectiveCloudCredential =>
      cloudToken.trim().isNotEmpty ? cloudToken.trim() : cloudAuthCode.trim();

  List<AiProviderEntry> get activeLlmProviders =>
      llmProviders.where((p) => p.isConfigured).toList();

  List<AiProviderEntry> get activeAsrProviders =>
      asrProviders.where((p) => p.isConfigured).toList();

  bool isReady(String type) {
    if (isCloudMode) {
      return normalizedCloudServerUrl.isNotEmpty &&
          effectiveCloudCredential.isNotEmpty;
    }
    return type == 'asr'
        ? activeAsrProviders.isNotEmpty
        : activeLlmProviders.isNotEmpty;
  }

  AiConfig copyWith({
    String? mode,
    List<AiProviderEntry>? llmProviders,
    List<AiProviderEntry>? asrProviders,
    String? cloudServerUrl,
    String? cloudAuthCode,
    String? cloudToken,
    int? speech,
  }) {
    return AiConfig(
      mode: mode ?? this.mode,
      llmProviders: llmProviders ?? this.llmProviders,
      asrProviders: asrProviders ?? this.asrProviders,
      cloudServerUrl: cloudServerUrl ?? this.cloudServerUrl,
      cloudAuthCode: cloudAuthCode ?? this.cloudAuthCode,
      cloudToken: cloudToken ?? this.cloudToken,
      speech: speech ?? this.speech,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'mode': mode,
    'llmProviders': llmProviders.map((e) => e.toJson()).toList(),
    'asrProviders': asrProviders.map((e) => e.toJson()).toList(),
    'cloudServerUrl': normalizedCloudServerUrl,
    'cloudAuthCode': cloudAuthCode.trim(),
    'cloudToken': cloudToken.trim(),
    'speech': speech,
  };

  /// Parses full config or user-supplied JSON import (supporting modern
  /// multi-provider JSON, unified `providers` arrays, self-hosted cloud fields,
  /// and legacy v1.0-v1.3 single-key fields).
  factory AiConfig.fromJson(dynamic raw) {
    if (raw is! Map) return const AiConfig();

    List<AiProviderEntry> parseList(dynamic src) {
      if (src is! List) return const <AiProviderEntry>[];
      final out = <AiProviderEntry>[];
      for (var i = 0; i < src.length; i++) {
        final entry = AiProviderEntry.fromJson(src[i], fallbackIndex: i);
        if (entry != null) out.add(entry);
      }
      return out;
    }

    final llm = <AiProviderEntry>[
      ...parseList(raw['llmProviders'] ?? raw['llm_providers'] ?? raw['llm']),
    ];
    final asr = <AiProviderEntry>[
      ...parseList(raw['asrProviders'] ?? raw['asr_providers'] ?? raw['asr']),
    ];

    // Also accept unified `providers: [{type: 'llm'|'asr', ...}]`
    final unified = raw['providers'];
    if (unified is List<dynamic>) {
      for (var i = 0; i < unified.length; i++) {
        final item = unified[i];
        if (item is! Map<dynamic, dynamic>) continue;
        final kind = (item['type'] ?? item['kind'] ?? 'llm')
            .toString()
            .trim()
            .toLowerCase();
        final entry = AiProviderEntry.fromJson(item, fallbackIndex: i);
        if (entry == null) continue;
        if (kind == 'asr' || kind == 'speech' || kind == 'audio') {
          asr.add(entry);
        } else {
          llm.add(entry);
        }
      }
    }

    // Legacy v1.0-v1.3 migration: single `key` + `base` + `model` / `minimax`
    final legacyKey = (raw['key'] ?? '').toString().trim();
    final legacyBase = (raw['base'] ?? '').toString().trim().replaceAll(
      RegExp(r'/+$'),
      '',
    );
    final legacyModel = (raw['model'] ?? '').toString().trim();
    final legacyAsrModel = (raw['asrModel'] ?? '').toString().trim();
    final legacyMiniMaxModel = (raw['miniMaxModel'] ?? '').toString().trim();
    final legacyLlmProvider = (raw['llmProvider'] ?? raw['provider'] ?? '')
        .toString()
        .trim();
    final legacyAsrProvider = (raw['asrProvider'] ?? raw['provider'] ?? '')
        .toString()
        .trim();

    if (llm.isEmpty && legacyKey.isNotEmpty) {
      final isMiniMax = legacyLlmProvider == 'minimax';
      final resolvedBase = isMiniMax
          ? (legacyBase.contains('api-bj.minimaxi.com')
                ? AppConstants.aiMiniMaxBaseBj
                : AppConstants.aiMiniMaxBase)
          : legacyBase;
      final resolvedModel = isMiniMax
          ? (legacyMiniMaxModel.isNotEmpty
                ? legacyMiniMaxModel
                : AppConstants.aiMiniMaxModel)
          : (legacyModel.isNotEmpty
                ? legacyModel
                : AppConstants.aiDefaultModel);
      if (resolvedBase.isNotEmpty) {
        llm.add(
          AiProviderEntry(
            id: 'legacy-llm',
            name: isMiniMax ? 'MiniMax' : '自定义 LLM',
            baseUrl: resolvedBase,
            apiKey: legacyKey,
            model: resolvedModel,
          ),
        );
      }
    }

    if (asr.isEmpty && legacyKey.isNotEmpty) {
      final isMiniMax = legacyAsrProvider == 'minimax';
      final resolvedBase = isMiniMax
          ? (legacyBase.contains('api-bj.minimaxi.com')
                ? AppConstants.aiMiniMaxBaseBj
                : AppConstants.aiMiniMaxBase)
          : legacyBase;
      final resolvedModel = isMiniMax
          ? AppConstants.aiMiniMaxAsrModel
          : (legacyAsrModel.isNotEmpty
                ? legacyAsrModel
                : AppConstants.aiDefaultAsrModel);
      if (resolvedBase.isNotEmpty) {
        asr.add(
          AiProviderEntry(
            id: 'legacy-asr',
            name: isMiniMax ? 'MiniMax ASR' : '自定义 ASR',
            baseUrl: resolvedBase,
            apiKey: legacyKey,
            model: resolvedModel,
            endpointPath: isMiniMax ? '/v1/speech_to_text' : '',
          ),
        );
      }
    }

    final cloudMap = raw['cloud'] is Map<dynamic, dynamic>
        ? raw['cloud'] as Map<dynamic, dynamic>
        : null;
    final cloudServerUrl =
        (raw['cloudServerUrl'] ??
                raw['cloud_server_url'] ??
                raw['serverUrl'] ??
                raw['server_url'] ??
                cloudMap?['serverUrl'] ??
                cloudMap?['url'] ??
                '')
            .toString()
            .trim()
            .replaceAll(RegExp(r'/+$'), '');
    final cloudAuthCode =
        (raw['cloudAuthCode'] ??
                raw['cloud_auth_code'] ??
                raw['authCode'] ??
                raw['auth_code'] ??
                cloudMap?['authCode'] ??
                cloudMap?['code'] ??
                '')
            .toString()
            .trim();
    final cloudToken =
        (raw['cloudToken'] ?? raw['cloud_token'] ?? cloudMap?['token'] ?? '')
            .toString()
            .trim();

    final rawMode = (raw['mode'] ?? '').toString().trim().toLowerCase();
    String mode;
    if (rawMode == 'cloud' || rawMode == 'self-hosted' || rawMode == 'server') {
      mode = 'cloud';
    } else if (rawMode == 'providers' ||
        rawMode == 'custom' ||
        rawMode == 'openai') {
      mode = 'providers';
    } else if (llm.isEmpty &&
        asr.isEmpty &&
        (cloudServerUrl.isNotEmpty ||
            cloudAuthCode.isNotEmpty ||
            cloudToken.isNotEmpty)) {
      mode = 'cloud';
    } else {
      mode = 'providers';
    }

    return AiConfig(
      mode: mode,
      llmProviders: llm,
      asrProviders: asr,
      cloudServerUrl: cloudServerUrl,
      cloudAuthCode: cloudAuthCode,
      cloudToken: cloudToken,
      speech: raw['speech'] == 1 || raw['speech'] == true ? 1 : 0,
    );
  }
}

class AiOrderStep {
  const AiOrderStep({required this.subject, required this.why});
  final String subject;
  final String why;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'subject': subject,
    'why': why,
  };

  static AiOrderStep? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final sub = (raw['subject'] ?? '').toString().trim();
    if (sub.isEmpty) return null;
    final why = (raw['why'] ?? '').toString().trim();
    return AiOrderStep(
      subject: sub.length > 8 ? sub.substring(0, 8) : sub,
      why: why.length > 12 ? why.substring(0, 12) : why,
    );
  }
}

class AiOrderCache {
  const AiOrderCache({
    required this.order,
    this.tip = '',
    required this.sig,
    required this.at,
  });

  final List<AiOrderStep> order;
  final String tip;
  final String sig;
  final int at;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'order': order.map((e) => e.toJson()).toList(),
    'tip': tip,
    'sig': sig,
    'at': at,
  };

  static AiOrderCache? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final rawOrder = raw['order'];
    if (rawOrder is! List) return null;
    final steps = rawOrder
        .map(AiOrderStep.fromJson)
        .whereType<AiOrderStep>()
        .take(10)
        .toList();
    if (steps.length < 2) return null;
    final tip = (raw['tip'] ?? '').toString().trim();
    final sig = (raw['sig'] ?? '').toString().trim();
    return AiOrderCache(
      order: steps,
      tip: tip.length > 40 ? tip.substring(0, 40) : tip,
      sig: sig.length > 400 ? sig.substring(0, 400) : sig,
      at: raw['at'] is num ? (raw['at'] as num).toInt() : 0,
    );
  }
}

class AiPickEntry {
  const AiPickEntry({
    required this.names,
    this.oneoff = const <String>[],
    required this.at,
  });

  final List<String> names;
  final List<String> oneoff;
  final int at;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'names': names,
    'oneoff': oneoff,
    'at': at,
  };

  static AiPickEntry? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final rawNames = raw['names'];
    if (rawNames is! List) return null;
    final names = rawNames
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty && e.length <= 14)
        .take(3)
        .toList();
    if (names.isEmpty) return null;
    final rawOneoff = raw['oneoff'] is List
        ? raw['oneoff'] as List<dynamic>
        : const <dynamic>[];
    final oneoff = rawOneoff
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .take(20)
        .toList();
    return AiPickEntry(
      names: names,
      oneoff: oneoff,
      at: raw['at'] is num ? (raw['at'] as num).toInt() : 0,
    );
  }
}

class AiHiddenMarker {
  const AiHiddenMarker({required this.date, required this.at});
  final String date;
  final int at;

  Map<String, dynamic> toJson() => <String, dynamic>{'date': date, 'at': at};

  static AiHiddenMarker? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final d = raw['date']?.toString();
    if (!ZuoyetieDateUtils.isValidDateKey(d)) return null;
    return AiHiddenMarker(
      date: d!,
      at: raw['at'] is num ? (raw['at'] as num).toInt() : 0,
    );
  }
}

class UpdatePrefs {
  const UpdatePrefs({
    this.checkPreview = false,
    this.useMirror = true,
    this.customMirror = '',
    this.source = 'auto', // 'auto' | 'gitee' | 'github'
  });

  final bool checkPreview;
  final bool useMirror;
  final String customMirror;
  final String source;

  static String normalizeSource(dynamic raw) {
    final v = (raw ?? 'auto').toString().trim().toLowerCase();
    return switch (v) {
      'gitee' || 'github' || 'auto' => v,
      _ => 'auto',
    };
  }

  UpdatePrefs copyWith({
    bool? checkPreview,
    bool? useMirror,
    String? customMirror,
    String? source,
  }) {
    return UpdatePrefs(
      checkPreview: checkPreview ?? this.checkPreview,
      useMirror: useMirror ?? this.useMirror,
      customMirror: customMirror ?? this.customMirror,
      source: source != null ? normalizeSource(source) : this.source,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'checkPreview': checkPreview,
    'useMirror': useMirror,
    'customMirror': customMirror.trim(),
    'source': source,
  };

  factory UpdatePrefs.fromJson(dynamic raw) {
    if (raw is! Map) return const UpdatePrefs();
    return UpdatePrefs(
      checkPreview: raw['checkPreview'] == true || raw['checkPreview'] == 1,
      useMirror: raw['useMirror'] == null
          ? true
          : (raw['useMirror'] == true || raw['useMirror'] == 1),
      customMirror: (raw['customMirror'] ?? '').toString().trim(),
      source: normalizeSource(raw['source']),
    );
  }
}

/// Complete database model 100% compatible with yitie's `data.json` v1.
class HomeworkDb {
  const HomeworkDb({
    this.version = AppConstants.dbVersion,
    this.days = const <String, Map<String, List<HomeworkItem>>>{},
    this.profiles = const {},
    this.archived = const {},
    this.styles = const {},
    this.localCardStylesBackup,
    this.prefs = const UserPrefs(),
    this.recentPages = const <String, List<String>>{},
    this.aiPick = const <String, Map<String, AiPickEntry>>{},
    this.aiOrder = const <String, AiOrderCache>{},
    this.aiHidden,
    this.books = const <String, List<BookEntry>>{},
    this.words = const <String, List<String>>{},
    this.cardBg = const <String, CardBgConfig>{},
    this.sync = const SyncConfig(),
    this.ai = const AiConfig(),
    this.update = const UpdatePrefs(),
    this.checkin = const CheckinData(),
    this.control = const CentralControlConfig(),
  });

  final int version;
  final Map<String, Map<String, List<HomeworkItem>>> days;
  final UserPrefs prefs;
  final Map<String, SubjectProfile> profiles;
  final Set<String> archived;
  final Map<String, CardStyle> styles;

  // Subject-specific school designs are overlays. Removing a policy reveals local art.
  bool hasManagedCard(String id) =>
      control.isActive &&
      (control.effectivePolicy.subjectCards.containsKey(id) ||
          control.effectivePolicy.cardStylePreset.isNotEmpty);

  CardStyle? displayStyle(String id) =>
      (control.isActive ? control.effectivePolicy.subjectCards[id] : null) ??
      styles[id];

  CardBgConfig? displayBackground(String id) {
    if (!control.isActive ||
        !control.effectivePolicy.subjectCards.containsKey(id)) {
      return cardBg[id];
    }
    return CardBgConfig.fromJson({
      'on': 1,
      'theme': control.effectivePolicy.subjectBackgrounds[id],
    });
  }

  Map<String, dynamic> previewAppearance() => {
    'cardStyles': {
      for (final entry in styles.entries)
        entry.key: entry.value.toJson()..remove('imageFile'),
    },
    'cardBg': {
      for (final entry in cardBg.entries) entry.key: entry.value.toJson(),
    },
    'prefs': {
      'theme': prefs.theme,
      'scale': prefs.scale,
      'showCardStickers': prefs.showCardStickers,
      'stickerSmartAvoidance': prefs.stickerSmartAvoidance,
      'highlightUrgentDue': prefs.highlightUrgentDue,
      'showAnnouncementBar': prefs.showAnnouncementBar,
      'reduceMotion': prefs.reduceMotion,
    },
  };
  // A2 / M13: Classroom's original styles backed up before a school/holiday preset applies,
  // and restored automatically when Central Control clears `cardStylePreset`.
  final Map<String, CardStyle>? localCardStylesBackup;

  SubjectConfig? subject(String id) => profiles[id]?.config ?? subjectById(id);
  List<SubjectConfig> get allSubjects => [
    for (final s in kSubjects) subject(s.id)!,
    for (final p in profiles.values)
      if (!kSubjectMap.containsKey(p.id)) p.config,
  ];
  List<SubjectConfig> get subjects =>
      allSubjects.where((s) => !archived.contains(s.id)).toList();

  // Merge missing definitions before sanitizing days. Existing local choices win.
  HomeworkDb mergeSettings(HomeworkDb other) => copyWith(
    profiles: {...other.profiles, ...profiles},
    archived: profiles.isEmpty && archived.isEmpty && days.isEmpty
        ? other.archived
        : archived,
    books: {...other.books, ...books},
    words: {...other.words, ...words},
    styles: {...other.styles, ...styles},
    cardBg: {...other.cardBg, ...cardBg},
    recentPages: {...other.recentPages, ...recentPages},
    checkin: checkin.mergeImported(other.checkin),
  );
  final Map<String, List<String>> recentPages;
  final Map<String, Map<String, AiPickEntry>> aiPick;
  final Map<String, AiOrderCache> aiOrder;
  final AiHiddenMarker? aiHidden;
  final Map<String, List<BookEntry>> books;
  final Map<String, List<String>> words;
  final Map<String, CardBgConfig> cardBg;
  final SyncConfig sync;
  final AiConfig ai;
  final UpdatePrefs update;
  final CheckinData checkin;
  final CentralControlConfig control;

  /// Effective AI readiness taking Central Control automatic takeover into account.
  bool isAiReady(String type) {
    if (control.isActive) {
      if (!control.aiStatus.enabled) return false;
      return type == 'asr'
          ? control.aiStatus.asrReady
          : control.aiStatus.llmReady;
    }
    return ai.isReady(type);
  }

  /// Whether cloud homework synchronization is actively enabled (either via Central Control takeover or manual sync).
  bool get isEffectiveSyncActive =>
      control.isManagedDevice || (sync.enabled && sync.isConfigured);

  factory HomeworkDb.blank() => const HomeworkDb();

  List<BookEntry> booksOf(String subjectId) {
    final custom = books[subjectId];
    if (custom != null) return custom;
    return subject(subjectId)?.defaultBooks ?? const <BookEntry>[];
  }

  List<String> wordsOf(String subjectId) {
    final custom = words[subjectId];
    if (custom != null) return custom;
    return subject(subjectId)?.defaultWords ?? const <String>['订正', '临时练习'];
  }

  /// Count only assignments still on the board, including legacy registrations
  /// inferred from missing seats. Count each pupil once across assignments.
  ({
    int active,
    int expected,
    int leave,
    int registered,
    int missingStudents,
    int missingSubmissions,
  })
  checkinSummary(String dateKey) {
    final active = checkin.seatConfig.activeSeats.length;
    final leave = checkin.effectiveLeaveSeats(dateKey).length;
    final items = <String>{
      for (final subject in allSubjects)
        for (final item
            in dayMap(dateKey)[subject.id] ?? const <HomeworkItem>[])
          if (checkin.isItemRegistered(dateKey, item.id)) item.id,
    };
    final missing = <int>{};
    var submissions = 0;
    for (final id in items) {
      final seats = checkin.effectiveMissingSeats(dateKey, id);
      missing.addAll(seats);
      submissions += seats.length;
    }
    return (
      active: active,
      expected: active - leave,
      leave: leave,
      registered: items.length,
      missingStudents: missing.length,
      missingSubmissions: submissions,
    );
  }

  Map<String, List<HomeworkItem>> dayMap(String dateKey) =>
      days[dateKey] ?? const <String, List<HomeworkItem>>{};

  List<HomeworkItem> itemsFor(String dateKey, String subjectId) =>
      dayMap(dateKey)[subjectId] ?? const <HomeworkItem>[];

  int totalCountForDate(String dateKey) {
    var total = 0;
    for (final list in dayMap(dateKey).values) {
      total += list.length;
    }
    return total;
  }

  String signatureForDate(String dateKey) {
    final map = dayMap(dateKey);
    final keys = map.keys.toList()..sort();
    final parts = <String>[];
    for (final sid in keys) {
      final list = map[sid] ?? const <HomeworkItem>[];
      for (final item in list) {
        parts.add('$sid:${item.book}:${item.detail}:${item.due}');
      }
    }
    return parts.join('|');
  }

  HomeworkDb copyWith({
    int? version,
    Map<String, Map<String, List<HomeworkItem>>>? days,
    Map<String, SubjectProfile>? profiles,
    Set<String>? archived,
    Map<String, CardStyle>? styles,
    Map<String, CardStyle>? localCardStylesBackup,
    bool clearLocalCardStylesBackup = false,
    UserPrefs? prefs,
    Map<String, List<String>>? recentPages,
    Map<String, Map<String, AiPickEntry>>? aiPick,
    Map<String, AiOrderCache>? aiOrder,
    AiHiddenMarker? aiHidden,
    bool clearAiHidden = false,
    Map<String, List<BookEntry>>? books,
    Map<String, List<String>>? words,
    Map<String, CardBgConfig>? cardBg,
    SyncConfig? sync,
    AiConfig? ai,
    UpdatePrefs? update,
    CheckinData? checkin,
    CentralControlConfig? control,
  }) {
    return HomeworkDb(
      version: version ?? this.version,
      days: days ?? this.days,
      profiles: profiles ?? this.profiles,
      archived: archived ?? this.archived,
      styles: styles ?? this.styles,
      localCardStylesBackup: clearLocalCardStylesBackup
          ? null
          : (localCardStylesBackup ?? this.localCardStylesBackup),
      prefs: prefs ?? this.prefs,
      recentPages: recentPages ?? this.recentPages,
      aiPick: aiPick ?? this.aiPick,
      aiOrder: aiOrder ?? this.aiOrder,
      aiHidden: clearAiHidden ? null : (aiHidden ?? this.aiHidden),
      books: books ?? this.books,
      words: words ?? this.words,
      cardBg: cardBg ?? this.cardBg,
      sync: sync ?? this.sync,
      ai: ai ?? this.ai,
      update: update ?? this.update,
      checkin: checkin ?? this.checkin,
      control: control ?? this.control,
    );
  }

  /// Strips secrets (`sync`, `ai` & `control`) for JSON export and cloud sync.
  Map<String, dynamic> toSafeExportJson({
    bool includeSyncMeta = false,
    bool withImages = true,
  }) {
    final json = toJson(withImages: withImages)
      ..remove('sync')
      ..remove('ai')
      ..remove('control')
      ..remove('localCardStylesBackup');

    if (includeSyncMeta) {
      json['_exportedAt'] = DateTime.now().toUtc().toIso8601String();
      json['_version'] = '2.0';
    }
    return json;
  }

  Map<String, dynamic> toJson({
    bool withImages = true,
    bool externalizeImages = false,
  }) {
    final daysJson = <String, dynamic>{};
    for (final entry in days.entries) {
      final subJson = <String, dynamic>{};
      for (final subEntry in entry.value.entries) {
        if (subEntry.value.isNotEmpty) {
          subJson[subEntry.key] = subEntry.value
              .map((item) => item.toJson())
              .toList();
        }
      }
      if (subJson.isNotEmpty) {
        daysJson[entry.key] = subJson;
      }
    }

    final booksJson = <String, dynamic>{};
    for (final e in books.entries) {
      booksJson[e.key] = e.value.map((b) => b.toJson()).toList();
    }

    final wordsJson = <String, dynamic>{};
    for (final e in words.entries) {
      wordsJson[e.key] = e.value
          .map((w) => <String, String>{'name': w})
          .toList();
    }

    final cardBgJson = <String, dynamic>{};
    for (final e in cardBg.entries) {
      if (e.value.enabled) {
        cardBgJson[e.key] = e.value.toJson();
      }
    }

    final aiPickJson = <String, dynamic>{};
    for (final e in aiPick.entries) {
      aiPickJson[e.key] = <String, dynamic>{
        for (final sub in e.value.entries) sub.key: sub.value.toJson(),
      };
    }

    final aiOrderJson = <String, dynamic>{};
    for (final e in aiOrder.entries) {
      aiOrderJson[e.key] = e.value.toJson();
    }

    return <String, dynamic>{
      'version': version,
      'days': daysJson,
      if (profiles.isNotEmpty)
        'subjects': profiles.values.map((e) => e.toJson()).toList(),
      if (archived.isNotEmpty) 'archivedSubjects': archived.toList(),
      if (styles.isNotEmpty)
        'cardStyles': styles.map(
          (key, value) => MapEntry(
            key,
            value.toJson(
              withImage: withImages,
              externalizeImages: externalizeImages,
            ),
          ),
        ),
      if (localCardStylesBackup != null)
        'localCardStylesBackup': localCardStylesBackup!.map(
          (key, value) => MapEntry(
            key,
            value.toJson(
              withImage: withImages,
              externalizeImages: externalizeImages,
            ),
          ),
        ),
      'prefs': prefs.toJson(),
      'recentPages': recentPages,
      'aiPick': aiPickJson,
      'aiOrder': aiOrderJson,
      'aiHidden': aiHidden?.toJson(),
      'books': booksJson,
      'words': wordsJson,
      'cardBg': cardBgJson,
      'sync': sync.toJson(),
      'ai': ai.toJson(),
      'update': update.toJson(),
      if (!checkin.isDefaultEmpty) 'checkin': checkin.toJson(),
      if (control.enrolled || control.explicitlyUnenrolled)
        'control': control.toJson(),
    };
  }

  /// M16: Ordered schema migration pipeline so older v1 files upgrade cleanly
  /// and newer unknown fields are tolerated without crashing.
  static Map<dynamic, dynamic> _migrateRawJson(Map<dynamic, dynamic> raw) {
    final rawVer = raw['version'] is num ? (raw['version'] as num).toInt() : 1;
    if (rawVer >= AppConstants.dbVersion) return raw;
    final migrated = Map<dynamic, dynamic>.from(raw);
    if (rawVer < 2) {
      // v1 -> v2: normalize legacy `winter` theme & ensure version marker = 2
      final prefs = migrated['prefs'];
      if (prefs is Map && prefs['theme'] == 'winter') {
        migrated['prefs'] = <dynamic, dynamic>{...prefs, 'theme': 'light'};
      }
      migrated['version'] = 2;
    }
    return migrated;
  }

  /// Sanitizes and parses arbitrary `data.json`, enforcing all yitie invariants.
  factory HomeworkDb.fromJson(dynamic input) {
    if (input is! Map) return HomeworkDb.blank();
    final raw = _migrateRawJson(input);

    final profiles = <String, SubjectProfile>{};
    if (raw['subjects'] is List) {
      for (final p
          in (raw['subjects'] as List<dynamic>)
              .map(SubjectProfile.parse)
              .whereType<SubjectProfile>()) {
        profiles[p.id] = p;
      }
    }
    final known = {...kSubjectMap.keys, ...profiles.keys};
    final archived = raw['archivedSubjects'] is List
        ? (raw['archivedSubjects'] as List<dynamic>)
              .whereType<String>()
              .where(known.contains)
              .toSet()
        : <String>{};
    if (archived.length == known.length) archived.remove(known.first);
    final styles = <String, CardStyle>{};
    final rawStyles = raw['cardStyles'];
    if (rawStyles is Map) {
      for (final e in rawStyles.entries) {
        final key = e.key.toString();
        if (known.contains(key) && e.value is Map) {
          styles[key] = CardStyle.fromJson(e.value);
        }
      }
    }
    Map<String, CardStyle>? localCardStylesBackup;
    final rawBackup = raw['localCardStylesBackup'];
    if (rawBackup is Map) {
      localCardStylesBackup = <String, CardStyle>{};
      for (final e in rawBackup.entries) {
        final key = e.key.toString();
        if (known.contains(key) && e.value is Map) {
          localCardStylesBackup[key] = CardStyle.fromJson(e.value);
        }
      }
    }

    // 1. Days
    final days = <String, Map<String, List<HomeworkItem>>>{};
    final rawDays = raw['days'];
    if (rawDays is Map) {
      for (final dEntry in rawDays.entries) {
        final dateKey = dEntry.key.toString();
        if (!ZuoyetieDateUtils.isValidDateKey(dateKey)) continue;
        final rawSub = dEntry.value;
        if (rawSub is! Map) continue;
        final subMap = <String, List<HomeworkItem>>{};
        for (final sEntry in rawSub.entries) {
          final sid = sEntry.key.toString();
          if (!known.contains(sid)) continue;
          final rawList = sEntry.value;
          if (rawList is! List) continue;
          final seenIds = <String>{};
          final list = <HomeworkItem>[];
          for (final rawItem in rawList) {
            final item = HomeworkItem.fromJson(rawItem);
            if (item == null) continue;
            final uniqueId = seenIds.contains(item.id)
                ? IdGenerator.next()
                : item.id;
            seenIds.add(uniqueId);
            list.add(uniqueId == item.id ? item : item.copyWith(id: uniqueId));
          }
          if (list.isNotEmpty) {
            subMap[sid] = list;
          }
        }
        if (subMap.isNotEmpty) {
          days[dateKey] = subMap;
        }
      }
    }

    // 2. Recent pages (cap 8 per key)
    final recentPages = <String, List<String>>{};
    final rawRecent = raw['recentPages'];
    if (rawRecent is Map) {
      for (final e in rawRecent.entries) {
        if (e.value is! List) continue;
        final cleaned = (e.value as List<dynamic>)
            .map((x) => x.toString().trim())
            .where((x) => x.isNotEmpty)
            .take(AppConstants.maxRecentPages)
            .toList();
        if (cleaned.isNotEmpty) {
          recentPages[e.key.toString()] = cleaned;
        }
      }
    }

    // 3. AI Pick (keep latest 3 date keys)
    final aiPick = <String, Map<String, AiPickEntry>>{};
    final rawPick = raw['aiPick'];
    if (rawPick is Map) {
      final validDates =
          rawPick.keys
              .map((k) => k.toString())
              .where(ZuoyetieDateUtils.isValidDateKey)
              .toList()
            ..sort((a, b) => b.compareTo(a));
      for (final dk in validDates.take(3)) {
        final subRaw = rawPick[dk];
        if (subRaw is! Map) continue;
        final subMap = <String, AiPickEntry>{};
        for (final se in subRaw.entries) {
          final sid = se.key.toString();
          if (!known.contains(sid)) continue;
          final parsed = AiPickEntry.fromJson(se.value);
          if (parsed != null) subMap[sid] = parsed;
        }
        if (subMap.isNotEmpty) aiPick[dk] = subMap;
      }
    }

    // 4. AI Order (keep latest 5 date keys)
    final aiOrder = <String, AiOrderCache>{};
    final rawOrder = raw['aiOrder'];
    if (rawOrder is Map) {
      final validDates =
          rawOrder.keys
              .map((k) => k.toString())
              .where(ZuoyetieDateUtils.isValidDateKey)
              .toList()
            ..sort((a, b) => b.compareTo(a));
      for (final dk in validDates.take(5)) {
        final parsed = AiOrderCache.fromJson(rawOrder[dk]);
        if (parsed != null) aiOrder[dk] = parsed;
      }
    }

    // 5. Books
    final books = <String, List<BookEntry>>{};
    final rawBooks = raw['books'];
    if (rawBooks is Map) {
      for (final e in rawBooks.entries) {
        final sid = e.key.toString();
        if (!known.contains(sid) || e.value is! List) continue;
        final parsed = (e.value as List<dynamic>)
            .map(BookEntry.fromJson)
            .whereType<BookEntry>()
            .toList();
        if (parsed.isNotEmpty || (e.value as List<dynamic>).isEmpty) {
          books[sid] = parsed;
        }
      }
    }

    // 6. Words
    final words = <String, List<String>>{};
    final rawWords = raw['words'];
    if (rawWords is Map) {
      for (final e in rawWords.entries) {
        final sid = e.key.toString();
        if (!known.contains(sid) || e.value is! List) continue;
        final parsed = <String>[];
        for (final item in (e.value as List<dynamic>)) {
          final name = item is Map
              ? (item['name'] ?? '').toString().trim()
              : item.toString().trim();
          if (name.isNotEmpty && !parsed.contains(name)) {
            parsed.add(name);
          }
        }
        if (parsed.isNotEmpty || (e.value as List<dynamic>).isEmpty) {
          words[sid] = parsed;
        }
      }
    }

    // 7. Card bubble backgrounds (auto-migrating legacy Beta art)
    final cardBg = <String, CardBgConfig>{};
    final rawBg = raw['cardBg'];
    if (rawBg is Map) {
      for (final e in rawBg.entries) {
        final sid = e.key.toString();
        if (!known.contains(sid)) continue;
        final cfg = CardBgConfig.fromJson(e.value);
        if (cfg != null) cardBg[sid] = cfg;
      }
    }

    return HomeworkDb(
      version: AppConstants.dbVersion,
      days: days,
      profiles: profiles,
      archived: archived,
      styles: styles,
      localCardStylesBackup: localCardStylesBackup,
      prefs: UserPrefs.fromJson(raw['prefs']),
      recentPages: recentPages,
      aiPick: aiPick,
      aiOrder: aiOrder,
      aiHidden: AiHiddenMarker.fromJson(raw['aiHidden']),
      books: books,
      words: words,
      cardBg: cardBg,
      sync: SyncConfig.fromJson(raw['sync']),
      ai: AiConfig.fromJson(raw['ai']),
      update: UpdatePrefs.fromJson(raw['update']),
      checkin: CheckinData.fromJson(raw['checkin']),
      control: CentralControlConfig.fromJson(raw['control']),
    );
  }
}
