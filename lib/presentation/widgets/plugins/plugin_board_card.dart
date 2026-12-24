import 'package:material_ui/material_ui.dart';

import '../../../application/providers/plugin_controller.dart';
import '../../../core/theme/theme_canvas.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/plugin_models.dart';
import '../board/theme_backdrop.dart';
import 'plugin_style_utils.dart';
import 'plugin_ui_renderer.dart';

typedef PluginBoardActionCallback = void Function(
  ZuoyetiePluginManifest plugin,
  String actionId,
  Map<String, dynamic> params, {
  String? modalTitle,
  PluginUiNode? modalBody,
});

/// Renders a plugin-registered custom board card directly in the homework board.
/// Plugins have complete freedom over background, gradients, borders, radii,
/// shadows, background images, animated vector ArtSurface layers, and UI body.
class PluginBoardCardWidget extends StatelessWidget {
  const PluginBoardCardWidget({
    super.key,
    required this.entry,
    required this.controller,
    required this.db,
    required this.activeDate,
    required this.fontPx,
    required this.onDispatchAction,
  });

  final RegisteredBoardCard entry;
  final PluginController controller;
  final HomeworkDb db;
  final String activeDate;
  final double fontPx;
  final PluginBoardActionCallback onDispatchAction;

  String _resolve(String raw) => controller.resolveTemplate(
    raw,
    plugin: entry.plugin,
    db: db,
    activeDate: activeDate,
  );

  List<Map<String, dynamic>> _interpolateArt(List<Map<String, dynamic>> raw) {
    Map<String, dynamic> walkMap(Map<String, dynamic> src) {
      final out = <String, dynamic>{};
      for (final e in src.entries) {
        final v = e.value;
        if (e.key == 'text' && v is String && v.contains('{{')) {
          out[e.key] = _resolve(v);
        } else if (v is List && e.key == 'children') {
          out[e.key] = [
            for (final child in v)
              if (child is Map) walkMap(Map<String, dynamic>.from(child)),
          ];
        } else {
          out[e.key] = v;
        }
      }
      return out;
    }

    return <Map<String, dynamic>>[for (final layer in raw) walkMap(layer)];
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final card = entry.card;
    final style = card.style;

    final defaultBg = Color.alphaBlend(
      t.primary.withValues(alpha: 0.065),
      t.isDark ? const Color(0xff1d2927) : Colors.white,
    );
    final defaultBorder = t.primary.withValues(alpha: 0.13);
    final hasCustomBg =
        style.containsKey('background') ||
        style.containsKey('bg') ||
        style.containsKey('color') ||
        style.containsKey('gradient') ||
        style.containsKey('backgroundImage');
    final hasCustomBorder =
        style.containsKey('borderColor') || style.containsKey('borderWidth');

    final decoration = PluginStyleUtils.buildBoxDecoration(
      style,
      t,
      defaultBackground: hasCustomBg ? null : defaultBg,
      defaultBorderColor: hasCustomBorder ? null : defaultBorder,
      defaultBorderWidth: hasCustomBorder ? 0 : 1.0,
      defaultRadius: 20,
      pluginSourceDir: entry.plugin.sourceDir,
    );
    final radius = PluginStyleUtils.parseBorderRadius(
      style['radius'] ?? style['borderRadius'],
      fallback: 20,
    );
    final padding = PluginStyleUtils.parseEdgeInsets(
      style['padding'],
      fallback: EdgeInsets.all((fontPx * 0.85).clamp(10.0, 28.0)),
    );
    final defaultTextColor = PluginStyleUtils.parseColor(
      style['textColor'] ?? style['foreground'],
      t,
    );
    final defaultAccentColor = PluginStyleUtils.parseColor(
      style['accentColor'] ?? style['accent'],
      t,
    );

    final viewSize = Size(
      card.artViewBox.isNotEmpty ? card.artViewBox[0] : 400,
      card.artViewBox.length >= 2 ? card.artViewBox[1] : 240,
    );
    final artBindings = <String, String>{
      'date': ZuoyetieDateUtils.formatDisplay(activeDate),
      'subjects': db.dayMap(activeDate).length.toString(),
      'total': db.totalCountForDate(activeDate).toString(),
    };
    final backLayers = card.artBack.isNotEmpty
        ? ThemeCanvas.tryParseLayers(_interpolateArt(card.artBack))
        : const <ArtLayer>[];
    final frontLayers = card.artFront.isNotEmpty
        ? ThemeCanvas.tryParseLayers(_interpolateArt(card.artFront))
        : const <ArtLayer>[];

    final resolvedTitle = card.title.isNotEmpty ? _resolve(card.title) : '';
    final headerColor = defaultAccentColor ?? defaultTextColor ?? t.primary;

    final contentChildren = <Widget>[
      if (resolvedTitle.isNotEmpty) ...<Widget>[
        Row(
          children: <Widget>[
            if (card.icon.isNotEmpty) ...<Widget>[
              Icon(
                resolvePluginIcon(card.icon),
                size: (fontPx * 1.1).clamp(16.0, 32.0),
                color: headerColor,
              ),
              SizedBox(width: (fontPx * 0.4).clamp(6.0, 14.0)),
            ],
            Expanded(
              child: Text(
                resolvedTitle,
                style: TextStyle(
                  fontSize: (fontPx * 1.05).clamp(14.0, 32.0),
                  fontWeight: FontWeight.w800,
                  color: headerColor,
                ),
              ),
            ),
          ],
        ),
        if (card.body != null)
          SizedBox(height: (fontPx * 0.4).clamp(6.0, 16.0)),
      ],
      if (card.body != null)
        PluginUiRenderer(
          node: card.body!,
          plugin: entry.plugin,
          controller: controller,
          db: db,
          activeDate: activeDate,
          defaultTextColor: defaultTextColor,
          defaultAccentColor: defaultAccentColor,
          baseFontPx: fontPx,
          onAction: (actionId, params) =>
              onDispatchAction(entry.plugin, actionId, params),
        ),
    ];

    Widget inner = contentChildren.isEmpty
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: contentChildren,
          );

    if (card.scrollable && contentChildren.isNotEmpty) {
      inner = SingleChildScrollView(child: inner);
    }

    Widget stacked = Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        if (backLayers.isNotEmpty)
          Positioned.fill(
            child: ArtSurface(
              layers: backLayers,
              view: viewSize,
              bindings: artBindings,
            ),
          ),
        Padding(padding: padding, child: inner),
        if (frontLayers.isNotEmpty)
          Positioned.fill(
            child: ArtSurface(
              layers: frontLayers,
              view: viewSize,
              bindings: artBindings,
            ),
          ),
      ],
    );

    final hasCardAction =
        (card.actionId != null && card.actionId!.isNotEmpty) ||
        card.modalBody != null;
    if (hasCardAction) {
      stacked = Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: () => onDispatchAction(
            entry.plugin,
            (card.actionId != null && card.actionId!.isNotEmpty)
                ? card.actionId!
                : 'openModal',
            card.actionParams,
            modalTitle: card.modalTitle,
            modalBody: card.modalBody,
          ),
          child: stacked,
        ),
      );
    }

    final clipped = style['clip'] == false
        ? stacked
        : ClipRRect(borderRadius: radius, child: stacked);

    final cardWidth = PluginStyleUtils.parseDouble(
      style['width'],
      min: 60,
      max: 2400,
    );
    final cardHeight = PluginStyleUtils.parseDouble(
      style['height'],
      min: 32,
      max: 1600,
    );
    final minHeight =
        PluginStyleUtils.parseDouble(style['minHeight'], min: 0, max: 1600) ??
        (contentChildren.isEmpty && (backLayers.isNotEmpty || frontLayers.isNotEmpty)
            ? 120.0
            : 0.0);
    final maxHeight =
        PluginStyleUtils.parseDouble(style['maxHeight'], min: 32, max: 1600) ??
        double.infinity;

    return RepaintBoundary(
      key: ValueKey<String>('plugin-board-card-${entry.cardKey}'),
      child: Container(
        width: cardWidth,
        height: cardHeight,
        constraints: BoxConstraints(
          minHeight: minHeight,
          maxHeight: maxHeight,
        ),
        decoration: decoration,
        child: clipped,
      ),
    );
  }
}
