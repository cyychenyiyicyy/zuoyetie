import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/desktop_shell_controller.dart';
import '../../../application/providers/homework_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/bubble_themes.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/update_manifest.dart';
import 'background_market_dialog.dart';
import 'share_preview_dialog.dart';

/// Complete 4-tab MD3 NavigationRail Settings Dialog:
/// 0: 显示与外观 | 1: 学科与作业本 | 2: 云同步与 AI | 3: 数据管理
class SettingsDialog extends ConsumerStatefulWidget {
  const SettingsDialog({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  ConsumerState<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends ConsumerState<SettingsDialog> {
  late int _tab;
  String _selectedSubjectId = kSubjects.first.id;
  bool _busy = false;
  String _aiMsg = '';
  UpdateCheckResult? _updateResult;

  final TextEditingController _newBookCtrl = TextEditingController();
  final TextEditingController _newWordCtrl = TextEditingController();
  final TextEditingController _activationCodeCtrl = TextEditingController();
  final TextEditingController _apiKeyCtrl = TextEditingController();
  final TextEditingController _customBaseCtrl = TextEditingController();
  final TextEditingController _customModelCtrl = TextEditingController();
  final TextEditingController _giteeOwnerCtrl = TextEditingController();
  final TextEditingController _giteeRepoCtrl = TextEditingController();
  final TextEditingController _giteeTokenCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 3);
    final db = ref.read(homeworkControllerProvider).db;
    _apiKeyCtrl.text = db.ai.key;
    _customBaseCtrl.text = db.ai.base;
    _customModelCtrl.text = db.ai.model;
    _giteeOwnerCtrl.text = db.sync.owner;
    _giteeRepoCtrl.text = db.sync.repo;
    _giteeTokenCtrl.text = db.sync.token;
  }

  @override
  void dispose() {
    _newBookCtrl.dispose();
    _newWordCtrl.dispose();
    _activationCodeCtrl.dispose();
    _apiKeyCtrl.dispose();
    _customBaseCtrl.dispose();
    _customModelCtrl.dispose();
    _giteeOwnerCtrl.dispose();
    _giteeRepoCtrl.dispose();
    _giteeTokenCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hwState = ref.watch(homeworkControllerProvider);
    final t = ZuoyetieTokens.of(context);

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960, maxHeight: 740),
        child: Row(
          children: <Widget>[
            // Left MD3 NavigationRail
            Container(
              width: 196,
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
              decoration: BoxDecoration(
                color: t.surfaceContainer,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(28),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      '${AppConstants.appName}设置',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: t.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _RailTab(
                    icon: Icons.palette_rounded,
                    label: '显示与外观',
                    selected: _tab == 0,
                    onTap: () => setState(() => _tab = 0),
                  ),
                  _RailTab(
                    icon: Icons.menu_book_rounded,
                    label: '学科与作业本',
                    selected: _tab == 1,
                    onTap: () => setState(() => _tab = 1),
                  ),
                  _RailTab(
                    icon: Icons.cloud_sync_rounded,
                    label: '云同步与 AI',
                    selected: _tab == 2,
                    onTap: () => setState(() => _tab = 2),
                  ),
                  _RailTab(
                    icon: Icons.storage_rounded,
                    label: '数据管理',
                    selected: _tab == 3,
                    onTap: () => setState(() => _tab = 3),
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      'Flutter 原生版\nv${AppConstants.appVersion}',
                      style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),

            // Right Detail Pane
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          const <String>[
                            '显示与外观',
                            '学科与作业本',
                            '云同步与 AI',
                            '数据管理',
                          ][_tab],
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: t.onSurface,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Expanded(
                      child: SingleChildScrollView(
                        child: switch (_tab) {
                          0 => _buildDisplayTab(hwState.db, t),
                          1 => _buildSubjectTab(hwState.db, t),
                          2 => _buildSyncAiTab(hwState.db, t),
                          _ => _buildDataTab(hwState, t),
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- Tab 0: Display & Appearance ----------------

  Widget _buildDisplayTab(HomeworkDb db, ZuoyetieTokens t) {
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final shellCtrl = ref.read(desktopShellControllerProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text('界面主题', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            _ThemePreviewCard(
              id: 'winter',
              title: '冬日初雪',
              subtitle: '清透冰蓝 + 轻雪氛围',
              bg: ZuoyetieTokens.winter.surface,
              accent: ZuoyetieTokens.winter.primary,
              selected: db.prefs.theme == 'winter',
              onTap: () => ctrl.setTheme('winter'),
            ),
            const SizedBox(width: 12),
            _ThemePreviewCard(
              id: 'light',
              title: '白板',
              subtitle: '日间高对比护眼绿',
              bg: ZuoyetieTokens.light.surface,
              accent: ZuoyetieTokens.light.primary,
              selected: db.prefs.theme == 'light',
              onTap: () => ctrl.setTheme('light'),
            ),
            const SizedBox(width: 12),
            _ThemePreviewCard(
              id: 'dark',
              title: '黑板',
              subtitle: '教室低眩光深色板面',
              bg: ZuoyetieTokens.dark.surface,
              accent: ZuoyetieTokens.dark.primary,
              selected: db.prefs.theme == 'dark',
              onTap: () => ctrl.setTheme('dark'),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SwitchListTile(
          title: const Text('冬日飘雪动画'),
          subtitle: const Text('仅在「冬日初雪」主题下生效，自动限帧 ~30fps 低占用'),
          value: db.prefs.snowEnabled,
          onChanged: ctrl.setSnowEnabled,
        ),
        const Divider(),
        ListTile(
          title: Text('整屏字号（${(db.prefs.scale * 100).round()}%）'),
          subtitle: Slider(
            value: db.prefs.scale,
            min: AppConstants.minScale,
            max: AppConstants.maxScale,
            divisions: 50,
            onChanged: ctrl.setZoomScale,
          ),
          trailing: TextButton(
            onPressed: () => ctrl.setZoomScale(AppConstants.defaultScale),
            child: const Text('恢复 100%'),
          ),
        ),
        const Divider(),
        ListTile(
          leading: Icon(Icons.picture_in_picture_alt_rounded, color: t.primary),
          title: const Text('切换小窗置顶模式'),
          subtitle: const Text('单窗无缝变形为紧凑置顶浮窗，跨平台零崩'),
          trailing: FilledButton.tonal(
            onPressed: () {
              Navigator.of(context).pop();
              shellCtrl.toggleMiniMode();
            },
            child: const Text('打开小窗'),
          ),
        ),
      ],
    );
  }

  // ---------------- Tab 1: Subjects, Books & Quick Words ----------------

  Widget _buildSubjectTab(HomeworkDb db, ZuoyetieTokens t) {
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final sub = subjectById(_selectedSubjectId)!;
    final books = List<BookEntry>.from(db.booksOf(_selectedSubjectId));
    final words = List<String>.from(db.wordsOf(_selectedSubjectId));
    final bgCfg = db.cardBg[_selectedSubjectId];
    final bubbleSpec =
        (bgCfg?.enabled ?? false) ? kBubbleThemeMap[bgCfg!.theme] : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // 5x2 Subject Picker
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final s in kSubjects)
              ChoiceChip(
                avatar: Icon(s.icon, size: 16, color: s.accentForTheme(t.themeId)),
                label: Text(s.name),
                selected: s.id == _selectedSubjectId,
                onSelected: (_) => setState(() => _selectedSubjectId = s.id),
              ),
          ],
        ),
        const SizedBox(height: 16),

        // Bubble theme preview + open market
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: t.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.auto_fix_high_rounded,
                  color: sub.accentForTheme(t.themeId)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${sub.name}卡片气泡主题：${bubbleSpec == null ? '素卡（默认）' : '${bubbleSpec.name} · ${bubbleSpec.mascotName}'}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '可为每个科目单独挑选 20 套主题气泡与贴纸',
                      style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              FilledButton.tonal(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => BackgroundMarketDialog(
                    subject: sub,
                    currentThemeId: bgCfg?.theme,
                    onSelectTheme: (themeId) =>
                        ctrl.setCardBackground(sub.id, themeId),
                  ),
                ),
                child: const Text('打开背景市场'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Books CRUD
        Row(
          children: <Widget>[
            Text('${sub.name}作业本（${books.length}）',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const Spacer(),
            TextButton(
              onPressed: ctrl.resetDefaultBooks,
              child: const Text('恢复全部默认作业本'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < books.length; i++)
          ListTile(
            dense: true,
            title: Text(books[i].name),
            leading: ActionChip(
              label: Text(books[i].kind == BookKind.lesson ? '课时' : '页码'),
              onPressed: () {
                books[i] = books[i].copyWith(
                  kind: books[i].kind == BookKind.lesson
                      ? BookKind.page
                      : BookKind.lesson,
                );
                ctrl.setSubjectBooks(sub.id, books);
              },
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (i > 0)
                  IconButton(
                    tooltip: '上移',
                    icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                    onPressed: () {
                      final tmp = books.removeAt(i);
                      books.insert(i - 1, tmp);
                      ctrl.setSubjectBooks(sub.id, books);
                    },
                  ),
                IconButton(
                  tooltip: '删除',
                  icon: Icon(Icons.delete_outline_rounded,
                      size: 18, color: books.length > 1 ? t.error : t.outline),
                  onPressed: books.length <= 1
                      ? null
                      : () {
                          books.removeAt(i);
                          ctrl.setSubjectBooks(sub.id, books);
                        },
                ),
              ],
            ),
          ),
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _newBookCtrl,
                decoration: const InputDecoration(
                  hintText: '新增作业本名称（如：错题本）',
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(
              onPressed: () {
                final name = _newBookCtrl.text.trim();
                if (name.isEmpty) return;
                books.add(BookEntry(name: name, kind: BookKind.page));
                ctrl.setSubjectBooks(sub.id, books);
                _newBookCtrl.clear();
              },
              child: const Text('添加作业本'),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // Quick Words CRUD
        Text('${sub.name}高频任务词（${words.length}）',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (var i = 0; i < words.length; i++)
              InputChip(
                label: Text(words[i]),
                onDeleted: () {
                  words.removeAt(i);
                  ctrl.setSubjectWords(sub.id, words);
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _newWordCtrl,
                decoration: const InputDecoration(
                  hintText: '新增任务词（如：背古诗 / 听写）',
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(
              onPressed: () {
                final w = _newWordCtrl.text.trim();
                if (w.isEmpty || words.contains(w)) return;
                words.add(w);
                ctrl.setSubjectWords(sub.id, words);
                _newWordCtrl.clear();
              },
              child: const Text('添加任务词'),
            ),
          ],
        ),
      ],
    );
  }

  // ---------------- Tab 2: Cloud Sync, TieCloud AI & Updates ----------------

  Widget _buildSyncAiTab(HomeworkDb db, ZuoyetieTokens t) {
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final aiRepo = ref.read(aiServiceRepositoryProvider);
    final updateRepo = ref.read(updateRepositoryProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // One-click import config JSON
        Row(
          children: <Widget>[
            const Text('快捷配置导入', style: TextStyle(fontWeight: FontWeight.w700)),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: _importConfigFile,
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: const Text('导入云同步/AI 配置文件 (.json)'),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // TieCloud 6-digit Activation
        _SectionCard(
          title: '贴云授权（内置 DeepSeek ASR + LLM）',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                db.ai.cloudToken.isNotEmpty
                    ? '当前状态：已激活贴云授权'
                    : '当前状态：未激活（输入 6 位产品授权码即可一键使用）',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: db.ai.cloudToken.isNotEmpty
                      ? const Color(0xFF2E9E5B)
                      : t.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _activationCodeCtrl,
                      maxLength: 6,
                      decoration: const InputDecoration(
                        labelText: '6 位数字授权码',
                        counterText: '',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() {
                              _busy = true;
                              _aiMsg = '正在激活贴云...';
                            });
                            try {
                              final token = await aiRepo.activateTieCloud(
                                _activationCodeCtrl.text,
                              );
                              await ctrl.updateAiConfig(
                                db.ai.copyWith(cloudToken: token),
                              );
                              await aiRepo.fetchTieCloudHealth();
                              setState(() => _aiMsg = '贴云激活成功');
                            } catch (e) {
                              setState(() => _aiMsg = '$e');
                            } finally {
                              if (mounted) setState(() => _busy = false);
                            }
                          },
                    child: Text(db.ai.cloudToken.isNotEmpty ? '重新激活' : '激活贴云'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // ASR & LLM Provider Routing + BYOK Key
        _SectionCard(
          title: '语音识别（ASR）与大语言模型（LLM）选型',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const SizedBox(width: 96, child: Text('语音识别：')),
                  DropdownButton<String>(
                    value: db.ai.asrProvider,
                    items: const <DropdownMenuItem<String>>[
                      DropdownMenuItem(value: 'cloud', child: Text('贴云（DeepSeek ASR）')),
                      DropdownMenuItem(value: 'minimax', child: Text('MiniMax (BYOK)')),
                      DropdownMenuItem(value: 'custom', child: Text('自定义兼容接口')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        ctrl.updateAiConfig(db.ai.copyWith(asrProvider: v));
                      }
                    },
                  ),
                ],
              ),
              Row(
                children: <Widget>[
                  const SizedBox(width: 96, child: Text('大语言模型：')),
                  DropdownButton<String>(
                    value: db.ai.llmProvider,
                    items: const <DropdownMenuItem<String>>[
                      DropdownMenuItem(value: 'cloud', child: Text('贴云内置模型')),
                      DropdownMenuItem(value: 'minimax', child: Text('MiniMax (BYOK)')),
                      DropdownMenuItem(value: 'custom', child: Text('自定义 OpenAI 兼容')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        ctrl.updateAiConfig(db.ai.copyWith(llmProvider: v));
                      }
                    },
                  ),
                ],
              ),
              if (db.ai.asrProvider != 'cloud' ||
                  db.ai.llmProvider != 'cloud') ...<Widget>[
                const SizedBox(height: 10),
                TextField(
                  controller: _apiKeyCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'BYOK API Key（MiniMax / 自定义）',
                    isDense: true,
                  ),
                ),
                if (db.ai.asrProvider == 'custom' ||
                    db.ai.llmProvider == 'custom') ...<Widget>[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _customBaseCtrl,
                    decoration: const InputDecoration(
                      labelText: '自定义 Base URL（不含末尾斜杠）',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _customModelCtrl,
                    decoration: const InputDecoration(
                      labelText: '自定义模型 ID',
                      isDense: true,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    FilledButton.tonal(
                      onPressed: () => ctrl.updateAiConfig(db.ai.copyWith(
                        key: _apiKeyCtrl.text.trim(),
                        base: _customBaseCtrl.text.trim(),
                        model: _customModelCtrl.text.trim(),
                      )),
                      child: const Text('保存 API 配置'),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () {
                        _apiKeyCtrl.clear();
                        ctrl.updateAiConfig(db.ai.copyWith(key: ''));
                      },
                      child: const Text('清除 Key'),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() {
                              _busy = true;
                              _aiMsg = '正在测试模型连通性...';
                            });
                            try {
                              final r = await aiRepo.testLlmConnection(db.ai);
                              setState(() => _aiMsg = '连接正常：$r');
                            } catch (e) {
                              setState(() => _aiMsg = '连接失败：$e');
                            } finally {
                              if (mounted) setState(() => _busy = false);
                            }
                          },
                    child: const Text('测试模型连接'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _aiMsg,
                      style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('全局输入框语音输入按钮'),
                subtitle: const Text('开启后在录入弹窗的输入框右侧显示麦克风按钮'),
                value: db.ai.speechEnabled,
                onChanged: (v) =>
                    ctrl.updateAiConfig(db.ai.copyWith(speech: v ? 1 : 0)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Gitee Cloud Sync
        _SectionCard(
          title: 'Gitee 作业云同步（与网页版完全互通）',
          child: Column(
            children: <Widget>[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('开启自动云同步（改动 5 分钟防抖上传 + 每日快照）'),
                value: db.sync.enabled,
                onChanged: (v) =>
                    ctrl.updateSyncConfig(db.sync.copyWith(on: v ? 1 : 0)),
              ),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _giteeOwnerCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Gitee 用户名 (owner)',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _giteeRepoCtrl,
                      decoration: const InputDecoration(
                        labelText: '仓库名 (repo)',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _giteeTokenCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Gitee Personal Access Token',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  FilledButton.tonal(
                    onPressed: () => ctrl.updateSyncConfig(db.sync.copyWith(
                      owner: _giteeOwnerCtrl.text.trim(),
                      repo: _giteeRepoCtrl.text.trim(),
                      token: _giteeTokenCtrl.text.trim(),
                    )),
                    child: const Text('保存配置'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () async {
                      final r = await ctrl.syncDownloadNow();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(r.message)),
                        );
                      }
                    },
                    child: const Text('从云端恢复（合并）'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () async {
                      final r = await ctrl.syncUploadNow();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(r.message)),
                        );
                      }
                    },
                    child: const Text('立即上传'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Signed Update + Hot Data Sync
        _SectionCard(
          title: '应用更新与云端数据热更（Ed25519 验签）',
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      '当前版本：v${AppConstants.appVersion}（独立原生版）',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      _updateResult?.message ?? '支持整包签名版本检测，及教材目录/模板云端热更',
                      style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              FilledButton.tonal(
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        final res = await updateRepo.checkForUpdates();
                        if (mounted) {
                          setState(() {
                            _updateResult = res;
                            _busy = false;
                          });
                        }
                      },
                child: const Text('检查更新'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------- Tab 3: Data Management ----------------

  Widget _buildDataTab(HomeworkState hwState, ZuoyetieTokens t) {
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final shellCtrl = ref.read(desktopShellControllerProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ListTile(
          leading: const Icon(Icons.download_rounded),
          title: const Text('导出全部作业（JSON 备份）'),
          subtitle: const Text('自动脱敏，不包含云同步 Token 与 AI 密钥'),
          trailing: FilledButton.tonal(
            onPressed: () => _saveTextFile(
              suggestedName: '作业数据-${hwState.activeDate}.json',
              ext: 'json',
              content: ctrl.exportAllJson(),
            ),
            child: const Text('导出 JSON'),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.upload_rounded),
          title: const Text('从文件导入作业（安全合并）'),
          subtitle: const Text('兼容旧版 ClassTool / 作业贴 data.json，仅增量追加不覆盖'),
          trailing: FilledButton.tonal(
            onPressed: _importHomeworkJson,
            child: const Text('选择文件'),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.description_rounded),
          title: const Text('导出当日作业为 Markdown 文本'),
          trailing: FilledButton.tonal(
            onPressed: () => _saveTextFile(
              suggestedName: '作业-${hwState.activeDate}.md',
              ext: 'md',
              content: ctrl.exportMarkdownForActiveDate(),
            ),
            child: const Text('导出文本'),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.image_rounded),
          title: const Text('导出当日高清 PNG 分享图'),
          subtitle: const Text('原生 RepaintBoundary 2x 高清渲染，可直接发班级群'),
          trailing: FilledButton.tonal(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => SharePreviewDialog(
                db: hwState.db,
                activeDate: hwState.activeDate,
              ),
            ),
            child: const Text('预览导出'),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.folder_open_rounded),
          title: const Text('打开本地数据目录'),
          trailing: OutlinedButton(
            onPressed: shellCtrl.openDataDirectory,
            child: const Text('打开文件夹'),
          ),
        ),
        const Divider(height: 28),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: t.errorContainer.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.warning_amber_rounded, color: t.error),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('危险操作：抹掉全部数据',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    Text('清空本地所有日期的作业记录与自定义设置，操作不可恢复',
                        style: TextStyle(fontSize: 12)),
                  ],
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: t.error,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('确认抹掉全部数据？'),
                      content: const Text('建议先导出 JSON 备份。确定要重置全部本地数据吗？'),
                      actions: <Widget>[
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.of(ctx).pop(true),
                          child: const Text('确认抹掉'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await ctrl.wipeAllData();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('已重置全部本地数据')),
                      );
                    }
                  }
                },
                child: const Text('抹掉全部'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _saveTextFile({
    required String suggestedName,
    required String ext,
    required String content,
  }) async {
    final loc = await getSaveLocation(
      suggestedName: suggestedName,
      acceptedTypeGroups: <XTypeGroup>[
        XTypeGroup(label: ext.toUpperCase(), extensions: <String>[ext]),
      ],
    );
    if (loc == null) return;
    await File(loc.path).writeAsString(content, flush: true);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已保存：${loc.path}')),
      );
    }
  }

  Future<void> _importHomeworkJson() async {
    final file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[
        XTypeGroup(label: 'JSON', extensions: <String>['json']),
      ],
    );
    if (file == null) return;
    try {
      final raw = await file.readAsString();
      await ref.read(homeworkControllerProvider.notifier).importJsonData(raw);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已成功导入并合并作业数据')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导入失败：$e')),
        );
      }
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
      final map = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final ctrl = ref.read(homeworkControllerProvider.notifier);
      final db = ref.read(homeworkControllerProvider).db;
      if (map['owner'] != null && map['repo'] != null) {
        final nextSync = SyncConfig.fromJson(map).copyWith(on: 1);
        await ctrl.updateSyncConfig(nextSync);
        _giteeOwnerCtrl.text = nextSync.owner;
        _giteeRepoCtrl.text = nextSync.repo;
        _giteeTokenCtrl.text = nextSync.token;
      }
      if (map['ai'] is Map) {
        final nextAi = AiConfig.fromJson(map['ai']);
        await ctrl.updateAiConfig(nextAi);
        _apiKeyCtrl.text = nextAi.key;
      } else if (map['minimax'] is Map) {
        final mm = map['minimax'] as Map<dynamic, dynamic>;
        await ctrl.updateAiConfig(db.ai.copyWith(
          key: (mm['key'] ?? db.ai.key).toString(),
        ));
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('配置文件已导入')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('配置文件解析失败：$e')),
        );
      }
    }
  }
}

class _RailTab extends StatelessWidget {
  const _RailTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        dense: true,
        selected: selected,
        selectedTileColor: t.primaryContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: Icon(
          icon,
          size: 20,
          color: selected ? t.onPrimaryContainer : t.onSurfaceVariant,
        ),
        title: Text(
          label,
          style: TextStyle(
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? t.onPrimaryContainer : t.onSurface,
          ),
        ),
        onTap: onTap,
      ),
    );
  }
}

class _ThemePreviewCard extends StatelessWidget {
  const _ThemePreviewCard({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.bg,
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  final String id;
  final String title;
  final String subtitle;
  final Color bg;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? accent : t.outlineVariant,
              width: selected ? 2.4 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: id == 'dark' ? Colors.white : Colors.black87,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: id == 'dark' ? Colors.white70 : Colors.black54,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});
  final String title;
  final Widget child;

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
          Text(title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}
