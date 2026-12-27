import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../application/providers/plugin_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/id_generator.dart';
import '../../../data/repositories/webdav_sync_repository.dart';
import '../../../domain/entities/central_control_models.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/plugin_models.dart';
import '../../common/modal_dialog_helper.dart';
import '../../common/zuoyetie_snackbar.dart';
import '../plugins/plugin_extension_host.dart';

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
  const CloudAiSettingsSection({
    super.key,
    this.aiOnly = false,
    this.onOpenCentralControl,
  });
  final bool aiOnly;
  final VoidCallback? onOpenCentralControl;

  @override
  ConsumerState<CloudAiSettingsSection> createState() =>
      _CloudAiSettingsSectionState();
}

class _CloudAiSettingsSectionState
    extends ConsumerState<CloudAiSettingsSection> {
  bool _busy = false;
  String _aiMsg = '';
  String _webdavMsg = '';
  bool _obscureAuthCode = true;
  bool _obscureWebdavPass = true;
  String _syncModeDraft = 'server';

  final TextEditingController _cloudUrlCtrl = TextEditingController();
  final TextEditingController _cloudAuthCtrl = TextEditingController();
  final TextEditingController _syncUrl = TextEditingController();
  final TextEditingController _syncCode = TextEditingController();
  final TextEditingController _webdavUrlCtrl = TextEditingController();
  final TextEditingController _webdavUserCtrl = TextEditingController();
  final TextEditingController _webdavPassCtrl = TextEditingController();
  final TextEditingController _webdavPathCtrl = TextEditingController();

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
    _syncModeDraft = db.sync.mode;
    _webdavUrlCtrl.text = db.sync.webdavUrl;
    _webdavUserCtrl.text = db.sync.webdavUsername;
    _webdavPassCtrl.text = db.sync.webdavPassword;
    _webdavPathCtrl.text = db.sync.webdavPath.isNotEmpty
        ? db.sync.webdavPath
        : '/zuoyetie/homework.json';
  }

  @override
  void dispose() {
    _cloudUrlCtrl.dispose();
    _cloudAuthCtrl.dispose();
    _syncUrl.dispose();
    _syncCode.dispose();
    _webdavUrlCtrl.dispose();
    _webdavUserCtrl.dispose();
    _webdavPassCtrl.dispose();
    _webdavPathCtrl.dispose();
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

  Future<void> _testLlm(AiConfig ai, {AiProviderEntry? singleProvider}) async {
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
      setState(() => _aiMsg = '');
      showZuoyetieSnackBar(
        context,
        'AI 服务连接已保存',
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
        cloudToken:
            url == ai.normalizedCloudServerUrl &&
                code == ai.cloudAuthCode.trim()
            ? ai.cloudToken
            : '',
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
            ? Map<String, dynamic>.from(decoded['ai'] as Map<dynamic, dynamic>)
            : Map<String, dynamic>.from(decoded);
        if (decoded['minimax'] is Map<dynamic, dynamic> &&
            aiSource['key'] == null &&
            aiSource['llmProviders'] == null) {
          final mm = decoded['minimax'] as Map<dynamic, dynamic>;
          aiSource['provider'] = 'minimax';
          aiSource['key'] = (mm['key'] ?? '').toString();
        }
        final parsedAi = AiConfig.fromJson(aiSource);
        final sameServer =
            parsedAi.cloudServerUrl.isEmpty ||
            parsedAi.normalizedCloudServerUrl == db.ai.normalizedCloudServerUrl;
        final sameCode =
            parsedAi.cloudAuthCode.isEmpty ||
            parsedAi.cloudAuthCode == db.ai.cloudAuthCode;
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
              : sameServer
              ? db.ai.cloudAuthCode
              : '',
          cloudToken: parsedAi.cloudToken.isNotEmpty
              ? parsedAi.cloudToken
              : sameServer && sameCode
              ? db.ai.cloudToken
              : '',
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
          showZuoyetieSnackBar(context, '未在 JSON 中找到 AI 配置', isError: true);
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
    final payload = const JsonEncoder.withIndent('  ')
        .convert(<String, dynamic>{'ai': db.ai.toJson()});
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

  Widget _buildCentralTakeoverCard({
    required CentralControlConfig control,
    required bool isAi,
    required HomeworkState hwState,
    required HomeworkController ctrl,
    required ZuoyetieTokens t,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      key: ValueKey(isAi ? 'central-takeover-ai' : 'central-takeover-sync'),
      elevation: 0,
      margin: EdgeInsets.zero,
      color: cs.primaryContainer.withValues(alpha: t.isDark ? 0.36 : 0.48),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: cs.primary.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: cs.primary,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    isAi ? Icons.auto_awesome_rounded : Icons.cloud_done_rounded,
                    color: cs.onPrimary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        isAi ? 'AI 服务已由集控中心自动接管' : '云同步服务已由集控中心自动接管',
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: cs.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '当前服务：${control.displayServiceTitle}（手动设置已锁定）',
                        style: TextStyle(
                          fontSize: 13,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(Icons.lock_rounded, size: 14, color: cs.primary),
                      const SizedBox(width: 4),
                      Text(
                        '集控托管',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: cs.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              isAi
                  ? (control.aiStatus.enabled
                        ? '语音转写（ASR: ${control.aiStatus.asrReady ? control.aiStatus.asrModel : '未启用'}）与作业整理模型（LLM: ${control.aiStatus.llmReady ? control.aiStatus.llmModel : '未启用'}）均由学校集控服务器统一代理。如需恢复自行配置，请先退出集控。'
                        : '集控服务器当前未开启云端 AI 服务。加入集控状态下不可手动填写个人接口，请联系管理员在集控后台开启 AI 代理。')
                  : '本机作业、科目与登记数据自动与集控班级「${control.className}」双向同步（当前状态：${hwState.syncStatusText}）。如需切换为 WebDAV 或自建同步服务器，请先退出集控。',
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: <Widget>[
                if (!isAi)
                  FilledButton.tonalIcon(
                    onPressed: hwState.syncStatus == SyncIndicatorStatus.syncing
                        ? null
                        : () => unawaited(ctrl.syncNow()),
                    icon: const Icon(Icons.sync_rounded, size: 18),
                    label: const Text('立即同步班级作业'),
                  ),
                if (widget.onOpenCentralControl != null)
                  FilledButton.icon(
                    onPressed: widget.onOpenCentralControl,
                    icon: const Icon(Icons.admin_panel_settings_rounded, size: 18),
                    label: const Text('前往集控中心'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _testWebDav(HomeworkDb db) async {
    final cfg = db.sync.copyWith(
      mode: 'webdav',
      webdavUrl: _webdavUrlCtrl.text.trim().replaceAll(RegExp(r'/+$'), ''),
      webdavUsername: _webdavUserCtrl.text.trim(),
      webdavPassword: _webdavPassCtrl.text,
      webdavPath: _webdavPathCtrl.text.trim(),
    );
    setState(() {
      _busy = true;
      _webdavMsg = '正在测试 WebDAV 连接...';
    });
    final repo = WebDavSyncRepository();
    try {
      final res = await repo.testConnection(cfg);
      if (mounted) {
        setState(() => _webdavMsg = res.message);
        showZuoyetieSnackBar(context, res.message, isError: !res.ok);
      }
    } finally {
      repo.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hwState = ref.watch(homeworkControllerProvider);
    final db = hwState.db;
    final ai = db.ai;
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final t = ZuoyetieTokens.of(context);

    // Automatic Central Control Takeover:
    // - Cloud Sync is always managed by Central Control when enrolled.
    // - AI is taken over when Central Control configures AI, disables AI Lab, or locks settings;
    //   otherwise allow local BYOK fallback so teachers are not stuck without AI.
    final centralAiManaged =
        !widget.aiOnly ||
        !db.control.effectivePolicy.allowAiLab ||
        db.control.effectivePolicy.lockSettings ||
        (db.control.aiStatus.enabled &&
            (db.control.aiStatus.llmReady || db.control.aiStatus.asrReady));
    if (db.control.isActive && centralAiManaged) {
      final card = _buildCentralTakeoverCard(
        control: db.control,
        isAi: widget.aiOnly,
        hwState: hwState,
        ctrl: ctrl,
        t: t,
      );
      if (!widget.aiOnly) return card;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SectionBox(
            title: 'AI 功能开关',
            child: Column(
              children: <Widget>[
                SwitchListTile(
                  key: const ValueKey('ai-settings-order-toggle'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('显示 AI 完成顺序建议'),
                  subtitle: const Text('在看板空余列展示 AI 推荐的作业完成顺序卡片'),
                  value: db.prefs.showAiOrder,
                  onChanged: (v) => unawaited(ctrl.setShowAiOrder(v)),
                ),
                SwitchListTile(
                  key: const ValueKey('ai-settings-auto-refresh-toggle'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('作业变化后自动刷新建议'),
                  subtitle: const Text('增改作业后后台静默更新推荐完成顺序'),
                  value: db.prefs.autoRefreshAiOrder,
                  onChanged: db.prefs.showAiOrder
                      ? (v) => unawaited(
                          ctrl.updatePrefs(
                            (p) => p.copyWith(autoRefreshAiOrder: v),
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          card,
        ],
      );
    }

    if (!widget.aiOnly) {
      final isWebDav = _syncModeDraft == 'webdav';
      final pluginSyncProviders = ref.watch(
        pluginControllerProvider.select((s) => s.syncProviders),
      );
      final pluginCtrl = ref.read(pluginControllerProvider.notifier);
      final builtInSync = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SectionBox(
            title: '同步行为',
            child: SwitchListTile(
              key: const ValueKey('settings-auto-sync-toggle'),
              contentPadding: EdgeInsets.zero,
              title: const Text('编辑作业后自动同步'),
              subtitle: const Text('每次增删改作业后自动防抖推送至云端，关闭后仅手动点击同步'),
              value: db.prefs.autoSyncOnEdit,
              onChanged: (v) => unawaited(
                ctrl.updatePrefs((p) => p.copyWith(autoSyncOnEdit: v)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const <ButtonSegment<String>>[
              ButtonSegment<String>(
                value: 'webdav',
                icon: Icon(Icons.cloud_queue_rounded, size: 18),
                label: Text('WebDAV 通用云同步'),
              ),
              ButtonSegment<String>(
                value: 'server',
                icon: Icon(Icons.dns_outlined, size: 18),
                label: Text('独立同步服务器'),
              ),
            ],
            selected: <String>{_syncModeDraft},
            onSelectionChanged: (next) {
              if (next.isNotEmpty) {
                setState(() {
                  _syncModeDraft = next.first;
                  _webdavMsg = '';
                });
              }
            },
          ),
          const SizedBox(height: 14),
          if (isWebDav)
            _SectionBox(
              title: 'WebDAV 通用云同步（坚果云 / Nextcloud / AList / NAS）',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    '支持任意标准 WebDAV 服务，自动进行三方安全合并同步，无需部署专用服务端。',
                    style: TextStyle(fontSize: 13, color: t.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('webdav-url-input'),
                    controller: _webdavUrlCtrl,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.cloud_outlined),
                      labelText: 'WebDAV 服务器地址',
                      hintText: '例如：https://dav.jianguoyun.com/dav',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          key: const ValueKey('webdav-user-input'),
                          controller: _webdavUserCtrl,
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.person_outline_rounded),
                            labelText: '用户名 / 账号',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('webdav-pass-input'),
                          controller: _webdavPassCtrl,
                          obscureText: _obscureWebdavPass,
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.key_rounded),
                            labelText: '密码 / 应用专用密码',
                            isDense: true,
                            suffixIcon: IconButton(
                              onPressed: () => setState(
                                () => _obscureWebdavPass = !_obscureWebdavPass,
                              ),
                              icon: Icon(
                                _obscureWebdavPass
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('webdav-path-input'),
                    controller: _webdavPathCtrl,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.folder_outlined),
                      labelText: '远端同步文件路径',
                      hintText: '/zuoyetie/homework.json',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      FilledButton.icon(
                        key: const ValueKey('webdav-connect-btn'),
                        icon: const Icon(Icons.sync_rounded),
                        label: const Text('连接并同步 WebDAV'),
                        onPressed:
                            hwState.syncStatus == SyncIndicatorStatus.syncing ||
                                _busy
                            ? null
                            : () async {
                                final url = _webdavUrlCtrl.text
                                    .trim()
                                    .replaceAll(RegExp(r'/+$'), '');
                                final path = WebDavSyncRepository
                                    .normalizeRemotePath(_webdavPathCtrl.text);
                                final config = db.sync.copyWith(
                                  on: 1,
                                  mode: 'webdav',
                                  webdavUrl: url,
                                  webdavUsername: _webdavUserCtrl.text.trim(),
                                  webdavPassword: _webdavPassCtrl.text,
                                  webdavPath: path,
                                  baseline:
                                      db.sync.mode == 'webdav' &&
                                          db.sync.webdavUrl == url &&
                                          db.sync.webdavPath == path
                                      ? db.sync.baseline
                                      : const <String, dynamic>{},
                                );
                                if (!config.isWebDavConfigured) {
                                  showZuoyetieSnackBar(
                                    context,
                                    '请填写有效的 WebDAV 地址（以 http:// 或 https:// 开头）',
                                    isError: true,
                                  );
                                  return;
                                }
                                await ctrl.updateSyncConfig(config);
                              },
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : () => unawaited(_testWebDav(db)),
                        icon: const Icon(Icons.bolt_rounded, size: 17),
                        label: const Text('测试连接'),
                      ),
                      if (db.sync.enabled && db.sync.isWebDavMode)
                        TextButton(
                          onPressed: () => unawaited(
                            ctrl.updateSyncConfig(db.sync.copyWith(on: 0)),
                          ),
                          child: const Text('暂停同步'),
                        ),
                      Text(
                        _webdavMsg.isNotEmpty
                            ? _webdavMsg
                            : (hwState.syncStatus == SyncIndicatorStatus.error
                                  ? db.sync.lastMsg
                                  : hwState.syncStatusText),
                        style: TextStyle(fontSize: 12.5, color: t.onSurfaceVariant),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else
            _SectionBox(
              title: '连接独立同步服务器',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('适用于独立单班同步；如需全校多班集控管理，请前往「集控中心」。'),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _syncUrl,
                    onChanged: (_) {
                      if (_syncCode.text == db.sync.authCode) {
                        _syncCode.clear();
                      }
                    },
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.dns_outlined),
                      labelText: '服务端地址',
                      hintText: 'https://homework.example.org',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _syncCode,
                    obscureText: true,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.key_rounded),
                      labelText: '授权码',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.icon(
                        icon: const Icon(Icons.sync),
                        label: const Text('连接并同步'),
                        onPressed:
                            hwState.syncStatus == SyncIndicatorStatus.syncing
                            ? null
                            : () async {
                                final url = _syncUrl.text.trim().replaceAll(
                                  RegExp(r'/+$'),
                                  '',
                                );
                                final code = _syncCode.text.trim();
                                final config = db.sync.copyWith(
                                  mode: 'server',
                                  serverUrl: url,
                                  authCode: code,
                                  on: 1,
                                  baseline:
                                      db.sync.mode == 'server' &&
                                          db.sync.serverUrl == url &&
                                          db.sync.authCode == code
                                      ? db.sync.baseline
                                      : const {},
                                );
                                if (!config.isConfigured) {
                                  showZuoyetieSnackBar(
                                    context,
                                    '请填写完整 HTTPS 地址和授权码',
                                    isError: true,
                                  );
                                  return;
                                }
                                await ctrl.updateSyncConfig(config);
                              },
                      ),
                      if (db.sync.enabled && !db.sync.isWebDavMode)
                        TextButton(
                          onPressed: () =>
                              ctrl.updateSyncConfig(db.sync.copyWith(on: 0)),
                          child: const Text('暂停同步'),
                        ),
                      Text(
                        hwState.syncStatus == SyncIndicatorStatus.error
                            ? db.sync.lastMsg
                            : hwState.syncStatusText,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text('还没有服务端？'),
                    children: [
                      SelectableText(
                        '部署指南  https://github.com/cyychenyiyicyy/zuoyetie-server',
                      ),
                      SizedBox(height: 12),
                    ],
                  ),
                ],
              ),
            ),
          if (pluginSyncProviders.isNotEmpty) ...<Widget>[
            const SizedBox(height: 14),
            _SectionBox(
              title: '插件自定义远程连接 / 同步引擎',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    '以下同步引擎由已启用且获高级授权的插件提供，可直接连接您的自定义服务器完成双向同步。',
                    style: TextStyle(fontSize: 12.5, color: t.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  for (final entry in pluginSyncProviders) ...<Widget>[
                    Container(
                      key: ValueKey<String>(
                        'plugin-sync-provider-${entry.providerKey}',
                      ),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: t.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: t.outlineVariant.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Icon(
                                resolvePluginIcon(entry.spec.icon),
                                size: 20,
                                color: t.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${entry.spec.name} · ${entry.plugin.name}',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: t.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (entry.spec.description.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 4),
                            Text(
                              entry.spec.description,
                              style: TextStyle(
                                fontSize: 12,
                                color: t.onSurfaceVariant,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: <Widget>[
                              OutlinedButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () async {
                                        setState(() => _busy = true);
                                        try {
                                          final res = await pluginCtrl
                                              .runSyncProvider(
                                                entry: entry,
                                                operation: 'test',
                                                db: db,
                                                activeDate: hwState.activeDate,
                                              );
                                          if (context.mounted) {
                                            showZuoyetieSnackBar(
                                              context,
                                              res.notice ??
                                                  (res.isError
                                                      ? '连接测试失败'
                                                      : '连接测试成功'),
                                              isError: res.isError,
                                            );
                                          }
                                        } finally {
                                          if (mounted) {
                                            setState(() => _busy = false);
                                          }
                                        }
                                      },
                                icon: const Icon(Icons.wifi_tethering_rounded, size: 16),
                                label: const Text('测试连接'),
                              ),
                              FilledButton.tonalIcon(
                                onPressed: _busy
                                    ? null
                                    : () async {
                                        setState(() => _busy = true);
                                        try {
                                          final res = await pluginCtrl
                                              .runSyncProvider(
                                                entry: entry,
                                                operation: 'push',
                                                db: db,
                                                activeDate: hwState.activeDate,
                                              );
                                          if (context.mounted) {
                                            showZuoyetieSnackBar(
                                              context,
                                              res.notice ??
                                                  (res.isError
                                                      ? '推送失败'
                                                      : '已推送作业到自定义服务端'),
                                              isError: res.isError,
                                            );
                                          }
                                        } finally {
                                          if (mounted) {
                                            setState(() => _busy = false);
                                          }
                                        }
                                      },
                                icon: const Icon(Icons.cloud_upload_outlined, size: 16),
                                label: const Text('推送到远端'),
                              ),
                              FilledButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () async {
                                        setState(() => _busy = true);
                                        try {
                                          final res = await pluginCtrl
                                              .runSyncProvider(
                                                entry: entry,
                                                operation: 'pull',
                                                db: db,
                                                activeDate: hwState.activeDate,
                                              );
                                          if (context.mounted) {
                                            showZuoyetieSnackBar(
                                              context,
                                              res.notice ??
                                                  (res.isError
                                                      ? '拉取失败'
                                                      : '已从自定义服务端拉取同步'),
                                              isError: res.isError,
                                            );
                                          }
                                        } finally {
                                          if (mounted) {
                                            setState(() => _busy = false);
                                          }
                                        }
                                      },
                                icon: const Icon(Icons.cloud_download_outlined, size: 16),
                                label: const Text('从远端拉取'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
      return PluginOverrideHost(
        target: 'syncPanel',
        fallback: builtInSync,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SectionBox(
          title: 'AI 功能开关',
          child: Column(
            children: <Widget>[
              SwitchListTile(
                key: const ValueKey('ai-settings-order-toggle'),
                contentPadding: EdgeInsets.zero,
                title: const Text('显示 AI 完成顺序建议'),
                subtitle: const Text('根据当日作业量自动推荐完成顺序，关闭后不再显示也不再生成'),
                value: db.prefs.showAiOrder,
                onChanged: (v) => unawaited(ctrl.setShowAiOrder(v)),
              ),
              SwitchListTile(
                key: const ValueKey('ai-settings-auto-refresh-toggle'),
                contentPadding: EdgeInsets.zero,
                title: const Text('作业变化后自动刷新建议'),
                subtitle: const Text('增改作业后自动在后台更新完成顺序建议'),
                value: db.prefs.autoRefreshAiOrder,
                onChanged: db.prefs.showAiOrder
                    ? (v) => unawaited(
                        ctrl.updatePrefs(
                          (p) => p.copyWith(autoRefreshAiOrder: v),
                        ),
                      )
                    : null,
              ),
              SwitchListTile(
                key: const ValueKey('ai-settings-speech-toggle'),
                contentPadding: EdgeInsets.zero,
                title: const Text('启用语音录入与课堂 AI 识别'),
                subtitle: const Text('允许在快捷录入与 AI 识别室中使用语音转写功能'),
                value: ai.speechEnabled,
                onChanged: (v) => unawaited(
                  ctrl.updateAiConfig(ai.copyWith(speech: v ? 1 : 0)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Two-Scheme Selector Cards
        Row(
          children: <Widget>[
            Expanded(
              child: _SchemeOptionCard(
                key: const ValueKey('ai-scheme-providers'),
                icon: Icons.hub_rounded,
                title: '自配接口',
                subtitle: '分别配置语音和模型',
                selected: !ai.isCloudMode,
                onTap: () => _switchMode(ai, 'providers'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _SchemeOptionCard(
                key: const ValueKey('ai-scheme-cloud'),
                icon: Icons.cloud_done_rounded,
                title: '使用服务端',
                subtitle: '使用地址和授权码',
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

        if (_aiMsg.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_aiMsg, style: TextStyle(color: t.onSurfaceVariant)),
          ),
        ExpansionTile(
          title: const Text('更多选项'),
          subtitle: const Text('输入框语音按钮、配置导入与导出'),
          children: [
            if (ai.isCloudMode)
              ListTile(
                key: const ValueKey('cloud-activate-btn'),
                title: Text(ai.cloudToken.trim().isEmpty ? '授权码激活' : '重新激活'),
                subtitle: const Text('仅在服务端要求换取令牌时使用'),
                trailing: const Icon(Icons.vpn_key_outlined),
                onTap: _busy ? null : () => _activateCloudServer(ai),
              ),
            SwitchListTile(
              title: const Text('在输入框显示麦克风'),
              value: ai.speechEnabled,
              onChanged: (v) =>
                  ctrl.updateAiConfig(ai.copyWith(speech: v ? 1 : 0)),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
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
          ],
        ),
      ],
    );
  }

  Widget _buildProvidersPanel(AiConfig ai, ZuoyetieTokens t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // ASR Multi-Provider List
        _SectionBox(
          title: '语音识别',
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
            emptyHint: '长按「添加作业」说话，松开后转成文字。',
            t: t,
          ),
        ),
        const SizedBox(height: 12),
        // LLM Multi-Provider List
        _SectionBox(
          title: '作业整理',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              OutlinedButton.icon(
                onPressed: _busy || ai.activeLlmProviders.isEmpty
                    ? null
                    : () => _testLlm(ai),
                icon: const Icon(Icons.bolt_rounded, size: 16),
                label: const Text('测试'),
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
            emptyHint: '自动拆分科目、作业内容和截止时间。',
            t: t,
          ),
        ),
        const SizedBox(height: 12),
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
      return Text(
        emptyHint,
        style: TextStyle(fontSize: 13, color: t.onSurfaceVariant),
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
                ? () => _moveProvider(ai: ai, isAsr: isAsr, index: i, delta: -1)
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
    final sync = ref.watch(homeworkControllerProvider).db.sync;
    final ready = ai.isReady('llm');
    final hasToken = ai.cloudToken.trim().isNotEmpty;
    return _SectionBox(
      title: 'AI 服务连接',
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
            '录音和识别内容会发送到此服务端。请确认已启用 AI 服务。',
            style: TextStyle(fontSize: 13, color: t.onSurfaceVariant),
          ),
          if (sync.isConfigured)
            TextButton.icon(
              onPressed: () {
                _cloudUrlCtrl.text = sync.serverUrl;
                _cloudAuthCtrl.text = sync.authCode;
              },
              icon: const Icon(Icons.content_copy_rounded, size: 16),
              label: const Text('填入作业同步的地址和授权码'),
            ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('cloud-server-url'),
            controller: _cloudUrlCtrl,
            onChanged: (_) {
              if (_cloudAuthCtrl.text == ai.cloudAuthCode ||
                  _cloudAuthCtrl.text == sync.authCode) {
                _cloudAuthCtrl.clear();
              }
            },
            decoration: const InputDecoration(
              labelText: '服务端地址',
              hintText: 'https://homework.example.org',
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
              labelText: '授权码',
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
              FilledButton(
                key: const ValueKey('cloud-save-btn'),
                onPressed: _busy ? null : () => _saveCloudServer(ai),
                child: const Text('保存配置'),
              ),

              OutlinedButton(
                onPressed: _busy ? null : () => _checkCloudHealth(ai),
                child: const Text('测试连接'),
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
                            setState(() => _aiMsg = 'AI 服务连接已清除');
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
            icon: Icon(Icons.delete_outline_rounded, size: 18, color: t.error),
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
  const _SectionBox({required this.title, required this.child, this.trailing});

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
