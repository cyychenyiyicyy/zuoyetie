import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/id_generator.dart';
import '../../../domain/entities/homework_db.dart';
import '../../common/modal_dialog_helper.dart';
import '../../common/zuoyetie_snackbar.dart';


const String _kAiConfigExampleJson = '''{
  "ai": {
    "mode": "providers",
    "speech": 1,
    "llmProviders": [
      {
        "name": "DeepSeek 主线路",
        "baseUrl": "https://api.deepseek.com",
        "apiKey": "sk-your-deepseek-key",
        "model": "deepseek-chat",
        "enabled": true
      },
      {
        "name": "OpenAI 备用线路",
        "baseUrl": "https://api.openai.com/v1",
        "apiKey": "sk-your-openai-key",
        "model": "gpt-4o-mini",
        "enabled": true
      }
    ],
    "asrProviders": [
      {
        "name": "OpenAI Whisper",
        "baseUrl": "https://api.openai.com/v1",
        "apiKey": "sk-your-openai-key",
        "model": "whisper-1",
        "endpointPath": "/v1/audio/transcriptions",
        "enabled": true
      }
    ],
    "cloudServerUrl": "https://your-server.example.com/yitieapi",
    "cloudAuthCode": ""
  }
}''';

/// Refactored Cloud Sync & AI configuration tab supporting:
/// - Scheme 1: OpenAI-compatible LLM & ASR multi-provider with ordered fallback + JSON import/export
/// - Scheme 2: Self-hosted Cloud Server (Server URL + Auth Code)
class CloudAiSettingsSection extends ConsumerStatefulWidget {
  const CloudAiSettingsSection({super.key});

  @override
  ConsumerState<CloudAiSettingsSection> createState() =>
      _CloudAiSettingsSectionState();
}

class _CloudAiSettingsSectionState
    extends ConsumerState<CloudAiSettingsSection> {
  bool _busy = false;
  String _aiMsg = '';
  bool _obscureAuthCode = true;

  final TextEditingController _cloudUrlCtrl = TextEditingController();
  final TextEditingController _cloudAuthCtrl = TextEditingController();
  final TextEditingController _syncUrl = TextEditingController();
  final TextEditingController _syncCode = TextEditingController();

  @override
  void initState() {
    super.initState();
    final db = ref.read(homeworkControllerProvider).db;
    _syncControllers(db);
  }

  void _syncControllers(HomeworkDb db) {
    _cloudUrlCtrl.text = db.ai.cloudServerUrl;
    _cloudAuthCtrl.text = db.ai.cloudAuthCode;
    _syncUrl.text = db.sync.serverUrl;
    _syncCode.text = db.sync.authCode;
  }

  @override
  void dispose() {
    _cloudUrlCtrl.dispose();
    _cloudAuthCtrl.dispose();
    _syncUrl.dispose();
    _syncCode.dispose();
    super.dispose();
  }

  Future<void> _switchMode(AiConfig ai, String nextMode) async {
    if (ai.mode == nextMode) return;
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateAiConfig(ai.copyWith(mode: nextMode));
    if (mounted) setState(() => _aiMsg = '');
  }

  Future<void> _editProvider({
    required AiConfig ai,
    required bool isAsr,
    int? index,
  }) async {
    final list = isAsr ? ai.asrProviders : ai.llmProviders;
    final initial = index == null ? null : list[index];
    final result = await showZuoyetieDialog<AiProviderEntry>(
      context: context,
      builder: (_) => _ProviderEditDialog(isAsr: isAsr, initial: initial),
    );
    if (result == null || !mounted) return;
    final updated = List<AiProviderEntry>.from(list);
    if (index == null) {
      updated.add(result);
    } else {
      updated[index] = result;
    }
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateAiConfig(
          isAsr
              ? ai.copyWith(asrProviders: updated)
              : ai.copyWith(llmProviders: updated),
        );
    if (mounted) {
      showZuoyetieSnackBar(
        context,
        index == null ? '已添加接口：${result.name}' : '已更新接口：${result.name}',
        icon: Icons.check_circle_outline_rounded,
      );
    }
  }

  Future<void> _moveProvider({
    required AiConfig ai,
    required bool isAsr,
    required int index,
    required int delta,
  }) async {
    final list = List<AiProviderEntry>.from(
      isAsr ? ai.asrProviders : ai.llmProviders,
    );
    final next = index + delta;
    if (next < 0 || next >= list.length) return;
    final item = list.removeAt(index);
    list.insert(next, item);
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateAiConfig(
          isAsr
              ? ai.copyWith(asrProviders: list)
              : ai.copyWith(llmProviders: list),
        );
  }

  Future<void> _toggleProvider({
    required AiConfig ai,
    required bool isAsr,
    required int index,
    required bool enabled,
  }) async {
    final list = List<AiProviderEntry>.from(
      isAsr ? ai.asrProviders : ai.llmProviders,
    );
    list[index] = list[index].copyWith(enabled: enabled);
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateAiConfig(
          isAsr
              ? ai.copyWith(asrProviders: list)
              : ai.copyWith(llmProviders: list),
        );
  }

  Future<void> _deleteProvider({
    required AiConfig ai,
    required bool isAsr,
    required int index,
  }) async {
    final list = List<AiProviderEntry>.from(
      isAsr ? ai.asrProviders : ai.llmProviders,
    );
    final target = list[index];
    final ok = await confirmAction(
      context,
      '删除接口「${target.name}」？',
      '删除后将不再参与顺序调用，可随时重新添加或通过 JSON 导入。',
      '删除',
    );
    if (!ok || !mounted) return;
    list.removeAt(index);
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateAiConfig(
          isAsr
              ? ai.copyWith(asrProviders: list)
              : ai.copyWith(llmProviders: list),
        );
  }

  Future<void> _testLlm(
    AiConfig ai, {
    AiProviderEntry? singleProvider,
  }) async {
    setState(() {
      _busy = true;
      _aiMsg = singleProvider == null
          ? '正在按顺序测试模型接口链路...'
          : '正在测试 ${singleProvider.name}...';
    });
    try {
      final reply = await ref
          .read(aiServiceRepositoryProvider)
          .testLlmConnection(ai, singleProvider: singleProvider);
      if (mounted) setState(() => _aiMsg = '连接正常：$reply');
    } catch (e) {
      if (mounted) setState(() => _aiMsg = '连接失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveCloudServer(AiConfig ai) async {
    final url = _cloudUrlCtrl.text.trim().replaceAll(RegExp(r'/+$'), '');
    final code = _cloudAuthCtrl.text.trim();
    if (url.isNotEmpty &&
        !(url.startsWith('http://') || url.startsWith('https://'))) {
      showZuoyetieSnackBar(
        context,
        '服务器地址请以 http:// 或 https:// 开头',
        isError: true,
      );
      return;
    }
    final changed =
        url != ai.normalizedCloudServerUrl || code != ai.cloudAuthCode.trim();
    await ref
        .read(homeworkControllerProvider.notifier)
        .updateAiConfig(
          ai.copyWith(
            mode: 'cloud',
            cloudServerUrl: url,
            cloudAuthCode: code,
            cloudToken: changed ? '' : ai.cloudToken,
          ),
        );
    if (mounted) {
      setState(() => _aiMsg = '已保存自部署服务器配置');
      showZuoyetieSnackBar(
        context,
        '已保存自部署服务器配置',
        icon: Icons.check_circle_outline_rounded,
      );
    }
  }

  Future<void> _activateCloudServer(AiConfig ai) async {
    final url = _cloudUrlCtrl.text.trim().replaceAll(RegExp(r'/+$'), '');
    final code = _cloudAuthCtrl.text.trim();
    setState(() {
      _busy = true;
      _aiMsg = '正在向自部署服务器验证授权码...';
    });
    try {
      final aiRepo = ref.read(aiServiceRepositoryProvider);
      final token = await aiRepo.activateCloudServer(
        serverUrl: url,
        authCode: code,
      );
      final health = await aiRepo.fetchCloudHealth(url);
      await ref
          .read(homeworkControllerProvider.notifier)
          .updateAiConfig(
            ai.copyWith(
              mode: 'cloud',
              cloudServerUrl: url,
              cloudAuthCode: code,
              cloudToken: token,
            ),
          );
      if (mounted) {
        final detail = health.ok
            ? '激活成功（LLM: ${health.llmModel} · ASR: ${health.asrModel}）'
            : '激活成功，已获取授权令牌';
        setState(() => _aiMsg = detail);
        showZuoyetieSnackBar(
          context,
          '自部署云服务激活成功',
          icon: Icons.verified_rounded,
        );
      }
    } catch (e) {
      if (mounted) setState(() => _aiMsg = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkCloudHealth(AiConfig ai) async {
    final url = _cloudUrlCtrl.text.trim().replaceAll(RegExp(r'/+$'), '');
    final code = _cloudAuthCtrl.text.trim();
    if (url.isEmpty) {
      setState(() => _aiMsg = '请先填写自部署服务器地址');
      return;
    }
    setState(() {
      _busy = true;
      _aiMsg = '正在检测自部署服务器状态...';
    });
    try {
      final aiRepo = ref.read(aiServiceRepositoryProvider);
      final health = await aiRepo.fetchCloudHealth(url);
      final probeCfg = ai.copyWith(
        mode: 'cloud',
        cloudServerUrl: url,
        cloudAuthCode: code,
      );
      if (probeCfg.isReady('llm')) {
        final llmReply = await aiRepo.testLlmConnection(probeCfg);
        if (mounted) {
          setState(
            () => _aiMsg = health.ok
                ? '服务健康（${health.llmModel} / ${health.asrModel}），测试：$llmReply'
                : '模型连通：$llmReply',
          );
        }
      } else if (mounted) {
        setState(
          () => _aiMsg = health.ok
              ? '服务器在线（LLM: ${health.llmModel} · ASR: ${health.asrModel}），请填写授权码'
              : '健康检查未返回 200，请核对地址',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _aiMsg = '检测失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importConfigFile() async {
    final file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[
        XTypeGroup(label: 'JSON 配置文件', extensions: <String>['json']),
      ],
    );
    if (file == null) return;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('JSON 顶层必须是对象');
      }
      final ctrl = ref.read(homeworkControllerProvider.notifier);
      final db = ref.read(homeworkControllerProvider).db;
      var importedCount = 0;

      // AI config (supports nested `ai`, top-level `llmProviders`/`asrProviders`/`providers`, or cloud fields)
      final hasAiFields =
          decoded['ai'] is Map ||
          decoded['llmProviders'] is List ||
          decoded['llm_providers'] is List ||
          decoded['asrProviders'] is List ||
          decoded['asr_providers'] is List ||
          decoded['providers'] is List ||
          decoded['cloudServerUrl'] != null ||
          decoded['serverUrl'] != null ||
          decoded['cloud'] is Map ||
          decoded['minimax'] is Map;

      if (hasAiFields) {
        final aiSource = decoded['ai'] is Map<dynamic, dynamic>
            ? Map<String, dynamic>.from(
                decoded['ai'] as Map<dynamic, dynamic>,
              )
            : Map<String, dynamic>.from(decoded);
        if (decoded['minimax'] is Map<dynamic, dynamic> &&
            aiSource['key'] == null &&
            aiSource['llmProviders'] == null) {
          final mm = decoded['minimax'] as Map<dynamic, dynamic>;
          aiSource['provider'] = 'minimax';
          aiSource['key'] = (mm['key'] ?? '').toString();
        }
        final parsedAi = AiConfig.fromJson(aiSource);
        final mergedAi = db.ai.copyWith(
          mode: parsedAi.mode,
          llmProviders: parsedAi.llmProviders.isNotEmpty
              ? parsedAi.llmProviders
              : db.ai.llmProviders,
          asrProviders: parsedAi.asrProviders.isNotEmpty
              ? parsedAi.asrProviders
              : db.ai.asrProviders,
          cloudServerUrl: parsedAi.cloudServerUrl.isNotEmpty
              ? parsedAi.cloudServerUrl
              : db.ai.cloudServerUrl,
          cloudAuthCode: parsedAi.cloudAuthCode.isNotEmpty
              ? parsedAi.cloudAuthCode
              : db.ai.cloudAuthCode,
          cloudToken: parsedAi.cloudToken.isNotEmpty
              ? parsedAi.cloudToken
              : db.ai.cloudToken,
          speech: aiSource.containsKey('speech')
              ? parsedAi.speech
              : db.ai.speech,
        );
        await ctrl.updateAiConfig(mergedAi);
        _cloudUrlCtrl.text = mergedAi.cloudServerUrl;
        _cloudAuthCtrl.text = mergedAi.cloudAuthCode;
        importedCount++;
      }

      if (mounted) {
        if (importedCount == 0) {
          showZuoyetieSnackBar(
            context,
            '未在 JSON 中找到可识别的 AI 或云同步字段',
            isError: true,
          );
        } else {
          final fresh = ref.read(homeworkControllerProvider).db.ai;
          setState(
            () => _aiMsg =
                '已导入配置：LLM ${fresh.llmProviders.length} 个 · ASR ${fresh.asrProviders.length} 个',
          );
          showZuoyetieSnackBar(
            context,
            '配置文件已成功导入',
            icon: Icons.check_circle_outline_rounded,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        showZuoyetieSnackBar(context, '配置文件解析失败：$e', isError: true);
      }
    }
  }

  Future<void> _exportCurrentAiConfig(HomeworkDb db) async {
    final loc = await getSaveLocation(
      suggestedName: 'zuoyetie-ai-config.json',
      acceptedTypeGroups: const <XTypeGroup>[
        XTypeGroup(label: 'JSON', extensions: <String>['json']),
      ],
    );
    if (loc == null) return;
    final payload = const JsonEncoder.withIndent(
      '  ',
    ).convert(<String, dynamic>{'ai': db.ai.toJson()});
    await File(loc.path).writeAsString(payload, flush: true);
    if (mounted) {
      showZuoyetieSnackBar(
        context,
        '已导出 AI 配置：${loc.path}',
        icon: Icons.check_circle_outline_rounded,
      );
    }
  }

  Future<void> _showJsonSchemaDialog(HomeworkDb db) async {
    final t = ZuoyetieTokens.of(context);
    await showZuoyetieDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620, maxHeight: 620),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.data_object_rounded, color: t.primary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'AI 配置 JSON 格式示例',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '支持多 Provider 顺序配置与自部署云端字段，导入时按数组顺序依次作为优先与备用线路。',
                  style: TextStyle(fontSize: 13, color: t.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: t.surfaceContainer,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: t.outlineVariant),
                    ),
                    child: const SingleChildScrollView(
                      child: SelectableText(
                        _kAiConfigExampleJson,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12.5,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          const ClipboardData(text: _kAiConfigExampleJson),
                        );
                        if (ctx.mounted) {
                          showZuoyetieSnackBar(
                            ctx,
                            '已复制示例 JSON',
                            icon: Icons.copy_rounded,
                          );
                        }
                      },
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: const Text('复制示例'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        unawaited(_exportCurrentAiConfig(db));
                      },
                      icon: const Icon(Icons.download_rounded, size: 17),
                      label: const Text('导出当前 AI 配置'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hwState = ref.watch(homeworkControllerProvider);
    final db = hwState.db;
    final ai = db.ai;
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final t = ZuoyetieTokens.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _SectionBox(
          title:'作业同步',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,children:[
            const Text('与手机使用相同的地址和授权码。连接会合并并上传本机全部日期的作业和科目，请先确认班级。'),
            const SizedBox(height:12),
            TextField(controller:_syncUrl,decoration:const InputDecoration(labelText:'服务端地址',hintText:'https://homework.example.org')),
            const SizedBox(height:10),
            TextField(controller:_syncCode,obscureText:true,decoration:const InputDecoration(labelText:'授权码')),
            const SizedBox(height:10),
            Wrap(spacing:10,runSpacing:6,crossAxisAlignment:WrapCrossAlignment.center,children:[
              FilledButton.icon(icon:const Icon(Icons.sync),label:const Text('连接并同步'),onPressed:hwState.syncStatus==SyncIndicatorStatus.syncing?null:()async{
                final url=_syncUrl.text.trim().replaceAll(RegExp(r'/+
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text(
              'AI 接入方案',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: t.onSurface,
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              key: const ValueKey('ai-import-json'),
              onPressed: _importConfigFile,
              icon: const Icon(Icons.upload_file_rounded, size: 17),
              label: const Text('导入 JSON 配置'),
            ),
            TextButton.icon(
              key: const ValueKey('ai-json-schema'),
              onPressed: () => _showJsonSchemaDialog(db),
              icon: const Icon(Icons.data_object_rounded, size: 17),
              label: const Text('JSON 格式示例 / 导出'),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Two-Scheme Selector Cards
        Row(
          children: <Widget>[
            Expanded(
              child: _SchemeOptionCard(
                key: const ValueKey('ai-scheme-providers'),
                icon: Icons.hub_rounded,
                title: '方案一 · 自配接口（多 Provider）',
                subtitle: '填写 OpenAI 兼容 LLM 与 ASR 密钥，按顺序自动切换',
                selected: !ai.isCloudMode,
                onTap: () => _switchMode(ai, 'providers'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _SchemeOptionCard(
                key: const ValueKey('ai-scheme-cloud'),
                icon: Icons.cloud_done_rounded,
                title: '方案二 · 自部署云端服务',
                subtitle: '填写自部署服务器地址与授权码，统一接入模型与语音',
                selected: ai.isCloudMode,
                onTap: () => _switchMode(ai, 'cloud'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Scheme-specific Panel
        if (!ai.isCloudMode)
          _buildProvidersPanel(ai, t)
        else
          _buildCloudPanel(ai, t),

        const SizedBox(height: 12),

        // Shared voice input toggle + status line
        _SectionBox(
          title: '语音输入开关与连通状态',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (_aiMsg.isNotEmpty) ...<Widget>[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: t.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: t.outlineVariant),
                  ),
                  child: Text(
                    _aiMsg,
                    style: TextStyle(fontSize: 12.5, color: t.onSurface),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('全局输入框语音输入按钮'),
                subtitle: const Text('开启后在录入弹窗的输入框右侧显示麦克风按钮（需配置可用 ASR）'),
                value: ai.speechEnabled,
                onChanged: (v) =>
                    ctrl.updateAiConfig(ai.copyWith(speech: v ? 1 : 0)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),


      ],
    );
  }

  Widget _buildProvidersPanel(AiConfig ai, ZuoyetieTokens t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Priority / Fallback hint banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(
            color: t.primaryContainer.withValues(alpha: t.isDark ? 0.35 : 0.6),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.swap_vert_rounded,
                size: 18,
                color: t.onPrimaryContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '按列表从上到下顺序调用：当首选接口或模型不可用时，将自动顺延尝试下一个已启用的 Provider。',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: t.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // LLM Multi-Provider List
        _SectionBox(
          title: '大语言模型接口（OpenAI 兼容 · ${ai.llmProviders.length}）',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              OutlinedButton.icon(
                onPressed: _busy || ai.activeLlmProviders.isEmpty
                    ? null
                    : () => _testLlm(ai),
                icon: const Icon(Icons.bolt_rounded, size: 16),
                label: const Text('测试链路'),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                key: const ValueKey('add-llm-provider'),
                onPressed: () => _editProvider(ai: ai, isAsr: false),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('添加模型接口'),
              ),
            ],
          ),
          child: _buildProviderList(
            ai: ai,
            providers: ai.llmProviders,
            isAsr: false,
            emptyHint: '尚未添加 OpenAI 兼容模型接口。点击右上角「添加模型接口」或通过 JSON 导入多个 Provider。',
            t: t,
          ),
        ),
        const SizedBox(height: 12),

        // ASR Multi-Provider List
        _SectionBox(
          title: '语音识别接口（ASR · ${ai.asrProviders.length}）',
          trailing: FilledButton.tonalIcon(
            key: const ValueKey('add-asr-provider'),
            onPressed: () => _editProvider(ai: ai, isAsr: true),
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text('添加语音接口'),
          ),
          child: _buildProviderList(
            ai: ai,
            providers: ai.asrProviders,
            isAsr: true,
            emptyHint:
                '尚未添加 ASR 语音识别接口（支持 OpenAI Whisper / 硅基流动 / MiniMax 等兼容接口）。',
            t: t,
          ),
        ),
      ],
    );
  }

  Widget _buildProviderList({
    required AiConfig ai,
    required List<AiProviderEntry> providers,
    required bool isAsr,
    required String emptyHint,
    required ZuoyetieTokens t,
  }) {
    if (providers.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        decoration: BoxDecoration(
          color: t.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: t.outlineVariant.withValues(alpha: 0.7)),
        ),
        child: Text(
          emptyHint,
          style: TextStyle(fontSize: 13, color: t.onSurfaceVariant),
        ),
      );
    }

    return Column(
      children: <Widget>[
        for (var i = 0; i < providers.length; i++) ...<Widget>[
          _ProviderTile(
            index: i,
            entry: providers[i],
            isAsr: isAsr,
            busy: _busy,
            onToggle: (v) =>
                _toggleProvider(ai: ai, isAsr: isAsr, index: i, enabled: v),
            onMoveUp: i > 0
                ? () =>
                      _moveProvider(ai: ai, isAsr: isAsr, index: i, delta: -1)
                : null,
            onMoveDown: i < providers.length - 1
                ? () => _moveProvider(ai: ai, isAsr: isAsr, index: i, delta: 1)
                : null,
            onTest: isAsr
                ? null
                : () => _testLlm(ai, singleProvider: providers[i]),
            onEdit: () => _editProvider(ai: ai, isAsr: isAsr, index: i),
            onDelete: () => _deleteProvider(ai: ai, isAsr: isAsr, index: i),
          ),
          if (i < providers.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildCloudPanel(AiConfig ai, ZuoyetieTokens t) {
    final ready = ai.isReady('llm');
    final hasToken = ai.cloudToken.trim().isNotEmpty;
    return _SectionBox(
      title: '自部署云端服务器（统一代理 LLM 与 ASR）',
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: ready
              ? const Color(0xFF2E9E5B).withValues(alpha: 0.14)
              : t.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          hasToken ? '已激活令牌' : (ready ? '已填写授权码' : '未配置'),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: ready ? const Color(0xFF2E9E5B) : t.onSurfaceVariant,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '填写您自部署的作业帖云端服务地址与授权码。若服务端采用授权码换令牌机制，可点击「授权码激活」；若服务端直接校验授权码，保存即可使用。',
            style: TextStyle(fontSize: 12.5, color: t.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('cloud-server-url'),
            controller: _cloudUrlCtrl,
            decoration: const InputDecoration(
              labelText: '自部署服务器地址',
              hintText: '例如：https://your-server.example.com/yitieapi',
              prefixIcon: Icon(Icons.dns_rounded, size: 19),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('cloud-auth-code'),
            controller: _cloudAuthCtrl,
            obscureText: _obscureAuthCode,
            decoration: InputDecoration(
              labelText: '授权码 / 访问凭证',
              hintText: '填写服务器分配的授权码或激活码',
              prefixIcon: const Icon(Icons.vpn_key_rounded, size: 19),
              suffixIcon: IconButton(
                tooltip: _obscureAuthCode ? '显示授权码' : '隐藏授权码',
                onPressed: () =>
                    setState(() => _obscureAuthCode = !_obscureAuthCode),
                icon: Icon(
                  _obscureAuthCode
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 19,
                ),
              ),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton.tonal(
                key: const ValueKey('cloud-save-btn'),
                onPressed: _busy ? null : () => _saveCloudServer(ai),
                child: const Text('保存配置'),
              ),
              FilledButton(
                key: const ValueKey('cloud-activate-btn'),
                onPressed: _busy ? null : () => _activateCloudServer(ai),
                child: Text(hasToken ? '重新激活' : '授权码激活'),
              ),
              OutlinedButton(
                onPressed: _busy ? null : () => _checkCloudHealth(ai),
                child: const Text('检测服务连通性'),
              ),
              if (ai.cloudServerUrl.isNotEmpty ||
                  ai.cloudAuthCode.isNotEmpty ||
                  ai.cloudToken.isNotEmpty)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          _cloudUrlCtrl.clear();
                          _cloudAuthCtrl.clear();
                          await ref
                              .read(homeworkControllerProvider.notifier)
                              .updateAiConfig(
                                ai.copyWith(
                                  cloudServerUrl: '',
                                  cloudAuthCode: '',
                                  cloudToken: '',
                                ),
                              );
                          if (mounted) {
                            setState(() => _aiMsg = '已清除自部署服务器配置');
                          }
                        },
                  child: const Text('清除配置'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SchemeOptionCard extends StatelessWidget {
  const _SchemeOptionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Material(
      color: selected
          ? t.primaryContainer.withValues(alpha: t.isDark ? 0.55 : 0.72)
          : t.surfaceContainer,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? t.primary : t.outlineVariant,
              width: selected ? 2.0 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    icon,
                    size: 20,
                    color: selected ? t.primary : t.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: t.onSurface,
                      ),
                    ),
                  ),
                  if (selected)
                    Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: t.primary,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: t.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({
    required this.index,
    required this.entry,
    required this.isAsr,
    required this.busy,
    required this.onToggle,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onTest,
    required this.onEdit,
    required this.onDelete,
  });

  final int index;
  final AiProviderEntry entry;
  final bool isAsr;
  final bool busy;
  final ValueChanged<bool> onToggle;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback? onTest;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final badgeText = index == 0 ? '#1 优先' : '#${index + 1} 备选';
    final incomplete =
        entry.baseUrl.trim().isEmpty ||
        entry.apiKey.trim().isEmpty ||
        entry.model.trim().isEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: entry.enabled
            ? t.surfaceContainerLow
            : t.surfaceContainerLow.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: incomplete
              ? t.error.withValues(alpha: 0.45)
              : (index == 0 && entry.enabled
                    ? t.primary.withValues(alpha: 0.4)
                    : t.outlineVariant),
        ),
      ),
      child: Row(
        children: <Widget>[
          // Priority badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: index == 0 && entry.enabled
                  ? t.primaryContainer
                  : t.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              badgeText,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: index == 0 && entry.enabled
                    ? t.onPrimaryContainer
                    : t.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        entry.name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: entry.enabled
                              ? t.onSurface
                              : t.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (entry.model.isNotEmpty) ...<Widget>[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: t.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          entry.model,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: t.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  incomplete
                      ? '配置不完整（需填写地址、密钥与模型）'
                      : '${entry.normalizedBaseUrl}'
                            '${isAsr && entry.endpointPath.isNotEmpty ? ' · ${entry.endpointPath}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: incomplete ? t.error : t.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Switch(value: entry.enabled, onChanged: onToggle),
          IconButton(
            tooltip: '上移优先级',
            visualDensity: VisualDensity.compact,
            onPressed: onMoveUp,
            icon: const Icon(Icons.arrow_upward_rounded, size: 18),
          ),
          IconButton(
            tooltip: '下移优先级',
            visualDensity: VisualDensity.compact,
            onPressed: onMoveDown,
            icon: const Icon(Icons.arrow_downward_rounded, size: 18),
          ),
          if (onTest != null)
            IconButton(
              tooltip: '单独测试此接口',
              visualDensity: VisualDensity.compact,
              onPressed: busy || !entry.isConfigured ? null : onTest,
              icon: const Icon(Icons.bolt_rounded, size: 18),
            ),
          IconButton(
            tooltip: '编辑接口',
            visualDensity: VisualDensity.compact,
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 18),
          ),
          IconButton(
            tooltip: '删除接口',
            visualDensity: VisualDensity.compact,
            onPressed: onDelete,
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: t.error,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProviderEditDialog extends StatefulWidget {
  const _ProviderEditDialog({required this.isAsr, this.initial});

  final bool isAsr;
  final AiProviderEntry? initial;

  @override
  State<_ProviderEditDialog> createState() => _ProviderEditDialogState();
}

class _ProviderEditDialogState extends State<_ProviderEditDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _baseCtrl;
  late final TextEditingController _keyCtrl;
  late final TextEditingController _modelCtrl;
  late final TextEditingController _pathCtrl;
  late bool _enabled;
  bool _obscureKey = true;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    _nameCtrl = TextEditingController(text: init?.name ?? '');
    _baseCtrl = TextEditingController(text: init?.baseUrl ?? '');
    _keyCtrl = TextEditingController(text: init?.apiKey ?? '');
    _modelCtrl = TextEditingController(text: init?.model ?? '');
    _pathCtrl = TextEditingController(text: init?.endpointPath ?? '');
    _enabled = init?.enabled ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _baseCtrl.dispose();
    _keyCtrl.dispose();
    _modelCtrl.dispose();
    _pathCtrl.dispose();
    super.dispose();
  }

  void _applyPreset({
    required String name,
    required String baseUrl,
    required String model,
    String endpointPath = '',
  }) {
    setState(() {
      if (_nameCtrl.text.trim().isEmpty) _nameCtrl.text = name;
      _baseCtrl.text = baseUrl;
      _modelCtrl.text = model;
      if (widget.isAsr) _pathCtrl.text = endpointPath;
    });
  }

  void _save() {
    final base = _baseCtrl.text.trim().replaceAll(RegExp(r'/+$'), '');
    final key = _keyCtrl.text.trim();
    final model = _modelCtrl.text.trim();
    final name = _nameCtrl.text.trim().isEmpty
        ? (model.isNotEmpty ? model : (widget.isAsr ? 'ASR 接口' : 'LLM 接口'))
        : _nameCtrl.text.trim();
    if (base.isEmpty ||
        !(base.startsWith('http://') || base.startsWith('https://'))) {
      showZuoyetieSnackBar(
        context,
        '请填写有效的接口地址（以 http:// 或 https:// 开头）',
        isError: true,
      );
      return;
    }
    if (model.isEmpty) {
      showZuoyetieSnackBar(context, '请填写模型 ID', isError: true);
      return;
    }
    Navigator.pop(
      context,
      AiProviderEntry(
        id: widget.initial?.id ?? IdGenerator.next(),
        name: name,
        baseUrl: base,
        apiKey: key,
        model: model,
        endpointPath: widget.isAsr ? _pathCtrl.text.trim() : '',
        enabled: _enabled,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final isEdit = widget.initial != null;
    final title = widget.isAsr
        ? (isEdit ? '编辑 ASR 语音接口' : '添加 ASR 语音接口')
        : (isEdit ? '编辑 OpenAI 兼容模型接口' : '添加 OpenAI 兼容模型接口');

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '常用服务商模板（点按快速填充地址与默认模型）：',
                style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: widget.isAsr
                    ? <Widget>[
                        ActionChip(
                          label: const Text('OpenAI Whisper'),
                          onPressed: () => _applyPreset(
                            name: 'OpenAI Whisper',
                            baseUrl: 'https://api.openai.com/v1',
                            model: 'whisper-1',
                            endpointPath: '/v1/audio/transcriptions',
                          ),
                        ),
                        ActionChip(
                          label: const Text('硅基流动 SenseVoice'),
                          onPressed: () => _applyPreset(
                            name: '硅基流动 ASR',
                            baseUrl: 'https://api.siliconflow.cn/v1',
                            model: 'FunAudioLLM/SenseVoiceSmall',
                            endpointPath: '/v1/audio/transcriptions',
                          ),
                        ),
                        ActionChip(
                          label: const Text('Groq Whisper'),
                          onPressed: () => _applyPreset(
                            name: 'Groq Whisper',
                            baseUrl: 'https://api.groq.com/openai/v1',
                            model: 'whisper-large-v3-turbo',
                            endpointPath: '/v1/audio/transcriptions',
                          ),
                        ),
                        ActionChip(
                          label: const Text('MiniMax ASR'),
                          onPressed: () => _applyPreset(
                            name: 'MiniMax ASR',
                            baseUrl: AppConstants.aiMiniMaxBase,
                            model: AppConstants.aiMiniMaxAsrModel,
                            endpointPath: '/v1/speech_to_text',
                          ),
                        ),
                      ]
                    : <Widget>[
                        ActionChip(
                          label: const Text('DeepSeek'),
                          onPressed: () => _applyPreset(
                            name: 'DeepSeek',
                            baseUrl: 'https://api.deepseek.com',
                            model: 'deepseek-chat',
                          ),
                        ),
                        ActionChip(
                          label: const Text('OpenAI'),
                          onPressed: () => _applyPreset(
                            name: 'OpenAI',
                            baseUrl: 'https://api.openai.com/v1',
                            model: 'gpt-4o-mini',
                          ),
                        ),
                        ActionChip(
                          label: const Text('硅基流动'),
                          onPressed: () => _applyPreset(
                            name: '硅基流动',
                            baseUrl: 'https://api.siliconflow.cn/v1',
                            model: 'Qwen/Qwen2.5-72B-Instruct',
                          ),
                        ),
                        ActionChip(
                          label: const Text('MiniMax'),
                          onPressed: () => _applyPreset(
                            name: 'MiniMax',
                            baseUrl: AppConstants.aiMiniMaxBase,
                            model: AppConstants.aiMiniMaxModel,
                          ),
                        ),
                        ActionChip(
                          label: const Text('Ollama 本地'),
                          onPressed: () => _applyPreset(
                            name: 'Ollama 本地',
                            baseUrl: 'http://127.0.0.1:11434/v1',
                            model: 'qwen2.5:7b',
                          ),
                        ),
                      ],
              ),
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('provider-name-field'),
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Provider 名称（备注）',
                  hintText: '例如：DeepSeek 主线路 / 备用中转',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('provider-base-field'),
                controller: _baseCtrl,
                decoration: const InputDecoration(
                  labelText: 'Base URL（OpenAI 兼容地址）*',
                  hintText: '例如：https://api.openai.com/v1',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('provider-key-field'),
                controller: _keyCtrl,
                obscureText: _obscureKey,
                decoration: InputDecoration(
                  labelText: 'API Key（密钥）*',
                  hintText: 'sk-...',
                  isDense: true,
                  suffixIcon: IconButton(
                    tooltip: _obscureKey ? '显示密钥' : '隐藏密钥',
                    onPressed: () => setState(() => _obscureKey = !_obscureKey),
                    icon: Icon(
                      _obscureKey
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 19,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('provider-model-field'),
                controller: _modelCtrl,
                decoration: InputDecoration(
                  labelText: '模型 ID *',
                  hintText: widget.isAsr
                      ? '例如：whisper-1 / FunAudioLLM/SenseVoiceSmall'
                      : '例如：deepseek-chat / gpt-4o-mini',
                  isDense: true,
                ),
              ),
              if (widget.isAsr) ...<Widget>[
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('provider-path-field'),
                  controller: _pathCtrl,
                  decoration: const InputDecoration(
                    labelText: '接口路径（可选，留空默认 /v1/audio/transcriptions）',
                    hintText: '/v1/audio/transcriptions 或 /v1/speech_to_text',
                    isDense: true,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('启用此接口'),
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const ValueKey('provider-save-btn'),
                    onPressed: _save,
                    child: const Text('保存接口'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionBox extends StatelessWidget {
  const _SectionBox({
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          Material(type: MaterialType.transparency, child: child),
        ],
      ),
    );
  }
}
),'');
                final code=_syncCode.text.trim();
                final config=SyncConfig(serverUrl:url,authCode:code,on:1,
                  baseline:db.sync.serverUrl==url && db.sync.authCode==code?db.sync.baseline:const {});
                if(!config.isConfigured){
                  showZuoyetieSnackBar(context,'请填写完整 HTTPS 地址和授权码',isError:true);
                  return;
                }
                await ctrl.updateSyncConfig(config);
              }),
              if(db.sync.enabled)TextButton(onPressed:()=>ctrl.updateSyncConfig(db.sync.copyWith(on:0)),child:const Text('暂停同步')),
              Text(hwState.syncStatus==SyncIndicatorStatus.error?db.sync.lastMsg:hwState.syncStatusText),
            ]),
            const SizedBox(height:6),
            const SelectableText('部署说明  github.com/cyychenyiyicyy/zuoyetie-server'),
          ]),
        ),
        const SizedBox(height:20),
        // AI
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text(
              'AI 接入方案',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: t.onSurface,
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              key: const ValueKey('ai-import-json'),
              onPressed: _importConfigFile,
              icon: const Icon(Icons.upload_file_rounded, size: 17),
              label: const Text('导入 JSON 配置'),
            ),
            TextButton.icon(
              key: const ValueKey('ai-json-schema'),
              onPressed: () => _showJsonSchemaDialog(db),
              icon: const Icon(Icons.data_object_rounded, size: 17),
              label: const Text('JSON 格式示例 / 导出'),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Two-Scheme Selector Cards
        Row(
          children: <Widget>[
            Expanded(
              child: _SchemeOptionCard(
                key: const ValueKey('ai-scheme-providers'),
                icon: Icons.hub_rounded,
                title: '方案一 · 自配接口（多 Provider）',
                subtitle: '填写 OpenAI 兼容 LLM 与 ASR 密钥，按顺序自动切换',
                selected: !ai.isCloudMode,
                onTap: () => _switchMode(ai, 'providers'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _SchemeOptionCard(
                key: const ValueKey('ai-scheme-cloud'),
                icon: Icons.cloud_done_rounded,
                title: '方案二 · 自部署云端服务',
                subtitle: '填写自部署服务器地址与授权码，统一接入模型与语音',
                selected: ai.isCloudMode,
                onTap: () => _switchMode(ai, 'cloud'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Scheme-specific Panel
        if (!ai.isCloudMode)
          _buildProvidersPanel(ai, t)
        else
          _buildCloudPanel(ai, t),

        const SizedBox(height: 12),

        // Shared voice input toggle + status line
        _SectionBox(
          title: '语音输入开关与连通状态',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (_aiMsg.isNotEmpty) ...<Widget>[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: t.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: t.outlineVariant),
                  ),
                  child: Text(
                    _aiMsg,
                    style: TextStyle(fontSize: 12.5, color: t.onSurface),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('全局输入框语音输入按钮'),
                subtitle: const Text('开启后在录入弹窗的输入框右侧显示麦克风按钮（需配置可用 ASR）'),
                value: ai.speechEnabled,
                onChanged: (v) =>
                    ctrl.updateAiConfig(ai.copyWith(speech: v ? 1 : 0)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),


      ],
    );
  }

  Widget _buildProvidersPanel(AiConfig ai, ZuoyetieTokens t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Priority / Fallback hint banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(
            color: t.primaryContainer.withValues(alpha: t.isDark ? 0.35 : 0.6),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.swap_vert_rounded,
                size: 18,
                color: t.onPrimaryContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '按列表从上到下顺序调用：当首选接口或模型不可用时，将自动顺延尝试下一个已启用的 Provider。',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: t.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // LLM Multi-Provider List
        _SectionBox(
          title: '大语言模型接口（OpenAI 兼容 · ${ai.llmProviders.length}）',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              OutlinedButton.icon(
                onPressed: _busy || ai.activeLlmProviders.isEmpty
                    ? null
                    : () => _testLlm(ai),
                icon: const Icon(Icons.bolt_rounded, size: 16),
                label: const Text('测试链路'),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                key: const ValueKey('add-llm-provider'),
                onPressed: () => _editProvider(ai: ai, isAsr: false),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('添加模型接口'),
              ),
            ],
          ),
          child: _buildProviderList(
            ai: ai,
            providers: ai.llmProviders,
            isAsr: false,
            emptyHint: '尚未添加 OpenAI 兼容模型接口。点击右上角「添加模型接口」或通过 JSON 导入多个 Provider。',
            t: t,
          ),
        ),
        const SizedBox(height: 12),

        // ASR Multi-Provider List
        _SectionBox(
          title: '语音识别接口（ASR · ${ai.asrProviders.length}）',
          trailing: FilledButton.tonalIcon(
            key: const ValueKey('add-asr-provider'),
            onPressed: () => _editProvider(ai: ai, isAsr: true),
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text('添加语音接口'),
          ),
          child: _buildProviderList(
            ai: ai,
            providers: ai.asrProviders,
            isAsr: true,
            emptyHint:
                '尚未添加 ASR 语音识别接口（支持 OpenAI Whisper / 硅基流动 / MiniMax 等兼容接口）。',
            t: t,
          ),
        ),
      ],
    );
  }

  Widget _buildProviderList({
    required AiConfig ai,
    required List<AiProviderEntry> providers,
    required bool isAsr,
    required String emptyHint,
    required ZuoyetieTokens t,
  }) {
    if (providers.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        decoration: BoxDecoration(
          color: t.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: t.outlineVariant.withValues(alpha: 0.7)),
        ),
        child: Text(
          emptyHint,
          style: TextStyle(fontSize: 13, color: t.onSurfaceVariant),
        ),
      );
    }

    return Column(
      children: <Widget>[
        for (var i = 0; i < providers.length; i++) ...<Widget>[
          _ProviderTile(
            index: i,
            entry: providers[i],
            isAsr: isAsr,
            busy: _busy,
            onToggle: (v) =>
                _toggleProvider(ai: ai, isAsr: isAsr, index: i, enabled: v),
            onMoveUp: i > 0
                ? () =>
                      _moveProvider(ai: ai, isAsr: isAsr, index: i, delta: -1)
                : null,
            onMoveDown: i < providers.length - 1
                ? () => _moveProvider(ai: ai, isAsr: isAsr, index: i, delta: 1)
                : null,
            onTest: isAsr
                ? null
                : () => _testLlm(ai, singleProvider: providers[i]),
            onEdit: () => _editProvider(ai: ai, isAsr: isAsr, index: i),
            onDelete: () => _deleteProvider(ai: ai, isAsr: isAsr, index: i),
          ),
          if (i < providers.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildCloudPanel(AiConfig ai, ZuoyetieTokens t) {
    final ready = ai.isReady('llm');
    final hasToken = ai.cloudToken.trim().isNotEmpty;
    return _SectionBox(
      title: '自部署云端服务器（统一代理 LLM 与 ASR）',
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: ready
              ? const Color(0xFF2E9E5B).withValues(alpha: 0.14)
              : t.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          hasToken ? '已激活令牌' : (ready ? '已填写授权码' : '未配置'),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: ready ? const Color(0xFF2E9E5B) : t.onSurfaceVariant,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '填写您自部署的作业帖云端服务地址与授权码。若服务端采用授权码换令牌机制，可点击「授权码激活」；若服务端直接校验授权码，保存即可使用。',
            style: TextStyle(fontSize: 12.5, color: t.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('cloud-server-url'),
            controller: _cloudUrlCtrl,
            decoration: const InputDecoration(
              labelText: '自部署服务器地址',
              hintText: '例如：https://your-server.example.com/yitieapi',
              prefixIcon: Icon(Icons.dns_rounded, size: 19),
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('cloud-auth-code'),
            controller: _cloudAuthCtrl,
            obscureText: _obscureAuthCode,
            decoration: InputDecoration(
              labelText: '授权码 / 访问凭证',
              hintText: '填写服务器分配的授权码或激活码',
              prefixIcon: const Icon(Icons.vpn_key_rounded, size: 19),
              suffixIcon: IconButton(
                tooltip: _obscureAuthCode ? '显示授权码' : '隐藏授权码',
                onPressed: () =>
                    setState(() => _obscureAuthCode = !_obscureAuthCode),
                icon: Icon(
                  _obscureAuthCode
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 19,
                ),
              ),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton.tonal(
                key: const ValueKey('cloud-save-btn'),
                onPressed: _busy ? null : () => _saveCloudServer(ai),
                child: const Text('保存配置'),
              ),
              FilledButton(
                key: const ValueKey('cloud-activate-btn'),
                onPressed: _busy ? null : () => _activateCloudServer(ai),
                child: Text(hasToken ? '重新激活' : '授权码激活'),
              ),
              OutlinedButton(
                onPressed: _busy ? null : () => _checkCloudHealth(ai),
                child: const Text('检测服务连通性'),
              ),
              if (ai.cloudServerUrl.isNotEmpty ||
                  ai.cloudAuthCode.isNotEmpty ||
                  ai.cloudToken.isNotEmpty)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          _cloudUrlCtrl.clear();
                          _cloudAuthCtrl.clear();
                          await ref
                              .read(homeworkControllerProvider.notifier)
                              .updateAiConfig(
                                ai.copyWith(
                                  cloudServerUrl: '',
                                  cloudAuthCode: '',
                                  cloudToken: '',
                                ),
                              );
                          if (mounted) {
                            setState(() => _aiMsg = '已清除自部署服务器配置');
                          }
                        },
                  child: const Text('清除配置'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SchemeOptionCard extends StatelessWidget {
  const _SchemeOptionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Material(
      color: selected
          ? t.primaryContainer.withValues(alpha: t.isDark ? 0.55 : 0.72)
          : t.surfaceContainer,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? t.primary : t.outlineVariant,
              width: selected ? 2.0 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    icon,
                    size: 20,
                    color: selected ? t.primary : t.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: t.onSurface,
                      ),
                    ),
                  ),
                  if (selected)
                    Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: t.primary,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: t.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({
    required this.index,
    required this.entry,
    required this.isAsr,
    required this.busy,
    required this.onToggle,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onTest,
    required this.onEdit,
    required this.onDelete,
  });

  final int index;
  final AiProviderEntry entry;
  final bool isAsr;
  final bool busy;
  final ValueChanged<bool> onToggle;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback? onTest;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final badgeText = index == 0 ? '#1 优先' : '#${index + 1} 备选';
    final incomplete =
        entry.baseUrl.trim().isEmpty ||
        entry.apiKey.trim().isEmpty ||
        entry.model.trim().isEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: entry.enabled
            ? t.surfaceContainerLow
            : t.surfaceContainerLow.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: incomplete
              ? t.error.withValues(alpha: 0.45)
              : (index == 0 && entry.enabled
                    ? t.primary.withValues(alpha: 0.4)
                    : t.outlineVariant),
        ),
      ),
      child: Row(
        children: <Widget>[
          // Priority badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: index == 0 && entry.enabled
                  ? t.primaryContainer
                  : t.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              badgeText,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: index == 0 && entry.enabled
                    ? t.onPrimaryContainer
                    : t.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        entry.name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: entry.enabled
                              ? t.onSurface
                              : t.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (entry.model.isNotEmpty) ...<Widget>[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: t.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          entry.model,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: t.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  incomplete
                      ? '配置不完整（需填写地址、密钥与模型）'
                      : '${entry.normalizedBaseUrl}'
                            '${isAsr && entry.endpointPath.isNotEmpty ? ' · ${entry.endpointPath}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: incomplete ? t.error : t.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Switch(value: entry.enabled, onChanged: onToggle),
          IconButton(
            tooltip: '上移优先级',
            visualDensity: VisualDensity.compact,
            onPressed: onMoveUp,
            icon: const Icon(Icons.arrow_upward_rounded, size: 18),
          ),
          IconButton(
            tooltip: '下移优先级',
            visualDensity: VisualDensity.compact,
            onPressed: onMoveDown,
            icon: const Icon(Icons.arrow_downward_rounded, size: 18),
          ),
          if (onTest != null)
            IconButton(
              tooltip: '单独测试此接口',
              visualDensity: VisualDensity.compact,
              onPressed: busy || !entry.isConfigured ? null : onTest,
              icon: const Icon(Icons.bolt_rounded, size: 18),
            ),
          IconButton(
            tooltip: '编辑接口',
            visualDensity: VisualDensity.compact,
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 18),
          ),
          IconButton(
            tooltip: '删除接口',
            visualDensity: VisualDensity.compact,
            onPressed: onDelete,
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: t.error,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProviderEditDialog extends StatefulWidget {
  const _ProviderEditDialog({required this.isAsr, this.initial});

  final bool isAsr;
  final AiProviderEntry? initial;

  @override
  State<_ProviderEditDialog> createState() => _ProviderEditDialogState();
}

class _ProviderEditDialogState extends State<_ProviderEditDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _baseCtrl;
  late final TextEditingController _keyCtrl;
  late final TextEditingController _modelCtrl;
  late final TextEditingController _pathCtrl;
  late bool _enabled;
  bool _obscureKey = true;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    _nameCtrl = TextEditingController(text: init?.name ?? '');
    _baseCtrl = TextEditingController(text: init?.baseUrl ?? '');
    _keyCtrl = TextEditingController(text: init?.apiKey ?? '');
    _modelCtrl = TextEditingController(text: init?.model ?? '');
    _pathCtrl = TextEditingController(text: init?.endpointPath ?? '');
    _enabled = init?.enabled ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _baseCtrl.dispose();
    _keyCtrl.dispose();
    _modelCtrl.dispose();
    _pathCtrl.dispose();
    super.dispose();
  }

  void _applyPreset({
    required String name,
    required String baseUrl,
    required String model,
    String endpointPath = '',
  }) {
    setState(() {
      if (_nameCtrl.text.trim().isEmpty) _nameCtrl.text = name;
      _baseCtrl.text = baseUrl;
      _modelCtrl.text = model;
      if (widget.isAsr) _pathCtrl.text = endpointPath;
    });
  }

  void _save() {
    final base = _baseCtrl.text.trim().replaceAll(RegExp(r'/+$'), '');
    final key = _keyCtrl.text.trim();
    final model = _modelCtrl.text.trim();
    final name = _nameCtrl.text.trim().isEmpty
        ? (model.isNotEmpty ? model : (widget.isAsr ? 'ASR 接口' : 'LLM 接口'))
        : _nameCtrl.text.trim();
    if (base.isEmpty ||
        !(base.startsWith('http://') || base.startsWith('https://'))) {
      showZuoyetieSnackBar(
        context,
        '请填写有效的接口地址（以 http:// 或 https:// 开头）',
        isError: true,
      );
      return;
    }
    if (model.isEmpty) {
      showZuoyetieSnackBar(context, '请填写模型 ID', isError: true);
      return;
    }
    Navigator.pop(
      context,
      AiProviderEntry(
        id: widget.initial?.id ?? IdGenerator.next(),
        name: name,
        baseUrl: base,
        apiKey: key,
        model: model,
        endpointPath: widget.isAsr ? _pathCtrl.text.trim() : '',
        enabled: _enabled,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final isEdit = widget.initial != null;
    final title = widget.isAsr
        ? (isEdit ? '编辑 ASR 语音接口' : '添加 ASR 语音接口')
        : (isEdit ? '编辑 OpenAI 兼容模型接口' : '添加 OpenAI 兼容模型接口');

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '常用服务商模板（点按快速填充地址与默认模型）：',
                style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: widget.isAsr
                    ? <Widget>[
                        ActionChip(
                          label: const Text('OpenAI Whisper'),
                          onPressed: () => _applyPreset(
                            name: 'OpenAI Whisper',
                            baseUrl: 'https://api.openai.com/v1',
                            model: 'whisper-1',
                            endpointPath: '/v1/audio/transcriptions',
                          ),
                        ),
                        ActionChip(
                          label: const Text('硅基流动 SenseVoice'),
                          onPressed: () => _applyPreset(
                            name: '硅基流动 ASR',
                            baseUrl: 'https://api.siliconflow.cn/v1',
                            model: 'FunAudioLLM/SenseVoiceSmall',
                            endpointPath: '/v1/audio/transcriptions',
                          ),
                        ),
                        ActionChip(
                          label: const Text('Groq Whisper'),
                          onPressed: () => _applyPreset(
                            name: 'Groq Whisper',
                            baseUrl: 'https://api.groq.com/openai/v1',
                            model: 'whisper-large-v3-turbo',
                            endpointPath: '/v1/audio/transcriptions',
                          ),
                        ),
                        ActionChip(
                          label: const Text('MiniMax ASR'),
                          onPressed: () => _applyPreset(
                            name: 'MiniMax ASR',
                            baseUrl: AppConstants.aiMiniMaxBase,
                            model: AppConstants.aiMiniMaxAsrModel,
                            endpointPath: '/v1/speech_to_text',
                          ),
                        ),
                      ]
                    : <Widget>[
                        ActionChip(
                          label: const Text('DeepSeek'),
                          onPressed: () => _applyPreset(
                            name: 'DeepSeek',
                            baseUrl: 'https://api.deepseek.com',
                            model: 'deepseek-chat',
                          ),
                        ),
                        ActionChip(
                          label: const Text('OpenAI'),
                          onPressed: () => _applyPreset(
                            name: 'OpenAI',
                            baseUrl: 'https://api.openai.com/v1',
                            model: 'gpt-4o-mini',
                          ),
                        ),
                        ActionChip(
                          label: const Text('硅基流动'),
                          onPressed: () => _applyPreset(
                            name: '硅基流动',
                            baseUrl: 'https://api.siliconflow.cn/v1',
                            model: 'Qwen/Qwen2.5-72B-Instruct',
                          ),
                        ),
                        ActionChip(
                          label: const Text('MiniMax'),
                          onPressed: () => _applyPreset(
                            name: 'MiniMax',
                            baseUrl: AppConstants.aiMiniMaxBase,
                            model: AppConstants.aiMiniMaxModel,
                          ),
                        ),
                        ActionChip(
                          label: const Text('Ollama 本地'),
                          onPressed: () => _applyPreset(
                            name: 'Ollama 本地',
                            baseUrl: 'http://127.0.0.1:11434/v1',
                            model: 'qwen2.5:7b',
                          ),
                        ),
                      ],
              ),
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('provider-name-field'),
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Provider 名称（备注）',
                  hintText: '例如：DeepSeek 主线路 / 备用中转',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('provider-base-field'),
                controller: _baseCtrl,
                decoration: const InputDecoration(
                  labelText: 'Base URL（OpenAI 兼容地址）*',
                  hintText: '例如：https://api.openai.com/v1',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('provider-key-field'),
                controller: _keyCtrl,
                obscureText: _obscureKey,
                decoration: InputDecoration(
                  labelText: 'API Key（密钥）*',
                  hintText: 'sk-...',
                  isDense: true,
                  suffixIcon: IconButton(
                    tooltip: _obscureKey ? '显示密钥' : '隐藏密钥',
                    onPressed: () => setState(() => _obscureKey = !_obscureKey),
                    icon: Icon(
                      _obscureKey
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 19,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('provider-model-field'),
                controller: _modelCtrl,
                decoration: InputDecoration(
                  labelText: '模型 ID *',
                  hintText: widget.isAsr
                      ? '例如：whisper-1 / FunAudioLLM/SenseVoiceSmall'
                      : '例如：deepseek-chat / gpt-4o-mini',
                  isDense: true,
                ),
              ),
              if (widget.isAsr) ...<Widget>[
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('provider-path-field'),
                  controller: _pathCtrl,
                  decoration: const InputDecoration(
                    labelText: '接口路径（可选，留空默认 /v1/audio/transcriptions）',
                    hintText: '/v1/audio/transcriptions 或 /v1/speech_to_text',
                    isDense: true,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('启用此接口'),
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const ValueKey('provider-save-btn'),
                    onPressed: _save,
                    child: const Text('保存接口'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionBox extends StatelessWidget {
  const _SectionBox({
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          Material(type: MaterialType.transparency, child: child),
        ],
      ),
    );
  }
}
