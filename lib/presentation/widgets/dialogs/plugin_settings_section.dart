import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../../application/providers/plugin_services.dart';
import '../plugins/plugin_ui_renderer.dart';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../application/providers/plugin_controller.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/central_control_models.dart';
import '../../../domain/entities/plugin_models.dart';
import '../../common/zuoyetie_snackbar.dart';

enum _PluginFilter { all, enabled, disabled }

/// Material Design 3 Plugin Management & Settings Console.
/// Follows MD3 surface tonal hierarchy, SegmentedButton filtering, clean tonal
/// cards, semantic capability chips, and collapsible per-plugin settings sheets.
class PluginSettingsSection extends ConsumerStatefulWidget {
  const PluginSettingsSection({super.key});

  @override
  ConsumerState<PluginSettingsSection> createState() =>
      _PluginSettingsSectionState();
}

class _PluginSettingsSectionState extends ConsumerState<PluginSettingsSection> {
  _PluginFilter _filter = _PluginFilter.all;
  final Set<String> _expandedIds = <String>{
    'official.class-countdown',
    'official.classroom-weather',
  };

  Future<void> _importPlugin(BuildContext context) async {
    final file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[
        XTypeGroup(
          label: '作业帖单文件插件包 (.ztp / .zytplugin)',
          extensions: <String>['ztp', 'zytplugin', 'zip'],
        ),
        XTypeGroup(
          label: '插件清单或旧版 JSON 包 (manifest.json)',
          extensions: <String>['json'],
        ),
      ],
    );
    if (file == null || !context.mounted) return;
    final imported = await ref
        .read(pluginControllerProvider.notifier)
        .importFromManifest(file.path, bytes:kIsWeb?await file.readAsBytes():null);
    if (!context.mounted) return;
    if (imported == null) {
      showZuoyetieSnackBar(
        context,
        '导入失败：请确认 .ztp 插件包或 manifest.json 格式有效',
        isError: true,
      );
    } else {
      setState(() => _expandedIds.add(imported.id));
      final needConsent =
          imported.requiresPrivilegedConsent ||
          (imported.runtimeScript != null &&
              imported.runtimeScript!.isNotEmpty);
      showZuoyetieSnackBar(
        context,
        needConsent
            ? '已导入插件「${imported.name}」v${imported.version}（含高级或脚本权限，请在下方确认授权）'
            : '已导入插件「${imported.name}」v${imported.version}',
        icon: Icons.extension_rounded,
      );
    }
  }

  Future<void> _exportPluginZtp(
    BuildContext context,
    ZuoyetiePluginManifest plugin,
  ) async {
    final safeName =
        '${plugin.id.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')}-${plugin.version.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')}.ztp';
    final loc = await getSaveLocation(
      suggestedName: safeName,
      acceptedTypeGroups: const <XTypeGroup>[
        XTypeGroup(label: '作业帖单文件插件包 (.ztp)', extensions: <String>['ztp']),
      ],
    );
    if (loc == null || !context.mounted) return;
    final destPath = loc.path.toLowerCase().endsWith('.ztp')
        ? loc.path
        : '${loc.path}.ztp';
    final ok = await ref
        .read(pluginControllerProvider.notifier)
        .exportPluginToZtp(plugin, destPath);
    if (!context.mounted) return;
    showZuoyetieSnackBar(
      context,
      ok ? '已导出单文件插件包：$destPath' : '导出 .ztp 插件包失败',
      isError: !ok,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final cs = Theme.of(context).colorScheme;
    final state = ref.watch(pluginControllerProvider);
    final ctrl = ref.read(pluginControllerProvider.notifier);
    final hwState = ref.watch(homeworkControllerProvider);

    final filtered = state.plugins.where((plugin) {
      final isOn = state.isEnabled(plugin);
      return switch (_filter) {
        _PluginFilter.all => true,
        _PluginFilter.enabled => isOn,
        _PluginFilter.disabled => !isOn,
      };
    }).toList();

    final enabledCount = state.enabledPlugins.length;
    final boardCardCount = state.boardCards.length;
    final settingsPageCount = state.settingsPages.length;
    final capsuleCount = state.dockCapsules.length;
    final pageCount = state.dockPages.length;
    final btnCount = state.dockButtons.length;
    final overrideCount = state.activeUiOverrides.length;
    final syncProviderCount = state.syncProviders.length;
    final hookCount = state.enabledPlugins.fold<int>(
      0,
      (sum, p) => sum + p.hooks.length,
    );
    final control = hwState.db.control;
    final allowLocalPlugins =
        !control.isActive || control.effectivePolicy.allowLocalPlugins;
    final managedById = <String, ManagedPluginDirective>{
      for (final d in control.managedPlugins) d.id: d,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // MD3 Tonal Hero Card
        Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          color: cs.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: cs.primaryContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        Icons.extension_rounded,
                        size: 26,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'TypeScript 插件扩展中心',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '支持 .ztp 单文件插件包（兼容 manifest.json），开放全界面插槽与组件接管、生命周期拦截钩子、完整数据读写与自定义远程同步引擎。',
                            style: TextStyle(
                              fontSize: 13,
                              color: cs.onSurfaceVariant,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ...<Widget>[
                      const SizedBox(width: 12),
                      IconButton.filledTonal(
                        tooltip: '重新扫描插件目录',
                        onPressed: () async {
                          await ctrl.reload();
                          if (context.mounted) {
                            showZuoyetieSnackBar(context, '已重新扫描插件目录');
                          }
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 20),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: allowLocalPlugins
                            ? () => _importPlugin(context)
                            : null,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(allowLocalPlugins ? '导入插件' : '集控已禁导入'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                // MD3 Tonal Metric Strip
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: <Widget>[
                    _MetricChip(
                      icon: Icons.check_circle_outline_rounded,
                      label: '已启用 $enabledCount / ${state.plugins.length}',
                      bg: cs.primaryContainer.withValues(alpha: 0.65),
                      fg: cs.onPrimaryContainer,
                    ),
                    if (boardCardCount > 0)
                      _MetricChip(
                        icon: Icons.dashboard_customize_outlined,
                        label: '看板卡片 $boardCardCount',
                        bg: cs.primaryContainer.withValues(alpha: 0.5),
                        fg: cs.onPrimaryContainer,
                      ),
                    if (settingsPageCount > 0)
                      _MetricChip(
                        icon: Icons.tune_rounded,
                        label: '侧栏设置页 $settingsPageCount',
                        bg: cs.secondaryContainer.withValues(alpha: 0.65),
                        fg: cs.onSecondaryContainer,
                      ),
                    _MetricChip(
                      icon: Icons.wb_sunny_outlined,
                      label: '信息胶囊 $capsuleCount',
                      bg: cs.tertiaryContainer.withValues(alpha: 0.75),
                      fg: cs.onTertiaryContainer,
                    ),
                    _MetricChip(
                      icon: Icons.view_carousel_outlined,
                      label: '胶囊页面 $pageCount',
                      bg: cs.secondaryContainer.withValues(alpha: 0.75),
                      fg: cs.onSecondaryContainer,
                    ),
                    _MetricChip(
                      icon: Icons.smart_button_rounded,
                      label: '底栏按钮 $btnCount',
                      bg: cs.surfaceContainerHighest,
                      fg: cs.onSurfaceVariant,
                    ),
                    if (hookCount > 0)
                      _MetricChip(
                        icon: Icons.gpp_good_outlined,
                        label: '拦截钩子 $hookCount',
                        bg: cs.tertiaryContainer.withValues(alpha: 0.7),
                        fg: cs.onTertiaryContainer,
                      ),
                    if (overrideCount > 0)
                      _MetricChip(
                        icon: Icons.layers_outlined,
                        label: '界面接管 $overrideCount',
                        bg: cs.errorContainer.withValues(alpha: 0.7),
                        fg: cs.onErrorContainer,
                      ),
                    if (syncProviderCount > 0)
                      _MetricChip(
                        icon: Icons.cloud_sync_outlined,
                        label: '同步引擎 $syncProviderCount',
                        bg: cs.primaryContainer.withValues(alpha: 0.7),
                        fg: cs.onPrimaryContainer,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        if (state.activeUiOverrides.isNotEmpty) ...<Widget>[
          Card(
            elevation: 0,
            margin: EdgeInsets.zero,
            color: cs.tertiaryContainer.withValues(alpha: 0.45),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.6)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.layers_rounded,
                        size: 18,
                        color: cs.onTertiaryContainer,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '当前界面组件自定义接管（${state.activeUiOverrides.length}）',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: cs.onTertiaryContainer,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final ov in state.activeUiOverrides)
                        InputChip(
                          label: Text(
                            '${kPluginUiOverrideTargetLabels[ov.spec.target] ?? ov.spec.target} ← ${ov.plugin.name}',
                          ),
                          onDeleted: control.isActive ? null : () => unawaited(
                            ctrl.approvePrivileged(ov.plugin, false),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],

        // MD3 Segmented Filter Bar (wraps gracefully on narrow 900px viewports)
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: <Widget>[
            SegmentedButton<_PluginFilter>(
              showSelectedIcon: false,
              segments: <ButtonSegment<_PluginFilter>>[
                ButtonSegment<_PluginFilter>(
                  value: _PluginFilter.all,
                  label: Text('全部 (${state.plugins.length})'),
                ),
                ButtonSegment<_PluginFilter>(
                  value: _PluginFilter.enabled,
                  label: Text('已启用 ($enabledCount)'),
                ),
                ButtonSegment<_PluginFilter>(
                  value: _PluginFilter.disabled,
                  label: Text('未启用 (${state.plugins.length - enabledCount})'),
                ),
              ],
              selected: <_PluginFilter>{_filter},
              onSelectionChanged: (next) {
                if (next.isNotEmpty) setState(() => _filter = next.first);
              },
            ),
            Text(
              '展开卡片即可调整对应插件设置',
              style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: 14),

        if (filtered.isEmpty)
          Card(
            elevation: 0,
            margin: EdgeInsets.zero,
            color: cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
              child: Column(
                children: <Widget>[
                  Icon(
                    Icons.extension_off_rounded,
                    size: 36,
                    color: cs.onSurfaceVariant,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '当前筛选下没有插件',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          for (final plugin in filtered) ...<Widget>[
            Builder(
              builder: (_) {
                final managed = managedById[plugin.id];
                final isRequiredManaged =
                    control.isActive &&
                    managed != null &&
                    managed.mode == 'required';
                final blockedByPolicy = state.isBlockedByPolicy(plugin);
                return _Md3PluginCard(
                  plugin: plugin,
                  enabled: state.isEnabled(plugin),
                  expanded: _expandedIds.contains(plugin.id),
                  values: state.settingsFor(plugin),
                  onApproveNode:
                      !control.isActive &&
                          plugin.runtimeScript != null &&
                          plugin.hasPermission('runtime:node')
                      ? (v) => unawaited(ctrl.approveNode(plugin, v))
                      : null,
                  onApprovePrivileged:
                      (!control.isActive ||
                          (!control.isManagedDevice &&
                              allowLocalPlugins && plugin.extension != null)) &&
                          !plugin.isBuiltin &&
                          plugin.requiresPrivilegedConsent
                      ? (v) => unawaited(ctrl.approvePrivileged(plugin, v))
                      : null,
                  onExportZtp:
                      !kIsWeb && !plugin.isBuiltin && plugin.sourceDir != null
                      ? () => unawaited(_exportPluginZtp(context, plugin))
                      : null,
                  isManagedByCentral: control.isActive && managed != null,
                  toggleLocked: isRequiredManaged || blockedByPolicy,
                  onToggleExpand: () => setState(() {
                    if (!_expandedIds.remove(plugin.id)) {
                      _expandedIds.add(plugin.id);
                    }
                  }),
                  onToggle: (v) {
                    if (isRequiredManaged || blockedByPolicy) return;
                    unawaited(ctrl.setPluginEnabled(plugin.id, v));
                    if (v) setState(() => _expandedIds.add(plugin.id));
                  },
                  onUpdateSetting: (k, v) =>
                      unawaited(ctrl.updatePluginSetting(plugin.id, k, v)),
                  onRemove:
                      plugin.isBuiltin ||
                          !allowLocalPlugins ||
                          isRequiredManaged
                      ? null
                      : () async {
                          final ok = await ctrl.removePlugin(plugin.id);
                          if (ok && context.mounted) {
                            showZuoyetieSnackBar(
                              context,
                              '已卸载插件「${plugin.name}」',
                            );
                          }
                        },
                  onTriggerAction: (actionId) async {
                    final res = await ctrl.runAction(
                      plugin: plugin,
                      actionId: actionId,
                      db: hwState.db,
                      activeDate: hwState.activeDate,
                    );
                    if ((res.isError || plugin.hasPermission('ui:notify')) &&
                        res.notice != null &&
                        context.mounted) {
                      showZuoyetieSnackBar(
                        context,
                        res.notice!,
                        isError: res.isError,
                      );
                    }
                  },
                );
              },
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
  });

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _Md3PluginCard extends StatelessWidget {
  const _Md3PluginCard({
    required this.plugin,
    required this.enabled,
    required this.expanded,
    required this.values,
    required this.onToggleExpand,
    required this.onToggle,
    required this.onUpdateSetting,
    required this.onTriggerAction,
    this.onApproveNode,
    this.onApprovePrivileged,
    this.onExportZtp,
    this.isManagedByCentral = false,
    this.toggleLocked = false,
    this.onRemove,
  });

  final ZuoyetiePluginManifest plugin;
  final bool enabled;
  final bool expanded;
  final Map<String, dynamic> values;
  final VoidCallback onToggleExpand;
  final ValueChanged<bool> onToggle;
  final void Function(String key, dynamic value) onUpdateSetting;
  final ValueChanged<String> onTriggerAction;
  final ValueChanged<bool>? onApproveNode;
  final ValueChanged<bool>? onApprovePrivileged;
  final VoidCallback? onExportZtp;
  final bool isManagedByCentral;
  final bool toggleLocked;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasSettings =
        plugin.hasPermission('settings:register') && plugin.settings.isNotEmpty;

    return Material(
      color: enabled ? cs.surfaceContainerLow : cs.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: enabled
              ? cs.outlineVariant.withValues(alpha: 0.7)
              : cs.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Top header tile
          InkWell(
            onTap: enabled && hasSettings ? onToggleExpand : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: enabled
                          ? cs.primaryContainer
                          : cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      resolvePluginIcon(plugin.icon),
                      size: 22,
                      color: enabled
                          ? cs.onPrimaryContainer
                          : cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Flexible(
                              child: Text(
                                plugin.name,
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: cs.onSurface,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'v${plugin.version}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        if (plugin.description.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 3),
                          Text(
                            plugin.description,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: cs.onSurfaceVariant,
                              height: 1.35,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: <Widget>[
                            if (isManagedByCentral)
                              _CapabilityPill(
                                label: toggleLocked ? '集控强制托管' : '集控下发',
                                bg: cs.primaryContainer,
                                fg: cs.onPrimaryContainer,
                              ),
                            if (plugin.isBuiltin)
                              _CapabilityPill(
                                label: '官方内置',
                                bg: cs.surfaceContainerHighest,
                                fg: cs.onSurfaceVariant,
                              ),
                            if (plugin.boardCards.isNotEmpty)
                              _CapabilityPill(
                                label: '${plugin.boardCards.length} 看板卡片',
                                bg: cs.primaryContainer.withValues(alpha: 0.75),
                                fg: cs.onPrimaryContainer,
                              ),
                            if (plugin.settingsPages.isNotEmpty)
                              _CapabilityPill(
                                label: '${plugin.settingsPages.length} 独立设置页',
                                bg: cs.secondaryContainer,
                                fg: cs.onSecondaryContainer,
                              ),
                            if (plugin.dockCapsules.isNotEmpty)
                              _CapabilityPill(
                                label: '${plugin.dockCapsules.length} 信息胶囊',
                                bg: cs.tertiaryContainer,
                                fg: cs.onTertiaryContainer,
                              ),
                            if (plugin.dockPages.isNotEmpty)
                              _CapabilityPill(
                                label: '${plugin.dockPages.length} 胶囊切页',
                                bg: cs.secondaryContainer,
                                fg: cs.onSecondaryContainer,
                              ),
                            if (plugin.dockButtons.isNotEmpty)
                              _CapabilityPill(
                                label: '${plugin.dockButtons.length} 底栏按钮',
                                bg: cs.primaryContainer.withValues(alpha: 0.7),
                                fg: cs.onPrimaryContainer,
                              ),
                            if (plugin.hooks.isNotEmpty)
                              _CapabilityPill(
                                label: '${plugin.hooks.length} 生命周期钩子',
                                bg: cs.tertiaryContainer,
                                fg: cs.onTertiaryContainer,
                              ),
                            if (plugin.uiSlots.isNotEmpty)
                              _CapabilityPill(
                                label: '${plugin.uiSlots.length} 界面插槽',
                                bg: cs.secondaryContainer,
                                fg: cs.onSecondaryContainer,
                              ),
                            if (plugin.uiOverrides.isNotEmpty)
                              _CapabilityPill(
                                label: '${plugin.uiOverrides.length} 组件接管',
                                bg: cs.errorContainer,
                                fg: cs.onErrorContainer,
                              ),
                            if (plugin.syncProviders.isNotEmpty)
                              _CapabilityPill(
                                label: '${plugin.syncProviders.length} 远程同步',
                                bg: cs.primaryContainer,
                                fg: cs.onPrimaryContainer,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (onExportZtp != null)
                    IconButton(
                      tooltip: '导出 .ztp 插件包',
                      onPressed: onExportZtp,
                      icon: Icon(
                        Icons.archive_outlined,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  if (onRemove != null)
                    IconButton(
                      tooltip: '卸载插件',
                      onPressed: onRemove,
                      icon: Icon(Icons.delete_outline_rounded, color: cs.error),
                    ),
                  if (enabled && hasSettings)
                    IconButton(
                      tooltip: expanded ? '收起设置' : '展开设置',
                      onPressed: onToggleExpand,
                      icon: Icon(
                        expanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  Switch(
                    value: enabled,
                    onChanged: toggleLocked ? null : onToggle,
                  ),
                ],
              ),
            ),
          ),

          if (enabled && onApproveNode != null)
            SwitchListTile(
              title: Text('允许此插件 v${plugin.version} 运行 Node'),
              subtitle: const Text('仅对可信代码开启。脚本可使用本机文件和网络。'),
              value: values['__hostNodeVersion'] == plugin.version,
              onChanged: onApproveNode,
            ),
          if (enabled && onApprovePrivileged != null)
            SwitchListTile(
              key: ValueKey<String>('plugin-approve-privileged-${plugin.id}'),
              title: Text('允许此插件 v${plugin.version} 使用高级扩展权限'),
              subtitle: Text(
                '含：${plugin.sensitivePermissions.map((p) => kPluginPermissionLabels[p] ?? p).join('、')}',
              ),
              value: values['__hostPrivilegedVersion'] == plugin.approvalKey,
              onChanged: onApprovePrivileged,
            ),
          if (enabled && plugin.backgroundServices.isNotEmpty)
            _ServicesPanel(plugin),
          // Collapsible MD3 Settings Body
          if (enabled && hasSettings && expanded)
            Material(
              color: cs.surfaceContainer.withValues(alpha: 0.55),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: cs.outlineVariant.withValues(alpha: 0.45),
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Icon(Icons.tune_rounded, size: 15, color: cs.primary),
                          const SizedBox(width: 6),
                          Text(
                            '插件配置项',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: cs.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      for (
                        var i = 0;
                        i < plugin.settings.length;
                        i++
                      ) ...<Widget>[
                        _Md3SettingItem(
                          spec: plugin.settings[i],
                          value:
                              values[plugin.settings[i].key] ??
                              plugin.settings[i].defaultValue,
                          onChanged: (v) =>
                              onUpdateSetting(plugin.settings[i].key, v),
                          onAction: plugin.settings[i].actionId != null
                              ? () => onTriggerAction(
                                  plugin.settings[i].actionId!,
                                )
                              : null,
                        ),
                        if (i < plugin.settings.length - 1)
                          Divider(
                            height: 12,
                            color: cs.outlineVariant.withValues(alpha: 0.35),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CapabilityPill extends StatelessWidget {
  const _CapabilityPill({
    required this.label,
    required this.bg,
    required this.fg,
  });

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

class _Md3SettingItem extends StatelessWidget {
  const _Md3SettingItem({
    required this.spec,
    required this.value,
    required this.onChanged,
    this.onAction,
  });

  final PluginSettingSpec spec;
  final dynamic value;
  final ValueChanged<dynamic> onChanged;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    switch (spec.type) {
      case PluginSettingType.toggle:
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            spec.label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
          subtitle: spec.subtitle.isNotEmpty
              ? Text(
                  spec.subtitle,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                )
              : null,
          value: value == true,
          onChanged: onChanged,
        );

      case PluginSettingType.slider:
        final safeMin = spec.min;
        final safeMax = spec.max > safeMin ? spec.max : safeMin + 1.0;
        final rawVal = value;
        final double current = rawVal is num
            ? rawVal.toDouble().clamp(safeMin, safeMax).toDouble()
            : safeMin;
        final isFractional = spec.step > 0 && spec.step < 1;
        final divisions = spec.step > 0
            ? ((safeMax - safeMin) / spec.step).round().clamp(1, 200)
            : null;
        final formattedVal = isFractional
            ? current.toStringAsFixed(1)
            : '${current.round()}';
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          spec.label,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurface,
                          ),
                        ),
                        if (spec.subtitle.isNotEmpty)
                          Text(
                            spec.subtitle,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      formattedVal,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: cs.onPrimaryContainer,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: <Widget>[
                  Text(
                    isFractional
                        ? safeMin.toStringAsFixed(1)
                        : '${safeMin.round()}',
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                  ),
                  Expanded(
                    child: Slider(
                      value: current,
                      min: safeMin,
                      max: safeMax,
                      divisions: divisions,
                      onChanged: (v) => onChanged(
                        isFractional
                            ? double.parse(v.toStringAsFixed(2))
                            : v.round(),
                      ),
                    ),
                  ),
                  Text(
                    isFractional
                        ? safeMax.toStringAsFixed(1)
                        : '${safeMax.round()}',
                    style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ],
          ),
        );

      case PluginSettingType.select:
        final current = value?.toString();
        final valid = spec.options.any((o) => o.value == current)
            ? current
            : (spec.options.isNotEmpty ? spec.options.first.value : null);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: <Widget>[
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      spec.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                    if (spec.subtitle.isNotEmpty)
                      Text(
                        spec.subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: cs.outlineVariant.withValues(alpha: 0.8),
                  ),
                ),
                child: DropdownButton<String>(
                  value: valid,
                  underline: const SizedBox.shrink(),
                  borderRadius: BorderRadius.circular(14),
                  items: <DropdownMenuItem<String>>[
                    for (final opt in spec.options)
                      DropdownMenuItem<String>(
                        value: opt.value,
                        child: Text(opt.label),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) onChanged(v);
                  },
                ),
              ),
            ],
          ),
        );

      case PluginSettingType.action:
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            spec.label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: cs.onSurface,
            ),
          ),
          subtitle: spec.subtitle.isNotEmpty
              ? Text(
                  spec.subtitle,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                )
              : null,
          trailing: FilledButton.tonal(
            onPressed: onAction,
            child: Text(spec.actionLabel ?? '执行'),
          ),
        );

      case PluginSettingType.text:
      case PluginSettingType.multiline:
      case PluginSettingType.number:
      case PluginSettingType.time:
      case PluginSettingType.color:
      case PluginSettingType.list:
        final rawVal = value;
        final String displayVal = rawVal is List<dynamic>
            ? rawVal.map((dynamic e) => e.toString()).join(', ')
            : '${rawVal ?? ''}';
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: <Widget>[
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      spec.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                    if (spec.subtitle.isNotEmpty)
                      Text(
                        spec.subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 3,
                child: _InlineTextSettingField(
                  initialValue: displayVal,
                  isNumber: spec.type == PluginSettingType.number,
                  isMultiline: spec.type == PluginSettingType.multiline,
                  isList: spec.type == PluginSettingType.list,
                  onSubmitted: onChanged,
                ),
              ),
            ],
          ),
        );
    }
  }
}

class _InlineTextSettingField extends StatefulWidget {
  const _InlineTextSettingField({
    required this.initialValue,
    required this.isNumber,
    this.isMultiline = false,
    this.isList = false,
    required this.onSubmitted,
  });

  final String initialValue;
  final bool isNumber;
  final bool isMultiline;
  final bool isList;
  final ValueChanged<dynamic> onSubmitted;

  @override
  State<_InlineTextSettingField> createState() =>
      _InlineTextSettingFieldState();
}

class _InlineTextSettingFieldState extends State<_InlineTextSettingField> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialValue);
  }

  @override
  void didUpdateWidget(covariant _InlineTextSettingField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialValue != widget.initialValue &&
        _ctrl.text != widget.initialValue) {
      _ctrl.text = widget.initialValue;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _commit(String raw) {
    if (widget.isNumber) {
      final parsed = num.tryParse(raw.trim());
      if (parsed != null) widget.onSubmitted(parsed);
    } else if (widget.isList) {
      final items = raw
          .split(RegExp(r'[,，\n]'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      widget.onSubmitted(items);
    } else {
      widget.onSubmitted(raw);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return TextField(
      controller: _ctrl,
      maxLines: widget.isMultiline ? 3 : 1,
      keyboardType: widget.isNumber ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: cs.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 11,
        ),
      ),
      onChanged: _commit,
      onSubmitted: _commit,
    );
  }
}

/// Full settings destinations share the same rendering engine and preferences
/// as dock pages, while remaining behind the host settings lock.
class PluginSettingsPage extends ConsumerWidget {
  const PluginSettingsPage({
    super.key,
    required this.entry,
    this.showSubtitle = true,
  });
  final RegisteredDockPage entry;
  final bool showSubtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = entry.plugin, page = entry.page;
    final hw = ref.watch(homeworkControllerProvider);
    final reg = ref.watch(pluginControllerProvider);
    final ctrl = ref.read(pluginControllerProvider.notifier);
    final values = reg.settingsFor(p);
    Future<void> action(String id, Map<String, dynamic> params) async {
      final res = await ctrl.runAction(
        plugin: p,
        actionId: id,
        params: params,
        db: hw.db,
        activeDate: hw.activeDate,
      );
      if (!context.mounted ||
          !ref
              .read(pluginControllerProvider)
              .settingsPages
              .any((e) => e.plugin == p)) {
        return;
      }
      if (res.copyText != null && p.hasPermission('clipboard:write')) {
        await Clipboard.setData(ClipboardData(text: res.copyText!));
      }
      if (!context.mounted) return;
      if (res.notice != null && (res.isError || p.hasPermission('ui:notify'))) {
        showZuoyetieSnackBar(context, res.notice!, isError: res.isError);
      }
      if (res.openPageKey != null) {
        ctrl.openPage(res.openPageKey);
        Navigator.of(context).pop();
      }
      if (res.modalBody != null &&
          p.hasPermission('ui:modal') &&
          context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(res.modalTitle ?? p.name),
            content: SingleChildScrollView(
              child: PluginUiRenderer(
                node: res.modalBody!,
                plugin: p,
                controller: ctrl,
                db: hw.db,
                activeDate: hw.activeDate,
                onAction: action,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('关闭'),
              ),
            ],
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.primaryContainer.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '插件 · ${p.name}   v${p.version}',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        if (showSubtitle && page.subtitle.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(page.subtitle),
          ),
        const SizedBox(height: 16),
        PluginUiRenderer(
          node: page.body,
          plugin: p,
          controller: ctrl,
          db: hw.db,
          activeDate: hw.activeDate,
          onAction: action,
        ),
        for (final spec in p.settings)
          if (page.settingKeys.contains(spec.key)) ...[
            const Divider(height: 26),
            _Md3SettingItem(
              spec: spec,
              value: values[spec.key] ?? spec.defaultValue,
              onChanged: (v) => ctrl.updatePluginSetting(p.id, spec.key, v),
              onAction: spec.actionId == null
                  ? null
                  : () => action(spec.actionId!, {}),
            ),
          ],
      ],
    );
  }
}

class _ServicesPanel extends ConsumerWidget {
  const _ServicesPanel(this.plugin);
  final ZuoyetiePluginManifest plugin;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final managed = ref.watch(
      homeworkControllerProvider.select((s) => s.db.control.isActive),
    );
    final approved =
        ref
            .watch(pluginControllerProvider)
            .settingsMap[plugin.id]?['__hostServiceVersion'] ==
        plugin.version;
    final statuses = ref.watch(pluginServicesProvider);
    return Column(
      children: [
        if (!managed)
          SwitchListTile(
            title: const Text('允许常驻后台服务'),
            subtitle: const Text('需同时允许 Node。离开页面后仍会运行，停用插件或退出应用时停止。'),
            value: approved,
            onChanged: (v) => ref
                .read(pluginControllerProvider.notifier)
                .approveServices(plugin, v),
          ),
        for (final spec in plugin.backgroundServices)
          Builder(
            builder: (context) {
              final key = plugin.fullPageKey(spec.id);
              final status = statuses[key] ?? '等待加载';
              final retry = ref
                  .read(pluginServicesProvider.notifier)
                  .canRetry(key);
              return ListTile(
                leading: Icon(
                  status == '运行中'
                      ? Icons.play_circle_outline
                      : Icons.sensors_off_outlined,
                ),
                title: Text(spec.label),
                subtitle: Text(status),
                trailing: retry
                    ? TextButton(
                        onPressed: () => ref
                            .read(pluginServicesProvider.notifier)
                            .retry(key),
                        child: const Text('重试'),
                      )
                    : null,
              );
            },
          ),
      ],
    );
  }
}
