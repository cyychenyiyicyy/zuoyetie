import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../../application/providers/plugin_services.dart';
import '../plugins/plugin_ui_renderer.dart';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../application/providers/mortise_extension_host.dart';
import '../../../application/providers/plugin_controller.dart';
import '../../../domain/entities/central_control_models.dart';
import '../../../domain/entities/plugin_models.dart';
import '../../common/zuoyetie_snackbar.dart';
import '../plugins/mortise_brand_mark.dart';

enum _PluginFilter { all, enabled, disabled }

/// Clean Google Material Design 3 Plugin & Extension Management Page.
/// Compact top filter/action bar, scannable M3 tonal list cards, inline
/// authorization & collapsible settings, and pinned bottom-left Mortise mark.
class PluginSettingsSection extends ConsumerStatefulWidget {
  const PluginSettingsSection({super.key, this.scrollable = false});

  /// When true (inside [SettingsDialog]), the list scrolls independently while
  /// the filter/import bar stays at top and the Mortise footer stays pinned at
  /// bottom-left.
  final bool scrollable;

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
          label: 'Mortise 扩展包 (.mortise)',
          extensions: <String>['mortise'],
        ),
      ],
    );
    if (file == null || !context.mounted) return;
    final imported = await ref
        .read(pluginControllerProvider.notifier)
        .importFromManifest(
          file.path,
          bytes: kIsWeb ? await file.readAsBytes() : null,
        );
    if (!context.mounted) return;
    if (imported == null) {
      final err =
          ref.read(pluginControllerProvider).lastError ??
          '导入失败：请确认 .mortise 扩展包格式有效';
      showZuoyetieSnackBar(context, err, isError: true);
    } else {
      setState(() => _expandedIds.add(imported.id));
      final needConsent = imported.requiresPrivilegedConsent;
      showZuoyetieSnackBar(
        context,
        needConsent
            ? '已导入「${imported.name}」v${imported.version}，请在列表中确认授权后生效'
            : '已导入「${imported.name}」v${imported.version}',
        icon: Icons.extension_rounded,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final state = ref.watch(pluginControllerProvider);
    final ctrl = ref.read(pluginControllerProvider.notifier);
    final hwState = ref.watch(homeworkControllerProvider);
    final mortiseHost = ref.watch(mortiseHostProvider);

    final filtered = state.plugins.where((plugin) {
      final isOn = state.isEnabled(plugin);
      return switch (_filter) {
        _PluginFilter.all => true,
        _PluginFilter.enabled => isOn,
        _PluginFilter.disabled => !isOn,
      };
    }).toList();

    final enabledCount = state.enabledPlugins.length;
    final control = hwState.db.control;
    final allowLocalPlugins =
        !control.isActive || control.effectivePolicy.allowLocalPlugins;
    final managedById = <String, ManagedPluginDirective>{
      for (final d in control.managedPlugins) d.id: d,
    };

    final toolbar = Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 10,
      children: <Widget>[
        SegmentedButton<_PluginFilter>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
          segments: <ButtonSegment<_PluginFilter>>[
            ButtonSegment<_PluginFilter>(
              value: _PluginFilter.all,
              label: Text('全部 ${state.plugins.length}'),
            ),
            ButtonSegment<_PluginFilter>(
              value: _PluginFilter.enabled,
              label: Text('已启用 $enabledCount'),
            ),
            ButtonSegment<_PluginFilter>(
              value: _PluginFilter.disabled,
              label: Text('未启用 ${state.plugins.length - enabledCount}'),
            ),
          ],
          selected: <_PluginFilter>{_filter},
          onSelectionChanged: (next) {
            if (next.isNotEmpty) setState(() => _filter = next.first);
          },
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            IconButton(
              tooltip: '重新扫描扩展目录',
              onPressed: () async {
                await ctrl.reload();
                if (context.mounted) {
                  showZuoyetieSnackBar(context, '已重新扫描扩展目录');
                }
              },
              icon: Icon(
                Icons.refresh_rounded,
                size: 20,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 6),
            FilledButton.tonalIcon(
              key: const ValueKey<String>('plugin-import-btn'),
              onPressed: allowLocalPlugins
                  ? () => _importPlugin(context)
                  : null,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(allowLocalPlugins ? '导入扩展' : '集控已禁导入'),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
              ),
            ),
          ],
        ),
      ],
    );

    final listChildren = <Widget>[
      if (state.deprecatedLegacyPlugins.isNotEmpty) ...<Widget>[
        Container(
          key: const ValueKey<String>('deprecated-legacy-plugins-banner'),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: cs.secondaryContainer.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: cs.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: cs.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      '检测到 ${state.deprecatedLegacyPlugins.length} 个旧版 .ztp 插件（已弃用且不再运行）',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: cs.onSecondaryContainer,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'v2.1.0 起统一使用 Mortise (.mortise) 扩展体系。残留项目：${state.deprecatedLegacyPlugins.map((e) => e.name).join('、')}',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSecondaryContainer.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
              if (allowLocalPlugins) ...<Widget>[
                const SizedBox(width: 10),
                TextButton(
                  onPressed: () async {
                    final n = await ctrl.removeAllDeprecatedLegacyPlugins();
                    if (context.mounted && n > 0) {
                      showZuoyetieSnackBar(context, '已清理 $n 个旧版 .ztp 插件残留');
                    }
                  },
                  child: const Text('清理残留'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
      if (state.activeUiOverrides.isNotEmpty) ...<Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: cs.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              Icon(Icons.layers_outlined, size: 16, color: cs.onSurfaceVariant),
              Text(
                '界面接管',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurfaceVariant,
                ),
              ),
              for (final ov in state.activeUiOverrides)
                InputChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    '${kPluginUiOverrideTargetLabels[ov.spec.target] ?? ov.spec.target} · ${ov.plugin.name}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  onDeleted: control.isActive
                      ? null
                      : () =>
                            unawaited(ctrl.approvePrivileged(ov.plugin, false)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
      if (filtered.isEmpty)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.4)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.extension_off_outlined,
                size: 32,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(height: 8),
              Text(
                '当前筛选下没有扩展',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        )
      else
        for (var i = 0; i < filtered.length; i++) ...<Widget>[
          Builder(
            builder: (_) {
              final plugin = filtered[i];
              final managed = managedById[plugin.id];
              final isRequiredManaged =
                  control.isActive &&
                  managed != null &&
                  managed.mode == 'required';
              final blockedByPolicy = state.isBlockedByPolicy(plugin);
              final isMortiseFaulted = mortiseHost.faultedIds.contains(
                plugin.id,
              );
              return _Md3PluginCard(
                plugin: plugin,
                enabled: state.isEnabled(plugin),
                expanded: _expandedIds.contains(plugin.id),
                values: state.settingsFor(plugin),
                isMortiseFaulted: isMortiseFaulted,
                onApproveNode: null,
                onApprovePrivileged:
                    (!control.isActive ||
                            (!control.isManagedDevice &&
                                allowLocalPlugins &&
                                plugin.mortise != null)) &&
                        !plugin.isBuiltin &&
                        plugin.requiresPrivilegedConsent
                    ? (v) => unawaited(ctrl.approvePrivileged(plugin, v))
                    : null,
                onExportZtp: null,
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
                  if (v &&
                      plugin.hasPermission('settings:register') &&
                      plugin.settings.isNotEmpty) {
                    setState(() => _expandedIds.add(plugin.id));
                  }
                },
                onUpdateSetting: (k, v) =>
                    unawaited(ctrl.updatePluginSetting(plugin.id, k, v)),
                onRemove:
                    plugin.isBuiltin || !allowLocalPlugins || isRequiredManaged
                    ? null
                    : () async {
                        final ok = await ctrl.removePlugin(plugin.id);
                        if (ok && context.mounted) {
                          showZuoyetieSnackBar(
                            context,
                            '已卸载「${plugin.name}」',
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
          if (i < filtered.length - 1) const SizedBox(height: 10),
        ],
    ];

    final footer = Padding(
      key: const ValueKey<String>('mortise-powered-by-footer'),
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Divider(
            height: 1,
            color: cs.outlineVariant.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              const MortiseBrandMark(size: 20),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'powered by mortise',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.15,
                    color: cs.onSurfaceVariant.withValues(alpha: 0.85),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (widget.scrollable) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          toolbar,
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 4),
              children: listChildren,
            ),
          ),
          footer,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        toolbar,
        const SizedBox(height: 12),
        ...listChildren,
        const SizedBox(height: 8),
        footer,
      ],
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
    this.isMortiseFaulted = false,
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
  final bool isMortiseFaulted;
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

    final String? originLabel = isManagedByCentral
        ? (toggleLocked ? '集控托管' : '集控下发')
        : plugin.isMortise
        ? (plugin.mortise!.isThemeOnly ? 'Mortise 主题' : 'Mortise')
        : plugin.extension != null
        ? '统一场景'
        : plugin.isBuiltin
        ? '内置'
        : null;

    return Material(
      color: enabled ? cs.surfaceContainerLow : cs.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: enabled
              ? cs.outlineVariant.withValues(alpha: 0.7)
              : cs.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          InkWell(
            onTap: enabled && hasSettings ? onToggleExpand : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: enabled
                          ? cs.primaryContainer
                          : cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      resolvePluginIcon(plugin.icon),
                      size: 20,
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
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: cs.onSurface,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'v${plugin.version}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            if (originLabel != null) ...<Widget>[
                              const SizedBox(width: 8),
                              _TagPill(
                                label: originLabel,
                                bg: plugin.isMortise
                                    ? cs.primaryContainer.withValues(alpha: 0.7)
                                    : cs.surfaceContainerHigh,
                                fg: plugin.isMortise
                                    ? cs.onPrimaryContainer
                                    : cs.onSurfaceVariant,
                              ),
                            ],
                          ],
                        ),
                        if (plugin.description.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 3),
                          Text(
                            plugin.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: cs.onSurfaceVariant,
                              height: 1.35,
                            ),
                          ),
                        ],
                        if (enabled && isMortiseFaulted) ...<Widget>[
                          const SizedBox(height: 5),
                          Text(
                            '运行异常，已安全回退到标准看板',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: cs.error,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (onExportZtp != null)
                    IconButton(
                      tooltip: '导出 .ztp 插件包',
                      visualDensity: VisualDensity.compact,
                      onPressed: onExportZtp,
                      icon: Icon(
                        Icons.archive_outlined,
                        size: 19,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  if (onRemove != null)
                    IconButton(
                      tooltip: '卸载扩展',
                      visualDensity: VisualDensity.compact,
                      onPressed: onRemove,
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 19,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  if (enabled && hasSettings)
                    IconButton(
                      tooltip: expanded ? '收起设置' : '插件设置',
                      visualDensity: VisualDensity.compact,
                      onPressed: onToggleExpand,
                      icon: Icon(
                        expanded
                            ? Icons.expand_less_rounded
                            : Icons.tune_rounded,
                        size: 19,
                        color: expanded ? cs.primary : cs.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(width: 2),
                  Switch(
                    value: enabled,
                    onChanged: toggleLocked ? null : onToggle,
                  ),
                ],
              ),
            ),
          ),

          if (enabled && onApproveNode != null) ...<Widget>[
            Divider(
              height: 1,
              color: cs.outlineVariant.withValues(alpha: 0.35),
            ),
            SwitchListTile(
              dense: true,
              title: Text(
                '允许此插件 v${plugin.version} 运行 Node',
                style: const TextStyle(fontSize: 13),
              ),
              subtitle: const Text(
                '仅对可信代码开启。脚本可使用本机文件和网络。',
                style: TextStyle(fontSize: 12),
              ),
              value: values['__hostNodeVersion'] == plugin.version,
              onChanged: onApproveNode,
            ),
          ],
          if (enabled && onApprovePrivileged != null) ...<Widget>[
            Divider(
              height: 1,
              color: cs.outlineVariant.withValues(alpha: 0.35),
            ),
            SwitchListTile(
              key: ValueKey<String>('plugin-approve-privileged-${plugin.id}'),
              dense: true,
              title: Text(
                plugin.isMortise
                    ? '授权运行此 Mortise 扩展 v${plugin.version}'
                    : '允许此插件 v${plugin.version} 使用高级扩展权限',
                style: const TextStyle(fontSize: 13),
              ),
              subtitle: Text(
                '权限：${plugin.sensitivePermissions.map((p) => kPluginPermissionLabels[p] ?? p).join('、')}',
                style: const TextStyle(fontSize: 12),
              ),
              value: values['__hostPrivilegedVersion'] == plugin.approvalKey,
              onChanged: onApprovePrivileged,
            ),
          ],
          if (enabled && plugin.backgroundServices.isNotEmpty)
            _ServicesPanel(plugin),
          if (enabled && hasSettings && expanded)
            Material(
              color: cs.surfaceContainer.withValues(alpha: 0.45),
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

class _TagPill extends StatelessWidget {
  const _TagPill({required this.label, required this.bg, required this.fg});

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg),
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
