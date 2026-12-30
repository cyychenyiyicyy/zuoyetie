import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/providers/plugin_controller.dart';
import '../../../core/theme/theme_canvas.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/homework_db.dart';
import '../../../domain/entities/plugin_models.dart';
import '../board/theme_backdrop.dart';
import 'plugin_style_utils.dart';

typedef PluginActionCallback = void Function(
  String actionId,
  Map<String, dynamic> params,
);

/// Rich Material Design 3 + free-form custom declarative UI renderer supporting
/// 35+ native components (free-styled boxes, hstack/vstack/stack layouts,
/// inline vector ArtSurface canvases, custom icons & images, layout grids, tabs,
/// accordions, tables, timelines, live countdowns, bar charts, ring gauges,
/// interactive checklists, form inputs, and homework/check-in bindings).
class PluginUiRenderer extends StatefulWidget {
  const PluginUiRenderer({
    super.key,
    required this.node,
    required this.plugin,
    required this.controller,
    required this.db,
    required this.activeDate,
    required this.onAction,
    this.defaultTextColor,
    this.defaultAccentColor,
    this.baseFontPx,
    this.slotVars = const <String, String>{},
  });

  final PluginUiNode node;
  final ZuoyetiePluginManifest plugin;
  final PluginController controller;
  final HomeworkDb db;
  final String activeDate;
  final PluginActionCallback onAction;
  final Color? defaultTextColor;
  final Color? defaultAccentColor;
  final double? baseFontPx;
  final Map<String, String> slotVars;

  @override
  State<PluginUiRenderer> createState() => _PluginUiRendererState();
}

class _PluginUiRendererState extends State<PluginUiRenderer> {
  final Map<String, TextEditingController> _inputCtrls =
      <String, TextEditingController>{};
  final Map<String, dynamic> _formValues = <String, dynamic>{};
  final Map<String, int> _tabIndices = <String, int>{};

  @override
  void dispose() {
    for (final c in _inputCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(String key, String initial) {
    return _inputCtrls.putIfAbsent(
      key,
      () => TextEditingController(text: initial),
    );
  }

  String _txt(dynamic value) => widget.controller.resolveTemplate(
    (value ?? '').toString(),
    plugin: widget.plugin,
    db: widget.db,
    activeDate: widget.activeDate,
    slotVars: widget.slotVars,
  );

  void _emitAction(String actionId, Map<String, dynamic> rawParams) {
    if (actionId.isEmpty) return;
    final merged = <String, dynamic>{
      ...rawParams,
      if (_formValues.isNotEmpty || _inputCtrls.isNotEmpty)
        'form': <String, dynamic>{
          ..._formValues,
          for (final e in _inputCtrls.entries) e.key: e.value.text,
        },
    };
    widget.onAction(actionId, merged);
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(child: _renderNode(context, widget.node, 'root'));
  }

  Widget _renderNode(BuildContext context, PluginUiNode n, String path) {
    final t = ZuoyetieTokens.of(context);
    final accent = widget.defaultAccentColor ?? t.primary;
    switch (n.type) {
      case 'column':
      case 'vstack':
        final gap = (n.props['gap'] is num)
            ? (n.props['gap'] as num).toDouble().clamp(0.0, 48.0)
            : 12.0;
        final mainAlign = PluginStyleUtils.parseMainAxisAlignment(
          n.props['mainAxisAlignment'] ?? n.props['justify'],
        );
        final crossAlign = PluginStyleUtils.parseCrossAxisAlignment(
          n.props['crossAxisAlignment'] ?? n.props['align'],
        );
        return Column(
          mainAxisAlignment: mainAlign,
          crossAxisAlignment: crossAlign,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (var i = 0; i < n.children.length; i++) ...<Widget>[
              _renderNode(context, n.children[i], '$path.c$i'),
              if (i < n.children.length - 1) SizedBox(height: gap),
            ],
          ],
        );

      case 'hstack':
        final gap = (n.props['gap'] is num)
            ? (n.props['gap'] as num).toDouble().clamp(0.0, 48.0)
            : 10.0;
        final mainAlign = PluginStyleUtils.parseMainAxisAlignment(
          n.props['mainAxisAlignment'] ?? n.props['justify'],
        );
        final crossAlign = PluginStyleUtils.parseCrossAxisAlignment(
          n.props['crossAxisAlignment'] ?? n.props['align'],
          fallback: CrossAxisAlignment.center,
        );
        return Row(
          mainAxisAlignment: mainAlign,
          crossAxisAlignment: crossAlign,
          children: <Widget>[
            for (var i = 0; i < n.children.length; i++) ...<Widget>[
              if (n.children[i].type == 'spacer' &&
                  n.children[i].props['flex'] == null &&
                  n.children[i].props['width'] == null &&
                  n.children[i].props['height'] == null)
                const Spacer()
              else if (n.children[i].props['flex'] is num)
                Expanded(
                  flex: (n.children[i].props['flex'] as num)
                      .toInt()
                      .clamp(1, 20),
                  child: _renderNode(context, n.children[i], '$path.h$i'),
                )
              else
                _renderNode(context, n.children[i], '$path.h$i'),
              if (i < n.children.length - 1 && gap > 0) SizedBox(width: gap),
            ],
          ],
        );

      case 'stack':
        return _buildStack(context, n, path);

      case 'box':
      case 'container':
        return _buildBox(context, t, n, path);

      case 'art':
      case 'canvas':
        return _buildArtNode(n);

      case 'icon':
        return _buildIconNode(t, accent, n);

      case 'image':
        return _buildImageNode(n);

      case 'row':
      case 'wrap':
        final gap = (n.props['gap'] is num)
            ? (n.props['gap'] as num).toDouble().clamp(0.0, 32.0)
            : 10.0;
        final runGap = (n.props['runGap'] is num)
            ? (n.props['runGap'] as num).toDouble().clamp(0.0, 32.0)
            : gap;
        return Wrap(
          spacing: gap,
          runSpacing: runGap,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            for (var i = 0; i < n.children.length; i++)
              _renderNode(context, n.children[i], '$path.r$i'),
          ],
        );

      case 'grid':
      case 'statGrid':
        if (n.children.isEmpty) return const SizedBox.shrink();
        final requestedCols = n.props['columns'] is num
            ? (n.props['columns'] as num).toInt().clamp(1, 4)
            : 4;
        final gap = n.props['gap'] is num
            ? (n.props['gap'] as num).toDouble().clamp(6.0, 28.0)
            : 14.0;
        return LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 680 ? requestedCols : 1;
            if (cols <= 1) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (var i = 0; i < n.children.length; i++) ...<Widget>[
                    _renderNode(context, n.children[i], '$path.g$i'),
                    if (i < n.children.length - 1) SizedBox(height: gap),
                  ],
                ],
              );
            }
            final rows = <List<(int, PluginUiNode)>>[];
            for (var i = 0; i < n.children.length; i += cols) {
              final end = i + cols > n.children.length
                  ? n.children.length
                  : i + cols;
              rows.add(<(int, PluginUiNode)>[
                for (var j = i; j < end; j++) (j, n.children[j]),
              ]);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (var r = 0; r < rows.length; r++) ...<Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (var i = 0; i < rows[r].length; i++) ...<Widget>[
                        Expanded(
                          child: _renderNode(
                            context,
                            rows[r][i].$2,
                            '$path.g${rows[r][i].$1}',
                          ),
                        ),
                        if (i < rows[r].length - 1) SizedBox(width: gap),
                      ],
                    ],
                  ),
                  if (r < rows.length - 1) SizedBox(height: gap),
                ],
              ],
            );
          },
        );

      case 'card':
        return _buildCard(context, t, n, path);

      case 'tabs':
        return _buildTabs(context, t, n, path);

      case 'accordion':
        return _buildAccordion(context, t, n, path);

      case 'scrollBox':
        final maxH = n.props['maxHeight'] is num
            ? (n.props['maxHeight'] as num).toDouble().clamp(80.0, 720.0)
            : 260.0;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (var i = 0; i < n.children.length; i++) ...<Widget>[
                  _renderNode(context, n.children[i], '$path.sb$i'),
                  if (i < n.children.length - 1) const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        );

      case 'spacer':
        final h = n.props['height'] is num
            ? (n.props['height'] as num).toDouble().clamp(0.0, 120.0)
            : 12.0;
        final w = n.props['width'] is num
            ? (n.props['width'] as num).toDouble().clamp(0.0, 120.0)
            : 0.0;
        return SizedBox(height: h, width: w > 0 ? w : null);

      case 'statCard':
        return _buildStatCard(t, n);

      case 'section':
        return _buildSectionCard(context, t, n, path);

      case 'notice':
        return _buildNoticeCard(t, n);

      case 'listTile':
        final actionId = (n.props['actionId'] ?? '').toString();
        final rawParams = n.props['actionParams'];
        final params = rawParams is Map
            ? Map<String, dynamic>.from(rawParams)
            : const <String, dynamic>{};
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          onTap: actionId.isNotEmpty
              ? () => _emitAction(actionId, params)
              : null,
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
              ? _buildBadge(
                  t,
                  _txt(n.props['badge']),
                  tone: n.props['tone']?.toString(),
                )
              : null,
        );

      case 'kvList':
        return _buildKvList(t, n);

      case 'table':
        return _buildTable(t, n);

      case 'timeline':
        return _buildTimeline(t, n);

      case 'countdown':
        if (!widget.plugin.hasPermission('timer:schedule')) {
          return _buildPermissionBlockedBox(t, '需要 timer:schedule 权限');
        }
        final cdStyle = (n.props['style'] ?? '').toString().trim().toLowerCase();
        if (cdStyle == 'splitflap' || cdStyle == 'split_flap' || cdStyle == 'flip') {
          return _SplitFlapCountdownCard(
            reachedTitle: _txt(n.props['reachedTitle'] ?? ''),
            title: _txt(n.props['title']),
            subtitle: _txt(n.props['subtitle']),
            targetDateStr: _txt(n.props['targetDate']),
            fallbackDays: int.tryParse(_txt(n.props['fallbackDays'])) ?? 0,
            units: (n.props['units'] ?? 'auto').toString().trim().toLowerCase(),
            showSeconds: n.props['showSeconds'] == true,
            titleSize: PluginStyleUtils.parseDouble(
              n.props['titleSize'],
              min: 14,
              max: 56,
            ),
            digitSize: PluginStyleUtils.parseDouble(
              n.props['digitSize'],
              min: 16,
              max: 56,
            ),
            radius: PluginStyleUtils.parseDouble(
              n.props['radius'],
              min: 0,
              max: 40,
            ),
            minHeight: PluginStyleUtils.parseDouble(
              n.props['minHeight'],
              min: 60,
              max: 240,
            ),
            backgroundColor: PluginStyleUtils.parseColor(
              n.props['background'],
              t,
            ),
            borderColor: PluginStyleUtils.parseColor(
              n.props['borderColor'],
              t,
            ),
            accentColor: PluginStyleUtils.parseColor(
              n.props['accentColor'] ?? n.props['color'],
              t,
            ),
            layout: (n.props['layout'] ?? 'row').toString().trim().toLowerCase(),
            framed: n.props['framed'] != false,
          );
        }
        return _LiveCountdownCard(
          title: _txt(n.props['title']),
          subtitle: _txt(n.props['subtitle']),
          targetDateStr: _txt(n.props['targetDate']),
          fallbackDays: int.tryParse(_txt(n.props['fallbackDays'])) ?? 0,
        );

      case 'carousel':
      case 'rotatingText':
        return _buildRotatingTextNode(context, t, n, path);

      case 'barChart':
        return _buildBarChart(t, n);

      case 'ringProgress':
        return _buildRingProgress(t, n);

      case 'tagGroup':
        return _buildTagGroup(t, n);

      case 'avatar':
        return _buildAvatar(t, n);

      case 'emptyState':
        return _buildEmptyState(t, n);

      case 'badge':
        return _buildBadge(
          t,
          _txt(n.props['text'] ?? n.props['label']),
          tone: n.props['tone']?.toString(),
          props: n.props,
        );

      case 'progress':
        final v = (n.props['value'] is num)
            ? (n.props['value'] as num).toDouble().clamp(0.0, 1.0)
            : (double.tryParse(_txt(n.props['value']))?.clamp(0.0, 1.0) ?? 0.5);
        final barColor =
            PluginStyleUtils.parseColor(n.props['color'], t) ?? accent;
        final trackColor =
            PluginStyleUtils.parseColor(n.props['background'], t) ??
            t.surfaceContainerHighest;
        final barHeight =
            PluginStyleUtils.parseDouble(n.props['height'], min: 3, max: 32) ??
            8.0;
        final barRadius = PluginStyleUtils.parseBorderRadius(
          n.props['radius'],
          fallback: 999,
        );
        return ClipRRect(
          borderRadius: barRadius,
          child: LinearProgressIndicator(
            value: v,
            minHeight: barHeight,
            backgroundColor: trackColor,
            valueColor: AlwaysStoppedAnimation<Color>(barColor),
          ),
        );

      case 'divider':
        final divColor =
            PluginStyleUtils.parseColor(n.props['color'], t) ??
            t.outlineVariant.withValues(alpha: 0.6);
        final thickness =
            PluginStyleUtils.parseDouble(
              n.props['thickness'],
              min: 0.5,
              max: 8,
            ) ??
            1.0;
        final height = PluginStyleUtils.parseDouble(
          n.props['height'],
          min: 1,
          max: 48,
        );
        return Divider(color: divColor, thickness: thickness, height: height);

      case 'button':
        return _buildButton(t, n);

      case 'textInput':
        return _buildTextInput(n, path);

      case 'switchInput':
        return _buildSwitchInput(t, n, path);

      case 'sliderInput':
        return _buildSliderInput(t, n, path);

      case 'selectInput':
        return _buildSelectInput(t, n, path);

      case 'checkboxList':
        return _buildCheckboxList(t, n);

      case 'homeworkSummary':
        return _buildHomeworkSummary(t);

      case 'checkinSummary':
        return _buildCheckinSummary(t);

      case 'text':
      default:
        return _buildTextNode(t, n);
    }
  }

  Widget _buildTextNode(ZuoyetieTokens t, PluginUiNode n) {
    final defaultSize = widget.baseFontPx != null
        ? (widget.baseFontPx! * 0.86).clamp(11.0, 26.0)
        : 14.0;
    final size =
        PluginStyleUtils.parseDouble(n.props['size'], min: 8, max: 96) ??
        defaultSize;
    final muted = n.props['muted'] == true;
    final bold = n.props['bold'] == true;
    final weight = PluginStyleUtils.parseFontWeight(
      n.props['weight'],
      bold: bold,
    );
    final explicitColor = PluginStyleUtils.parseColor(n.props['color'], t);
    final baseFg = widget.defaultTextColor ?? t.onSurface;
    final color =
        explicitColor ??
        (muted
            ? (widget.defaultTextColor != null
                  ? widget.defaultTextColor!.withValues(alpha: 0.72)
                  : t.onSurfaceVariant)
            : baseFg);
    final decoration = switch ((n.props['decoration'] ?? '').toString()) {
      'underline' => TextDecoration.underline,
      'lineThrough' => TextDecoration.lineThrough,
      _ => TextDecoration.none,
    };
    final maxLines = n.props['maxLines'] is num
        ? (n.props['maxLines'] as num).toInt().clamp(1, 50)
        : null;
    final textWidget = Text(
      _txt(n.props['text']),
      textAlign: PluginStyleUtils.parseTextAlign(n.props['align']),
      maxLines: maxLines,
      overflow: n.props['ellipsis'] == true || maxLines != null
          ? TextOverflow.ellipsis
          : null,
      style: TextStyle(
        fontSize: size,
        fontWeight: weight,
        fontStyle: n.props['italic'] == true
            ? FontStyle.italic
            : FontStyle.normal,
        fontFamily: n.props['monospace'] == true
            ? 'monospace'
            : n.props['fontFamily']?.toString(),
        letterSpacing: PluginStyleUtils.parseDouble(
          n.props['letterSpacing'],
          min: -4,
          max: 16,
        ),
        color: color,
        height:
            PluginStyleUtils.parseDouble(
              n.props['lineHeight'] ?? n.props['height'],
              min: 0.9,
              max: 3.0,
            ) ??
            1.42,
        decoration: decoration,
        fontFeatures: n.props['tabular'] == true
            ? const <FontFeature>[FontFeature.tabularFigures()]
            : null,
      ),
    );

    final bg = PluginStyleUtils.parseColor(n.props['background'], t);
    final pad = n.props['padding'] != null
        ? PluginStyleUtils.parseEdgeInsets(n.props['padding'])
        : null;
    if (bg == null && pad == null) return textWidget;
    return Container(
      padding: pad ?? const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: PluginStyleUtils.parseBorderRadius(
          n.props['radius'],
          fallback: 8,
        ),
      ),
      child: textWidget,
    );
  }

  Widget _buildBox(
    BuildContext context,
    ZuoyetieTokens t,
    PluginUiNode n,
    String path,
  ) {
    final style = <String, dynamic>{
      ...n.props,
      if (n.props['style'] is Map)
        ...Map<String, dynamic>.from(n.props['style'] as Map),
    };
    final decoration = PluginStyleUtils.buildBoxDecoration(
      style,
      t,
      pluginSourceDir: widget.plugin.sourceDir,
    );
    final padding = PluginStyleUtils.parseEdgeInsets(style['padding']);
    final margin = PluginStyleUtils.parseEdgeInsets(style['margin']);
    final width = PluginStyleUtils.parseDouble(style['width'], min: 0, max: 2400);
    final height = PluginStyleUtils.parseDouble(
      style['height'],
      min: 0,
      max: 2400,
    );
    final minWidth =
        PluginStyleUtils.parseDouble(style['minWidth'], min: 0, max: 2400) ?? 0;
    final minHeight =
        PluginStyleUtils.parseDouble(style['minHeight'], min: 0, max: 2400) ?? 0;
    final maxWidth =
        PluginStyleUtils.parseDouble(style['maxWidth'], min: 0, max: 2400) ??
        double.infinity;
    final maxHeight =
        PluginStyleUtils.parseDouble(style['maxHeight'], min: 0, max: 2400) ??
        double.infinity;
    final alignment = style['alignment'] != null
        ? PluginStyleUtils.parseAlignment(style['alignment'])
        : null;
    final gap = PluginStyleUtils.parseDouble(style['gap'], min: 0, max: 48) ?? 8;

    Widget? child;
    if (n.children.length == 1) {
      child = _renderNode(context, n.children.first, '$path.b0');
    } else if (n.children.length > 1) {
      if ((style['direction'] ?? '').toString() == 'row') {
        final hasMainAlign =
            style['mainAxisAlignment'] != null || style['justify'] != null;
        final hasFlexChild = n.children.any((c) => c.props['flex'] is num);
        child = Row(
          mainAxisSize:
              (hasMainAlign || hasFlexChild) ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: PluginStyleUtils.parseMainAxisAlignment(
            style['mainAxisAlignment'] ?? style['justify'],
          ),
          crossAxisAlignment: PluginStyleUtils.parseCrossAxisAlignment(
            style['crossAxisAlignment'] ?? style['align'],
            fallback: CrossAxisAlignment.center,
          ),
          children: <Widget>[
            for (var i = 0; i < n.children.length; i++) ...<Widget>[
              if (n.children[i].props['flex'] is num)
                Expanded(
                  flex: (n.children[i].props['flex'] as num)
                      .toInt()
                      .clamp(1, 20),
                  child: _renderNode(context, n.children[i], '$path.b$i'),
                )
              else
                _renderNode(context, n.children[i], '$path.b$i'),
              if (i < n.children.length - 1 && gap > 0) SizedBox(width: gap),
            ],
          ],
        );
      } else {
        child = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: PluginStyleUtils.parseCrossAxisAlignment(
            style['crossAxisAlignment'],
          ),
          children: <Widget>[
            for (var i = 0; i < n.children.length; i++) ...<Widget>[
              _renderNode(context, n.children[i], '$path.b$i'),
              if (i < n.children.length - 1 && gap > 0) SizedBox(height: gap),
            ],
          ],
        );
      }
    }

    final radius = PluginStyleUtils.parseBorderRadius(
      style['radius'] ?? style['borderRadius'],
    );
    Widget box = Container(
      width: width,
      height: height,
      constraints: BoxConstraints(
        minWidth: minWidth,
        minHeight: minHeight,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      ),
      alignment: alignment,
      margin: margin,
      padding: padding,
      decoration: decoration,
      clipBehavior: style['clip'] == true ? Clip.antiAlias : Clip.none,
      child: child,
    );

    final actionId = (n.props['actionId'] ?? '').toString().trim();
    if (actionId.isNotEmpty) {
      final rawParams = n.props['actionParams'];
      final params = rawParams is Map
          ? Map<String, dynamic>.from(rawParams)
          : const <String, dynamic>{};
      box = Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: () => _emitAction(actionId, params),
          child: box,
        ),
      );
    }

    final opacity = PluginStyleUtils.parseDouble(
      style['opacity'],
      min: 0,
      max: 1,
    );
    if (opacity != null && opacity < 1.0) {
      box = Opacity(opacity: opacity, child: box);
    }
    return box;
  }

  Widget _buildStack(BuildContext context, PluginUiNode n, String path) {
    final width = PluginStyleUtils.parseDouble(
      n.props['width'],
      min: 0,
      max: 2400,
    );
    final height = PluginStyleUtils.parseDouble(
      n.props['height'],
      min: 0,
      max: 2400,
    );
    final stack = Stack(
      alignment: PluginStyleUtils.parseAlignment(
        n.props['alignment'],
        fallback: Alignment.topLeft,
      ),
      clipBehavior: n.props['clip'] == false ? Clip.none : Clip.hardEdge,
      children: <Widget>[
        for (var i = 0; i < n.children.length; i++)
          _wrapStackChild(context, n.children[i], '$path.st$i'),
      ],
    );
    if (width != null || height != null) {
      return SizedBox(width: width, height: height, child: stack);
    }
    return stack;
  }

  Widget _wrapStackChild(BuildContext context, PluginUiNode child, String path) {
    final top = PluginStyleUtils.parseDouble(child.props['top']);
    final right = PluginStyleUtils.parseDouble(child.props['right']);
    final bottom = PluginStyleUtils.parseDouble(child.props['bottom']);
    final left = PluginStyleUtils.parseDouble(child.props['left']);
    final rendered = _renderNode(context, child, path);
    if (top != null || right != null || bottom != null || left != null) {
      return Positioned(
        top: top,
        right: right,
        bottom: bottom,
        left: left,
        child: rendered,
      );
    }
    return rendered;
  }

  Widget _buildArtNode(PluginUiNode n) {
    final rawLayers = n.props['layers'];
    if (rawLayers is! List || rawLayers.isEmpty) return const SizedBox.shrink();
    final interpolated = <Map<String, dynamic>>[];
    Map<String, dynamic> walk(Map<String, dynamic> src) {
      final out = <String, dynamic>{};
      for (final e in src.entries) {
        if (e.key == 'text' && e.value is String && (e.value as String).contains('{{')) {
          out[e.key] = _txt(e.value);
        } else if (e.key == 'children' && e.value is List) {
          out[e.key] = [
            for (final c in e.value as List)
              if (c is Map) walk(Map<String, dynamic>.from(c)),
          ];
        } else {
          out[e.key] = e.value;
        }
      }
      return out;
    }

    for (final item in rawLayers) {
      if (item is Map) interpolated.add(walk(Map<String, dynamic>.from(item)));
    }
    final layers = ThemeCanvas.tryParseLayers(interpolated);
    if (layers.isEmpty) return const SizedBox.shrink();

    final vb = n.props['viewBox'];
    var vw = 400.0;
    var vh = 200.0;
    if (vb is List && vb.length >= 2) {
      vw = PluginStyleUtils.parseDouble(vb[0], min: 16, max: 4096) ?? 400;
      vh = PluginStyleUtils.parseDouble(vb[1], min: 16, max: 4096) ?? 200;
    }
    final width = PluginStyleUtils.parseDouble(
      n.props['width'],
      min: 16,
      max: 2400,
    );
    final height =
        PluginStyleUtils.parseDouble(n.props['height'], min: 16, max: 1200) ??
        120.0;
    final radius = PluginStyleUtils.parseBorderRadius(n.props['radius']);
    final surface = LayoutBuilder(
      builder: (_, constraints) {
        final resolvedWidth =
            width ??
            (constraints.hasBoundedWidth && constraints.maxWidth > 0
                ? constraints.maxWidth
                : vw.clamp(32.0, 480.0));
        return SizedBox(
          width: resolvedWidth,
          height: height,
          child: ArtSurface(
            layers: layers,
            view: Size(vw, vh),
            bindings: <String, String>{
              'date': ZuoyetieDateUtils.formatDisplay(widget.activeDate),
              if (widget.plugin.hasPermission('homework:read')) 'subjects': widget.db.dayMap(widget.activeDate).length.toString(),
              if (widget.plugin.hasPermission('homework:read')) 'total': widget.db.totalCountForDate(widget.activeDate).toString(),
            },
          ),
        );
      },
    );
    return radius == BorderRadius.zero
        ? surface
        : ClipRRect(borderRadius: radius, child: surface);
  }

  Widget _buildIconNode(ZuoyetieTokens t, Color accent, PluginUiNode n) {
    final size =
        PluginStyleUtils.parseDouble(n.props['size'], min: 10, max: 96) ?? 22.0;
    final color = PluginStyleUtils.parseColor(n.props['color'], t) ?? accent;
    final bg = PluginStyleUtils.parseColor(n.props['background'], t);
    final pad = PluginStyleUtils.parseEdgeInsets(
      n.props['padding'],
      fallback: bg != null ? const EdgeInsets.all(6) : EdgeInsets.zero,
    );
    final radius = PluginStyleUtils.parseBorderRadius(
      n.props['radius'],
      fallback: 10,
    );
    Widget iconW = Icon(
      resolvePluginIcon((n.props['icon'] ?? n.props['name'])?.toString()),
      size: size,
      color: color,
    );
    if (bg != null || pad != EdgeInsets.zero) {
      iconW = Container(
        padding: pad,
        decoration: BoxDecoration(color: bg, borderRadius: radius),
        child: iconW,
      );
    }
    final actionId = (n.props['actionId'] ?? '').toString().trim();
    if (actionId.isNotEmpty) {
      final rawParams = n.props['actionParams'];
      final params = rawParams is Map
          ? Map<String, dynamic>.from(rawParams)
          : const <String, dynamic>{};
      iconW = InkWell(
        borderRadius: radius,
        onTap: () => _emitAction(actionId, params),
        child: iconW,
      );
    }
    return iconW;
  }

  Widget _buildImageNode(PluginUiNode n) {
    final src = _txt(n.props['src'] ?? n.props['path']);
    final provider = PluginStyleUtils.resolveImage(src, widget.plugin.sourceDir);
    if (provider == null) return const SizedBox.shrink();
    final width = PluginStyleUtils.parseDouble(
      n.props['width'],
      min: 8,
      max: 2400,
    );
    final height = PluginStyleUtils.parseDouble(
      n.props['height'],
      min: 8,
      max: 1600,
    );
    final opacity =
        PluginStyleUtils.parseDouble(n.props['opacity'], min: 0, max: 1) ?? 1.0;
    final radius = PluginStyleUtils.parseBorderRadius(n.props['radius']);
    Widget img = Image(
      image: provider,
      width: width,
      height: height,
      fit: PluginStyleUtils.parseBoxFit(n.props['fit']),
      opacity: AlwaysStoppedAnimation<double>(opacity),
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    if (radius != BorderRadius.zero) {
      img = ClipRRect(borderRadius: radius, child: img);
    }
    return img;
  }

  Widget _buildCard(
    BuildContext context,
    ZuoyetieTokens t,
    PluginUiNode n,
    String path,
  ) {
    final variant = (n.props['variant'] ?? 'filled').toString();
    final defaultBg = switch (variant) {
      'outlined' => t.surfaceContainerLow,
      'primary' => t.primaryContainer.withValues(alpha: t.isDark ? 0.36 : 0.55),
      _ => t.surfaceContainer,
    };
    final defaultBorder = variant == 'primary'
        ? t.primary.withValues(alpha: 0.3)
        : t.outlineVariant.withValues(alpha: 0.55);
    final style = <String, dynamic>{
      ...n.props,
      if (n.props['style'] is Map)
        ...Map<String, dynamic>.from(n.props['style'] as Map),
    };
    final decoration = PluginStyleUtils.buildBoxDecoration(
      style,
      t,
      defaultBackground: defaultBg,
      defaultBorderColor: defaultBorder,
      defaultBorderWidth: 1.0,
      defaultRadius: 20,
      pluginSourceDir: widget.plugin.sourceDir,
    );
    final padding = PluginStyleUtils.parseEdgeInsets(
      style['padding'],
      fallback: const EdgeInsets.all(16),
    );
    final gap = PluginStyleUtils.parseDouble(style['gap'], min: 0, max: 40) ?? 10;
    final radius = PluginStyleUtils.parseBorderRadius(
      style['radius'] ?? style['borderRadius'],
      fallback: 20,
    );
    Widget cardW = Container(
      padding: padding,
      decoration: decoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < n.children.length; i++) ...<Widget>[
            _renderNode(context, n.children[i], '$path.k$i'),
            if (i < n.children.length - 1 && gap > 0) SizedBox(height: gap),
          ],
        ],
      ),
    );
    final actionId = (n.props['actionId'] ?? '').toString().trim();
    if (actionId.isNotEmpty) {
      final rawParams = n.props['actionParams'];
      final params = rawParams is Map
          ? Map<String, dynamic>.from(rawParams)
          : const <String, dynamic>{};
      cardW = Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: () => _emitAction(actionId, params),
          child: cardW,
        ),
      );
    }
    return cardW;
  }

  Widget _buildTabs(
    BuildContext context,
    ZuoyetieTokens t,
    PluginUiNode n,
    String path,
  ) {
    if (n.children.isEmpty) return const SizedBox.shrink();
    final current = (_tabIndices[path] ?? 0).clamp(0, n.children.length - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (var i = 0; i < n.children.length; i++)
              ChoiceChip(
                avatar: n.children[i].props['icon'] != null
                    ? Icon(
                        resolvePluginIcon(
                          n.children[i].props['icon']?.toString(),
                        ),
                        size: 16,
                      )
                    : null,
                label: Text(
                  _txt(n.children[i].props['label'] ?? '标签 ${i + 1}'),
                ),
                selected: current == i,
                onSelected: (_) => setState(() => _tabIndices[path] = i),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _renderNode(context, n.children[current], '$path.t$current'),
      ],
    );
  }

  Widget _buildAccordion(
    BuildContext context,
    ZuoyetieTokens t,
    PluginUiNode n,
    String path,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: t.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: n.props['expanded'] == true,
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
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: <Widget>[
            for (var i = 0; i < n.children.length; i++) ...<Widget>[
              _renderNode(context, n.children[i], '$path.a$i'),
              if (i < n.children.length - 1) const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildKvList(ZuoyetieTokens t, PluginUiNode n) {
    final items = n.props['items'] is List<dynamic>
        ? n.props['items'] as List<dynamic>
        : const <dynamic>[];
    if (items.isEmpty) return const SizedBox.shrink();
    return Container(
      decoration: BoxDecoration(
        color: t.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: <Widget>[
          for (var i = 0; i < items.length; i++) ...<Widget>[
            if (items[i] is Map<dynamic, dynamic>)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: <Widget>[
                    Text(
                      _txt(
                        (items[i] as Map<dynamic, dynamic>)['key'] ??
                            (items[i] as Map<dynamic, dynamic>)['label'],
                      ),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: t.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    Flexible(
                      child: Text(
                        _txt((items[i] as Map<dynamic, dynamic>)['value']),
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: t.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (i < items.length - 1)
              Divider(
                height: 1,
                color: t.outlineVariant.withValues(alpha: 0.4),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildTable(ZuoyetieTokens t, PluginUiNode n) {
    final columns = n.props['columns'] is List<dynamic>
        ? (n.props['columns'] as List<dynamic>).map(_txt).toList()
        : const <String>[];
    final rows = n.props['rows'] is List<dynamic>
        ? n.props['rows'] as List<dynamic>
        : const <dynamic>[];
    if (columns.isEmpty) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: t.outlineVariant.withValues(alpha: 0.65)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: WidgetStatePropertyAll<Color>(t.surfaceContainer),
            columns: <DataColumn>[
              for (final col in columns)
                DataColumn(
                  label: Text(
                    col,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: t.onSurface,
                    ),
                  ),
                ),
            ],
            rows: <DataRow>[
              for (final r in rows)
                if (r is List)
                  DataRow(
                    cells: <DataCell>[
                      for (var i = 0; i < columns.length; i++)
                        DataCell(
                          Text(
                            i < r.length ? _txt(r[i]) : '',
                            style: TextStyle(color: t.onSurface),
                          ),
                        ),
                    ],
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTimeline(ZuoyetieTokens t, PluginUiNode n) {
    final items = n.props['items'] is List<dynamic>
        ? n.props['items'] as List<dynamic>
        : const <dynamic>[];
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var i = 0; i < items.length; i++)
          if (items[i] is Map<dynamic, dynamic>)
            _buildTimelineRow(
              t,
              items[i] as Map<dynamic, dynamic>,
              isLast: i == items.length - 1,
            ),
      ],
    );
  }

  Widget _buildTimelineRow(
    ZuoyetieTokens t,
    Map<dynamic, dynamic> item, {
    required bool isLast,
  }) {
    final status = (item['status'] ?? 'upcoming').toString();
    final dotColor = switch (status) {
      'done' => const Color(0xFF2E9E5B),
      'active' => t.primary,
      _ => t.outlineVariant,
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            width: 68,
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                _txt(item['time']),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: status == 'active' ? t.primary : t.onSurfaceVariant,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            width: 24,
            child: Column(
              children: <Widget>[
                Container(
                  width: 12,
                  height: 12,
                  margin: const EdgeInsets.only(top: 4),
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: t.outlineVariant.withValues(alpha: 0.6),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(left: 8, bottom: isLast ? 0 : 14),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: status == 'active'
                      ? t.primaryContainer.withValues(
                          alpha: t.isDark ? 0.32 : 0.45,
                        )
                      : t.surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _txt(item['title']),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: t.onSurface,
                      ),
                    ),
                    if (item['subtitle'] != null &&
                        _txt(item['subtitle']).isNotEmpty) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(
                        _txt(item['subtitle']),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: t.onSurfaceVariant,
                        ),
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

  Widget _buildBarChart(ZuoyetieTokens t, PluginUiNode n) {
    final items = n.props['items'] is List<dynamic>
        ? n.props['items'] as List<dynamic>
        : const <dynamic>[];
    if (items.isEmpty) return const SizedBox.shrink();
    var maxVal = 1.0;
    final parsed = <({String label, double value, String display})>[];
    for (final raw in items) {
      if (raw is! Map) continue;
      final v = raw['value'] is num
          ? (raw['value'] as num).toDouble()
          : (double.tryParse(_txt(raw['value'])) ?? 0.0);
      if (v > maxVal) maxVal = v;
      parsed.add((
        label: _txt(raw['label']),
        value: v.clamp(0.0, double.infinity),
        display: raw['display'] != null ? _txt(raw['display']) : '${v.round()}',
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final entry in parsed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 76,
                  child: Text(
                    entry.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: t.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: (entry.value / maxVal).clamp(0.0, 1.0),
                      minHeight: 12,
                      backgroundColor: t.surfaceContainerHighest,
                      valueColor: AlwaysStoppedAnimation<Color>(t.primary),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 44,
                  child: Text(
                    entry.display,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: t.primary,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildRingProgress(ZuoyetieTokens t, PluginUiNode n) {
    final v = n.props['value'] is num
        ? (n.props['value'] as num).toDouble().clamp(0.0, 1.0)
        : (double.tryParse(_txt(n.props['value']))?.clamp(0.0, 1.0) ?? 0.0);
    return Row(
      children: <Widget>[
        SizedBox(
          width: 68,
          height: 68,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              CircularProgressIndicator(
                value: v,
                strokeWidth: 7,
                backgroundColor: t.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(t.primary),
              ),
              Text(
                '${(v * 100).round()}%',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: t.onSurface,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                _txt(n.props['label']),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: t.onSurface,
                ),
              ),
              if (n.props['hint'] != null) ...<Widget>[
                const SizedBox(height: 3),
                Text(
                  _txt(n.props['hint']),
                  style: TextStyle(fontSize: 12.5, color: t.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTagGroup(ZuoyetieTokens t, PluginUiNode n) {
    final tags = n.props['tags'] is List<dynamic>
        ? n.props['tags'] as List<dynamic>
        : const <dynamic>[];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final tag in tags)
          _buildBadge(
            t,
            tag is Map ? _txt(tag['label']) : _txt(tag),
            tone: tag is Map ? tag['tone']?.toString() : null,
          ),
      ],
    );
  }

  Widget _buildAvatar(ZuoyetieTokens t, PluginUiNode n) {
    final label = _txt(n.props['label']);
    final iconName = n.props['icon']?.toString();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        CircleAvatar(
          radius: 18,
          backgroundColor: t.primaryContainer,
          foregroundColor: t.onPrimaryContainer,
          child: iconName != null
              ? Icon(resolvePluginIcon(iconName), size: 18)
              : Text(
                  label.isNotEmpty ? label.substring(0, 1) : '?',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
        ),
        if (label.isNotEmpty) ...<Widget>[
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(fontWeight: FontWeight.w700, color: t.onSurface),
          ),
        ],
      ],
    );
  }

  Widget _buildEmptyState(ZuoyetieTokens t, PluginUiNode n) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: t.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: <Widget>[
          Icon(
            resolvePluginIcon(n.props['icon']?.toString() ?? 'info'),
            size: 36,
            color: t.onSurfaceVariant,
          ),
          const SizedBox(height: 8),
          Text(
            _txt(n.props['title'] ?? '暂无内容'),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: t.onSurface,
            ),
          ),
          if (n.props['subtitle'] != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              _txt(n.props['subtitle']),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: t.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTextInput(PluginUiNode n, String path) {
    final name = (n.props['name'] ?? path).toString();
    final ctrl = _controllerFor(name, _txt(n.props['defaultValue'] ?? ''));
    final maxLines = n.props['multiline'] == true ? 3 : 1;
    return TextField(
      controller: ctrl,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: _txt(n.props['label']),
        hintText: _txt(n.props['placeholder'] ?? ''),
        isDense: true,
      ),
    );
  }

  Widget _buildSwitchInput(ZuoyetieTokens t, PluginUiNode n, String path) {
    final name = (n.props['name'] ?? path).toString();
    final storageKey = n.props['storageKey']?.toString();
    final storageVal = storageKey != null
        ? widget.controller.currentStorageFor(widget.plugin)[storageKey]
        : null;
    final val =
        (_formValues[name] ?? storageVal ?? n.props['defaultValue']) == true;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        _txt(n.props['label']),
        style: TextStyle(fontWeight: FontWeight.w700, color: t.onSurface),
      ),
      subtitle: n.props['subtitle'] != null
          ? Text(
              _txt(n.props['subtitle']),
              style: TextStyle(color: t.onSurfaceVariant),
            )
          : null,
      value: val,
      onChanged: (next) {
        setState(() => _formValues[name] = next);
        if (storageKey != null) {
          _emitAction('setStorage', <String, dynamic>{
            'key': storageKey,
            'value': next,
          });
        }
      },
    );
  }

  Widget _buildSliderInput(ZuoyetieTokens t, PluginUiNode n, String path) {
    final name = (n.props['name'] ?? path).toString();
    final min = n.props['min'] is num
        ? (n.props['min'] as num).toDouble()
        : 0.0;
    final max = n.props['max'] is num
        ? (n.props['max'] as num).toDouble()
        : 100.0;
    final safeMax = max > min ? max : min + 1.0;
    final raw = _formValues[name] ?? n.props['defaultValue'] ?? min;
    final current = (raw is num ? raw.toDouble() : min).clamp(min, safeMax);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                _txt(n.props['label']),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: t.onSurface,
                ),
              ),
            ),
            Text(
              '${current.round()}',
              style: TextStyle(fontWeight: FontWeight.w800, color: t.primary),
            ),
          ],
        ),
        Slider(
          value: current,
          min: min,
          max: safeMax,
          onChanged: (v) => setState(() => _formValues[name] = v.round()),
        ),
      ],
    );
  }

  Widget _buildSelectInput(ZuoyetieTokens t, PluginUiNode n, String path) {
    final name = (n.props['name'] ?? path).toString();
    final rawOpts = n.props['options'] is List<dynamic>
        ? n.props['options'] as List<dynamic>
        : const <dynamic>[];
    final opts = rawOpts.map(PluginSettingOption.fromJson).toList();
    if (opts.isEmpty) return const SizedBox.shrink();
    final cur =
        (_formValues[name] ?? n.props['defaultValue'] ?? opts.first.value)
            .toString();
    final valid = opts.any((o) => o.value == cur) ? cur : opts.first.value;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            _txt(n.props['label']),
            style: TextStyle(fontWeight: FontWeight.w700, color: t.onSurface),
          ),
        ),
        DropdownButton<String>(
          value: valid,
          items: <DropdownMenuItem<String>>[
            for (final o in opts)
              DropdownMenuItem<String>(value: o.value, child: Text(o.label)),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _formValues[name] = v);
          },
        ),
      ],
    );
  }

  Widget _buildCheckboxList(ZuoyetieTokens t, PluginUiNode n) {
    if (!widget.plugin.hasPermission('storage:kv')) {
      return _buildPermissionBlockedBox(t, '此清单组件需要插件声明 storage:kv 权限');
    }
    final storageKey = (n.props['storageKey'] ?? 'checklist').toString();
    final rawItems = n.props['items'] is List<dynamic>
        ? n.props['items'] as List<dynamic>
        : const <dynamic>[];
    final checkedRaw = widget.controller.currentStorageFor(
      widget.plugin,
    )[storageKey];
    final checkedIds = checkedRaw is List
        ? checkedRaw.map((e) => e.toString()).toSet()
        : <String>{};
    return Column(
      children: <Widget>[
        for (var i = 0; i < rawItems.length; i++)
          Builder(
            builder: (_) {
              final raw = rawItems[i];
              final id = raw is Map
                  ? (raw['id'] ?? 'item-$i').toString()
                  : 'item-$i';
              final label = raw is Map ? _txt(raw['label']) : _txt(raw);
              final sub = raw is Map && raw['subtitle'] != null
                  ? _txt(raw['subtitle'])
                  : '';
              final checked = checkedIds.contains(id);
              return CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: checked,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: checked ? t.onSurfaceVariant : t.onSurface,
                    decoration: checked ? TextDecoration.lineThrough : null,
                  ),
                ),
                subtitle: sub.isNotEmpty
                    ? Text(
                        sub,
                        style: TextStyle(
                          fontSize: 12,
                          color: t.onSurfaceVariant,
                        ),
                      )
                    : null,
                onChanged: (_) => _emitAction(
                  'toggleChecklistItem',
                  <String, dynamic>{'storageKey': storageKey, 'itemId': id},
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildPermissionBlockedBox(ZuoyetieTokens t, String reason) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.errorContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.lock_outline_rounded, size: 18, color: t.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              reason,
              style: TextStyle(fontSize: 13, color: t.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCheckinSummary(ZuoyetieTokens t) {
    if (!widget.plugin.hasPermission('checkin:read')) {
      return _buildPermissionBlockedBox(t, '该插件未声明 checkin:read 权限，已禁止读取登记数据');
    }
    final stats = widget.db.checkinSummary(widget.activeDate);
    final missingCount = stats.missingStudents;
    final unregistered = stats.registered == 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '当日登记（全班 ${stats.active} 人，应交 ${stats.expected} 人）',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: t.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '请假 ${stats.leave} 人  ·  已登记 ${stats.registered} 项  ·  缺交 ${stats.missingSubmissions} 人次',
                  style: TextStyle(fontSize: 12.5, color: t.onSurfaceVariant),
                ),
              ],
            ),
          ),
          _buildBadge(
            t,
            unregistered
                ? '未登记'
                : (stats.expected == 0 ? '无需提交' : missingCount == 0 ? '全员已交' : '$missingCount 人缺交'),
            tone: unregistered
                ? 'primary'
                : (missingCount == 0 ? 'secondary' : 'error'),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(ZuoyetieTokens t, PluginUiNode n) {
    final tone = (n.props['tone'] ?? 'primary').toString();
    final (Color bg, Color fg) = switch (tone) {
      'secondary' => (t.secondaryContainer, t.onSecondaryContainer),
      'tertiary' => (t.tertiaryContainer, t.onTertiaryContainer),
      'error' => (t.errorContainer, t.onErrorContainer),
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
    String path,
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
                _renderNode(context, n.children[i], '$path.s$i'),
                if (i < n.children.length - 1) const SizedBox(height: 12),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildNoticeCard(ZuoyetieTokens t, PluginUiNode n) {
    final tone = (n.props['tone'] ?? 'primary').toString();
    final (Color bg, Color fg) = switch (tone) {
      'error' => (t.errorContainer.withValues(alpha: 0.55), t.error),
      'tertiary' => (
        t.tertiaryContainer.withValues(alpha: 0.55),
        t.onTertiaryContainer,
      ),
      _ => (
        t.primaryContainer.withValues(alpha: t.isDark ? 0.35 : 0.55),
        t.primary,
      ),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            resolvePluginIcon(n.props['icon']?.toString()),
            size: 20,
            color: fg,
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

  Widget _buildBadge(
    ZuoyetieTokens t,
    String label, {
    String? tone,
    Map<String, dynamic> props = const <String, dynamic>{},
  }) {
    final (Color defaultBg, Color defaultFg) = switch (tone) {
      'primary' => (t.primaryContainer, t.onPrimaryContainer),
      'tertiary' => (t.tertiaryContainer, t.onTertiaryContainer),
      'error' => (t.errorContainer, t.onErrorContainer),
      _ => (t.secondaryContainer, t.onSecondaryContainer),
    };
    final bg = PluginStyleUtils.parseColor(props['background'], t) ?? defaultBg;
    final fg = PluginStyleUtils.parseColor(props['color'], t) ?? defaultFg;
    final borderColor = PluginStyleUtils.parseColor(props['borderColor'], t);
    final borderWidth =
        PluginStyleUtils.parseDouble(props['borderWidth'], min: 0.5, max: 6) ??
        1.0;
    final radius = PluginStyleUtils.parseBorderRadius(
      props['radius'],
      fallback: 999,
    );
    final fontSize =
        PluginStyleUtils.parseDouble(props['size'], min: 9, max: 32) ?? 12.0;
    final pad = PluginStyleUtils.parseEdgeInsets(
      props['padding'],
      fallback: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    );
    final iconName = props['icon']?.toString();
    Widget pill = Container(
      padding: pad,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
        border: borderColor != null
            ? Border.all(color: borderColor, width: borderWidth)
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (iconName != null && iconName.isNotEmpty) ...<Widget>[
            Icon(resolvePluginIcon(iconName), size: fontSize + 2, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
    final actionId = (props['actionId'] ?? '').toString().trim();
    if (actionId.isNotEmpty) {
      final rawParams = props['actionParams'];
      final params = rawParams is Map
          ? Map<String, dynamic>.from(rawParams)
          : const <String, dynamic>{};
      pill = InkWell(
        borderRadius: radius,
        onTap: () => _emitAction(actionId, params),
        child: pill,
      );
    }
    return pill;
  }

  Widget _buildButton(ZuoyetieTokens t, PluginUiNode n) {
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
    final customBg = PluginStyleUtils.parseColor(n.props['background'], t);
    final customFg = PluginStyleUtils.parseColor(n.props['color'], t);
    final customRadius = PluginStyleUtils.parseDouble(
      n.props['radius'],
      min: 0,
      max: 999,
    );
    final shape = customRadius != null
        ? RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(customRadius),
          )
        : null;

    void handle() => _emitAction(actionId, params);

    if (variant == 'text') {
      final style = TextButton.styleFrom(
        foregroundColor: customFg,
        backgroundColor: customBg,
        shape: shape,
      );
      return icon != null
          ? TextButton.icon(
              style: style,
              onPressed: handle,
              icon: icon,
              label: Text(label),
            )
          : TextButton(style: style, onPressed: handle, child: Text(label));
    }
    if (variant == 'filled') {
      final style = FilledButton.styleFrom(
        backgroundColor: customBg,
        foregroundColor: customFg,
        shape: shape,
      );
      return icon != null
          ? FilledButton.icon(
              style: style,
              onPressed: handle,
              icon: icon,
              label: Text(label),
            )
          : FilledButton(style: style, onPressed: handle, child: Text(label));
    }
    if (variant == 'outlined') {
      final style = OutlinedButton.styleFrom(
        foregroundColor: customFg,
        backgroundColor: customBg,
        side: customFg != null ? BorderSide(color: customFg) : null,
        shape: shape,
      );
      return icon != null
          ? OutlinedButton.icon(
              style: style,
              onPressed: handle,
              icon: icon,
              label: Text(label),
            )
          : OutlinedButton(style: style, onPressed: handle, child: Text(label));
    }
    final style = FilledButton.styleFrom(
      backgroundColor: customBg,
      foregroundColor: customFg,
      shape: shape,
    );
    return icon != null
        ? FilledButton.tonalIcon(
            style: style,
            onPressed: handle,
            icon: icon,
            label: Text(label),
          )
        : FilledButton.tonal(style: style, onPressed: handle, child: Text(label));
  }

  Widget _buildRotatingTextNode(
    BuildContext context,
    ZuoyetieTokens t,
    PluginUiNode n,
    String path,
  ) {
    final rawItems = n.props['items'];
    final slides = <_CarouselSlide>[];
    if (rawItems is List) {
      for (final entry in rawItems) {
        if (entry is Map) {
          final text = _txt(entry['text'] ?? entry['label'] ?? '');
          final imgRaw = entry['image'] ?? entry['src'] ?? entry['illustration'];
          final imgStr = imgRaw == null ? null : _txt(imgRaw).trim();
          if (text.trim().isNotEmpty || (imgStr != null && imgStr.isNotEmpty)) {
            slides.add(
              _CarouselSlide(
                text: text,
                imageSrc: (imgStr != null && imgStr.isNotEmpty) ? imgStr : null,
              ),
            );
          }
        } else {
          final text = _txt(entry);
          if (text.trim().isNotEmpty) {
            slides.add(_CarouselSlide(text: text));
          }
        }
      }
    }
    if (slides.isEmpty) {
      final fallback = _txt(n.props['text'] ?? '');
      if (fallback.isEmpty) return const SizedBox.shrink();
      slides.add(_CarouselSlide(text: fallback));
    }
    final prefix = _txt(n.props['prefix'] ?? '');
    final caption = _txt(n.props['caption'] ?? n.props['eyebrow'] ?? '');
    final align = (n.props['align'] ?? 'left').toString().trim().toLowerCase();
    final fontSize =
        PluginStyleUtils.parseDouble(
          n.props['fontSize'] ?? n.props['size'],
          min: 10,
          max: 72,
        ) ??
        24.0;
    final prefixFontSize =
        PluginStyleUtils.parseDouble(
          n.props['prefixFontSize'],
          min: 10,
          max: 72,
        ) ??
        fontSize;
    final captionSize =
        PluginStyleUtils.parseDouble(
          n.props['captionSize'] ?? n.props['eyebrowSize'],
          min: 10,
          max: 32,
        ) ??
        13.5;
    final weight = PluginStyleUtils.parseFontWeight(
      n.props['weight'],
      bold: n.props['bold'] == true,
      fallback: FontWeight.w700,
    );
    final prefixWeight = PluginStyleUtils.parseFontWeight(
      n.props['prefixWeight'],
      bold: n.props['bold'] == true,
      fallback: weight,
    );
    final baseFg = widget.defaultTextColor ?? t.onSurface;
    final color = PluginStyleUtils.parseColor(n.props['color'], t) ?? baseFg;
    final prefixColor =
        PluginStyleUtils.parseColor(n.props['prefixColor'], t) ?? color;
    final captionColor =
        PluginStyleUtils.parseColor(
          n.props['captionColor'] ?? n.props['eyebrowColor'],
          t,
        ) ??
        t.onSurfaceVariant;
    final intervalMs =
        (PluginStyleUtils.parseDouble(
                  n.props['intervalMs'],
                  min: 1200,
                  max: 60000,
                ) ??
                ((PluginStyleUtils.parseDouble(
                          n.props['intervalSec'],
                          min: 1.2,
                          max: 60,
                        ) ??
                        4.2) *
                    1000.0))
            .round();
    final transitionMs =
        (PluginStyleUtils.parseDouble(
                  n.props['transitionMs'],
                  min: 200,
                  max: 1400,
                ) ??
                520.0)
            .round();
    final showIndicators = n.props['showIndicators'] == true;
    final lineHeight =
        PluginStyleUtils.parseDouble(
          n.props['lineHeight'],
          min: 1.0,
          max: 2.2,
        ) ??
        1.32;
    final imageSize =
        PluginStyleUtils.parseDouble(
          n.props['imageSize'],
          min: 48,
          max: 320,
        ) ??
        164.0;
    final minImageSize =
        PluginStyleUtils.parseDouble(
          n.props['minImageSize'],
          min: 40,
          max: 220,
        ) ??
        76.0;
    final sectionGap =
        PluginStyleUtils.parseDouble(
          n.props['sectionGap'] ?? n.props['gap'],
          min: 4,
          max: 48,
        ) ??
        18.0;
    final initialIndex =
        int.tryParse(_txt(n.props['initialIndex'] ?? '0').trim()) ?? 0;

    Widget? middleChild;
    if (n.children.isNotEmpty) {
      middleChild = n.children.length == 1
          ? _renderNode(context, n.children.first, '$path.m0')
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (var i = 0; i < n.children.length; i++) ...<Widget>[
                  _renderNode(context, n.children[i], '$path.m$i'),
                  if (i < n.children.length - 1) const SizedBox(height: 10),
                ],
              ],
            );
    }

    return _RotatingTextCarousel(
      prefix: prefix,
      caption: caption,
      slides: slides,
      intervalMs: intervalMs,
      transitionMs: transitionMs,
      fontSize: fontSize,
      prefixFontSize: prefixFontSize,
      captionSize: captionSize,
      weight: weight,
      prefixWeight: prefixWeight,
      color: color,
      prefixColor: prefixColor,
      captionColor: captionColor,
      lineHeight: lineHeight,
      showIndicators: showIndicators,
      centered: align == 'center',
      imageSize: imageSize,
      minImageSize: minImageSize,
      sectionGap: sectionGap,
      initialIndex: initialIndex,
      pluginSourceDir: widget.plugin.sourceDir,
      middleChild: middleChild,
    );
  }

  Widget _buildHomeworkSummary(ZuoyetieTokens t) {
    if (!widget.plugin.hasPermission('homework:read')) {
      return _buildPermissionBlockedBox(t, '该插件未声明 homework:read 权限，已禁止读取作业');
    }
    final dayMap = widget.db.dayMap(widget.activeDate);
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
      for (final s in widget.db.allSubjects)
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
                              t.accent(s),
                            ),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Icon(
                            s.icon,
                            size: 14,
                            color: t.subjectIconForeground(
                              t.accent(s),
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

class _LiveCountdownCard extends StatefulWidget {
  const _LiveCountdownCard({
    required this.title,
    required this.subtitle,
    required this.targetDateStr,
    required this.fallbackDays,
  });

  final String title;
  final String subtitle;
  final String targetDateStr;
  final int fallbackDays;

  @override
  State<_LiveCountdownCard> createState() => _LiveCountdownCardState();
}

class _LiveCountdownCardState extends State<_LiveCountdownCard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final parsed = DateTime.tryParse(widget.targetDateStr.trim());
    final now = DateTime.now();
    int days;
    int hours = 0;
    if (parsed != null) {
      final diff = parsed.difference(now);
      if (diff.isNegative) {
        days = 0;
      } else {
        days = diff.inDays;
        hours = diff.inHours % 24;
      }
    } else {
      days = widget.fallbackDays.clamp(0, 9999);
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: t.primaryContainer.withValues(alpha: t.isDark ? 0.36 : 0.55),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: t.primary.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  widget.title.isNotEmpty ? widget.title : '目标倒计时',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: t.onPrimaryContainer,
                  ),
                ),
                if (widget.subtitle.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    widget.subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: t.onPrimaryContainer.withValues(alpha: 0.82),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: <Widget>[
                Text(
                  '$days',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    color: t.primary,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  parsed != null && hours > 0 ? '天 $hours时' : '天',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: t.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SplitFlapCountdownCard extends StatefulWidget {
  const _SplitFlapCountdownCard({
    required this.title,
    required this.reachedTitle,
    required this.subtitle,
    required this.targetDateStr,
    required this.fallbackDays,
    required this.units,
    required this.showSeconds,
    this.titleSize,
    this.digitSize,
    this.radius,
    this.minHeight,
    this.backgroundColor,
    this.borderColor,
    this.accentColor,
    this.layout = 'row',
    this.framed = true,
  });

  final String title;
  final String reachedTitle;
  final String subtitle;
  final String targetDateStr;
  final int fallbackDays;
  final String units;
  final bool showSeconds;
  final double? titleSize;
  final double? digitSize;
  final double? radius;
  final double? minHeight;
  final Color? backgroundColor;
  final Color? borderColor;
  final Color? accentColor;
  final String layout;
  final bool framed;

  @override
  State<_SplitFlapCountdownCard> createState() =>
      _SplitFlapCountdownCardState();
}

class _SplitFlapCountdownCardState extends State<_SplitFlapCountdownCard>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _resumed = true;
  bool _tickerEnabled = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _syncTimer();
  }

  @override
  void didUpdateWidget(_SplitFlapCountdownCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showSeconds != widget.showSeconds ||
        oldWidget.units != widget.units ||
        oldWidget.targetDateStr != widget.targetDateStr) {
      _syncTimer();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    if (_resumed && mounted) setState(() {});
    _syncTimer();
  }

  void _syncTimer() {
    _timer?.cancel();
    _timer = null;
    if (!_resumed || !_tickerEnabled) return;
    final target = DateTime.tryParse(widget.targetDateStr.trim());
    if (target == null) return;
    final remaining = target.difference(clock.now()).inMicroseconds;
    if (remaining <= 0) return;
    // Schedule against the target, so late callbacks never accumulate drift.
    const second = Duration.microsecondsPerSecond;
    final step = widget.showSeconds || widget.units == 'hms' ||
        widget.units == 'dhms' || remaining <= Duration.microsecondsPerDay
        ? second : 10 * second;
    final delay = (remaining - 1) % step + 1;
    _timer = Timer(Duration(milliseconds: (delay + 999) ~/ 1000), () {
      if (!mounted) return;
      setState(() {});
      _syncTimer();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  String _pad2(int v) => v.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final parsed = DateTime.tryParse(widget.targetDateStr.trim());
    final remaining = parsed?.difference(clock.now());
    final reached = remaining != null && remaining <= Duration.zero;
    final title = reached && widget.reachedTitle.isNotEmpty
        ? widget.reachedTitle : widget.title;
    final secondsLeft = remaining == null || reached ? 0 :
        (remaining.inMicroseconds + Duration.microsecondsPerSecond - 1) ~/
            Duration.microsecondsPerSecond;
    final days = parsed == null ? widget.fallbackDays.clamp(0,9999) : secondsLeft ~/ 86400;
    final hours = secondsLeft ~/ 3600 % 24;
    final minutes = secondsLeft ~/ 60 % 60;
    final seconds = secondsLeft % 60;

    final accent = widget.accentColor ?? t.primary;
    final cardBg = widget.backgroundColor ?? t.surfaceContainerLow;
    final cardBorder = widget.borderColor ?? t.outlineVariant;
    final cardRadius = widget.radius ?? 24.0;
    final titleSize = widget.titleSize ?? 30.0;
    final digitSize = widget.digitSize ?? 28.0;

    final List<({String value, String label, bool accent, bool colonAfter})>
    tiles;
    if (widget.units == 'dhm') {
      tiles = [
        (value: _pad2(days), label: '天', accent: true, colonAfter: false),
        (value: _pad2(hours), label: '时', accent: false, colonAfter: true),
        (value: _pad2(minutes), label: '分', accent: false, colonAfter: false),
      ];
    } else if (widget.units == 'hms' ||
        (parsed != null && days == 0 && widget.units != 'dhms')) {
      tiles = [
        (value: _pad2(hours), label: '时', accent: true, colonAfter: true),
        (value: _pad2(minutes), label: '分', accent: false, colonAfter: true),
        (value: _pad2(seconds), label: '秒', accent: true, colonAfter: false),
      ];
    } else if (widget.showSeconds || widget.units == 'dhms') {
      tiles = [
        (value: _pad2(days), label: '天', accent: true, colonAfter: false),
        (value: _pad2(hours), label: '时', accent: false, colonAfter: true),
        (value: _pad2(minutes), label: '分', accent: false, colonAfter: true),
        (value: _pad2(seconds), label: '秒', accent: true, colonAfter: false),
      ];
    } else {
      tiles = [
        (value: _pad2(days), label: '天', accent: true, colonAfter: false),
        (value: _pad2(hours), label: '时', accent: false, colonAfter: true),
        (value: _pad2(minutes), label: '分', accent: false, colonAfter: false),
      ];
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.hasBoundedWidth ? constraints.maxWidth : 540.0;
        final isStacked = widget.layout == 'stacked';
        final narrow = maxW < (isStacked ? 360.0 : 500.0);
        final veryCompact = isStacked && maxW < 300.0;
        final resolvedTitleSize = veryCompact
            ? (titleSize * 0.72).clamp(16.0, 22.0)
            : (narrow ? (titleSize * 0.84).clamp(18.0, 26.0) : titleSize);
        final resolvedTileW = veryCompact
            ? (tiles.length >= 4 ? 42.0 : 48.0)
            : (tiles.length >= 4
                  ? (narrow ? 48.0 : 58.0)
                  : (narrow ? 52.0 : 64.0));
        final resolvedTileH = veryCompact
            ? (tiles.length >= 4 ? 44.0 : 50.0)
            : (tiles.length >= 4
                  ? (narrow ? 50.0 : 60.0)
                  : (narrow ? 54.0 : 66.0));
        final resolvedDigitSize = veryCompact
            ? (digitSize * 0.74).clamp(17.0, 23.0)
            : (narrow
                  ? (digitSize * 0.84).clamp(19.0, 26.0)
                  : (tiles.length >= 4 ? digitSize : digitSize + 2));
        final hPad = narrow ? 16.0 : 26.0;

        final tilesRow = Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            for (var i = 0; i < tiles.length; i++) ...<Widget>[
              Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _SplitFlapTile(
                    value: tiles[i].value,
                    width: resolvedTileW,
                    height: resolvedTileH,
                    fontSize: resolvedDigitSize,
                    textColor: tiles[i].accent ? accent : t.onSurface,
                    isDark: t.isDark,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    tiles[i].label,
                    style: TextStyle(
                      fontSize: veryCompact ? 10.5 : 12.0,
                      fontWeight: FontWeight.w700,
                      color: t.onSurfaceVariant,
                      height: 1.0,
                    ),
                  ),
                ],
              ),
              if (i < tiles.length - 1)
                tiles[i].colonAfter
                    ? Padding(
                        padding: EdgeInsets.only(
                          left: narrow ? 4 : 6,
                          right: narrow ? 4 : 6,
                          bottom: 18,
                        ),
                        child: Text(
                          ':',
                          style: TextStyle(
                            fontSize: narrow ? 15 : 18,
                            fontWeight: FontWeight.w800,
                            color: t.outlineVariant,
                            height: 1.0,
                          ),
                        ),
                      )
                    : SizedBox(width: narrow ? 7 : 10),
            ],
          ],
        );

        final Widget innerContent = isStacked
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  if (title.isNotEmpty)
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: resolvedTitleSize,
                        fontWeight: FontWeight.w800,
                        color: t.onSurface,
                        letterSpacing: -0.3,
                        height: 1.15,
                      ),
                    ),
                  if (widget.subtitle.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      widget.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: t.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (title.isNotEmpty || widget.subtitle.isNotEmpty)
                    SizedBox(height: veryCompact ? 8 : (narrow ? 10 : 14)),
                  FittedBox(fit: BoxFit.scaleDown, child: tilesRow),
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  if (title.isNotEmpty || widget.subtitle.isNotEmpty)
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          if (title.isNotEmpty)
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: resolvedTitleSize,
                                fontWeight: FontWeight.w800,
                                color: t.onSurface,
                                letterSpacing: -0.4,
                                height: 1.15,
                              ),
                            ),
                          if (widget.subtitle.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 3),
                            Text(
                              widget.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: t.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  if (title.isNotEmpty || widget.subtitle.isNotEmpty)
                    SizedBox(width: narrow ? 10 : 16),
                  Flexible(
                    flex: 0,
                    child: FittedBox(fit: BoxFit.scaleDown, child: tilesRow),
                  ),
                ],
              );

        if (!widget.framed) {
          return innerContent;
        }

        return Container(
          constraints: BoxConstraints(minHeight: widget.minHeight ?? 108.0),
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 14),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(cardRadius),
            border: Border.all(color: cardBorder, width: 1.2),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: t.isDark
                    ? const Color(0x2A000000)
                    : const Color(0x0E22140A),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: innerContent,
        );
      },
    );
  }
}

class _SplitFlapTile extends StatefulWidget {
  const _SplitFlapTile({
    required this.value,
    required this.width,
    required this.height,
    required this.fontSize,
    required this.textColor,
    required this.isDark,
  });

  final String value;
  final double width;
  final double height;
  final double fontSize;
  final Color textColor;
  final bool isDark;

  @override
  State<_SplitFlapTile> createState() => _SplitFlapTileState();
}

class _SplitFlapTileState extends State<_SplitFlapTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late String _current;
  late String _previous;

  @override
  void initState() {
    super.initState();
    _current = widget.value;
    _previous = widget.value;
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(_SplitFlapTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _current) {
      _previous = _current;
      _current = widget.value;
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      if (reduceMotion) {
        _ctrl.value = 1.0;
      } else {
        _ctrl.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _buildHalf({
    required String text,
    required bool isTop,
    double shadeAlpha = 0.0,
  }) {
    final topColors = widget.isDark
        ? const <Color>[Color(0xFF1F2B42), Color(0xFF182235)]
        : const <Color>[Color(0xFFFFFDFB), Color(0xFFF8F1EA)];
    final botColors = widget.isDark
        ? const <Color>[Color(0xFF131B2B), Color(0xFF1A2438)]
        : const <Color>[Color(0xFFF3EAE0), Color(0xFFFAF4EE)];
    final rimColor = widget.isDark
        ? const Color(0xFF2D3C58)
        : const Color(0xFFE9DDD2);
    final radius = isTop
        ? const BorderRadius.vertical(top: Radius.circular(12))
        : const BorderRadius.vertical(bottom: Radius.circular(12));
    final halfH = widget.height / 2;

    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        width: widget.width,
        height: halfH,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: isTop ? topColors : botColors,
                ),
                border: Border.all(color: rimColor, width: 0.9),
                borderRadius: radius,
              ),
            ),
            ClipRect(
              child: OverflowBox(
                alignment: isTop ? Alignment.topCenter : Alignment.bottomCenter,
                minHeight: widget.height,
                maxHeight: widget.height,
                minWidth: widget.width,
                maxWidth: widget.width,
                child: Center(
                  child: Text(
                    text,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: widget.fontSize,
                      fontWeight: FontWeight.w900,
                      color: widget.textColor,
                      height: 1.0,
                      letterSpacing: -0.6,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (shadeAlpha > 0.005)
              ColoredBox(
                color: (widget.isDark
                        ? const Color(0xFF000000)
                        : const Color(0xFF2A1B12))
                    .withValues(alpha: shadeAlpha),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final halfH = widget.height / 2;
    final lipColor = widget.isDark
        ? const Color(0xFF0C1220)
        : const Color(0xFFE5D7CA);
    final slitColor = widget.isDark
        ? const Color(0x70060A14)
        : const Color(0x609A6527);
    final catchLight = widget.isDark
        ? const Color(0x18FFFFFF)
        : const Color(0xC0FFFFFF);
    final hingeColor = widget.isDark
        ? const Color(0xFFB49465)
        : const Color(0xFFCE9F60);

    return RepaintBoundary(
      child: SizedBox(
        width: widget.width,
        height: widget.height + 2.5,
        child: Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            // Subtle tactile paper-stack shadow lip
            Positioned(
              left: 0,
              right: 0,
              top: 2.5,
              height: widget.height,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: lipColor,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: widget.isDark
                          ? const Color(0x36000000)
                          : const Color(0x1422140C),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _ctrl,
              builder: (_, _) {
                final v = _ctrl.value;
                final flipping = v < 0.999 && _previous != _current;
                final firstHalf = flipping && v < 0.5;
                final secondHalf = flipping && v >= 0.5;

                return SizedBox(
                  width: widget.width,
                  height: widget.height,
                  child: Stack(
                    children: <Widget>[
                      // Static top half (reveals incoming value)
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: halfH,
                        child: _buildHalf(text: _current, isTop: true),
                      ),
                      // Static bottom half (holds outgoing value during flip)
                      Positioned(
                        top: halfH,
                        left: 0,
                        right: 0,
                        height: halfH,
                        child: _buildHalf(
                          text: flipping ? _previous : _current,
                          isTop: false,
                        ),
                      ),
                      // Phase 1: folding upper flap (previous value)
                      if (firstHalf)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: halfH,
                          child: Transform(
                            alignment: Alignment.bottomCenter,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, 0.0038)
                              ..rotateX(
                                Curves.easeIn.transform(v * 2.0) *
                                    (math.pi / 2),
                              ),
                            child: _buildHalf(
                              text: _previous,
                              isTop: true,
                              shadeAlpha:
                                  0.18 * Curves.easeIn.transform(v * 2.0),
                            ),
                          ),
                        ),
                      // Phase 2: snapping lower flap (current value)
                      if (secondHalf)
                        Positioned(
                          top: halfH,
                          left: 0,
                          right: 0,
                          height: halfH,
                          child: Transform(
                            alignment: Alignment.topCenter,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, 0.0038)
                              ..rotateX(
                                -(1.0 -
                                        Curves.easeOutCubic.transform(
                                          (v - 0.5) * 2.0,
                                        )) *
                                    (math.pi / 2),
                              ),
                            child: _buildHalf(
                              text: _current,
                              isTop: false,
                              shadeAlpha:
                                  0.15 *
                                  (1.0 -
                                      Curves.easeOutCubic.transform(
                                        (v - 0.5) * 2.0,
                                      )),
                            ),
                          ),
                        ),
                      // Crisp hairline center mechanical slit + lower catch-light
                      Positioned(
                        left: 2,
                        right: 2,
                        top: halfH - 0.6,
                        height: 1.1,
                        child: ColoredBox(color: slitColor),
                      ),
                      Positioned(
                        left: 2,
                        right: 2,
                        top: halfH + 0.5,
                        height: 0.8,
                        child: ColoredBox(color: catchLight),
                      ),
                      // Minimal side hinge ticks
                      Positioned(
                        left: 0,
                        top: halfH - 4,
                        width: 2.2,
                        height: 8,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: hingeColor,
                            borderRadius: BorderRadius.circular(1.5),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        top: halfH - 4,
                        width: 2.2,
                        height: 8,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: hingeColor,
                            borderRadius: BorderRadius.circular(1.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _CarouselSlide {
  const _CarouselSlide({required this.text, this.imageSrc});

  final String text;
  final String? imageSrc;
}

class _RotatingTextCarousel extends StatefulWidget {
  const _RotatingTextCarousel({
    required this.prefix,
    required this.caption,
    required this.slides,
    required this.intervalMs,
    required this.transitionMs,
    required this.fontSize,
    required this.prefixFontSize,
    required this.captionSize,
    required this.weight,
    required this.prefixWeight,
    required this.color,
    required this.prefixColor,
    required this.captionColor,
    required this.lineHeight,
    required this.showIndicators,
    required this.centered,
    required this.imageSize,
    required this.minImageSize,
    required this.sectionGap,
    required this.initialIndex,
    this.pluginSourceDir,
    this.middleChild,
  });

  final String prefix;
  final String caption;
  final List<_CarouselSlide> slides;
  final int intervalMs;
  final int transitionMs;
  final double fontSize;
  final double prefixFontSize;
  final double captionSize;
  final FontWeight weight;
  final FontWeight prefixWeight;
  final Color color;
  final Color prefixColor;
  final Color captionColor;
  final double lineHeight;
  final bool showIndicators;
  final bool centered;
  final double imageSize;
  final double minImageSize;
  final double sectionGap;
  final int initialIndex;
  final String? pluginSourceDir;
  final Widget? middleChild;

  @override
  State<_RotatingTextCarousel> createState() => _RotatingTextCarouselState();
}

class _RotatingTextCarouselState extends State<_RotatingTextCarousel>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  // Strictly disjoint 2-phase timeline guarantees 0.0% visual overlap on EVERY
  // animation frame:
  //   [0.00 .. 0.44] Outgoing ONLY slides up & fades out cleanly past ClipRect.
  //   (0.44 .. 0.50) Clean micro-breath (viewport completely clear).
  //   [0.50 .. 1.00] Incoming ONLY slides up from below ClipRect & fades in.
  static const double _exitEnd = 0.44;
  static const double _enterStart = 0.50;

  late final AnimationController _ctrl;
  Timer? _timer;
  int _index = 0;
  int _prevIndex = 0;
  bool _resumed = true;
  bool _tickerEnabled = true;
  late List<ImageProvider?> _resolvedImages;
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _index = widget.slides.isEmpty
        ? 0
        : (widget.initialIndex % widget.slides.length + widget.slides.length) %
              widget.slides.length;
    _prevIndex = _index;
    _ctrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.transitionMs),
      value: 1.0,
    );
    _resolvedImages = _decodeImages();
  }

  List<ImageProvider?> _decodeImages() {
    return <ImageProvider?>[
      for (final s in widget.slides)
        PluginStyleUtils.resolveImage(s.imageSrc, widget.pluginSourceDir),
    ];
  }

  bool _sameSlideImages(List<_CarouselSlide> a, List<_CarouselSlide> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].imageSrc != b[i].imageSrc) return false;
    }
    return true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _syncTimer();
    if (!_precached) {
      _precached = true;
      for (final img in _resolvedImages) {
        if (img != null) {
          unawaited(precacheImage(img, context));
        }
      }
    }
  }

  @override
  void didUpdateWidget(_RotatingTextCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transitionMs != widget.transitionMs) {
      _ctrl.duration = Duration(milliseconds: widget.transitionMs);
    }
    if (widget.slides.isNotEmpty && _index >= widget.slides.length) {
      _index = 0;
      _prevIndex = 0;
      _ctrl.value = 1.0;
    }
    if (oldWidget.initialIndex != widget.initialIndex &&
        widget.slides.isNotEmpty) {
      final target =
          (widget.initialIndex % widget.slides.length + widget.slides.length) %
          widget.slides.length;
      if (target != _index) {
        _index = target;
        _prevIndex = target;
        _ctrl.value = 1.0;
      }
    }
    if (oldWidget.pluginSourceDir != widget.pluginSourceDir ||
        !_sameSlideImages(oldWidget.slides, widget.slides)) {
      _resolvedImages = _decodeImages();
      for (final img in _resolvedImages) {
        if (img != null && mounted) {
          unawaited(precacheImage(img, context));
        }
      }
    }
    if (oldWidget.intervalMs != widget.intervalMs ||
        oldWidget.slides.length != widget.slides.length) {
      _syncTimer();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _syncTimer();
  }

  void _syncTimer() {
    _timer?.cancel();
    _timer = null;
    if (!_resumed || !_tickerEnabled || widget.slides.length <= 1) return;
    _timer = Timer.periodic(Duration(milliseconds: widget.intervalMs), (_) {
      if (!mounted || widget.slides.length <= 1) return;
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      _prevIndex = _index;
      _index = (_index + 1) % widget.slides.length;
      if (reduceMotion) {
        _ctrl.value = 1.0;
        setState(() {});
      } else {
        setState(() {});
        _ctrl.forward(from: 0.0);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  double _measureTextWidth(String text, TextStyle style, TextScaler scaler) {
    if (text.isEmpty) return 0;
    final tp = TextPainter(
      text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final width = tp.width;
    tp.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.slides.isEmpty) return const SizedBox.shrink();
    final t = ZuoyetieTokens.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final scaler = MediaQuery.textScalerOf(context);
    final hasAnyImage = _resolvedImages.any((img) => img != null);
    final hasComposite =
        hasAnyImage || widget.middleChild != null || widget.caption.isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.hasBoundedWidth ? constraints.maxWidth : 520.0;
        final maxH = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : double.infinity;

        // Smooth compactness scale for centered showcase cards under tight space
        final double widthScale = hasComposite
            ? (maxW / 440.0).clamp(0.68, 1.0)
            : 1.0;
        final inlineArt = hasAnyImage && widget.middleChild != null && maxH < 415 && maxW >= 290;
        final double heightScale = (hasComposite && maxH.isFinite)
            ? (maxH / (inlineArt ? 250.0 : 460.0)).clamp(0.69, 1.0)
            : 1.0;
        final double scale = math.min(widthScale, heightScale);

        double effFontSize = (widget.fontSize * scale).clamp(13.5, 72.0);
        double effPrefixSize = (widget.prefixFontSize * scale).clamp(
          13.5,
          72.0,
        );
        final double effCaptionSize = (widget.captionSize * scale).clamp(
          11.0,
          28.0,
        );

        // Ensure even the longest wish line fits cleanly on one line without
        // clipping or shifting the fixed prefix horizontally.
        TextStyle makePrefixStyle(double sz) => TextStyle(
          fontSize: sz,
          fontWeight: widget.prefixWeight,
          color: widget.prefixColor,
          height: widget.lineHeight,
        );
        TextStyle makeItemStyle(double sz) => TextStyle(
          fontSize: sz,
          fontWeight: widget.weight,
          color: widget.color,
          height: widget.lineHeight,
        );

        var prefixStyle = makePrefixStyle(effPrefixSize);
        var itemStyle = makeItemStyle(effFontSize);
        const double prefixGap = 4.0;
        var prefixW = _measureTextWidth(widget.prefix, prefixStyle, scaler);
        List<double> measureSuffixes(TextStyle st) => <double>[
          for (final s in widget.slides) _measureTextWidth(s.text, st, scaler),
        ];
        var suffixWidths = measureSuffixes(itemStyle);
        var maxSuffixW = suffixWidths.isEmpty
            ? 0.0
            : suffixWidths.reduce(math.max);
        final reserveForIndicators =
            widget.showIndicators && widget.slides.length > 1
            ? (widget.slides.length * 11.0 + 30.0)
            : 0.0;
        final availLineW = math.max(120.0, maxW - reserveForIndicators);
        final extraGap = widget.prefix.isNotEmpty ? prefixGap : 0.0;
        final neededLineW = prefixW + extraGap + maxSuffixW + 4.0;
        if (neededLineW > availLineW && neededLineW > 0) {
          final shrink = (availLineW / neededLineW).clamp(0.58, 1.0);
          effFontSize = (effFontSize * shrink).clamp(12.0, 72.0);
          effPrefixSize = (effPrefixSize * shrink).clamp(12.0, 72.0);
          prefixStyle = makePrefixStyle(effPrefixSize);
          itemStyle = makeItemStyle(effFontSize);
          prefixW = _measureTextWidth(widget.prefix, prefixStyle, scaler);
          suffixWidths = measureSuffixes(itemStyle);
          maxSuffixW = suffixWidths.isEmpty
              ? 0.0
              : suffixWidths.reduce(math.max);
        }

        // Optical centering with a 100% locked prefix X-coordinate:
        // Compute left inset from the average/typical suffix width, capped so
        // even the widest suffix still fits cleanly without ever clipping right.
        final sortedWidths = List<double>.from(suffixWidths)..sort();
        final medianSuffixW = sortedWidths.isEmpty
            ? 0.0
            : sortedWidths[sortedWidths.length ~/ 2];
        final typicalLineW = prefixW + extraGap + medianSuffixW;
        final maxLineW = prefixW + extraGap + maxSuffixW + 4.0;
        final double centeredLeftInset = widget.centered
            ? math.max(
                0.0,
                math.min(
                  (availLineW - typicalLineW) / 2.0,
                  availLineW - maxLineW,
                ),
              )
            : 0.0;

        final scaledLinePx = scaler.scale(
          math.max(effFontSize, effPrefixSize) * widget.lineHeight,
        );
        final viewportH = scaledLinePx.ceilToDouble() + 4.0;
        final resolvedImgSize = (widget.imageSize * scale).clamp(
          widget.minImageSize,
          widget.imageSize,
        );
        final resolvedGap = (widget.sectionGap * scale).clamp(6.0, 42.0);

        return RepaintBoundary(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) {
              final rawT = reduceMotion ? 1.0 : _ctrl.value;
              final int? activeIdx;
              final double textDy;
              final double textOpacity;
              final double imgScale;
              final double imgOpacity;

              if (rawT >= 0.999 || _prevIndex == _index) {
                activeIdx = _index % widget.slides.length;
                textDy = 0.0;
                textOpacity = 1.0;
                imgScale = 1.0;
                imgOpacity = 1.0;
              } else if (rawT < _exitEnd) {
                final p = Curves.easeInCubic.transform(
                  (rawT / _exitEnd).clamp(0.0, 1.0),
                );
                activeIdx = _prevIndex % widget.slides.length;
                textDy = -p * viewportH * 1.15;
                textOpacity = (1.0 - p).clamp(0.0, 1.0);
                imgScale = 1.0 - 0.06 * p;
                imgOpacity = (1.0 - p).clamp(0.0, 1.0);
              } else if (rawT < _enterStart) {
                // Strictly empty clear frame between outgoing and incoming.
                activeIdx = null;
                textDy = 0.0;
                textOpacity = 0.0;
                imgScale = 0.94;
                imgOpacity = 0.0;
              } else {
                final p = Curves.easeOutCubic.transform(
                  ((rawT - _enterStart) / (1.0 - _enterStart)).clamp(0.0, 1.0),
                );
                activeIdx = _index % widget.slides.length;
                textDy = (1.0 - p) * viewportH * 1.15;
                textOpacity = p.clamp(0.0, 1.0);
                imgScale = 0.94 + 0.06 * p;
                imgOpacity = p.clamp(0.0, 1.0);
              }

              final activeSlide = activeIdx != null
                  ? widget.slides[activeIdx]
                  : null;
              final activeImage = activeIdx != null
                  ? _resolvedImages[activeIdx]
                  : null;

              final suffixViewport = SizedBox(
                height: viewportH,
                child: ClipRect(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: activeSlide == null
                        ? const SizedBox.shrink()
                        : Transform.translate(
                            offset: Offset(0, textDy),
                            child: Opacity(
                              opacity: textOpacity,
                              child: Text(
                                activeSlide.text,
                                key: ValueKey<String>(
                                  'carousel-slide-$activeIdx',
                                ),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: itemStyle,
                              ),
                            ),
                          ),
                  ),
                ),
              );

              // Rock-steady fixed prefix: locked left inset keeps `愿今年` at an
              // invariant X-coordinate across all slides while optically centering
              // typical wishes inside the card with zero right-edge clipping.
              final wishLineRow = Row(
                mainAxisSize: MainAxisSize.max,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  if (centeredLeftInset > 0.5)
                    SizedBox(width: centeredLeftInset),
                  if (widget.prefix.isNotEmpty) ...<Widget>[
                    SizedBox(
                      height: viewportH,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          widget.prefix,
                          key: const ValueKey<String>('carousel-fixed-prefix'),
                          maxLines: 1,
                          softWrap: false,
                          style: prefixStyle,
                        ),
                      ),
                    ),
                    const SizedBox(width: prefixGap),
                  ],
                  Expanded(child: suffixViewport),
                  if (widget.showIndicators &&
                      widget.slides.length > 1) ...<Widget>[
                    const SizedBox(width: 14),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        for (var i = 0; i < widget.slides.length; i++) ...<Widget>[
                          AnimatedContainer(
                            duration: reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 260),
                            curve: Curves.easeOutCubic,
                            width: i == (_index % widget.slides.length) ? 20 : 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: i == (_index % widget.slides.length)
                                  ? t.primary
                                  : t.outlineVariant,
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                          if (i < widget.slides.length - 1)
                            const SizedBox(width: 5),
                        ],
                      ],
                    ),
                  ],
                ],
              );

              final Widget wishLine = wishLineRow;

              if (!hasComposite) {
                return wishLine;
              }

              Widget? illustrationWidget;
              if (hasAnyImage) {
                final Widget imgVisual = activeImage == null
                    ? const SizedBox.shrink()
                    : Image(
                        key: ValueKey<String>('carousel-img-$activeIdx'),
                        image: activeImage,
                        width: resolvedImgSize,
                        height: resolvedImgSize,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                        gaplessPlayback: true,
                      );
                // Midnight uses a porcelain medallion with a thin gold rim.
                // Keep the same footprint through the empty transition frame.
                final framedVisual = t.isDark
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8EE),
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFFD7AF75),width: 2),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: ClipOval(child: imgVisual),
                        ),
                      )
                    : ClipOval(child: imgVisual);
                illustrationWidget = SizedBox(
                  width: resolvedImgSize,
                  height: resolvedImgSize,
                  child: Center(
                    child: Opacity(
                      opacity: imgOpacity,
                      child: Transform.scale(
                        scale: imgScale,
                        child: framedVisual,
                      ),
                    ),
                  ),
                );
              }

              final bodyCol = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: widget.centered
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (inlineArt && illustrationWidget != null) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox.square(dimension: math.min(maxW * .34,resolvedImgSize),
                          child: FittedBox(child: illustrationWidget)),
                        SizedBox(width: resolvedGap),
                        Flexible(child: widget.middleChild!),
                      ],
                    ),
                  ] else if (illustrationWidget != null) ...<Widget>[
                    illustrationWidget,
                    SizedBox(height: resolvedGap),
                  ],
                  if (widget.middleChild != null) ...<Widget>[
                    if (!inlineArt) widget.middleChild!,
                    SizedBox(height: (resolvedGap * 0.85).clamp(8.0, 20.0)),
                    if (widget.caption.isNotEmpty) ...<Widget>[
                      Center(
                        child: Container(
                          width: 48,
                          height: 1.2,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: <Color>[
                                Colors.transparent,
                                t.outlineVariant.withValues(alpha: 0.65),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: (resolvedGap * 0.72).clamp(6.0, 16.0)),
                    ],
                  ],
                  if (widget.caption.isNotEmpty) ...<Widget>[
                    Text(
                      widget.caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: widget.centered
                          ? TextAlign.center
                          : TextAlign.left,
                      style: TextStyle(
                        fontSize: effCaptionSize,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: widget.captionColor,
                        height: 1.2,
                      ),
                    ),
                    SizedBox(height: (8.0 * scale).clamp(4.0, 10.0)),
                  ],
                  wishLine,
                ],
              );

              if (maxH.isFinite) {
                return FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.center,
                  child: SizedBox(width: maxW, child: bodyCol),
                );
              }
              return bodyCol;
            },
          ),
        );
      },
    );
  }
}
