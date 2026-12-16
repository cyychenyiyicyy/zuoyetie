import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../application/providers/plugin_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/plugin_models.dart';
import 'plugin_ui_renderer.dart';

/// Unified full-screen host frame for any plugin page registered into the
/// bottom dock mode-switcher capsule.
class PluginPageView extends ConsumerWidget {
  const PluginPageView({
    super.key,
    required this.entry,
    required this.onBackToBoard,
    required this.onOpenPluginSettings,
    required this.onDispatchAction,
  });

  final RegisteredDockPage entry;
  final VoidCallback onBackToBoard;
  final VoidCallback onOpenPluginSettings;
  final void Function(
    ZuoyetiePluginManifest plugin,
    String actionId,
    Map<String, dynamic> params,
  )
  onDispatchAction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ZuoyetieTokens.of(context);
    final hwState = ref.watch(homeworkControllerProvider);
    final pluginCtrl = ref.read(pluginControllerProvider.notifier);
    // Watch plugin state so setting updates immediately re-render the page.
    ref.watch(pluginControllerProvider);

    final title = pluginCtrl.resolveTemplate(
      entry.page.title,
      plugin: entry.plugin,
      db: hwState.db,
      activeDate: hwState.activeDate,
    );
    final subtitle = pluginCtrl.resolveTemplate(
      entry.page.subtitle,
      plugin: entry.plugin,
      db: hwState.db,
      activeDate: hwState.activeDate,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        28,
        14,
        28,
        AppConstants.dockHeight + 36,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Unified Zuoyetie page header
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 18,
                ),
                decoration: BoxDecoration(
                  color: t.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: t.outlineVariant.withValues(alpha: 0.72),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: t.primaryContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        resolvePluginIcon(entry.page.icon),
                        size: 24,
                        color: t.onPrimaryContainer,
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
                                  title,
                                  style: TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w800,
                                    color: t.onSurface,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: t.secondaryContainer,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '插件 v${entry.plugin.version}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: t.onSecondaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (subtitle.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 4),
                            Text(
                              subtitle,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: t.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (entry.plugin.settings.isNotEmpty)
                      FilledButton.tonalIcon(
                        onPressed: onOpenPluginSettings,
                        icon: const Icon(Icons.tune_rounded, size: 18),
                        label: const Text('插件设置'),
                      ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: onBackToBoard,
                      icon: const Icon(Icons.dashboard_rounded, size: 18),
                      label: const Text('返回看板'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Plugin declarative UI body
              PluginUiRenderer(
                node: entry.page.body,
                plugin: entry.plugin,
                controller: pluginCtrl,
                db: hwState.db,
                activeDate: hwState.activeDate,
                onAction: (actionId, params) =>
                    onDispatchAction(entry.plugin, actionId, params),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
