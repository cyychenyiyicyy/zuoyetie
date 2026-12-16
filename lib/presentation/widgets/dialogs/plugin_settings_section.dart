import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../application/providers/plugin_controller.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/plugin_models.dart';
import '../../common/zuoyetie_snackbar.dart';

/// Settings tab for managing installed TypeScript plugins and rendering every
/// plugin's registered settings in Zuoyetie's unified MD3 style.
class PluginSettingsSection extends ConsumerWidget {
  const PluginSettingsSection({super.key});

  Future<void> _importPlugin(BuildContext context, WidgetRef ref) async {
    final file = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[
        XTypeGroup(label: '作业帖插件清单 (manifest.json)', extensions: <String>['json']),
      ],
    );
    if (file == null || !context.mounted) return;
    final imported = await ref
        .read(pluginControllerProvider.notifier)
        .importFromManifest(file.path);
    if (!context.mounted) return;
    if (imported == null) {
      showZuoyetieSnackBar(context, '导入失败：manifest.json 格式无效', isError: true);
    } else {
      showZuoyetieSnackBar(
        context,
        '已导入插件「${imported.name}」v${imported.version}',
        icon: Icons.extension_rounded,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ZuoyetieTokens.of(context);
    final state = ref.watch(pluginControllerProvider);
    final ctrl = ref.read(pluginControllerProvider.notifier);
    final hwState = ref.watch(homeworkControllerProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Header banner
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: t.surfaceContainer,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: t.outlineVariant.withValues(alpha: 0.7)),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: t.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.extension_rounded,
                  color: t.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'TypeScript 插件扩展中心',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: t.onSurface,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '支持注册底栏胶囊切页、底栏快捷按钮与统一风格设置项；已启用 ${state.enabledPlugins.length}/${state.plugins.length} 个插件。',
                      style: TextStyle(fontSize: 12.5, color: t.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (!kIsWeb) ...<Widget>[
                OutlinedButton.icon(
                  onPressed: () async {
                    await ctrl.reload();
                    if (context.mounted) {
                      showZuoyetieSnackBar(context, '已重新扫描插件目录');
                    }
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('刷新'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => _importPlugin(context, ref),
                  icon: const Icon(Icons.file_upload_outlined, size: 17),
                  label: const Text('导入插件'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        for (final plugin in state.plugins) ...<Widget>[
          _PluginCard(
            plugin: plugin,
            enabled: state.isEnabled(plugin),
            values: state.settingsFor(plugin),
            onToggle: (v) => ctrl.setPluginEnabled(plugin.id, v),
            onUpdateSetting: (k, v) => ctrl.updatePluginSetting(plugin.id, k, v),
            onRemove: plugin.isBuiltin
                ? null
                : () async {
                    final ok = await ctrl.removePlugin(plugin.id);
                    if (ok && context.mounted) {
                      showZuoyetieSnackBar(context, '已移除插件「${plugin.name}」');
                    }
                  },
            onTriggerAction: (actionId) async {
              final res = await ctrl.runAction(
                plugin: plugin,
                actionId: actionId,
                db: hwState.db,
                activeDate: hwState.activeDate,
              );
              if (res.notice != null && context.mounted) {
                showZuoyetieSnackBar(
                  context,
                  res.notice!,
                  isError: res.isError,
                );
              }
            },
          ),
          const SizedBox(height: 14),
        ],
      ],
    );
  }
}

class _PluginCard extends StatelessWidget {
  const _PluginCard({
    required this.plugin,
    required this.enabled,
    required this.values,
    required this.onToggle,
    required this.onUpdateSetting,
    required this.onTriggerAction,
    this.onRemove,
  });

  final ZuoyetiePluginManifest plugin;
  final bool enabled;
  final Map<String, dynamic> values;
  final ValueChanged<bool> onToggle;
  final void Function(String key, dynamic value) onUpdateSetting;
  final ValueChanged<String> onTriggerAction;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Material(
      color: t.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: enabled
              ? t.primary.withValues(alpha: 0.4)
              : t.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: enabled ? t.primaryContainer : t.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  resolvePluginIcon(plugin.icon),
                  size: 20,
                  color: enabled ? t.onPrimaryContainer : t.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          plugin.name,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: t.onSurface,
                          ),
                        ),
                        Text(
                          'v${plugin.version}',
                          style: TextStyle(
                            fontSize: 12,
                            color: t.onSurfaceVariant,
                          ),
                        ),
                        if (plugin.isBuiltin)
                          _MiniTag(label: '内置示范', t: t),
                        if (plugin.dockPages.isNotEmpty)
                          _MiniTag(
                            label: '${plugin.dockPages.length} 个胶囊页面',
                            t: t,
                          ),
                        if (plugin.dockButtons.isNotEmpty)
                          _MiniTag(
                            label: '${plugin.dockButtons.length} 个底栏按钮',
                            t: t,
                          ),
                      ],
                    ),
                    if (plugin.description.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(
                        plugin.description,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: t.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (onRemove != null)
                IconButton(
                  tooltip: '卸载插件',
                  onPressed: onRemove,
                  icon: Icon(Icons.delete_outline_rounded, color: t.error),
                ),
              Switch(value: enabled, onChanged: onToggle),
            ],
          ),

          if (enabled && plugin.settings.isNotEmpty) ...<Widget>[
            const Divider(height: 22),
            Text(
              '插件设置项',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: t.primary,
              ),
            ),
            const SizedBox(height: 8),
            for (final spec in plugin.settings)
              _PluginSettingRow(
                spec: spec,
                value: values[spec.key] ?? spec.defaultValue,
                onChanged: (v) => onUpdateSetting(spec.key, v),
                onAction: spec.actionId != null
                    ? () => onTriggerAction(spec.actionId!)
                    : null,
              ),
          ],
        ],
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.label, required this.t});

  final String label;
  final ZuoyetieTokens t;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: t.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: t.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _PluginSettingRow extends StatelessWidget {
  const _PluginSettingRow({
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
    final t = ZuoyetieTokens.of(context);
    switch (spec.type) {
      case PluginSettingType.toggle:
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(spec.label, style: const TextStyle(fontSize: 14)),
          subtitle: spec.subtitle.isNotEmpty
              ? Text(spec.subtitle, style: const TextStyle(fontSize: 12))
              : null,
          value: value == true,
          onChanged: onChanged,
        );

      case PluginSettingType.slider:
        final rawVal = value;
        final double current = rawVal is num
            ? rawVal.toDouble().clamp(spec.min, spec.max).toDouble()
            : spec.min;
        final divisions = spec.step > 0
            ? ((spec.max - spec.min) / spec.step).round().clamp(1, 200)
            : null;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(
                    spec.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: t.onSurface,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${current.round()}',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: t.primary,
                    ),
                  ),
                ],
              ),
              Slider(
                value: current,
                min: spec.min,
                max: spec.max,
                divisions: divisions,
                onChanged: (v) => onChanged(v.round()),
              ),
            ],
          ),
        );

      case PluginSettingType.select:
        final current = value?.toString();
        final valid = spec.options.any((o) => o.value == current)
            ? current
            : (spec.options.isNotEmpty ? spec.options.first.value : null);
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(spec.label, style: const TextStyle(fontSize: 14)),
          subtitle: spec.subtitle.isNotEmpty
              ? Text(spec.subtitle, style: const TextStyle(fontSize: 12))
              : null,
          trailing: DropdownButton<String>(
            value: valid,
            underline: const SizedBox.shrink(),
            borderRadius: BorderRadius.circular(12),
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
        );

      case PluginSettingType.action:
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(spec.label, style: const TextStyle(fontSize: 14)),
          subtitle: spec.subtitle.isNotEmpty
              ? Text(spec.subtitle, style: const TextStyle(fontSize: 12))
              : null,
          trailing: FilledButton.tonal(
            onPressed: onAction,
            child: Text(spec.actionLabel ?? '执行'),
          ),
        );

      case PluginSettingType.text:
      case PluginSettingType.number:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: <Widget>[
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(spec.label, style: const TextStyle(fontSize: 14)),
                    if (spec.subtitle.isNotEmpty)
                      Text(
                        spec.subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: t.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: _InlineTextSettingField(
                  initialValue: '${value ?? ''}',
                  isNumber: spec.type == PluginSettingType.number,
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
    required this.onSubmitted,
  });

  final String initialValue;
  final bool isNumber;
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
    } else {
      widget.onSubmitted(raw);
    }
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctrl,
      keyboardType: widget.isNumber ? TextInputType.number : TextInputType.text,
      decoration: const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      onChanged: _commit,
      onSubmitted: _commit,
    );
  }
}
