import 'package:material_ui/material_ui.dart';

import '../../../application/providers/plugin_controller.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/plugin_models.dart';

typedef PluginActionCallback =
    void Function(String actionId, Map<String, dynamic> params);

/// Renders a plugin's declarative [PluginUiNode] tree using Zuoyetie's native
/// MD3 tokens and components so every plugin page or modal looks 100% native.
class PluginUiRenderer extends StatelessWidget {
  const PluginUiRenderer({
    super.key,
    required this.node,
    required this.plugin,
    required this.controller,
    required this.db,
    required this.activeDate,
    required this.onAction,
  });

  final PluginUiNode node;
  final ZuoyetiePluginManifest plugin;
  final PluginController controller;
  final HomeworkDb db;
  final String activeDate;
  final PluginActionCallback onAction;

  String _txt(dynamic value) => controller.resolveTemplate(
    (value ?? '').toString(),
    plugin: plugin,
    db: db,
    activeDate: activeDate,
  );

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(child: _renderNode(context, node));
  }

  Widget _renderNode(BuildContext context, PluginUiNode n) {
    final t = ZuoyetieTokens.of(context);
    switch (n.type) {
      case 'column':
        final gap = (n.props['gap'] is num)
            ? (n.props['gap'] as num).toDouble().clamp(0.0, 40.0)
            : 12.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < n.children.length; i++) ...<Widget>[
              _renderNode(context, n.children[i]),
              if (i < n.children.length - 1) SizedBox(height: gap),
            ],
          ],
        );

      case 'row':
      case 'wrap':
        final gap = (n.props['gap'] is num)
            ? (n.props['gap'] as num).toDouble().clamp(0.0, 32.0)
            : 10.0;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            for (final child in n.children) _renderNode(context, child),
          ],
        );

      case 'statGrid':
        if (n.children.isEmpty) return const SizedBox.shrink();
        return LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 680;
            if (!wide) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (var i = 0; i < n.children.length; i++) ...<Widget>[
                    _renderNode(context, n.children[i]),
                    if (i < n.children.length - 1) const SizedBox(height: 12),
                  ],
                ],
              );
            }
            final rows = <List<PluginUiNode>>[];
            for (var i = 0; i < n.children.length; i += 4) {
              final end = i + 4 > n.children.length ? n.children.length : i + 4;
              rows.add(n.children.sublist(i, end));
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (var r = 0; r < rows.length; r++) ...<Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (var i = 0; i < rows[r].length; i++) ...<Widget>[
                        Expanded(child: _renderNode(context, rows[r][i])),
                        if (i < rows[r].length - 1) const SizedBox(width: 14),
                      ],
                    ],
                  ),
                  if (r < rows.length - 1) const SizedBox(height: 12),
                ],
              ],
            );
          },
        );

      case 'statCard':
        return _buildStatCard(t, n);

      case 'section':
        return _buildSectionCard(context, t, n);

      case 'notice':
        return _buildNoticeCard(t, n);

      case 'listTile':
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          leading: n.props['icon'] != null
              ? Icon(
                  resolvePluginIcon(n.props['icon']?.toString()),
                  color: t.primary,
                )
              : null,
          title: Text(
            _txt(n.props['title']),
            style: TextStyle(fontWeight: FontWeight.w700, color: t.onSurface),
          ),
          subtitle: n.props['subtitle'] != null
              ? Text(
                  _txt(n.props['subtitle']),
                  style: TextStyle(color: t.onSurfaceVariant),
                )
              : null,
          trailing: n.props['badge'] != null
              ? _buildBadge(t, _txt(n.props['badge']))
              : null,
        );

      case 'badge':
        return _buildBadge(t, _txt(n.props['text'] ?? n.props['label']));

      case 'progress':
        final v = (n.props['value'] is num)
            ? (n.props['value'] as num).toDouble().clamp(0.0, 1.0)
            : 0.5;
        return ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: v,
            minHeight: 8,
            backgroundColor: t.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(t.primary),
          ),
        );

      case 'divider':
        return Divider(color: t.outlineVariant.withValues(alpha: 0.6));

      case 'button':
        return _buildButton(n);

      case 'homeworkSummary':
        return _buildHomeworkSummary(t);

      case 'text':
      default:
        final size = (n.props['size'] is num)
            ? (n.props['size'] as num).toDouble().clamp(11.0, 32.0)
            : 14.0;
        final muted = n.props['muted'] == true;
        final bold = n.props['bold'] == true;
        return Text(
          _txt(n.props['text']),
          style: TextStyle(
            fontSize: size,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            color: muted ? t.onSurfaceVariant : t.onSurface,
            height: 1.45,
          ),
        );
    }
  }

  Widget _buildStatCard(ZuoyetieTokens t, PluginUiNode n) {
    final tone = (n.props['tone'] ?? 'primary').toString();
    final (Color bg, Color fg) = switch (tone) {
      'secondary' => (t.secondaryContainer, t.onSecondaryContainer),
      'tertiary' => (t.tertiaryContainer, t.onTertiaryContainer),
      _ => (t.primaryContainer, t.onPrimaryContainer),
    };
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: t.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: t.outlineVariant.withValues(alpha: 0.72)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  resolvePluginIcon(n.props['icon']?.toString()),
                  size: 20,
                  color: fg,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _txt(n.props['label']),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: t.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            _txt(n.props['value']),
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: t.onSurface,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          if (n.props['hint'] != null &&
              _txt(n.props['hint']).isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              _txt(n.props['hint']),
              style: TextStyle(fontSize: 12.5, color: t.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionCard(
    BuildContext context,
    ZuoyetieTokens t,
    PluginUiNode n,
  ) {
    final badge = _txt(n.props['badge']);
    return Material(
      color: t.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: t.outlineVariant.withValues(alpha: 0.72)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                resolvePluginIcon(n.props['icon']?.toString()),
                size: 20,
                color: t.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _txt(n.props['title']),
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: t.onSurface,
                  ),
                ),
              ),
              if (badge.isNotEmpty) _buildBadge(t, badge),
            ],
          ),
          if (n.children.isNotEmpty) ...<Widget>[
            const SizedBox(height: 14),
            for (var i = 0; i < n.children.length; i++) ...<Widget>[
              _renderNode(context, n.children[i]),
              if (i < n.children.length - 1) const SizedBox(height: 12),
            ],
          ],
        ],
        ),
      ),
    );
  }

  Widget _buildNoticeCard(ZuoyetieTokens t, PluginUiNode n) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.primaryContainer.withValues(alpha: t.isDark ? 0.35 : 0.55),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            resolvePluginIcon(n.props['icon']?.toString()),
            size: 20,
            color: t.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  _txt(n.props['title']),
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: t.onSurface,
                  ),
                ),
                if (n.props['body'] != null &&
                    _txt(n.props['body']).isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    _txt(n.props['body']),
                    style: TextStyle(
                      fontSize: 13,
                      color: t.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBadge(ZuoyetieTokens t, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: t.secondaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: t.onSecondaryContainer,
        ),
      ),
    );
  }

  Widget _buildButton(PluginUiNode n) {
    final label = _txt(n.props['label']);
    final icon = n.props['icon'] != null
        ? Icon(resolvePluginIcon(n.props['icon']?.toString()), size: 18)
        : null;
    final actionId = (n.props['actionId'] ?? '').toString();
    final rawParams = n.props['actionParams'];
    final params = rawParams is Map
        ? Map<String, dynamic>.from(rawParams)
        : const <String, dynamic>{};
    final variant = (n.props['variant'] ?? 'tonal').toString();

    void handle() {
      if (actionId.isNotEmpty) onAction(actionId, params);
    }

    if (variant == 'filled') {
      return icon != null
          ? FilledButton.icon(
              onPressed: handle,
              icon: icon,
              label: Text(label),
            )
          : FilledButton(onPressed: handle, child: Text(label));
    }
    if (variant == 'outlined') {
      return icon != null
          ? OutlinedButton.icon(
              onPressed: handle,
              icon: icon,
              label: Text(label),
            )
          : OutlinedButton(onPressed: handle, child: Text(label));
    }
    return icon != null
        ? FilledButton.tonalIcon(
            onPressed: handle,
            icon: icon,
            label: Text(label),
          )
        : FilledButton.tonal(onPressed: handle, child: Text(label));
  }

  Widget _buildHomeworkSummary(ZuoyetieTokens t) {
    final dayMap = db.dayMap(activeDate);
    if (dayMap.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: t.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          '当前日期暂未布置作业。',
          style: TextStyle(color: t.onSurfaceVariant, fontSize: 13.5),
        ),
      );
    }
    final activeSubjects = [
      for (final s in db.allSubjects)
        if ((dayMap[s.id]?.isNotEmpty ?? false)) s,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var i = 0; i < activeSubjects.length; i++) ...<Widget>[
          Builder(
            builder: (_) {
              final s = activeSubjects[i];
              final items = dayMap[s.id]!;
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: t.surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: t.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: t.subjectIconBackground(
                              s.accentForTheme(t.themeId),
                            ),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Icon(
                            s.icon,
                            size: 14,
                            color: t.subjectIconForeground(
                              s.accentForTheme(t.themeId),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          s.name,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: t.onSurface,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${items.length} 项',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: t.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (var idx = 0; idx < items.length; idx++)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          '${idx + 1}. ${items[idx].book.isNotEmpty ? '${items[idx].book} ' : ''}${items[idx].detail}${items[idx].due.isNotEmpty ? '（${items[idx].due}）' : ''}',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: t.onSurface,
                            height: 1.38,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          if (i < activeSubjects.length - 1) const SizedBox(height: 8),
        ],
      ],
    );
  }
}
