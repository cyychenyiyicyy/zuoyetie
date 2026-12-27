import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/desktop_shell_controller.dart';
import '../../../application/providers/homework_controller.dart';
import '../../../application/providers/plugin_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../data/repositories/central_control_repository.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/plugin_models.dart';
import '../../common/modal_dialog_helper.dart';
import '../../common/zuoyetie_snackbar.dart';
import 'about_section.dart';
import 'central_control_settings_section.dart';
import 'checkin_settings_section.dart';
import 'cloud_ai_settings_section.dart';
import 'plugin_settings_section.dart';
import 'setup_wizard.dart';
import 'share_preview_dialog.dart';
import 'subject_settings.dart';
import 'theme_gallery.dart';

/// Top-level consolidated settings pillars (reduced from 11 flat tabs to 6).
enum SettingsSection {
  appearance,
  classroom,
  sync,
  ai,
  plugins,
  system,
}

class _SectionMeta {
  const _SectionMeta({
    required this.section,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.navKey,
    this.desktopOnly = false,
    this.subTabs = const <String>[],
  });

  final SettingsSection section;
  final IconData icon;
  final String label;
  final String subtitle;
  final String navKey;
  final bool desktopOnly;
  final List<String> subTabs;
}

const List<_SectionMeta> _kSectionMetas = <_SectionMeta>[
  _SectionMeta(
    section: SettingsSection.appearance,
    icon: Icons.palette_rounded,
    label: '外观与显示',
    subtitle: '主题、字号、贴纸与可读性检查、动效、录入及窗口行为',
    navKey: 'settings-nav-appearance',
    subTabs: <String>['显示与装饰', '卡片样式', '交互与窗口'],
  ),
  _SectionMeta(
    section: SettingsSection.classroom,
    icon: Icons.school_rounded,
    label: '班级与科目',
    subtitle: '科目管理、作业本模板、备注快捷词与缺交登记座位',
    navKey: 'settings-nav-classroom',
    subTabs: <String>['科目与作业本', '座位与登记', '备注快捷词'],
  ),
  _SectionMeta(
    section: SettingsSection.sync,
    icon: Icons.cloud_sync_rounded,
    label: '连接与同步',
    subtitle: '学校集控、WebDAV 云盘、独立同步服务与自动同步开关',
    navKey: 'settings-nav-sync',
    desktopOnly: true,
    subTabs: <String>['集控中心', '独立同步'],
  ),
  _SectionMeta(
    section: SettingsSection.ai,
    icon: Icons.auto_awesome_rounded,
    label: 'AI 助手',
    subtitle: '完成顺序建议、语音识别开关与大模型线路配置',
    navKey: 'settings-nav-ai',
    desktopOnly: true,
  ),
  _SectionMeta(
    section: SettingsSection.plugins,
    icon: Icons.extension_rounded,
    label: '插件扩展',
    subtitle: '内置与第三方插件、权限控制与自定义看板卡片',
    navKey: 'settings-nav-plugins',
  ),
  _SectionMeta(
    section: SettingsSection.system,
    icon: Icons.tune_rounded,
    label: '系统与关于',
    subtitle: '版本更新、数据备份迁移、初次引导与隐私日志',
    navKey: 'settings-nav-system',
    subTabs: <String>['更新与关于', '数据备份', '引导与隐私'],
  ),
];

class _SearchableSettingItem {
  const _SearchableSettingItem({
    required this.title,
    required this.subtitle,
    required this.keywords,
    required this.icon,
    required this.section,
    this.subTab = 0,
    this.desktopOnly = false,
  });

  final String title;
  final String subtitle;
  final String keywords;
  final IconData icon;
  final SettingsSection section;
  final int subTab;
  final bool desktopOnly;

  bool matches(String query) {
    final q = query.toLowerCase();
    return title.toLowerCase().contains(q) ||
        subtitle.toLowerCase().contains(q) ||
        keywords.toLowerCase().contains(q);
  }
}

const List<_SearchableSettingItem> _kSettingsSearchIndex =
    <_SearchableSettingItem>[
      _SearchableSettingItem(
        title: '界面主题',
        subtitle: '白板、黑板、暖冬圣诞及自定义主题包导入与设计',
        keywords: '主题 皮肤 暗色 深色 浅色 白板 黑板 圣诞 theme pack',
        icon: Icons.palette_outlined,
        section: SettingsSection.appearance,
        subTab: 0,
      ),
      _SearchableSettingItem(
        title: '整屏字号缩放',
        subtitle: '调整教室大屏全局字体与卡片显示比例',
        keywords: '字体 字号 大小 缩放 scale zoom',
        icon: Icons.format_size_rounded,
        section: SettingsSection.appearance,
        subTab: 0,
      ),
      _SearchableSettingItem(
        title: '卡片贴纸显示与自动避让文字',
        subtitle: '全局开关卡片贴纸装饰，以及按贴纸实际区域避让作业文字',
        keywords: '贴纸 插画 装饰 避让 遮挡 排版 sticker avoid',
        icon: Icons.auto_awesome_mosaic_outlined,
        section: SettingsSection.appearance,
        subTab: 0,
      ),
      _SearchableSettingItem(
        title: '卡片可读性检查与旧卡提醒',
        subtitle: '设计卡片时实时检测对比度，加载低对比度旧卡片时温和提示',
        keywords: '可读性 对比度 清晰度 检查 提醒 旧卡片 配色 readability contrast',
        icon: Icons.contrast_rounded,
        section: SettingsSection.appearance,
        subTab: 0,
      ),
      _SearchableSettingItem(
        title: '界面动效与开屏动画',
        subtitle: '减弱过渡动画或关闭启动开屏，提升教室老旧设备流畅度',
        keywords: '动效 动画 流畅 开屏 启动 减弱 motion animation splash',
        icon: Icons.animation_rounded,
        section: SettingsSection.appearance,
        subTab: 0,
      ),
      _SearchableSettingItem(
        title: '显示 AI 完成顺序建议',
        subtitle: '控制看板空余区域是否自动生成与展示推荐顺序卡片',
        keywords: 'ai 顺序 建议 卡片 开关 隐藏 关闭',
        icon: Icons.auto_awesome_rounded,
        section: SettingsSection.appearance,
        subTab: 0,
      ),
      _SearchableSettingItem(
        title: '科目卡片样式工坊',
        subtitle: '单科或多选批量设计卡片背景、贴纸与元素排版',
        keywords: '卡片 样式 背景 贴纸 布局 设计 工坊 card studio sticker',
        icon: Icons.dashboard_customize_outlined,
        section: SettingsSection.appearance,
        subTab: 1,
      ),
      _SearchableSettingItem(
        title: '录入体验（连续录入、页码记忆与语音提示）',
        subtitle: '保存后保持录入窗口、记住最近页码与选科轮盘语音提示',
        keywords: '录入 连续 保存 保持 页码 记忆 语音 提示 轮盘 input editor',
        icon: Icons.edit_note_rounded,
        section: SettingsSection.appearance,
        subTab: 2,
      ),
      _SearchableSettingItem(
        title: '提醒与防误触（截止配色、撤销、清空确认、公告）',
        subtitle: '开关截止时间紧急配色、撤销提示条、清空二次确认与公告横幅',
        keywords: '提醒 截止 配色 撤销 清空 确认 公告 横幅 undo confirm due',
        icon: Icons.notifications_active_outlined,
        section: SettingsSection.appearance,
        subTab: 2,
      ),
      _SearchableSettingItem(
        title: '键盘快捷键、开机自启与窗口行为',
        subtitle: '看板快捷键、开机自动启动、启动窗口状态与小窗默认置顶',
        keywords: '快捷键 键盘 开机 自启 启动 最大化 全屏 窗口 小窗 置顶 shortcut autostart mini',
        icon: Icons.keyboard_rounded,
        section: SettingsSection.appearance,
        subTab: 2,
      ),
      _SearchableSettingItem(
        title: '科目与作业本管理',
        subtitle: '新增/删除/恢复科目，配置常用作业本与任务词',
        keywords: '科目 学科 作业本 常用词 课本 教材 subject book',
        icon: Icons.menu_book_rounded,
        section: SettingsSection.classroom,
        subTab: 0,
      ),
      _SearchableSettingItem(
        title: '班级座位与缺交登记',
        subtitle: '设置全班总座位数与无需登记的空座号',
        keywords: '班级 座位 座号 人数 排除 缺交 登记 checkin seat',
        icon: Icons.fact_check_outlined,
        section: SettingsSection.classroom,
        subTab: 1,
      ),
      _SearchableSettingItem(
        title: '备注快捷词管理',
        subtitle: '自定义添加作业时一键点选的常用备注快捷词',
        keywords: '备注 快捷词 常用词 作业 模板 题号 note preset',
        icon: Icons.edit_note_rounded,
        section: SettingsSection.classroom,
        subTab: 2,
      ),
      _SearchableSettingItem(
        title: '学校 / 组织集控中心',
        subtitle: '加入多班集控、配对绑定、手机扫码与远程策略同步',
        keywords: '集控 学校 组织 绑定 配对 邀请码 扫码 手机 central control',
        icon: Icons.admin_panel_settings_rounded,
        section: SettingsSection.sync,
        subTab: 0,
        desktopOnly: true,
      ),
      _SearchableSettingItem(
        title: 'WebDAV 云盘与独立同步服务器',
        subtitle: '连接坚果云、Nextcloud、NAS 或自建同步服务端',
        keywords: '同步 云同步 webdav 坚果云 nextcloud nas 服务器 sync',
        icon: Icons.cloud_queue_rounded,
        section: SettingsSection.sync,
        subTab: 1,
        desktopOnly: true,
      ),
      _SearchableSettingItem(
        title: 'AI 语音识别与大模型接口',
        subtitle: '配置 OpenAI 兼容模型、ASR 语音识别、自部署服务与顺序建议开关',
        keywords: 'ai 语音 识别 模型 llm asr whisper deepseek openai 麦克风 json',
        icon: Icons.hub_rounded,
        section: SettingsSection.ai,
        subTab: 0,
        desktopOnly: true,
      ),
      _SearchableSettingItem(
        title: '插件扩展与自定义看板卡片',
        subtitle: '启用、导入、配置插件及查看插件注册设置页',
        keywords: '插件 扩展 导入 天气 倒计时 卡片 plugin extension',
        icon: Icons.extension_rounded,
        section: SettingsSection.plugins,
        subTab: 0,
      ),
      _SearchableSettingItem(
        title: '应用更新（Gitee / GitHub）与关于',
        subtitle: '切换 Gitee 国内源或 GitHub 官方源检查更新及查看开源协议',
        keywords: '更新 升级 版本 gitee github 镜像 加速 签名 关于 协议 gpl license',
        icon: Icons.system_update_alt_rounded,
        section: SettingsSection.system,
        subTab: 0,
      ),
      _SearchableSettingItem(
        title: '数据备份、导入迁移与分享图导出',
        subtitle: 'JSON 备份还原、旧版 Gitee 迁移、PNG 分享图、Markdown 与抹掉数据',
        keywords: '数据 备份 导出 导入 json markdown png 分享图 目录 抹掉 清空 重置 gitee',
        icon: Icons.storage_rounded,
        section: SettingsSection.system,
        subTab: 1,
        desktopOnly: true,
      ),
      _SearchableSettingItem(
        title: '使用引导与本机隐私日志',
        subtitle: '重新运行初次设置引导或管理本机使用记录',
        keywords: '引导 向导 隐私 日志 记录 统计 setup privacy log',
        icon: Icons.privacy_tip_outlined,
        section: SettingsSection.system,
        subTab: 2,
        desktopOnly: true,
      ),
    ];

/// Clean, consolidated Material Design 3 Settings Dialog with 6 logical pillars,
/// segmented sub-views, instant search, tonal grouped cards, and full Central
/// Control policy lock enforcement.
class SettingsDialog extends ConsumerStatefulWidget {
  const SettingsDialog({
    super.key,
    this.initialTab = 0,
    this.initialSection,
    this.initialSubTab,
  });

  /// Legacy numeric tab index kept for full backward compatibility:
  /// 0=常规显示, 1=科目与作业本, 2=独立同步, 3=数据备份, 4=卡片样式,
  /// 5=引导与隐私, 6=更新与关于, 7=AI助手, 8=座位与登记, 9=插件扩展, 10=集控中心.
  final int initialTab;
  final SettingsSection? initialSection;
  final int? initialSubTab;

  @override
  ConsumerState<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends ConsumerState<SettingsDialog> {
  late SettingsSection _section;
  late int _subTab;
  String? _pluginPageKey;
  double? _previewScale;

  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  bool _settingsPinUnlocked = false;
  final TextEditingController _pinCtrl = TextEditingController();
  String _pinError = '';
  bool _verifyingPin = false;

  @override
  void initState() {
    super.initState();
    final (SettingsSection sec, int sub) = _resolveInitialRoute();
    _section = sec;
    _subTab = sub;
  }

  (SettingsSection, int) _resolveInitialRoute() {
    if (widget.initialSection != null) {
      return (widget.initialSection!, widget.initialSubTab ?? 0);
    }
    return switch (widget.initialTab) {
      4 => (SettingsSection.appearance, 1),
      1 => (SettingsSection.classroom, 0),
      8 => (SettingsSection.classroom, 1),
      10 => (SettingsSection.sync, 0),
      2 => (SettingsSection.sync, 1),
      7 => (SettingsSection.ai, 0),
      9 => (SettingsSection.plugins, 0),
      6 => (SettingsSection.system, 0),
      3 => (SettingsSection.system, 1),
      5 => (SettingsSection.system, 2),
      _ => (SettingsSection.appearance, 0),
    };
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  void _selectSection(SettingsSection next, {int subTab = 0}) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _section = next;
      _subTab = subTab;
      _pluginPageKey = null;
      if (_searchQuery.isNotEmpty) {
        _searchQuery = '';
        _searchCtrl.clear();
      }
    });
  }

  void _selectPluginPage(String pageKey) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _section = SettingsSection.plugins;
      _subTab = 0;
      _pluginPageKey = pageKey;
      if (_searchQuery.isNotEmpty) {
        _searchQuery = '';
        _searchCtrl.clear();
      }
    });
  }

  _SectionMeta _metaFor(SettingsSection sec) =>
      _kSectionMetas.firstWhere((m) => m.section == sec);

  bool _isLockedCurrentView(HomeworkDb db, {bool viewingPluginPage = false}) {
    if (!db.control.isActive ||
        !db.control.effectivePolicy.lockSettings ||
        _settingsPinUnlocked) {
      return false;
    }
    if (viewingPluginPage) return true;
    // Always allow viewing Central Control status (sync subTab 0) & About/Update (system subTab 0)
    if (_section == SettingsSection.sync && _subTab == 0) return false;
    if (_section == SettingsSection.system && _subTab == 0) return false;
    return true;
  }

  Future<void> _unlockSettingsWithPin(String expectedHash) async {
    final pin = _pinCtrl.text.trim();
    if (pin.isEmpty) {
      setState(() => _pinError = '请输入集控设置解锁 PIN');
      return;
    }
    setState(() {
      _verifyingPin = true;
      _pinError = '';
    });
    final ok = await CentralControlRepository.verifyPbkdf2Pin(
      pin,
      expectedHash,
    );
    if (!mounted) return;
    setState(() {
      _verifyingPin = false;
      if (ok) {
        _settingsPinUnlocked = true;
        _pinCtrl.clear();
        _pinError = '';
      } else {
        _pinError = '解锁 PIN 不正确，请核对后重试';
      }
    });
  }

  Widget _buildSettingsLockedGate(HomeworkDb db, ZuoyetieTokens t) {
    final pol = db.control.effectivePolicy;
    final hasPin = pol.hasSettingsPin && pol.settingsPinHash.isNotEmpty;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Card(
          elevation: 0,
          color: t.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: t.outlineVariant.withValues(alpha: 0.7)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Icon(Icons.lock_rounded, size: 42, color: t.primary),
                const SizedBox(height: 12),
                Text(
                  '本机设置已由集控锁定',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: t.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  hasPin
                      ? '「${db.control.orgName}」管理员启用了设置保护，请输入设置解锁 PIN 后临时修改。'
                      : '「${db.control.orgName}」管理员已锁定此页设置，如需调整请在集控管理后台下发策略。（「集控中心」与「更新与关于」仍可直接查看）',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: t.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                if (hasPin) ...<Widget>[
                  const SizedBox(height: 16),
                  TextField(
                    key: const ValueKey('settings-lock-pin-input'),
                    controller: _pinCtrl,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: '设置解锁 PIN',
                      prefixIcon: const Icon(Icons.pin_outlined),
                      errorText: _pinError.isNotEmpty ? _pinError : null,
                    ),
                    onSubmitted: (_) =>
                        unawaited(_unlockSettingsWithPin(pol.settingsPinHash)),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    key: const ValueKey('settings-lock-unlock-btn'),
                    onPressed: _verifyingPin
                        ? null
                        : () => unawaited(
                            _unlockSettingsWithPin(pol.settingsPinHash),
                          ),
                    icon: const Icon(Icons.lock_open_rounded, size: 18),
                    label: Text(_verifyingPin ? '验证中...' : '验证并解锁设置'),
                  ),
                ],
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
    final pluginState = ref.watch(pluginControllerProvider);
    final t = ZuoyetieTokens.of(context);
    final db = hwState.db;

    final visibleSections = _kSectionMetas
        .where((m) => !kIsWeb || !m.desktopOnly)
        .toList();
    final activeSection = visibleSections.any((m) => m.section == _section)
        ? _section
        : SettingsSection.appearance;
    final meta = _metaFor(activeSection);
    final subTabs = kIsWeb && activeSection == SettingsSection.system
        ? const <String>[]
        : meta.subTabs;
    final safeSubTab = subTabs.isEmpty ? 0 : _subTab.clamp(0, subTabs.length - 1);

    final pluginPages = pluginState.settingsPages;
    final activePluginPage = _pluginPageKey != null
        ? pluginPages.where((p) => p.pageKey == _pluginPageKey).firstOrNull
        : null;

    final screenW = MediaQuery.sizeOf(context).width;
    final isCompact = screenW < 720;
    final isWide = screenW >= 980;
    final railWidth = isWide ? 224.0 : 196.0;
    final isSearching = _searchQuery.trim().isNotEmpty;

    final syncActive = db.control.isManagedDevice || db.sync.enabled;
    final aiReady =
        (db.control.isActive &&
            db.control.aiStatus.enabled &&
            (db.control.aiStatus.llmReady || db.control.aiStatus.asrReady)) ||
        db.ai.isReady('llm') ||
        db.ai.isReady('asr');
    final enabledPluginCount = pluginState.enabledPlugins.length;

    final rightWorkspace = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Sticky Header + Sub-Tab Switcher
        Padding(
          padding: EdgeInsets.fromLTRB(
            isCompact ? 16 : 24,
            isCompact ? 12 : 18,
            isCompact ? 12 : 16,
            12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          isSearching
                              ? '搜索「${_searchQuery.trim()}」'
                              : activePluginPage != null
                              ? (activePluginPage.page.title.isNotEmpty
                                    ? activePluginPage.page.title
                                    : activePluginPage.page.label)
                              : meta.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: isCompact ? 17 : 20,
                            fontWeight: FontWeight.w800,
                            color: t.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isSearching
                              ? '点击任意结果即可快速跳转至对应设置位置'
                              : activePluginPage != null
                              ? (activePluginPage.page.subtitle.isNotEmpty
                                    ? activePluginPage.page.subtitle
                                    : '由插件「${activePluginPage.plugin.name}」提供的专属配置页')
                              : meta.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: t.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭设置',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),

              if (isCompact) ...<Widget>[
                const SizedBox(height: 10),
                SizedBox(
                  height: 36,
                  child: TextField(
                    key: const ValueKey('settings-search-input'),
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: TextStyle(fontSize: 13, color: t.onSurface),
                    decoration: InputDecoration(
                      hintText: '搜索设置...',
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 17,
                        color: t.onSurfaceVariant,
                      ),
                      isDense: true,
                      filled: true,
                      fillColor: t.surfaceContainerLow,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (final item in visibleSections)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            key: ValueKey<String>(item.navKey),
                            avatar: Icon(item.icon, size: 16),
                            label: Text(item.label),
                            selected:
                                !isSearching &&
                                activePluginPage == null &&
                                activeSection == item.section,
                            onSelected: (_) => _selectSection(item.section),
                          ),
                        ),
                    ],
                  ),
                ),
              ],

              // Segmented Sub-Tab Bar (2–3 clean segments)
              if (!isSearching &&
                  activePluginPage == null &&
                  subTabs.length > 1) ...<Widget>[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SegmentedButton<int>(
                      key: ValueKey<String>(
                        'settings-subtabs-${activeSection.name}',
                      ),
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                        padding: WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        ),
                      ),
                      segments: <ButtonSegment<int>>[
                        for (var i = 0; i < subTabs.length; i++)
                          ButtonSegment<int>(
                            value: i,
                            label: Text(subTabs[i]),
                          ),
                      ],
                      selected: <int>{safeSubTab},
                      onSelectionChanged: (next) {
                        if (next.isNotEmpty) {
                          setState(() => _subTab = next.first);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        Divider(height: 1, color: t.outlineVariant.withValues(alpha: 0.45)),

        // Main Content Body
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              isCompact ? 14 : 24,
              14,
              isCompact ? 14 : 24,
              18,
            ),
            child: isSearching
                ? _buildSearchResults(t, pluginPages)
                : _isLockedCurrentView(
                    db,
                    viewingPluginPage: activePluginPage != null,
                  )
                ? _buildSettingsLockedGate(db, t)
                : _buildActiveContent(
                    hwState: hwState,
                    section: activeSection,
                    subTab: safeSubTab,
                    activePluginPage: activePluginPage,
                    t: t,
                  ),
          ),
        ),
      ],
    );

    if (isCompact) {
      return Dialog(
        key: const ValueKey('settings-dialog'),
        insetPadding: const EdgeInsets.all(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680, maxHeight: 740),
          child: rightWorkspace,
        ),
      );
    }

    return Dialog(
      key: const ValueKey('settings-dialog'),
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980, maxHeight: 740),
        child: Row(
          children: <Widget>[
            // Left Sidebar: Brand + Search + 6 Clean Pillars
            Container(
              width: railWidth,
              padding: const EdgeInsets.fromLTRB(12, 18, 12, 14),
              decoration: BoxDecoration(
                color: t.surfaceContainer,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(28),
                ),
                border: Border(
                  right: BorderSide(
                    color: t.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // Brand Header
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      children: <Widget>[
                        Image.asset(
                          'assets/icons/icon64.png',
                          width: 30,
                          height: 30,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            '设置',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: t.onSurface,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: t.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'v${AppConstants.appVersion}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: t.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Instant Search Bar
                  SizedBox(
                    height: 38,
                    child: TextField(
                      key: const ValueKey('settings-search-input'),
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: TextStyle(fontSize: 13, color: t.onSurface),
                      decoration: InputDecoration(
                        hintText: '搜索设置...',
                        hintStyle: TextStyle(
                          fontSize: 12.5,
                          color: t.onSurfaceVariant,
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          size: 17,
                          color: t.onSurfaceVariant,
                        ),
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 34,
                          minHeight: 34,
                        ),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                tooltip: '清空搜索',
                                padding: EdgeInsets.zero,
                                iconSize: 16,
                                onPressed: () => setState(() {
                                  _searchQuery = '';
                                  _searchCtrl.clear();
                                }),
                                icon: const Icon(Icons.close_rounded),
                              )
                            : null,
                        filled: true,
                        fillColor: t.surfaceContainerLow,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: t.outlineVariant.withValues(alpha: 0.6),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: t.outlineVariant.withValues(alpha: 0.6),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: t.primary, width: 1.5),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 6 Top-Level Categories + Optional Plugin Custom Settings Pages
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.zero,
                      children: <Widget>[
                        for (final item in visibleSections)
                          _RailNavItem(
                            key: ValueKey<String>(item.navKey),
                            icon: item.icon,
                            label: item.label,
                            selected:
                                !isSearching &&
                                activePluginPage == null &&
                                activeSection == item.section,
                            statusDotColor: switch (item.section) {
                              SettingsSection.sync when syncActive =>
                                const Color(0xFF2E9E5B),
                              SettingsSection.ai when aiReady => t.primary,
                              _ => null,
                            },
                            badgeText:
                                item.section == SettingsSection.plugins &&
                                    enabledPluginCount > 0
                                ? '$enabledPluginCount'
                                : null,
                            onTap: () => _selectSection(
                              item.section,
                              subTab:
                                  item.section == SettingsSection.sync &&
                                      !db.control.isManagedDevice &&
                                      db.sync.enabled
                                  ? 1
                                  : 0,
                            ),
                          ),
                        if (pluginPages.isNotEmpty) ...<Widget>[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
                            child: Row(
                              children: <Widget>[
                                Text(
                                  '插件页面',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: t.onSurfaceVariant,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Divider(
                                    height: 1,
                                    color: t.outlineVariant.withValues(
                                      alpha: 0.45,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          for (final entry in pluginPages)
                            Tooltip(
                              message: '插件 · ${entry.plugin.name}',
                              child: _RailNavItem(
                                key: ValueKey<String>(
                                  'settings-nav-plugin-${entry.pageKey}',
                                ),
                                icon: resolvePluginIcon(entry.page.icon),
                                label: entry.page.label,
                                selected:
                                    !isSearching &&
                                    activePluginPage?.pageKey == entry.pageKey,
                                onTap: () => _selectPluginPage(entry.pageKey),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),

                  // Subtle Bottom Context Badge
                  const SizedBox(height: 8),
                  if (db.control.isActive)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: t.primaryContainer.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: Color(0xFF2E9E5B),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              db.control.displayServiceTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: t.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        '${AppConstants.appName} · 教室大屏看板',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: t.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Right Detail Workspace
            Expanded(child: rightWorkspace),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchResults(
    ZuoyetieTokens t,
    List<RegisteredDockPage> pluginPages,
  ) {
    final query = _searchQuery.trim();
    final qLower = query.toLowerCase();
    final hits = _kSettingsSearchIndex
        .where((item) => (!kIsWeb || !item.desktopOnly) && item.matches(query))
        .toList();
    final pluginHits = pluginPages
        .where(
          (entry) =>
              entry.page.label.toLowerCase().contains(qLower) ||
              entry.page.title.toLowerCase().contains(qLower) ||
              entry.page.subtitle.toLowerCase().contains(qLower) ||
              entry.plugin.name.toLowerCase().contains(qLower),
        )
        .toList();
    final totalHits = hits.length + pluginHits.length;

    if (totalHits == 0) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.search_off_rounded,
              size: 40,
              color: t.onSurfaceVariant,
            ),
            const SizedBox(height: 10),
            Text(
              '没有找到与「$query」匹配的设置项',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: t.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '试试搜索：主题、字号、卡片、AI、座位、集控、Gitee、备份',
              style: TextStyle(fontSize: 12.5, color: t.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: () => setState(() {
                _searchQuery = '';
                _searchCtrl.clear();
              }),
              child: const Text('清空搜索'),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      child: _SettingsGroupCard(
        title: '匹配结果（$totalHits）',
        children: <Widget>[
          for (final item in hits)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: t.primaryContainer.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  item.icon,
                  size: 19,
                  color: t.onPrimaryContainer,
                ),
              ),
              title: Text(
                item.title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                item.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: t.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _pathLabelFor(item.section, item.subTab),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: t.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: t.onSurfaceVariant,
                  ),
                ],
              ),
              onTap: () => _selectSection(item.section, subTab: item.subTab),
            ),
          for (final entry in pluginHits)
            ListTile(
              key: ValueKey<String>('settings-search-plugin-${entry.pageKey}'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: t.primaryContainer.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  resolvePluginIcon(entry.page.icon),
                  size: 19,
                  color: t.onPrimaryContainer,
                ),
              ),
              title: Text(
                entry.page.title.isNotEmpty
                    ? entry.page.title
                    : entry.page.label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                entry.page.subtitle.isNotEmpty
                    ? entry.page.subtitle
                    : '由插件「${entry.plugin.name}」注册的独立设置页',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: t.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '插件页面 · ${entry.plugin.name}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: t.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: t.onSurfaceVariant,
                  ),
                ],
              ),
              onTap: () => _selectPluginPage(entry.pageKey),
            ),
        ],
      ),
    );
  }

  String _pathLabelFor(SettingsSection sec, int subTab) {
    final m = _metaFor(sec);
    if (m.subTabs.isEmpty || subTab >= m.subTabs.length) return m.label;
    return '${m.label} · ${m.subTabs[subTab]}';
  }

  Widget _buildActiveContent({
    required HomeworkState hwState,
    required SettingsSection section,
    required int subTab,
    required RegisteredDockPage? activePluginPage,
    required ZuoyetieTokens t,
  }) {
    // Card Studio subject list manages its own ListView scrolling
    if (section == SettingsSection.appearance && subTab == 1) {
      return const SubjectSettings(studio: true, scrollable: true);
    }

    return SingleChildScrollView(
      key: ValueKey<String>(
        activePluginPage?.pageKey ?? '${section.name}-$subTab',
      ),
      child: switch (section) {
        SettingsSection.appearance =>
          subTab == 2
              ? _buildInteractionAndWindowTab(hwState.db, t)
              : _buildAppearanceGeneral(hwState.db, t),
        SettingsSection.classroom => switch (subTab) {
          1 => const CheckinSettingsSection(),
          2 => const _NotePresetsSettingsSection(),
          _ => const SubjectSettings(),
        },
        SettingsSection.sync =>
          subTab == 0
              ? const CentralControlSettingsSection()
              : CloudAiSettingsSection(
                  onOpenCentralControl: () =>
                      _selectSection(SettingsSection.sync, subTab: 0),
                ),
        SettingsSection.ai => CloudAiSettingsSection(
          aiOnly: true,
          onOpenCentralControl: () =>
              _selectSection(SettingsSection.sync, subTab: 0),
        ),
        SettingsSection.plugins =>
          activePluginPage != null
              ? PluginSettingsPage(
                  entry: activePluginPage,
                  showSubtitle: false,
                )
              : const PluginSettingsSection(),
        SettingsSection.system => switch (subTab) {
          1 => _buildDataBackupTab(hwState, t),
          2 => const UsageSettings(),
          _ => const AboutSection(),
        },
      },
    );
  }

  // ---------------- Section 1: Appearance & Display ----------------

  Widget _buildAppearanceGeneral(HomeworkDb db, ZuoyetieTokens t) {
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final policy = db.control.isActive ? db.control.effectivePolicy : null;
    final themeLocked = policy?.lockTheme == true;
    final scaleLocked = policy?.lockScale == true;
    final scalePct = ((_previewScale ?? db.prefs.scale) * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Group 1: Theme Gallery
        _SettingsGroupCard(
          title: themeLocked ? '界面主题 · 集控已锁定' : '界面主题',
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            ThemeGallery(
              locked: themeLocked,
              active: db.prefs.theme,
              showTitle: false,
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Group 2: Typography & Board Preferences
        _SettingsGroupCard(
          title: '字号与看板',
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.format_size_rounded,
                        size: 20,
                        color: t.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '整屏字号${scaleLocked ? ' · 集控已锁定' : ''}',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: t.primaryContainer.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$scalePct%',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: t.onPrimaryContainer,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      TextButton(
                        onPressed: scaleLocked || scalePct == 100
                            ? null
                            : () => ctrl.setZoomScale(AppConstants.defaultScale),
                        child: const Text('恢复 100%'),
                      ),
                    ],
                  ),
                  Slider(
                    value: _previewScale ?? db.prefs.scale,
                    min: AppConstants.minScale,
                    max: AppConstants.maxScale,
                    divisions: 50,
                    onChanged: scaleLocked
                        ? null
                        : (v) => setState(() => _previewScale = v),
                    onChangeEnd: scaleLocked
                        ? null
                        : (v) {
                            setState(() => _previewScale = null);
                            unawaited(ctrl.setZoomScale(v));
                          },
                  ),
                ],
              ),
            ),
            SwitchListTile(
              key: const ValueKey('settings-ai-order-toggle'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              secondary: Icon(Icons.auto_awesome_rounded, color: t.primary),
              title: const Text(
                '显示 AI 完成顺序建议',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('在看板空余区域展示推荐作业完成顺序'),
              value: db.prefs.showAiOrder,
              onChanged: (v) => unawaited(ctrl.setShowAiOrder(v)),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              leading: Icon(
                Icons.dashboard_customize_outlined,
                color: t.primary,
              ),
              title: const Text(
                '科目卡片样式工坊',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                policy?.allowCardStudio == false
                    ? '集控策略已锁定卡片工坊'
                    : '自定义各科卡片背景、贴纸与文字排版',
              ),
              trailing: FilledButton.tonal(
                onPressed: policy?.allowCardStudio == false
                    ? null
                    : () => setState(() => _subTab = 1),
                child: const Text('设计卡片'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Group 3: Card Stickers & Readability
        _SettingsGroupCard(
          title: '卡片贴纸与可读性',
          children: <Widget>[
            SwitchListTile(
              key: const ValueKey('settings-show-stickers-toggle'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              secondary: Icon(
                Icons.auto_awesome_mosaic_outlined,
                color: t.primary,
              ),
              title: const Text(
                '显示卡片贴纸与插画',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('关闭后全局隐藏卡片贴纸装饰，专注纯文字阅读'),
              value: db.prefs.showCardStickers,
              onChanged: (v) => unawaited(
                ctrl.updatePrefs((p) => p.copyWith(showCardStickers: v)),
              ),
            ),
            SwitchListTile(
              key: const ValueKey('settings-sticker-avoidance-toggle'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              secondary: Icon(
                Icons.wrap_text_rounded,
                color: t.primary,
              ),
              title: const Text(
                '贴纸自动避让作业文字',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('仅在贴纸实际高度范围内避让，上下方行保持完整宽度'),
              value: db.prefs.stickerSmartAvoidance,
              onChanged: db.prefs.showCardStickers
                  ? (v) => unawaited(
                      ctrl.updatePrefs(
                        (p) => p.copyWith(stickerSmartAvoidance: v),
                      ),
                    )
                  : null,
            ),
            SwitchListTile(
              key: const ValueKey('settings-readability-check-toggle'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              secondary: Icon(Icons.contrast_rounded, color: t.primary),
              title: const Text(
                '卡片可读性检查与旧卡提醒',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('设计卡片时实时检测对比度，加载低对比度旧卡片时提示优化'),
              value: db.prefs.cardReadabilityCheck,
              onChanged: (v) => unawaited(
                ctrl.updatePrefs((p) => p.copyWith(cardReadabilityCheck: v)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Group 4: Motion & Startup Visuals
        _SettingsGroupCard(
          title: '界面动效',
          children: <Widget>[
            SwitchListTile(
              key: const ValueKey('settings-reduce-motion-toggle'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              secondary: Icon(Icons.animation_rounded, color: t.primary),
              title: const Text(
                '减弱界面动效',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('减少弹窗与切换动画，老旧教室一体机更省电流畅'),
              value: db.prefs.reduceMotion,
              onChanged: (v) => unawaited(
                ctrl.updatePrefs((p) => p.copyWith(reduceMotion: v)),
              ),
            ),
            if (!kIsWeb)
              SwitchListTile(
                key: const ValueKey('settings-splash-anim-toggle'),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 2,
                ),
                secondary: Icon(Icons.play_circle_outline_rounded, color: t.primary),
                title: const Text(
                  '启动时显示开屏动画',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('关闭后启动软件直接进入作业看板'),
                value: db.prefs.showSplashAnimation,
                onChanged: (v) => unawaited(
                  ctrl.updatePrefs((p) => p.copyWith(showSplashAnimation: v)),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildInteractionAndWindowTab(HomeworkDb db, ZuoyetieTokens t) {
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final shellCtrl = ref.read(desktopShellControllerProvider.notifier);
    final shellState = ref.watch(desktopShellControllerProvider);
    final policy = db.control.isActive ? db.control.effectivePolicy : null;
    final startupLocked = policy?.lockStartupWindow == true;
    final autoStartLocked = policy?.autoStart == true;
    final isDesktop =
        !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Group 1: Homework Input Experience
        _SettingsGroupCard(
          title: '录入体验',
          children: <Widget>[
            SwitchListTile(
              key: const ValueKey('settings-keep-editor-open-toggle'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              secondary: Icon(Icons.playlist_add_rounded, color: t.primary),
              title: const Text(
                '保存后保持录入窗口打开',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('适合连续录入多条作业，免去重复点击打开窗口'),
              value: db.prefs.keepEditorOpenAfterAdd,
              onChanged: (v) => unawaited(
                ctrl.updatePrefs((p) => p.copyWith(keepEditorOpenAfterAdd: v)),
              ),
            ),
            SwitchListTile(
              key: const ValueKey('settings-remember-pages-toggle'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              secondary: Icon(Icons.history_rounded, color: t.primary),
              title: const Text(
                '记住各科最近使用的页码',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('录入同本作业本时快捷续接上次页码'),
              value: db.prefs.rememberRecentPages,
              onChanged: (v) => unawaited(
                ctrl.updatePrefs((p) => p.copyWith(rememberRecentPages: v)),
              ),
            ),
            SwitchListTile(
              key: const ValueKey('settings-voice-tip-toggle'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              secondary: Icon(Icons.mic_none_rounded, color: t.primary),
              title: const Text(
                '选科轮盘显示语音录入提示',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('打开选科轮盘时显示语音速录入口引导'),
              value: !db.prefs.hideVoiceTip,
              onChanged: (v) => unawaited(
                ctrl.updatePrefs((p) => p.copyWith(hideVoiceTip: !v)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Group 2: Reminders & Safeguards
        _SettingsGroupCard(
          title: '提醒与防误触',
          children: <Widget>[
            SwitchListTile(
              key: const ValueKey('settings-urgent-due-toggle'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              secondary: Icon(Icons.schedule_rounded, color: t.primary),
              title: const Text(
                '截止时间紧急配色提醒',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('按今天、晚自习、明天等紧迫度以醒目颜色区分截止时间'),
              value: db.prefs.highlightUrgentDue,
              onChanged: (v) => unawaited(
                ctrl.updatePrefs((p) => p.copyWith(highlightUrgentDue: v)),
              ),
            ),
            SwitchListTile(
              key: const ValueKey('settings-undo-notice-toggle'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              secondary: Icon(Icons.undo_rounded, color: t.primary),
              title: const Text(
                '删除或清空后显示撤销提示',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('删除作业后在底部提供 7 秒一键撤销'),
              value: db.prefs.showUndoNotifications,
              onChanged: (v) => unawaited(
                ctrl.updatePrefs((p) => p.copyWith(showUndoNotifications: v)),
              ),
            ),
            SwitchListTile(
              key: const ValueKey('settings-confirm-clear-toggle'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              secondary: Icon(Icons.shield_outlined, color: t.primary),
              title: const Text(
                '清空当天作业前二次确认',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('防止在教室大屏误触底栏「清空」按钮'),
              value: db.prefs.confirmBeforeClearDay,
              onChanged: (v) => unawaited(
                ctrl.updatePrefs((p) => p.copyWith(confirmBeforeClearDay: v)),
              ),
            ),
            SwitchListTile(
              key: const ValueKey('settings-announcement-bar-toggle'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              secondary: Icon(Icons.campaign_outlined, color: t.primary),
              title: const Text(
                '显示顶部通知公告横幅',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('接收学校集控下发公告时在看板顶部展示提示条'),
              value: db.prefs.showAnnouncementBar,
              onChanged: (v) => unawaited(
                ctrl.updatePrefs((p) => p.copyWith(showAnnouncementBar: v)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Group 3: Keyboard Shortcuts & Desktop Window Behavior
        _SettingsGroupCard(
          title: '快捷键与窗口行为',
          children: <Widget>[
            SwitchListTile(
              key: const ValueKey('settings-shortcuts-toggle'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 2,
              ),
              secondary: Icon(Icons.keyboard_rounded, color: t.primary),
              title: const Text(
                '启用看板键盘快捷键',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('←/→ 切日期、N 选科、T 回今天、D 换主题、F/F11 全屏、+/- 缩放'),
              value: db.prefs.enableKeyboardShortcuts,
              onChanged: (v) => unawaited(
                ctrl.updatePrefs((p) => p.copyWith(enableKeyboardShortcuts: v)),
              ),
            ),
            if (isDesktop) ...<Widget>[
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 2,
                ),
                secondary: Icon(
                  Icons.power_settings_new_rounded,
                  color: t.primary,
                ),
                title: Text(
                  autoStartLocked ? '开机自动启动（集控已启用）' : '开机自动启动',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: const Text('登录教室电脑后自动在前台显示作业看板'),
                value: autoStartLocked || shellState.autoStartEnabled,
                onChanged: autoStartLocked
                    ? null
                    : (v) => unawaited(shellCtrl.setOsAutoStart(v)),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                leading: Icon(Icons.open_in_full_rounded, color: t.primary),
                title: Text(
                  startupLocked ? '启动时窗口状态（集控已锁定）' : '启动时窗口状态',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: const Text('打开看板时的默认窗口大小'),
                trailing: DropdownButton<StartupWindow>(
                  value: db.prefs.startupWindow,
                  underline: const SizedBox.shrink(),
                  items: const <DropdownMenuItem<StartupWindow>>[
                    DropdownMenuItem(
                      value: StartupWindow.normal,
                      child: Text('普通窗口'),
                    ),
                    DropdownMenuItem(
                      value: StartupWindow.maximized,
                      child: Text('最大化'),
                    ),
                    DropdownMenuItem(
                      value: StartupWindow.fullscreen,
                      child: Text('全屏'),
                    ),
                  ],
                  onChanged: startupLocked
                      ? null
                      : (v) {
                          if (v != null) unawaited(ctrl.setStartupWindow(v));
                        },
                ),
              ),
              SwitchListTile(
                key: const ValueKey('settings-mini-ontop-toggle'),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 2,
                ),
                secondary: Icon(Icons.push_pin_outlined, color: t.primary),
                title: const Text(
                  '小窗模式默认置顶',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('切换到小窗时自动悬浮在课件与其他窗口上方'),
                value: db.prefs.miniAlwaysOnTop,
                onChanged: (v) => unawaited(
                  ctrl.updatePrefs((p) => p.copyWith(miniAlwaysOnTop: v)),
                ),
              ),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                leading: Icon(
                  Icons.picture_in_picture_alt_rounded,
                  color: t.primary,
                ),
                title: const Text(
                  '小窗置顶模式',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  policy?.allowMiniMode == false
                      ? '集控策略已禁用小窗模式'
                      : '悬浮在课件上方，随时展开完整看板',
                ),
                trailing: FilledButton.tonal(
                  onPressed: policy?.allowMiniMode == false
                      ? null
                      : () {
                          Navigator.of(context).pop();
                          unawaited(shellCtrl.toggleMiniMode());
                        },
                  child: const Text('打开小窗'),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  // ---------------- Section 6 (Sub-tab 1): Data Backup & Migration ----------------

  Widget _buildDataBackupTab(HomeworkState hwState, ZuoyetieTokens t) {
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final shellCtrl = ref.read(desktopShellControllerProvider.notifier);
    final wipeDisabled =
        hwState.db.control.isActive &&
        !hwState.db.control.effectivePolicy.allowWipeData;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SettingsGroupCard(
          title: '备份与迁移',
          children: <Widget>[
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              leading: Icon(Icons.download_rounded, color: t.primary),
              title: const Text(
                '导出全部作业（JSON 备份）',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('包含卡片样式与科目设置，自动剥离云同步和 AI 密钥'),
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
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              leading: Icon(Icons.upload_rounded, color: t.primary),
              title: const Text(
                '从文件导入作业（安全合并）',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('兼容旧版 ClassTool / 作业帖 data.json，仅增量追加'),
              trailing: FilledButton.tonal(
                onPressed: _importHomeworkJson,
                child: const Text('选择文件'),
              ),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              leading: Icon(Icons.cloud_download_outlined, color: t.primary),
              title: const Text(
                '从旧版 Gitee 同步仓库导入',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('一键拉取原 Gitee 备份仓库中的 data.json 并合并'),
              trailing: FilledButton.tonal(
                onPressed: _openGiteeImportDialog,
                child: const Text('从 Gitee 导入'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        _SettingsGroupCard(
          title: '分享导出与目录',
          children: <Widget>[
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              leading: Icon(Icons.image_rounded, color: t.primary),
              title: const Text(
                '导出当日高清 PNG 分享图',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('2x 高清渲染，适合直接发班级群'),
              trailing: FilledButton.tonal(
                onPressed: () => showZuoyetieDialog<void>(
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
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              leading: Icon(Icons.description_rounded, color: t.primary),
              title: const Text(
                '导出当日作业为 Markdown 文本',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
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
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              leading: Icon(Icons.folder_open_rounded, color: t.primary),
              title: const Text(
                '打开本地数据目录',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              trailing: OutlinedButton(
                onPressed: shellCtrl.openDataDirectory,
                child: const Text('打开文件夹'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Danger Zone Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: t.errorContainer.withValues(alpha: 0.42),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: t.error.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: <Widget>[
              Icon(Icons.warning_amber_rounded, color: t.error),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '抹掉全部本地数据',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: t.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      wipeDisabled
                          ? '集控策略已禁止本机抹掉数据'
                          : '清空所有日期的作业记录与自定义设置，不可恢复',
                      style: TextStyle(
                        fontSize: 12,
                        color: t.onErrorContainer.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: t.error,
                  foregroundColor: Colors.white,
                ),
                onPressed: wipeDisabled
                    ? null
                    : () async {
                        final ok = await showZuoyetieDialog<bool>(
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
                            showZuoyetieSnackBar(
                              context,
                              '已重置全部本地数据',
                              icon: Icons.check_circle_outline_rounded,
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
      showZuoyetieSnackBar(
        context,
        '已保存：${loc.path}',
        icon: Icons.check_circle_outline_rounded,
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
        showZuoyetieSnackBar(
          context,
          '已成功导入并合并作业数据',
          icon: Icons.check_circle_outline_rounded,
        );
      }
    } catch (e) {
      if (mounted) {
        showZuoyetieSnackBar(context, '导入失败：$e', isError: true);
      }
    }
  }

  Future<void> _openGiteeImportDialog() async {
    final ownerCtrl = TextEditingController();
    final repoCtrl = TextEditingController();
    final branchCtrl = TextEditingController(text: 'master');
    final pathCtrl = TextEditingController(text: 'data.json');
    final tokenCtrl = TextEditingController();

    final ok = await showZuoyetieDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('从旧版 Gitee 同步仓库导入历史'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: ownerCtrl,
                decoration: const InputDecoration(
                  labelText: 'Gitee 用户名 / 组织名',
                  hintText: '例如：class2026',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: repoCtrl,
                decoration: const InputDecoration(
                  labelText: '仓库名',
                  hintText: '例如：homework-backup',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: branchCtrl,
                      decoration: const InputDecoration(
                        labelText: '分支',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: pathCtrl,
                      decoration: const InputDecoration(
                        labelText: '文件路径',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: tokenCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '私人令牌 Access Token（公开仓库可留空）',
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('拉取并合并'),
          ),
        ],
      ),
    );

    final owner = ownerCtrl.text.trim();
    final repo = repoCtrl.text.trim();
    final branch = branchCtrl.text.trim();
    final filePath = pathCtrl.text.trim();
    final token = tokenCtrl.text.trim();
    ownerCtrl.dispose();
    repoCtrl.dispose();
    branchCtrl.dispose();
    pathCtrl.dispose();
    tokenCtrl.dispose();

    if (ok != true || !mounted) return;
    try {
      final addedDays = await ref
          .read(homeworkControllerProvider.notifier)
          .importFromGiteeRepo(
            owner: owner,
            repo: repo,
            branch: branch,
            filePath: filePath,
            token: token,
          );
      if (mounted) {
        showZuoyetieSnackBar(
          context,
          '已从 Gitee 合并历史作业（新增 $addedDays 天记录）',
          icon: Icons.check_circle_outline_rounded,
        );
      }
    } catch (e) {
      if (mounted) {
        showZuoyetieSnackBar(
          context,
          e.toString().replaceFirst('Exception: ', ''),
          isError: true,
        );
      }
    }
  }
}

class _SettingsGroupCard extends StatelessWidget {
  const _SettingsGroupCard({
    required this.title,
    required this.children,
    this.padding = EdgeInsets.zero,
  });

  final String title;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: t.onSurfaceVariant,
              letterSpacing: 0.2,
            ),
          ),
        ),
        Material(
          color: t.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: t.outlineVariant.withValues(alpha: 0.55)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (var i = 0; i < children.length; i++) ...<Widget>[
                  children[i],
                  if (i < children.length - 1)
                    Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                      color: t.outlineVariant.withValues(alpha: 0.35),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RailNavItem extends StatelessWidget {
  const _RailNavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.statusDotColor,
    this.badgeText,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? statusDotColor;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Material(
        color: selected ? t.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: <Widget>[
                Icon(
                  icon,
                  size: 20,
                  color: selected ? t.onPrimaryContainer : t.onSurfaceVariant,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? t.onPrimaryContainer : t.onSurface,
                    ),
                  ),
                ),
                if (statusDotColor != null)
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: statusDotColor,
                      shape: BoxShape.circle,
                    ),
                  )
                else if (badgeText != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? t.primary.withValues(alpha: 0.16)
                          : t.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badgeText!,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: selected
                            ? t.onPrimaryContainer
                            : t.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Customizable quick-note words editor under Classroom -> 备注快捷词.
class _NotePresetsSettingsSection extends ConsumerStatefulWidget {
  const _NotePresetsSettingsSection();

  @override
  ConsumerState<_NotePresetsSettingsSection> createState() =>
      _NotePresetsSettingsSectionState();
}

class _NotePresetsSettingsSectionState
    extends ConsumerState<_NotePresetsSettingsSection> {
  final TextEditingController _inputCtrl = TextEditingController();

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  Future<void> _addWord(List<String> current) async {
    final word = _inputCtrl.text.trim();
    if (word.isEmpty) return;
    if (word.characters.length > 40) {
      showZuoyetieSnackBar(context, '备注快捷词长度不能超过 40 字', isError: true);
      return;
    }
    if (current.contains(word)) {
      showZuoyetieSnackBar(context, '「$word」已在快捷词列表中');
      _inputCtrl.clear();
      return;
    }
    if (current.length >= 40) {
      showZuoyetieSnackBar(context, '最多支持 40 个备注快捷词', isError: true);
      return;
    }
    await ref
        .read(homeworkControllerProvider.notifier)
        .setNotePresets(<String>[...current, word]);
    if (mounted && _inputCtrl.text.trim() == word) _inputCtrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final hwState = ref.watch(homeworkControllerProvider);
    final prefs = hwState.db.prefs;
    final words = prefs.effectiveNotePresets;
    final isCustom = prefs.customNotePresets != null;
    final ctrl = ref.read(homeworkControllerProvider.notifier);

    return Column(
      key: const ValueKey('note-presets-settings-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SettingsGroupCard(
          title: '快捷备注词管理',
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Text(
              '这些快捷词会在「快捷添加作业 → 备注与题号」以及「自定义作业 → 备注要求」中作为一键点选标签显示。',
              style: TextStyle(
                fontSize: 13,
                color: t.onSurfaceVariant,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    key: const ValueKey('note-preset-add-input'),
                    controller: _inputCtrl,
                    maxLength: 40,
                    decoration: InputDecoration(
                      labelText: '新增备注快捷词',
                      hintText: '例如：家长签字、拍照上传、明天早读抽查',
                      counterText: '',
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onSubmitted: (_) => unawaited(_addWord(words)),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  key: const ValueKey('note-preset-add-btn'),
                  onPressed: () => unawaited(_addWord(words)),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('添加'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (words.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  '当前没有备注快捷词，请在上方添加或点击「恢复默认」。',
                  style: TextStyle(fontSize: 13, color: t.onSurfaceVariant),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (var i = 0; i < words.length; i++)
                    InputChip(
                      key: ValueKey<String>('note-preset-chip-$i'),
                      label: Text(words[i]),
                      onDeleted: () {
                        final next = List<String>.from(words)..removeAt(i);
                        unawaited(ctrl.setNotePresets(next));
                      },
                    ),
                ],
              ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Text(
                  '当前共 ${words.length} 项${isCustom ? '（已自定义）' : '（系统默认）'}',
                  style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
                ),
                const Spacer(),
                TextButton.icon(
                  key: const ValueKey('note-preset-reset-btn'),
                  onPressed: isCustom
                      ? () async {
                          await ctrl.setNotePresets(null);
                          if (context.mounted) {
                            showZuoyetieSnackBar(context, '已恢复默认备注快捷词');
                          }
                        }
                      : null,
                  icon: const Icon(Icons.restore_rounded, size: 18),
                  label: const Text('恢复默认'),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
