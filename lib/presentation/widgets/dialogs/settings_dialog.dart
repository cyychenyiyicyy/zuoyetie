import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'about_section.dart';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/desktop_shell_controller.dart';
import '../../../application/providers/homework_controller.dart';
import '../../../core/constants/app_constants.dart';
import 'central_control_settings_section.dart';
import 'checkin_settings_section.dart';
import 'cloud_ai_settings_section.dart';
import 'plugin_settings_section.dart';
import 'subject_settings.dart';
import 'setup_wizard.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/homework_db.dart';
import '../../common/modal_dialog_helper.dart';
import '../../common/zuoyetie_snackbar.dart';
import 'share_preview_dialog.dart';

class SettingsDialog extends ConsumerStatefulWidget {
  const SettingsDialog({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  ConsumerState<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends ConsumerState<SettingsDialog> {
  late int _tab;
  double? _previewScale;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 10);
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
              width: 202,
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
                    child: Row(
                      children: [
                        Image.asset(
                          'assets/icons/icon64.png',
                          width: 33,
                          height: 33,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '${AppConstants.appName}设置',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: t.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          _RailTab(
                            icon: Icons.palette_rounded,
                            label: '显示与外观',
                            selected: _tab == 0,
                            onTap: () => setState(() => _tab = 0),
                          ),
                          _RailTab(
                            icon: Icons.dashboard_customize_outlined,
                            label: '卡片样式',
                            selected: _tab == 4,
                            onTap: () => setState(() => _tab = 4),
                          ),
                          _RailTab(
                            icon: Icons.menu_book_rounded,
                            label: '科目与作业本',
                            selected: _tab == 1,
                            onTap: () => setState(() => _tab = 1),
                          ),
                          _RailTab(
                            icon: Icons.fact_check_outlined,
                            label: '班级与登记',
                            selected: _tab == 8,
                            onTap: () => setState(() => _tab = 8),
                          ),
                          _RailTab(
                            icon: Icons.extension_rounded,
                            label: '插件扩展',
                            selected: _tab == 9,
                            onTap: () => setState(() => _tab = 9),
                          ),
                          if (!kIsWeb)
                            _RailTab(
                              icon: Icons.admin_panel_settings_rounded,
                              label: hwState.db.control.isActive
                                  ? '集控中心 · 已连接'
                                  : '集控中心',
                              selected: _tab == 10,
                              onTap: () => setState(() => _tab = 10),
                            ),
                          if (!kIsWeb)
                            _RailTab(
                              icon: Icons.cloud_sync_rounded,
                              label: '作业同步',
                              selected: _tab == 2,
                              onTap: () => setState(() => _tab = 2),
                            ),
                          if (!kIsWeb)
                            _RailTab(
                              icon: Icons.auto_awesome_rounded,
                              label: 'AI 接入',
                              selected: _tab == 7,
                              onTap: () => setState(() => _tab = 7),
                            ),
                          if (!kIsWeb)
                            _RailTab(
                              icon: Icons.storage_rounded,
                              label: '数据管理',
                              selected: _tab == 3,
                              onTap: () => setState(() => _tab = 3),
                            ),
                          if (!kIsWeb)
                            _RailTab(
                              icon: Icons.privacy_tip_outlined,
                              label: '引导与隐私',
                              selected: _tab == 5,
                              onTap: () => setState(() => _tab = 5),
                            ),
                          _RailTab(
                            icon: Icons.info_outline_rounded,
                            label: '关于',
                            selected: _tab == 6,
                            onTap: () => setState(() => _tab = 6),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      '作业帖\nv${AppConstants.appVersion}',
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
                            '科目与作业本',
                            '作业同步',
                            '数据管理',
                            '卡片样式',
                            '引导与隐私',
                            '关于',
                            'AI 接入',
                            '班级与登记',
                            '插件扩展',
                            '集控中心',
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
                      child: _tab == 4
                          ? const SubjectSettings(studio: true, scrollable: true)
                          : SingleChildScrollView(
                              key: ValueKey(_tab),
                              child: switch (_tab) {
                                0 => _buildDisplayTab(hwState.db, t),
                                1 => const SubjectSettings(),
                                5 => const UsageSettings(),
                                6 => const AboutSection(),
                                2 => CloudAiSettingsSection(
                                  onOpenCentralControl: () =>
                                      setState(() => _tab = 10),
                                ),
                                7 => CloudAiSettingsSection(
                                  aiOnly: true,
                                  onOpenCentralControl: () =>
                                      setState(() => _tab = 10),
                                ),
                                8 => const CheckinSettingsSection(),
                                9 => const PluginSettingsSection(),
                                10 => const CentralControlSettingsSection(),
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
    final policy = db.control.isActive ? db.control.effectivePolicy : null;
    final themeLocked = policy?.lockTheme == true;
    final scaleLocked = policy?.lockScale == true;
    final startupLocked = policy?.lockStartupWindow == true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.dashboard_customize_outlined, color: t.primary),
          title: const Text('卡片样式'),
          subtitle: Text(
            policy?.allowCardStudio == false
                ? '集控策略已锁定卡片工坊'
                : '为每个科目单独设计背景，拖动元素调整布局',
          ),
          trailing: FilledButton.tonal(
            onPressed: policy?.allowCardStudio == false
                ? null
                : () => setState(() => _tab = 4),
            child: const Text('设计卡片'),
          ),
        ),
        const Divider(height: 24),
        Text(
          themeLocked ? '界面主题（已由集控锁定）' : '界面主题',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        IgnorePointer(
          ignoring: themeLocked,
          child: Opacity(
            opacity: themeLocked ? 0.55 : 1.0,
            child: Row(
              children: <Widget>[
                _ThemePreviewCard(
                  id: 'light',
                  title: '白板（浅色）',
                  subtitle: '日间高对比护眼绿',
                  bg: ZuoyetieTokens.light.surface,
                  accent: ZuoyetieTokens.light.primary,
                  selected: db.prefs.theme == 'light',
                  onTap: () => ctrl.setTheme('light'),
                ),
                const SizedBox(width: 12),
                _ThemePreviewCard(
                  id: 'dark',
                  title: '黑板（深色）',
                  subtitle: '教室低眩光深色板面',
                  bg: ZuoyetieTokens.dark.surface,
                  accent: ZuoyetieTokens.dark.primary,
                  selected: db.prefs.theme == 'dark',
                  onTap: () => ctrl.setTheme('dark'),
                ),
                const SizedBox(width: 12),
                _ThemePreviewCard(
                  id: 'christmas',
                  title: '暖冬圣诞（节日）',
                  subtitle: '姜饼松枝与全套圣诞卡片',
                  bg: ZuoyetieTokens.christmas.surface,
                  accent: ZuoyetieTokens.christmas.primary,
                  selected: db.prefs.theme == 'christmas',
                  onTap: () => ctrl.setTheme('christmas'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Divider(),
        ListTile(
          title: Text(
            '整屏字号（${((_previewScale ?? db.prefs.scale) * 100).round()}%）${scaleLocked ? ' · 集控已锁定' : ''}',
          ),
          subtitle: Slider(
            value: _previewScale ?? db.prefs.scale,
            min: AppConstants.minScale,
            max: AppConstants.maxScale,
            divisions: 50,
            onChanged: scaleLocked ? null : (v) => setState(() => _previewScale = v),
            onChangeEnd: scaleLocked
                ? null
                : (v) {
                    setState(() => _previewScale = null);
                    unawaited(ctrl.setZoomScale(v));
                  },
          ),
          trailing: TextButton(
            onPressed: scaleLocked
                ? null
                : () => ctrl.setZoomScale(AppConstants.defaultScale),
            child: const Text('恢复 100%'),
          ),
        ),
        const Divider(),
        if (!kIsWeb)
          ListTile(
            leading: Icon(Icons.open_in_full_rounded, color: t.primary),
            title: Text(startupLocked ? '启动时窗口状态（集控已锁定）' : '启动时窗口状态'),
            subtitle: const Text('下次打开看板时生效，后台启动仍保持静默'),
            trailing: DropdownButton<StartupWindow>(
              value: db.prefs.startupWindow,
              items: const [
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
        if (!kIsWeb)
          ListTile(
            leading: Icon(
              Icons.picture_in_picture_alt_rounded,
              color: t.primary,
            ),
            title: const Text('切换小窗置顶模式'),
            subtitle: Text(
              policy?.allowMiniMode == false
                  ? '集控策略已禁用小窗模式'
                  : '浮在课件上方，随时展开完整看板',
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
          subtitle: const Text('包含卡片图片和科目设置，不包含云同步与 AI 密钥'),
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
                    Text(
                      '危险操作：抹掉全部数据',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '清空本地所有日期的作业记录与自定义设置，操作不可恢复',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: t.error,
                  foregroundColor: Colors.white,
                ),
                onPressed: hwState.db.control.isActive &&
                        !hwState.db.control.effectivePolicy.allowWipeData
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
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          dense: true,
          selected: selected,
          selectedTileColor: t.primaryContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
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
                  Flexible(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: id == 'dark' ? Colors.white : Colors.black87,
                      ),
                      overflow: TextOverflow.ellipsis,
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
