import '../../core/constants/app_constants.dart';
import '../../core/constants/bubble_themes.dart';
import '../../core/constants/subjects.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/id_generator.dart';
import 'homework_item.dart';
import 'subject_profile.dart';
import 'card_style.dart';

class UserPrefs {
  const UserPrefs({
    this.theme = 'light',this.hideVoiceTip=false,
    this.scale = AppConstants.defaultScale,
  });

  final bool hideVoiceTip;
  final String theme; // 'light' | 'dark'
  final double scale; // [0.8, 1.8]

  UserPrefs copyWith({String? theme, double? scale,bool? hideVoiceTip}) {
    return UserPrefs(
      theme: theme ?? this.theme,hideVoiceTip:hideVoiceTip??this.hideVoiceTip,
      scale: (scale ?? this.scale).clamp(
        AppConstants.minScale,
        AppConstants.maxScale,
      ),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'theme': theme, 'hideVoiceTip':hideVoiceTip,
    'scale': double.parse(scale.toStringAsFixed(2)),
  };

  factory UserPrefs.fromJson(dynamic raw) {
    if (raw is! Map) return const UserPrefs();
    final t = raw['theme']?.toString();
    // Legacy 'winter' gracefully maps to 'light'; only 'light' and 'dark' are supported.
    final validTheme = t == 'dark' ? 'dark' : 'light';
    final rawScale = raw['scale'];
    final scaleVal = rawScale is num
        ? rawScale.toDouble()
        : (double.tryParse(rawScale?.toString() ?? '') ??
              AppConstants.defaultScale);
    return UserPrefs(
      theme: validTheme,hideVoiceTip:raw['hideVoiceTip']==true,
      scale: scaleVal.clamp(AppConstants.minScale, AppConstants.maxScale),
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
  const SyncConfig({this.on=0,this.serverUrl='',this.authCode='',this.baseline=const {},this.lastMsg=''});
  final int on;
  final String serverUrl,authCode,lastMsg;
  final Map<String,dynamic> baseline;
  bool get enabled => on==1;
  bool get isConfigured {
    final uri=Uri.tryParse(serverUrl);
    return uri!=null && uri.scheme=='https' && uri.host.isNotEmpty &&
      uri.userInfo.isEmpty && !uri.hasQuery && !uri.hasFragment && authCode.trim().isNotEmpty;
  }
  SyncConfig copyWith({int? on,Map<String,dynamic>? baseline,String? lastMsg}) =>
    SyncConfig(on:on??this.on,serverUrl:serverUrl,authCode:authCode,
      baseline:baseline??this.baseline,lastMsg:lastMsg??this.lastMsg);
  Map<String,dynamic> toJson()=>{'on':on,'serverUrl':serverUrl,'authCode':authCode,'baseline':baseline,'lastMsg':lastMsg};
  factory SyncConfig.fromJson(dynamic raw){
    if(raw is! Map || raw['serverUrl'] is! String)return const SyncConfig();
    return SyncConfig(on: raw['on']==1?1:0,serverUrl:raw['serverUrl'].toString().trim().replaceAll(RegExp(r'/+ {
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

  String get normalizedBaseUrl =>
      baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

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
        (raw['baseUrl'] ??
                raw['base_url'] ??
                raw['base'] ??
                raw['url'] ??
                '')
            .toString()
            .trim()
            .replaceAll(RegExp(r'/+$'), '');
    final apiKey =
        (raw['apiKey'] ?? raw['api_key'] ?? raw['key'] ?? raw['token'] ?? '')
            .toString()
            .trim();
    final model =
        (raw['model'] ?? raw['modelId'] ?? raw['model_id'] ?? '')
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

  String get effectiveCloudCredential => cloudToken.trim().isNotEmpty
      ? cloudToken.trim()
      : cloudAuthCode.trim();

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
    final legacyBase = (raw['base'] ?? '')
        .toString()
        .trim()
        .replaceAll(RegExp(r'/+$'), '');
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
  });

  final bool checkPreview;
  final bool useMirror;
  final String customMirror;

  UpdatePrefs copyWith({
    bool? checkPreview,
    bool? useMirror,
    String? customMirror,
  }) {
    return UpdatePrefs(
      checkPreview: checkPreview ?? this.checkPreview,
      useMirror: useMirror ?? this.useMirror,
      customMirror: customMirror ?? this.customMirror,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'checkPreview': checkPreview,
    'useMirror': useMirror,
    'customMirror': customMirror.trim(),
  };

  factory UpdatePrefs.fromJson(dynamic raw) {
    if (raw is! Map) return const UpdatePrefs();
    return UpdatePrefs(
      checkPreview: raw['checkPreview'] == true || raw['checkPreview'] == 1,
      useMirror: raw['useMirror'] == null
          ? true
          : (raw['useMirror'] == true || raw['useMirror'] == 1),
      customMirror: (raw['customMirror'] ?? '').toString().trim(),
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
  });

  final int version;
  final Map<String, Map<String, List<HomeworkItem>>> days;
  final UserPrefs prefs;
  final Map<String, SubjectProfile> profiles;
  final Set<String> archived;
  final Map<String, CardStyle> styles;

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
  }) {
    return HomeworkDb(
      version: version ?? this.version,
      days: days ?? this.days,
      profiles: profiles ?? this.profiles,
      archived: archived ?? this.archived,
      styles: styles ?? this.styles,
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
    );
  }

  /// Strips secrets (`sync` & `ai`) for JSON export and cloud sync.
  Map<String, dynamic> toSafeExportJson({
    bool includeSyncMeta = false,
    bool withImages = true,
  }) {
    final json = toJson(withImages: withImages)
      ..remove('sync')
      ..remove('ai');

    if (includeSyncMeta) {
      json['_exportedAt'] = DateTime.now().toUtc().toIso8601String();
      json['_version'] = '1.0';
    }
    return json;
  }

  Map<String, dynamic> toJson({bool withImages = true}) {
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
          (key, value) => MapEntry(key, value.toJson(withImage: withImages)),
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
    };
  }

  /// Sanitizes and parses arbitrary `data.json`, enforcing all yitie invariants.
  factory HomeworkDb.fromJson(dynamic raw) {
    if (raw is! Map) return HomeworkDb.blank();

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
    );
  }
}
),''),
      authCode:(raw['authCode']??'').toString().trim(),
      baseline:raw['baseline'] is Map<String,dynamic>?raw['baseline'] as Map<String,dynamic>:const {},
      lastMsg:(raw['lastMsg']??'').toString());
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

  String get normalizedBaseUrl =>
      baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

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
        (raw['baseUrl'] ??
                raw['base_url'] ??
                raw['base'] ??
                raw['url'] ??
                '')
            .toString()
            .trim()
            .replaceAll(RegExp(r'/+$'), '');
    final apiKey =
        (raw['apiKey'] ?? raw['api_key'] ?? raw['key'] ?? raw['token'] ?? '')
            .toString()
            .trim();
    final model =
        (raw['model'] ?? raw['modelId'] ?? raw['model_id'] ?? '')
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

  String get effectiveCloudCredential => cloudToken.trim().isNotEmpty
      ? cloudToken.trim()
      : cloudAuthCode.trim();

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
    final legacyBase = (raw['base'] ?? '')
        .toString()
        .trim()
        .replaceAll(RegExp(r'/+$'), '');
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
  });

  final bool checkPreview;
  final bool useMirror;
  final String customMirror;

  UpdatePrefs copyWith({
    bool? checkPreview,
    bool? useMirror,
    String? customMirror,
  }) {
    return UpdatePrefs(
      checkPreview: checkPreview ?? this.checkPreview,
      useMirror: useMirror ?? this.useMirror,
      customMirror: customMirror ?? this.customMirror,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'checkPreview': checkPreview,
    'useMirror': useMirror,
    'customMirror': customMirror.trim(),
  };

  factory UpdatePrefs.fromJson(dynamic raw) {
    if (raw is! Map) return const UpdatePrefs();
    return UpdatePrefs(
      checkPreview: raw['checkPreview'] == true || raw['checkPreview'] == 1,
      useMirror: raw['useMirror'] == null
          ? true
          : (raw['useMirror'] == true || raw['useMirror'] == 1),
      customMirror: (raw['customMirror'] ?? '').toString().trim(),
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
  });

  final int version;
  final Map<String, Map<String, List<HomeworkItem>>> days;
  final UserPrefs prefs;
  final Map<String, SubjectProfile> profiles;
  final Set<String> archived;
  final Map<String, CardStyle> styles;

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
  }) {
    return HomeworkDb(
      version: version ?? this.version,
      days: days ?? this.days,
      profiles: profiles ?? this.profiles,
      archived: archived ?? this.archived,
      styles: styles ?? this.styles,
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
    );
  }

  /// Strips secrets (`sync` & `ai`) for JSON export and cloud sync.
  Map<String, dynamic> toSafeExportJson({
    bool includeSyncMeta = false,
    bool withImages = true,
  }) {
    final json = toJson(withImages: withImages)
      ..remove('sync')
      ..remove('ai');

    if (includeSyncMeta) {
      json['_exportedAt'] = DateTime.now().toUtc().toIso8601String();
      json['_version'] = '1.0';
    }
    return json;
  }

  Map<String, dynamic> toJson({bool withImages = true}) {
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
          (key, value) => MapEntry(key, value.toJson(withImage: withImages)),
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
    };
  }

  /// Sanitizes and parses arbitrary `data.json`, enforcing all yitie invariants.
  factory HomeworkDb.fromJson(dynamic raw) {
    if (raw is! Map) return HomeworkDb.blank();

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
    );
  }
}
