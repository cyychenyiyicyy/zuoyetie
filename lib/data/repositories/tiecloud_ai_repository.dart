import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/constants/app_constants.dart';
import '../../core/constants/subjects.dart';
import '../../domain/entities/ai_lab_models.dart';
import '../../domain/entities/central_control_models.dart';
import '../../domain/entities/homework_db.dart';
import '../../domain/repositories/ai_service_repository.dart';

class _AiRoute {
  const _AiRoute({
    required this.label,
    required this.base,
    required this.key,
    required this.model,
    required this.isCloud,
    this.endpointPath = '',
  });

  final String label;
  final String base;
  final String key;
  final String model;
  final bool isCloud;
  final String endpointPath;
}

/// Multi-provider OpenAI-compatible (LLM + ASR with automatic ordered fallback)
/// and Self-Hosted Cloud AI repository, including strict anti-hallucination
/// validation for AI Lab extraction.
class TieCloudAiRepository implements AiServiceRepository {
  final List<SubjectConfig> Function()? subjects;
  final CentralControlConfig Function()? centralControlProvider;
  List<SubjectConfig> get _subjects => subjects?.call() ?? kSubjects;
  TieCloudAiRepository({
    http.Client? client,
    this.subjects,
    this.centralControlProvider,
  }) : _client = client ?? http.Client();

  final http.Client _client;
  String _cloudAsrModel = AppConstants.aiDefaultAsrModel;
  String _cloudLlmModel = AppConstants.aiDefaultModel;

  static final RegExp _logisticsClauseRe = RegExp(
    r'(收一下|交一下|发一下|领一下|拿一下|去办公室|课代表来|课代表把|帮我拿|把卷子发|把作业收|收齐|抱过来)',
  );

  static final RegExp _assignmentClauseRe = RegExp(
    r'(作业|写|做|背|默|抄|预习|复习|订正|改错|完成|P\d+|第.{0,4}[页题课节章]|周练|导学案|练习册|校本|学案|作文)',
    caseSensitive: false,
  );

  static final RegExp _noiseTranscriptRe = RegExp(
    r'^(谢谢观看|感谢观看|感谢收看|请订阅|点赞订阅|字幕由.+提供|thankyouforwatching|subtitlesby.+|[嗯啊呃哦哈]+)$',
    caseSensitive: false,
  );

  static String normalizeServerUrl(String raw) =>
      raw.trim().replaceAll(RegExp(r'/+$'), '');

  /// Resolves an OpenAI-compatible chat completions URL cleanly regardless of
  /// whether the user entered `https://api.example.com`, `.../v1`, or the full
  /// `.../v1/chat/completions`.
  static Uri resolveChatCompletionUri(String baseUrl) {
    final clean = normalizeServerUrl(baseUrl);
    if (clean.endsWith('/chat/completions')) {
      return Uri.parse(clean);
    }
    if (RegExp(r'/v\d+(?:beta)?$').hasMatch(clean)) {
      return Uri.parse('$clean/chat/completions');
    }
    return Uri.parse('$clean/v1/chat/completions');
  }

  /// Resolves an ASR transcription endpoint URL, supporting OpenAI Whisper
  /// (`/v1/audio/transcriptions`), MiniMax / self-hosted (`/v1/speech_to_text`),
  /// or an explicit [endpointPath].
  static Uri resolveAsrUri(
    String baseUrl, {
    String endpointPath = '',
    bool isCloud = false,
  }) {
    final clean = normalizeServerUrl(baseUrl);
    final customPath = endpointPath.trim();
    if (customPath.isNotEmpty) {
      if (customPath.startsWith('http://') ||
          customPath.startsWith('https://')) {
        return Uri.parse(customPath);
      }
      final normalizedPath = customPath.startsWith('/')
          ? customPath
          : '/$customPath';
      if (RegExp(r'/v\d+(?:beta)?$').hasMatch(clean) &&
          normalizedPath.startsWith('/v1/')) {
        return Uri.parse('$clean${normalizedPath.substring(3)}');
      }
      return Uri.parse('$clean$normalizedPath');
    }
    if (clean.endsWith('/audio/transcriptions') ||
        clean.endsWith('/speech_to_text')) {
      return Uri.parse(clean);
    }
    if (isCloud) {
      if (RegExp(r'/v\d+(?:beta)?$').hasMatch(clean)) {
        return Uri.parse('$clean/speech_to_text');
      }
      return Uri.parse('$clean/v1/speech_to_text');
    }
    if (RegExp(r'/v\d+(?:beta)?$').hasMatch(clean)) {
      return Uri.parse('$clean/audio/transcriptions');
    }
    return Uri.parse('$clean${AppConstants.aiDefaultAsrPath}');
  }

  List<_AiRoute> _resolveLocalRoutes(AiConfig config, String type) {
    if (config.isCloudMode) {
      final server = config.normalizedCloudServerUrl;
      final cred = config.effectiveCloudCredential;
      if (server.isEmpty || cred.isEmpty) return const <_AiRoute>[];
      return <_AiRoute>[
        _AiRoute(
          label: '自部署云端服务',
          base: server,
          key: cred,
          model: type == 'asr' ? _cloudAsrModel : _cloudLlmModel,
          isCloud: true,
        ),
      ];
    }
    final list = type == 'asr'
        ? config.activeAsrProviders
        : config.activeLlmProviders;
    return <_AiRoute>[
      for (var i = 0; i < list.length; i++)
        _AiRoute(
          label: '#${i + 1} ${list[i].name} (${list[i].model})',
          base: list[i].normalizedBaseUrl,
          key: list[i].apiKey.trim(),
          model: list[i].model.trim(),
          endpointPath: list[i].endpointPath.trim(),
          isCloud: false,
        ),
    ];
  }

  List<_AiRoute> _resolveRoutes(AiConfig config, String type) {
    final central = centralControlProvider?.call();
    if (central != null && central.isActive) {
      if (!central.effectivePolicy.allowAiLab ||
          (type == 'asr' && !central.effectivePolicy.allowVoiceAi)) {
        return const <_AiRoute>[];
      }
      final serverReady =
          central.aiStatus.enabled &&
          (type == 'asr'
              ? central.aiStatus.asrReady
              : central.aiStatus.llmReady);
      final localFallback = central.effectivePolicy.lockSettings
          ? const <_AiRoute>[]
          : _resolveLocalRoutes(config, type);
      if (serverReady) {
        final base = central.normalizedServerUrl;
        return <_AiRoute>[
          _AiRoute(
            label: '集控 AI 代理（${central.orgName.isNotEmpty ? central.orgName : '集控服务'}）',
            base: '$base/api/v1/device/ai',
            key: central.deviceToken.trim(),
            model: type == 'asr'
                ? (central.aiStatus.asrModel.isNotEmpty
                      ? central.aiStatus.asrModel
                      : _cloudAsrModel)
                : (central.aiStatus.llmModel.isNotEmpty
                      ? central.aiStatus.llmModel
                      : _cloudLlmModel),
            endpointPath: type == 'asr'
                ? '$base/api/v1/device/ai/speech_to_text'
                : '$base/api/v1/device/ai/chat/completions',
            isCloud: true,
          ),
          ...localFallback,
        ];
      }
      return localFallback;
    }
    return _resolveLocalRoutes(config, type);
  }

  @override
  Future<String> activateCloudServer({
    required String serverUrl,
    required String authCode,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    if (base.isEmpty ||
        !(base.startsWith('http://') || base.startsWith('https://'))) {
      throw Exception('请输入有效的服务器地址（以 http:// 或 https:// 开头）');
    }
    final code = authCode.trim();
    if (code.isEmpty) {
      throw Exception('请输入授权码');
    }
    final res = await _client
        .post(
          Uri.parse('$base/v1/activate'),
          headers: const <String, String>{
            'Content-Type': 'application/json',
            'Cache-Control': 'no-store',
          },
          body: jsonEncode(<String, String>{'code': code}),
        )
        .timeout(const Duration(seconds: 12));

    if (res.statusCode == 401) {
      throw Exception('授权码无效，请核对后重试');
    }
    if (res.statusCode == 429) {
      throw Exception('请求过于频繁，请稍后再试');
    }
    if (res.statusCode != 200) {
      throw Exception('云端激活失败（HTTP ${res.statusCode}）');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final token = (body['token'] ?? '').toString().trim();
    if (token.isEmpty) {
      throw Exception('服务器未返回有效授权令牌');
    }
    return token;
  }

  @override
  Future<bool> verifyCloudActivation({
    required String serverUrl,
    required String credential,
  }) async {
    final base = normalizeServerUrl(serverUrl);
    if (base.isEmpty || credential.trim().isEmpty) return false;
    final res = await _client
        .get(
          Uri.parse('$base/v1/activation'),
          headers: <String, String>{
            'Authorization': 'Bearer ${credential.trim()}',
            'Cache-Control': 'no-store',
          },
        )
        .timeout(const Duration(seconds: 12));
    return res.statusCode == 200;
  }

  @override
  Future<TieCloudHealth> fetchCloudHealth(String serverUrl) async {
    final base = normalizeServerUrl(serverUrl);
    if (base.isEmpty) {
      return TieCloudHealth(
        ok: false,
        asrModel: _cloudAsrModel,
        llmModel: _cloudLlmModel,
      );
    }
    final res = await _client
        .get(Uri.parse('$base/health'))
        .timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      return TieCloudHealth(
        ok: false,
        asrModel: _cloudAsrModel,
        llmModel: _cloudLlmModel,
      );
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final asr = (body['asrModel'] ?? _cloudAsrModel).toString();
    final llm = (body['llmModel'] ?? _cloudLlmModel).toString();
    _cloudAsrModel = asr;
    _cloudLlmModel = llm;
    return TieCloudHealth(
      ok: true,
      asrModel: asr,
      llmModel: llm,
      llmProvider: (body['llmProvider'] ?? '').toString(),
    );
  }

  @override
  Future<String> testLlmConnection(
    AiConfig config, {
    AiProviderEntry? singleProvider,
  }) async {
    final effectiveConfig = singleProvider == null
        ? config
        : AiConfig(
            mode: 'providers',
            llmProviders: <AiProviderEntry>[
              singleProvider.copyWith(enabled: true),
            ],
          );
    final result = await _chatCompletionWithTrace(
      config: effectiveConfig,
      systemPrompt: '你是连接测试助手，只回复“OK”。',
      userPrompt: 'ping',
      maxTokens: 32,
      jsonMode: false,
    );
    final reply = result.content.trim().isEmpty ? 'OK' : result.content.trim();
    if (result.fallbackCount > 0) {
      return '前 ${result.fallbackCount} 个接口不可用，已自动顺延至 ${result.routeLabel}：$reply';
    }
    return '${result.routeLabel}：$reply';
  }

  @override
  Future<String> transcribeWav(
    AiConfig config,
    Uint8List wavBytes, {
    String filename = 'recording.wav',
    Duration timeout = const Duration(seconds: 90),
  }) async {
    final routes = _resolveRoutes(config, 'asr');
    if (routes.isEmpty) {
      final central = centralControlProvider?.call();
      if (central != null &&
          central.isActive &&
          (!central.effectivePolicy.allowAiLab ||
              !central.effectivePolicy.allowVoiceAi)) {
        throw Exception('集控管理员已禁用 AI 语音识别功能');
      }
      throw Exception(
        config.isCloudMode
            ? '请先在「设置 → AI 助手」填写自部署服务器地址与授权码'
            : '请先在「设置 → AI 助手」添加至少一个可用的 ASR 语音识别接口',
      );
    }

    final errors = <String>[];
    for (final route in routes) {
      try {
        return await _transcribeSingleRoute(
          route,
          wavBytes,
          filename: filename,
          timeout: timeout,
        );
      } catch (e) {
        errors.add('${route.label}: ${_cleanErr(e)}');
      }
    }
    if (errors.length == 1) {
      throw Exception(errors.single);
    }
    throw Exception('所有 ASR 接口均不可用（已依次尝试 ${errors.length} 个）：${errors.join('；')}');
  }

  Future<String> _transcribeSingleRoute(
    _AiRoute route,
    Uint8List wavBytes, {
    required String filename,
    required Duration timeout,
  }) async {
    if (route.isCloud && wavBytes.length > AppConstants.tieCloudMaxAudioBytes) {
      throw Exception('音频超过云端单次 8 MiB 上限');
    }

    final uri = resolveAsrUri(
      route.base,
      endpointPath: route.endpointPath,
      isCloud: route.isCloud,
    );
    final req = http.MultipartRequest('POST', uri);
    req.headers['Authorization'] = 'Bearer ${route.key}';
    if (route.model.isNotEmpty) {
      req.fields['model'] = route.model;
    }
    req.files.add(
      http.MultipartFile.fromBytes('file', wavBytes, filename: filename),
    );

    final streamed = await _client.send(req).timeout(timeout);
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode != 200) {
      throw Exception('HTTP ${res.statusCode}');
    }
    final decoded = jsonDecode(res.body);
    if (decoded is String) return decoded.trim();
    if (decoded is! Map<String, dynamic>) {
      throw Exception('ASR 返回格式异常');
    }
    final baseResp = decoded['base_resp'];
    if (baseResp is Map &&
        baseResp['status_code'] != null &&
        baseResp['status_code'] != 0) {
      throw Exception(
        'ASR 错误：${baseResp['status_msg'] ?? baseResp['status_code']}',
      );
    }
    final data = decoded['data'];
    final text = data is Map && data['text'] != null
        ? data['text'].toString()
        : (decoded['text'] ?? '').toString();
    return text.trim();
  }

  Future<String> _chatCompletion({
    required AiConfig config,
    required String systemPrompt,
    required String userPrompt,
    int maxTokens = 4096,
    bool jsonMode = true,
  }) async {
    final res = await _chatCompletionWithTrace(
      config: config,
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      maxTokens: maxTokens,
      jsonMode: jsonMode,
    );
    return res.content;
  }

  Future<({String content, String routeLabel, int fallbackCount})>
  _chatCompletionWithTrace({
    required AiConfig config,
    required String systemPrompt,
    required String userPrompt,
    int maxTokens = 4096,
    bool jsonMode = true,
  }) async {
    final routes = _resolveRoutes(config, 'llm');
    if (routes.isEmpty) {
      final central = centralControlProvider?.call();
      if (central != null &&
          central.isActive &&
          !central.effectivePolicy.allowAiLab) {
        throw Exception('集控管理员已禁用 AI 作业解析功能');
      }
      throw Exception(
        config.isCloudMode
            ? '请先在「设置 → AI 助手」填写自部署服务器地址与授权码'
            : '请先在「设置 → AI 助手」添加至少一个可用的 OpenAI 兼容模型接口',
      );
    }

    final errors = <String>[];
    for (var i = 0; i < routes.length; i++) {
      final route = routes[i];
      try {
        final content = await _chatCompletionSingleRoute(
          route: route,
          systemPrompt: systemPrompt,
          userPrompt: userPrompt,
          maxTokens: maxTokens,
          jsonMode: jsonMode,
        );
        return (content: content, routeLabel: route.label, fallbackCount: i);
      } catch (e) {
        errors.add('${route.label}: ${_cleanErr(e)}');
      }
    }
    if (errors.length == 1) {
      throw Exception(errors.single);
    }
    throw Exception('所有模型接口均不可用（已依次尝试 ${errors.length} 个）：${errors.join('；')}');
  }

  Future<String> _chatCompletionSingleRoute({
    required _AiRoute route,
    required String systemPrompt,
    required String userPrompt,
    required int maxTokens,
    required bool jsonMode,
  }) async {
    final payload = <String, dynamic>{
      'model': route.model,
      'messages': <Map<String, String>>[
        <String, String>{'role': 'system', 'content': systemPrompt},
        <String, String>{'role': 'user', 'content': userPrompt},
      ],
      'max_tokens': maxTokens,
      if (jsonMode)
        'response_format': const <String, String>{'type': 'json_object'},
    };

    final chatUri = route.endpointPath.startsWith('http://') ||
            route.endpointPath.startsWith('https://')
        ? Uri.parse(route.endpointPath)
        : resolveChatCompletionUri(route.base);

    final res = await _client
        .post(
          chatUri,
          headers: <String, String>{
            'Authorization': 'Bearer ${route.key}',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 60));

    if (res.statusCode != 200) {
      throw Exception('HTTP ${res.statusCode}');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final choices = body['choices'];
    if (choices is! List || choices.isEmpty) {
      throw Exception('模型返回空 choices');
    }
    final first = choices.first as Map<String, dynamic>;
    if (jsonMode && first['finish_reason'] == 'length') {
      throw Exception('模型输出被截断（length）');
    }
    final msg =
        first['message'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final content = (msg['content'] ?? msg['reasoning_content'] ?? '')
        .toString()
        .trim();
    if (content.isEmpty) {
      throw Exception('模型返回空内容');
    }
    return content;
  }

  static String _cleanErr(Object e) {
    final s = e.toString();
    return s.startsWith('Exception: ') ? s.substring(11) : s;
  }

  @override
  Future<AiParseResult> parseManualHomework(
    AiConfig config,
    String transcript,
  ) async {
    final subjectPairs = _subjects.map((s) => '${s.id}=${s.name}').join(', ');
    final raw = await _chatCompletion(
      config: config,
      systemPrompt:
          '你是教室作业整理助手。将口述文本拆解为 JSON：{"items":[{"subject":"math","book":"练习册","detail":"P12-13","due":"明天交","note":""}]}。'
          'subject 只能取以下值：$subjectPairs。不要编造未提及的页码或科目。',
      userPrompt: transcript,
      maxTokens: 4096,
      jsonMode: true,
    );

    final parsed = _extractJsonObject(raw);
    final rawItems = parsed['items'] is List
        ? parsed['items'] as List<dynamic>
        : const <dynamic>[];
    final out = <AiParsedItem>[];
    for (final entry in rawItems.take(15)) {
      if (entry is! Map) continue;
      final key = (entry['subject'] ?? '').toString().trim();
      final sub = _subjects
          .where((s) => s.id == key || s.name == key || s.shortName == key)
          .firstOrNull;
      final book = (entry['book'] ?? '').toString().trim();
      if (sub == null || book.isEmpty) continue;
      out.add(
        AiParsedItem(
          subjectId: sub.id,
          book: book,
          detail: (entry['detail'] ?? '').toString().trim(),
          due: (entry['due'] ?? '').toString().trim(),
          note: (entry['note'] ?? '').toString().trim(),
        ),
      );
    }
    return AiParseResult(items: out, rawOutput: raw);
  }

  @override
  Future<AiParseResult> parseAiLabBatch({
    required AiConfig config,
    required String transcript,
    required String previousContext,
    required Map<String, List<dynamic>> existingBoardSummary,
  }) async {
    final userPayload = jsonEncode(<String, dynamic>{
      'subjects': _subjects.map((s) => <String>[s.id, s.name]).toList(),
      'existing': existingBoardSummary.entries
          .expand((e) => e.value)
          .take(20)
          .toList(),
      'previous': previousContext,
      'transcript': transcript,
    });

    final raw = await _chatCompletion(
      config: config,
      systemPrompt:
          '你是高精度课堂作业提取器。仅当老师明确布置课后作业时输出 JSON：'
          '{"items":[{"subject":"math","book":"练习册","detail":"P12-13","note":"","due":"明天交","evidence":"原话片段","uncertain":false}]}。'
          '单纯领卷/收卷/叫课代表去办公室不是作业，必须忽略。evidence 必须是 transcript 原文子串，不确定的标 uncertain:true。',
      userPrompt: userPayload,
      maxTokens: 8192,
      jsonMode: true,
    );

    final items = validateAiLabResponse(
      rawJsonText: raw,
      transcript: transcript,
      allowed: _subjects,
    );
    return AiParseResult(items: items, rawOutput: raw);
  }

  /// Strict anti-hallucination validator migrated from yitie's `parseAiLabItems`.
  static List<AiParsedItem> validateAiLabResponse({
    required String rawJsonText,
    List<SubjectConfig> allowed = kSubjects,
    required String transcript,
  }) {
    final obj = _extractJsonObject(rawJsonText);
    final rawItems = obj['items'] is List
        ? obj['items'] as List<dynamic>
        : const <dynamic>[];
    final normTranscript = normalizeForMatch(transcript);
    final out = <AiParsedItem>[];

    for (final raw in rawItems.take(10)) {
      if (raw is! Map) continue;
      if (raw['uncertain'] != false) continue;

      final sid = (raw['subject'] ?? '').toString().trim();
      if (!allowed.any((s) => s.id == sid)) continue;

      final book = (raw['book'] ?? '').toString().trim();
      final detail = (raw['detail'] ?? '').toString().trim();
      final due = (raw['due'] ?? '').toString().trim();
      final rawNote = (raw['note'] ?? '').toString().trim();
      final evidence = (raw['evidence'] ?? '').toString().trim();

      if (book.isEmpty || book.length > 80) continue;
      if (detail.isEmpty || detail.length > 300) continue;
      if (due.length > 50 || rawNote.length > 180) continue;

      // Evidence must be >=4 normalized chars and exact substring of transcript
      final normEv = normalizeForMatch(evidence);
      if (normEv.length < 4 || !normTranscript.contains(normEv)) continue;

      // Reject pure logistics notices without explicit assignment wording
      if (_logisticsClauseRe.hasMatch(evidence) &&
          !_assignmentClauseRe.hasMatch(evidence)) {
        continue;
      }

      // Non-empty due must appear in evidence
      if (due.isNotEmpty) {
        final normDue = normalizeForMatch(due).replaceAll('交', '');
        if (normDue.length >= 2 && !normEv.contains(normDue)) {
          continue;
        }
      }

      // All Arabic numbers in extracted fields must be grounded in evidence (Arabic or Chinese numerals)
      final evidenceNums = extractNumbers(evidence);
      final fieldNums = extractArabicNumbers('$book $detail $rawNote $due');
      var allNumsGrounded = true;
      for (final n in fieldNums) {
        if (!evidenceNums.contains(n)) {
          allNumsGrounded = false;
          break;
        }
      }
      if (!allNumsGrounded) continue;

      // Strip logistics clauses from note
      final cleanNote = rawNote
          .split(RegExp(r'[；;，,]'))
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty && !_logisticsClauseRe.hasMatch(c))
          .join('；');

      out.add(
        AiParsedItem(
          subjectId: sid,
          book: book,
          detail: detail,
          due: due,
          note: cleanNote,
          evidence: evidence,
        ),
      );
    }

    return out;
  }

  static bool isNoiseTranscript(String text) {
    final cleaned = normalizeForMatch(text);
    if (cleaned.length < 2) return true;
    if (_noiseTranscriptRe.hasMatch(cleaned)) return true;
    if (RegExp(r'(.)\1{9,}').hasMatch(cleaned)) return true;
    return false;
  }

  static String normalizeForMatch(String input) {
    return input.toLowerCase().replaceAll(
      RegExp(r'[\s\p{P}\p{S}]', unicode: true),
      '',
    );
  }

  static Set<int> extractArabicNumbers(String s) {
    return RegExp(r'\d+')
        .allMatches(s)
        .map((m) => int.tryParse(m.group(0)!))
        .whereType<int>()
        .toSet();
  }

  static Set<int> extractNumbers(String s) {
    final out = extractArabicNumbers(s);
    const digits = <String, int>{
      '零': 0,
      '〇': 0,
      '一': 1,
      '二': 2,
      '两': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
      '七': 7,
      '八': 8,
      '九': 9,
    };
    const units = <String, int>{'十': 10, '百': 100, '千': 1000};

    final matches = RegExp(r'[零〇一二两三四五六七八九十百千]+').allMatches(s);
    for (final m in matches) {
      final token = m.group(0)!;
      final val = _parseChineseNum(token, digits, units);
      if (val != null) out.add(val);
    }
    return out;
  }

  static int? _parseChineseNum(
    String s,
    Map<String, int> digits,
    Map<String, int> units,
  ) {
    var total = 0;
    var current = 0;
    var seen = false;
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      if (digits.containsKey(ch)) {
        current = digits[ch]!;
        seen = true;
      } else if (units.containsKey(ch)) {
        final u = units[ch]!;
        total += (current == 0 ? 1 : current) * u;
        current = 0;
        seen = true;
      }
    }
    if (!seen) return null;
    return total + current;
  }

  @override
  Future<AiOrderCache?> generateDailyOrder({
    required AiConfig config,
    required HomeworkDb db,
    required String dateKey,
  }) async {
    try {
      final dayMap = db.dayMap(dateKey);
      if (dayMap.length < 2) return null;
      final lines = <String>[];
      for (final e in dayMap.entries) {
        final name = db.subject(e.key)?.name ?? e.key;
        final summary = e.value
            .map(
              (i) =>
                  '${i.book}${i.detail.isNotEmpty ? ' ${i.detail}' : ''}${i.due.isNotEmpty ? '(${i.due})' : ''}',
            )
            .join('、');
        lines.add('$name：$summary');
      }
      final raw = await _chatCompletion(
        config: config,
        systemPrompt:
            '根据今日各科作业量与截止时间，给出推荐完成顺序 JSON：'
            '{"order":[{"subject":"数学","why":"明早交先写"}],"tip":"一句简短建议"}。'
            'why 不超过 8 字，tip 不超过 30 字。',
        userPrompt: lines.join('\n'),
        maxTokens: 1024,
        jsonMode: true,
      );
      final obj = _extractJsonObject(raw);
      return AiOrderCache.fromJson(<String, dynamic>{
        ...obj,
        'sig': db.signatureForDate(dateKey),
        'at': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic> _extractJsonObject(String raw) {
    final trimmed = raw.trim();
    final start = trimmed.indexOf('{');
    final end = trimmed.lastIndexOf('}');
    if (start < 0 || end <= start) {
      return const <String, dynamic>{};
    }
    try {
      final decoded = jsonDecode(trimmed.substring(start, end + 1));
      return decoded is Map<String, dynamic>
          ? decoded
          : const <String, dynamic>{};
    } catch (_) {
      return const <String, dynamic>{};
    }
  }
}
