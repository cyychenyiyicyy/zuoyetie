import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mortise/mortise.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../application/providers/plugin_controller.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/plugin_models.dart';
import '../../common/modal_dialog_helper.dart';
import '../../common/zuoyetie_snackbar.dart';
import 'plugin_ui_renderer.dart';

/// User-initiated theme changes share one hook path. Policy and plugin
/// changes do not trigger the same hook recursively.
Future<void> selectThemeWithHooks(
  BuildContext context,
  WidgetRef ref, [
  String? id,
]) async {
  final hw = ref.read(homeworkControllerProvider);
  if (hw.db.control.isActive && hw.db.control.effectivePolicy.lockTheme) return;
  final packs = ref.read(themeLibraryProvider);
  if (packs.isEmpty) return;
  final current = hw.db.prefs.theme;
  final target =
      id ??
      packs[(packs.indexWhere((p) => p.id == current) + 1) % packs.length].id;
  if (target == current) return;
  final plugins = ref.read(pluginControllerProvider.notifier);
  final payload = {'previousTheme': current, 'theme': target};
  final decision = await plugins.runBeforeHook(
    event: 'theme.beforeChange',
    payload: payload,
    db: hw.db,
    activeDate: hw.activeDate,
  );
  if (!context.mounted) return;
  if (!decision.allow) {
    await showPluginHookRejectionDialog(context, decision);
    return;
  }
  await ref.read(homeworkControllerProvider.notifier).setTheme(target);
  if (!context.mounted) return;
  final after = ref.read(homeworkControllerProvider);
  if (after.db.prefs.theme != target) return;
  unawaited(
    plugins.emitAfterHook(
      event: 'theme.afterChange',
      payload: payload,
      db: after.db,
      activeDate: after.activeDate,
    ),
  );
}

/// Shared helper to execute a plugin UI action from any slot, override, or modal.
Future<void> dispatchPluginExtensionAction(
  BuildContext context,
  WidgetRef ref, {
  required ZuoyetiePluginManifest plugin,
  required String actionId,
  Map<String, dynamic> params = const <String, dynamic>{},
}) async {
  final hwState = ref.read(homeworkControllerProvider);
  final pluginCtrl = ref.read(pluginControllerProvider.notifier);
  final res = await pluginCtrl.runAction(
    plugin: plugin,
    actionId: actionId,
    params: params,
    db: hwState.db,
    activeDate: hwState.activeDate,
  );
  if (!context.mounted) return;
  if (res.copyText != null && res.copyText!.isNotEmpty) {
    await Clipboard.setData(ClipboardData(text: res.copyText!));
    if (!context.mounted) return;
  }
  if (res.openPageKey != null) {
    pluginCtrl.openPage(res.openPageKey);
  }
  if (res.modalBody != null && plugin.hasPermission('ui:modal')) {
    await showPluginExtensionModal(
      context,
      plugin: plugin,
      title: res.modalTitle ?? plugin.name,
      body: res.modalBody!,
    );
  }
  if ((res.isError || plugin.hasPermission('ui:notify')) &&
      res.notice != null &&
      res.notice!.isNotEmpty &&
      context.mounted) {
    showZuoyetieSnackBar(context, res.notice!, isError: res.isError);
  }
}

/// Shows a declarative modal dialog contributed by a plugin.
Future<void> showPluginExtensionModal(
  BuildContext context, {
  required ZuoyetiePluginManifest plugin,
  required String title,
  required PluginUiNode body,
}) async {
  await showZuoyetieDialog<void>(
    context: context,
    builder: (dialogCtx) => Consumer(
      builder: (ctx, modalRef, _) {
        final t = ZuoyetieTokens.of(ctx);
        final hwState = modalRef.watch(homeworkControllerProvider);
        final pluginCtrl = modalRef.read(pluginControllerProvider.notifier);
        modalRef.watch(pluginControllerProvider);
        return Dialog(
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640, maxHeight: 600),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        resolvePluginIcon(plugin.icon),
                        color: t.primary,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: t.onSurface,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭',
                        onPressed: () => Navigator.of(dialogCtx).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: SingleChildScrollView(
                      child: PluginUiRenderer(
                        node: body,
                        plugin: plugin,
                        controller: pluginCtrl,
                        db: hwState.db,
                        activeDate: hwState.activeDate,
                        onAction: (aid, params) => unawaited(
                          dispatchPluginExtensionAction(
                            ctx,
                            modalRef,
                            plugin: plugin,
                            actionId: aid,
                            params: params,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.tonal(
                      onPressed: () => Navigator.of(dialogCtx).pop(),
                      child: const Text('知道了'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Automatically presents a Material 3 rejection dialog (or custom plugin modal)
/// whenever a `before*` interceptor hook denies an operation (e.g. background image review).
Future<void> showPluginHookRejectionDialog(
  BuildContext context,
  PluginHookDecision decision,
) async {
  if (decision.allow || !context.mounted) return;
  final plugin = decision.plugin;
  if (plugin != null &&
      decision.modalBody != null &&
      plugin.hasPermission('ui:modal')) {
    await showPluginExtensionModal(
      context,
      plugin: plugin,
      title:
          decision.modalTitle ??
          decision.rejectTitle ??
          '${plugin.name} 已拒绝此操作',
      body: decision.modalBody!,
    );
    return;
  }
  final t = ZuoyetieTokens.of(context);
  await showZuoyetieDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const ValueKey('plugin-hook-rejection-dialog'),
      icon: Icon(Icons.gpp_bad_rounded, color: t.error, size: 30),
      title: Text(decision.rejectTitle ?? '操作已被插件拦截'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            decision.rejectMessage ?? '未通过插件审查校验，已取消本次更改。',
            style: TextStyle(fontSize: 14, color: t.onSurface, height: 1.45),
          ),
          if (plugin != null) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              '拦截来源：${plugin.name} (v${plugin.version})',
              style: TextStyle(fontSize: 12, color: t.onSurfaceVariant),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('知道了'),
        ),
      ],
    ),
  );
}

/// Non-destructive UI extension slot host. Renders nothing (zero overhead)
/// when no enabled plugin targets [slot] or outside a [ProviderScope].
class PluginSlotHost extends StatelessWidget {
  const PluginSlotHost({
    super.key,
    required this.slot,
    this.slotVars = const <String, String>{},
    this.axis = Axis.vertical,
    this.spacing = 8,
    this.padding = EdgeInsets.zero,
  });

  final String slot;
  final Map<String, String> slotVars;
  final Axis axis;
  final double spacing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    if (context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() ==
        null) {
      return const SizedBox.shrink();
    }
    return _ScopedPluginSlotHost(
      slot: slot,
      slotVars: slotVars,
      axis: axis,
      spacing: spacing,
      padding: padding,
    );
  }
}

class _ScopedPluginSlotHost extends ConsumerWidget {
  const _ScopedPluginSlotHost({
    required this.slot,
    required this.slotVars,
    required this.axis,
    required this.spacing,
    required this.padding,
  });

  final String slot;
  final Map<String, String> slotVars;
  final Axis axis;
  final double spacing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(
      pluginControllerProvider.select((s) => s.uiSlotsFor(slot)),
    );
    final kernel = context
        .dependOnInheritedWidgetOfExactType<MortiseTheme>()
        ?.notifier;
    final mortiseViews = kernel == null
        ? const <MortiseView>[]
        : <MortiseView>[
            ...kernel.slots(slot, SlotPosition.before),
            ...kernel.slots(slot, SlotPosition.center),
            ...kernel.slots(slot, SlotPosition.after),
            ...kernel.slots(slot, SlotPosition.replace),
          ];
    if (entries.isEmpty && mortiseViews.isEmpty) return const SizedBox.shrink();
    final hwState = ref.watch(homeworkControllerProvider);
    final pluginCtrl = ref.read(pluginControllerProvider.notifier);

    final rawWidgets = <Widget>[
      for (final entry in entries)
        KeyedSubtree(
          key: ValueKey<String>('plugin-slot-${entry.slotKey}'),
          child: PluginUiRenderer(
            node: entry.spec.body,
            plugin: entry.plugin,
            controller: pluginCtrl,
            db: hwState.db,
            activeDate: hwState.activeDate,
            slotVars: slotVars,
            onAction: (aid, params) => unawaited(
              dispatchPluginExtensionAction(
                context,
                ref,
                plugin: entry.plugin,
                actionId: aid,
                params: <String, dynamic>{
                  ...params,
                  'slotVars': pluginCtrl.visibleSlotVars(
                    entry.plugin,
                    slotVars,
                  ),
                },
              ),
            ),
          ),
        ),
      for (final view in mortiseViews)
        KeyedSubtree(
          key: ValueKey<String>('mortise-slot-$slot-${view.owner.id}-${view.key}'),
          child: MortiseNode(view),
        ),
    ];

    final children = <Widget>[
      for (var i = 0; i < rawWidgets.length; i++) ...<Widget>[
        rawWidgets[i],
        if (i < rawWidgets.length - 1)
          axis == Axis.horizontal
              ? SizedBox(width: spacing)
              : SizedBox(height: spacing),
      ],
    ];

    final content = axis == Axis.horizontal
        ? Row(mainAxisSize: MainAxisSize.min, children: children)
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );

    return padding == EdgeInsets.zero
        ? content
        : Padding(padding: padding, child: content);
  }
}

/// Full component override host. When an enabled, consented plugin registers a
/// `uiOverrides` entry for [target], renders the plugin's custom UI; otherwise
/// renders [fallback] with zero layout change.
class PluginOverrideHost extends StatelessWidget {
  const PluginOverrideHost({
    super.key,
    required this.target,
    required this.fallback,
    this.slotVars = const <String, String>{},
  });

  final String target;
  final Widget fallback;
  final Map<String, String> slotVars;

  @override
  Widget build(BuildContext context) {
    if (context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() ==
        null) {
      return fallback;
    }
    return _ScopedPluginOverrideHost(
      target: target,
      fallback: fallback,
      slotVars: slotVars,
    );
  }
}

class _ScopedPluginOverrideHost extends ConsumerWidget {
  const _ScopedPluginOverrideHost({
    required this.target,
    required this.fallback,
    required this.slotVars,
  });

  final String target;
  final Widget fallback;
  final Map<String, String> slotVars;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kernel = context
        .dependOnInheritedWidgetOfExactType<MortiseTheme>()
        ?.notifier;
    if (kernel != null) {
      final mortiseOverrides = kernel.slots(
        'override.$target',
        SlotPosition.replace,
      );
      if (mortiseOverrides.isNotEmpty) {
        final view = mortiseOverrides.first;
        final allowed = ref.watch(
          pluginControllerProvider.select((s) {
            final plugin = s.plugins
                .where((p) => p.id == view.owner.id)
                .firstOrNull;
            return plugin != null &&
                plugin.hasPermission('ui:override') &&
                s.isEnabled(plugin) &&
                s.isPrivilegedApproved(plugin);
          }),
        );
        if (allowed) {
          return KeyedSubtree(
            key: ValueKey<String>(
              'mortise-override-$target-${view.owner.id}-${view.key}',
            ),
            child: MortiseNode(view),
          );
        }
      }
    }
    final override = ref.watch(
      pluginControllerProvider.select((s) => s.uiOverrideFor(target)),
    );
    if (override == null) return fallback;
    final hwState = ref.watch(homeworkControllerProvider);
    final pluginCtrl = ref.read(pluginControllerProvider.notifier);
    return KeyedSubtree(
      key: ValueKey<String>('plugin-override-$target-${override.overrideKey}'),
      child: PluginUiRenderer(
        node: override.spec.body,
        plugin: override.plugin,
        controller: pluginCtrl,
        db: hwState.db,
        activeDate: hwState.activeDate,
        slotVars: slotVars,
        onAction: (aid, params) => unawaited(
          dispatchPluginExtensionAction(
            context,
            ref,
            plugin: override.plugin,
            actionId: aid,
            params: <String, dynamic>{
              ...params,
              'slotVars': pluginCtrl.visibleSlotVars(override.plugin, slotVars),
            },
          ),
        ),
      ),
    );
  }
}
