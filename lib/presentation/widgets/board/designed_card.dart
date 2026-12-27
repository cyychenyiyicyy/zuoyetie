import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/constants/bubble_themes.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/utils/detail_parser.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/homework_item.dart';
import '../../../domain/entities/card_style.dart';

import 'sticker_avoidance.dart';
import 'sticker_canvas.dart';
import 'theme_backdrop.dart';
import '../../../core/theme/theme_canvas.dart';
import 'card_row_layout.dart';

class DesignedCard extends StatelessWidget {
  const DesignedCard({
    super.key,
    required this.style,
    required this.subject,
    required this.items,
    required this.font,
    this.theme,
    this.selected,
    this.selectedParts = const <CardPart>{},
    this.onSelect,
    this.onMove,
    this.onPlace,
    this.onTransform,
    this.onTap,
    this.hot = false,
    this.stickerIndex,
    this.onStickerSelect,
    this.onStickerChange,
    this.showStickers = true,
    this.smartAvoidance = true,
    this.highlightUrgentDue = true,
  });
  final CardStyle style;
  final SubjectConfig subject;
  final List<HomeworkItem> items;
  final BubbleThemeSpec? theme;
  final double font;
  final CardPart? selected;
  final Set<CardPart> selectedParts;
  final ValueChanged<CardPart>? onSelect;
  final void Function(CardPart part, double dx, double dy)? onMove;
  final void Function(CardPart part, double x, double y, double width)? onPlace;
  final void Function(CardPart part, String property, double value)?
  onTransform;
  final VoidCallback? onTap;
  final bool hot;
  final int? stickerIndex;
  final ValueChanged<int>? onStickerSelect;
  final void Function(int, CardSticker)? onStickerChange;
  final bool showStickers;
  final bool smartAvoidance;
  final bool highlightUrgentDue;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);

    final accent = (style.accent == null
        ? t.accent(subject)
        : Color(style.accent!));
    final base = (style.fill == null
        ? (t.isDark ? const Color(0xff1d2927) : Colors.white)
        : Color(style.fill!));
    final ink =
        t.pack.subjectColor(subject.id, 'ink') ??
        ((base.computeLuminance() < .38
            ? Colors.white
            : const Color(0xff172620)));
    final radius = BorderRadius.circular(style.radius);
    final interactiveParts =
        onSelect != null || onPlace != null || onMove != null;
    final interactiveStickers =
        onStickerSelect != null || onStickerChange != null;

    final scene = t.pack.canvas;
    Widget art(List<ArtLayer> layers) => Positioned.fill(
      child: ArtSurface(
        layers: layers,
        view: ThemeCanvas.cardSize,
        bindings: {'subject': subject.name, 'count': items.length.toString()},
      ),
    );
    final bodyStack = Stack(
      children: [
        if (style.image != null || theme != null)
          Positioned.fill(
            child: style.image != null
                ? Image.memory(
                    style.image!,
                    fit: BoxFit.cover,
                    cacheWidth: 640,
                    opacity: style.texture < 0.999
                        ? AlwaysStoppedAnimation<double>(style.texture)
                        : null,
                    filterQuality: FilterQuality.low,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  )
                : theme!.texture(style.texture),
          ),
        if (scene != null && scene.paper.isNotEmpty) art(scene.paper),
        if (style.stripe)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 3,
            child: ColoredBox(color: accent.withValues(alpha: .62)),
          ),
        Padding(
          padding: EdgeInsets.all(style.padding * font),
          child: LayoutBuilder(
            builder: (context, bounds) {
              final padPx = style.padding * font;
              final activeStickers = showStickers
                  ? style.stickers.where((v) => v.visible).toList()
                  : const <CardSticker>[];
              final avoidStickers =
                  smartAvoidance &&
                  style.reserveSpace &&
                  activeStickers.isNotEmpty;
              final width = bounds.maxWidth;
              final outer = width + 2 * padPx;
              final bounded =
                  bounds.hasBoundedHeight && bounds.maxHeight.isFinite;
              final order = CardPart.values.toList()
                ..sort((a, b) {
                  final cmp = style.elements[a]!.layer.compareTo(
                    style.elements[b]!.layer,
                  );
                  return cmp == 0 ? a.index.compareTo(b.index) : cmp;
                });
              final baseTextStyle = DefaultTextStyle.of(context).style;
              final scaler = MediaQuery.textScalerOf(context);

              Map<CardPart, String> textsForRow(int row) {
                final item = row < 0 ? null : items[row];
                return <CardPart, String>{
                  CardPart.icon: 'icon',
                  CardPart.title: subject.name,
                  CardPart.count: '${items.length} 项',
                  CardPart.caption: style.caption,
                  CardPart.sticker: (showStickers && theme != null)
                      ? 'sticker'
                      : '',
                  if (item != null) ...{
                    CardPart.number: '${row + 1}',
                    CardPart.book: item.book,
                    CardPart.detail: item.detail,
                    CardPart.note: item.note,
                    CardPart.due: item.due,
                    CardPart.lesson: item.lessonTitle,
                    CardPart.source: item.isFromAiLab ? 'AI 识别' : '',
                  },
                };
              }

              Map<CardPart, TextStyle> stylesForRow(
                int row,
                Map<CardPart, String> texts,
              ) {
                final map = <CardPart, TextStyle>{};
                for (final p in order) {
                  final spec = style.elements[p]!;
                  final text = texts[p] ?? '';
                  if (p.row != (row >= 0) || !spec.visible || text.isEmpty) {
                    continue;
                  }
                  final color = spec.color != null
                      ? Color(spec.color!)
                      : (p == CardPart.title ||
                            p == CardPart.icon ||
                            p == CardPart.number)
                      ? accent
                      : p == CardPart.due
                      ? (highlightUrgentDue
                            ? t.dueColor(DetailParser.classifyDue(text))
                            : ink.withValues(alpha: .74))
                      : (p == CardPart.note ||
                            p == CardPart.source ||
                            p == CardPart.count)
                      ? ink.withValues(alpha: .66)
                      : ink;
                  final size = font * spec.size;
                  map[p] = baseTextStyle.copyWith(
                    fontSize: size,
                    color: color,
                    fontWeight: spec.bold ? FontWeight.w700 : FontWeight.w500,
                    height: 1.32,
                  );
                }
                return map;
              }

              double computeNaturalFloor() {
                if (!avoidStickers) return 2 * font;
                final maxSide = activeStickers.fold<double>(
                  0.0,
                  (acc, s) => math.max(acc, outer * s.scale),
                );
                return math.max(
                  2 * font,
                  maxSide + padPx * 0.4 - 2 * padPx,
                );
              }

              ({
                double naturalHeight,
                List<
                  ({
                    int row,
                    double top,
                    double end,
                    double nextTop,
                    Map<CardPart, String> texts,
                    Map<CardPart, TextStyle> styles,
                    CardRowLayout layout,
                  })
                >
                rows,
              })
              solvePass(
                StickerAvoidancePlanner? planner, [
                List<Rect>? precomputedRects,
              ]) {
                final cachedRects =
                    precomputedRects ?? planner?.computeInnerStickerRects();
                final rows =
                    <
                      ({
                        int row,
                        double top,
                        double end,
                        double nextTop,
                        Map<CardPart, String> texts,
                        Map<CardPart, TextStyle> styles,
                        CardRowLayout layout,
                      })
                    >[];
                var top = 0.0;
                var height = 0.0;
                for (var row = -1; row < items.length; row++) {
                  final texts = textsForRow(row);
                  final styles = stylesForRow(row, texts);
                  final rowTop = top;
                  final layout = CardRowLayout(
                    width: width,
                    font: font,
                    scaler: scaler,
                    style: style,
                    texts: texts,
                    styles: styles,
                    bandSpanFor: planner == null
                        ? null
                        : (relTop, relBottom) => planner.safeSpanForBand(
                            rowTop + relTop,
                            rowTop + relBottom,
                            cachedRects: cachedRects,
                          ),
                  );
                  if (row < 0) {
                    layout.header();
                  } else {
                    layout.entry();
                  }
                  var end = top;
                  for (final p in styles.keys) {
                    final rect = layout.box(p);
                    final bottom = top + rect.bottom;
                    height = math.max(height, bottom);
                    if (p != CardPart.sticker) end = math.max(end, bottom);
                  }
                  final nextTop = row < 0
                      ? math.max(
                          end + (style.caption.isEmpty ? 0 : font * .4),
                          style.heading * font,
                        )
                      : end + style.gap * font;
                  rows.add((
                    row: row,
                    top: rowTop,
                    end: end,
                    nextTop: nextTop,
                    texts: texts,
                    styles: styles,
                    layout: layout,
                  ));
                  top = nextTop;
                }
                final floor = computeNaturalFloor();
                return (
                  naturalHeight: math.max(height, floor),
                  rows: rows,
                );
              }

              // Pass 1: initial layout (or exact layout when no sticker avoidance).
              var solved = solvePass(null);
              StickerAvoidancePlanner? finalPlanner;
              List<Rect>? finalStickerRects;
              double? convergedUnboundedHeight;
              if (avoidStickers) {
                if (bounded) {
                  // Bounded card's StickerCanvas always fills bounds.maxHeight + 2*padPx
                  // (even when inner content overflows into SingleChildScrollView).
                  final planner = StickerAvoidancePlanner(
                    innerWidth: width,
                    innerHeight: bounds.maxHeight,
                    padding: padPx,
                    font: font,
                    stickers: activeStickers,
                  );
                  final rects = planner.computeInnerStickerRects();
                  finalPlanner = planner;
                  finalStickerRects = rects;
                  solved = solvePass(planner, rects);
                } else {
                  final converged =
                      StickerAvoidancePlanner.solveUnboundedLayout(
                        initialHeight: solved.naturalHeight,
                        innerWidth: width,
                        padding: padPx,
                        font: font,
                        stickers: activeStickers,
                        layout: (planner, rects) => solvePass(planner, rects),
                        heightOf: (res) => res.naturalHeight,
                      );
                  finalPlanner = converged.planner;
                  finalStickerRects = converged.stickerRects;
                  solved = converged.result;
                  convergedUnboundedHeight = converged.innerHeight;
                }
              }

              final layers = <Widget>[];
              final controls = <Widget>[];
              for (final entry in solved.rows) {
                final row = entry.row;
                final top = entry.top;
                final end = entry.end;
                final nextTop = entry.nextTop;
                final texts = entry.texts;
                final styles = entry.styles;
                final layout = entry.layout;
                final placed = <CardPart, Widget>{};

                for (final p in styles.keys) {
                  final spec = style.elements[p]!;
                  final text = texts[p]!;
                  final rect = layout.box(p);
                  final x = rect.left;
                  final y = top + rect.top;
                  final w = rect.width;
                  final h = rect.height;
                  final ts = styles[p]!;
                  final color = ts.color!;
                  final size = ts.fontSize!;
                  final align = TextAlign.values[spec.align];
                  final hasAlpha = spec.opacity < 0.999;
                  var needsOpacityLayer = false;
                  late final Widget child;
                  if (p == CardPart.sticker || p == CardPart.icon) {
                    if (p == CardPart.sticker) {
                      child = theme!.sticker(spec.opacity);
                    } else {
                      needsOpacityLayer = hasAlpha;
                      child = DecoratedBox(
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Icon(
                            subject.icon,
                            color: color,
                            size: size * .78,
                          ),
                        ),
                      );
                    }
                  } else {
                    final clock = layout.clock(p, w);
                    final effectiveColor = hasAlpha
                        ? color.withValues(alpha: color.a * spec.opacity)
                        : color;
                    final effectiveTs = hasAlpha
                        ? ts.copyWith(color: effectiveColor)
                        : ts;
                    final label = Text(
                      text,
                      style: effectiveTs,
                      textAlign: align,
                    );
                    if (clock > 0) {
                      child = Row(
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: size * 1.1,
                            color: effectiveColor,
                          ),
                          SizedBox(width: size * .3),
                          Expanded(child: label),
                        ],
                      );
                    } else if (p == CardPart.number) {
                      child = DecoratedBox(
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: .09 * spec.opacity),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: label,
                      );
                    } else {
                      child = label;
                    }
                  }

                  Widget visual = child;
                  if (spec.rotation.abs() > 0.01) {
                    visual = Transform.rotate(
                      angle: spec.rotation * math.pi / 180,
                      child: visual,
                    );
                  }
                  if (needsOpacityLayer) {
                    visual = Opacity(opacity: spec.opacity, child: visual);
                  }

                  final isMultiMember =
                      selectedParts.contains(p) && row <= 0 && !spec.locked;
                  final active =
                      (p == selected || isMultiMember) &&
                      row <= 0 &&
                      !spec.locked;
                  final showHandles =
                      p == selected &&
                      selectedParts.length <= 1 &&
                      row <= 0 &&
                      !spec.locked;
                  if (showHandles && onTransform != null) {
                    const handle = 21.0;
                    final left = (x + w - handle / 2)
                        .clamp(0.0, math.max(0.0, bounds.maxWidth - handle))
                        .toDouble();
                    final handleTop = math.max(0.0, y - handle / 2);
                    controls.add(
                      Positioned(
                        left: left,
                        top: handleTop,
                        child: RotationHandle(
                          key: const ValueKey('rotate-content'),
                          size: handle,
                          center: Offset(
                            x + w / 2 - left,
                            y + h / 2 - handleTop,
                          ),
                          degrees: spec.rotation,
                          onRotate: (value) =>
                              onTransform!(p, 'rotation', value),
                        ),
                      ),
                    );
                    controls.add(
                      Positioned(
                        left: left,
                        top: math.max(handleTop + handle, y + h - handle),
                        child: _ScaleContentHandle(
                          key: const ValueKey('scale-content'),
                          handleSize: handle,
                          color: t.primary,
                          baseSize: spec.size,
                          font: font,
                          onScale: (value) => onTransform!(p, 'size', value),
                        ),
                      ),
                    );
                  }

                  if (!interactiveParts) {
                    placed[p] = Positioned(
                      key: ValueKey('$row-${p.name}'),
                      left: x,
                      top: y,
                      width: w,
                      height: h,
                      child: visual,
                    );
                  } else {
                    placed[p] = Positioned(
                      key: ValueKey('$row-${p.name}'),
                      left: x,
                      top: y,
                      width: w,
                      height: h,
                      child: IgnorePointer(
                        ignoring: spec.locked,
                        child: _DraggableCardPart(
                          active: active,
                          accent: t.primary,
                          x: x,
                          rectTop: rect.top,
                          w: w,
                          width: width,
                          font: font,
                          specX: spec.x,
                          onSelect: onSelect == null
                              ? null
                              : () => onSelect!(p),
                          onPlace: onPlace == null
                              ? null
                              : (nx, ny, nw) => onPlace!(p, nx, ny, nw),
                          onMove: onMove == null
                              ? null
                              : (dx, dy) => onMove!(p, dx, dy),
                          child: visual,
                        ),
                      ),
                    );
                  }
                }
                for (final p in order) {
                  if (placed[p] != null) layers.add(placed[p]!);
                }
                if (style.divider && row >= 0 && row < items.length - 1) {
                  final divY = (end + nextTop) / 2;
                  final divSpan = finalPlanner == null
                      ? HorizontalSpan(left: 0, right: width)
                      : finalPlanner.safeSpanForBand(
                          divY - 1,
                          divY + 1,
                          cachedRects: finalStickerRects,
                        );
                  layers.add(
                    Positioned(
                      left: math.max(layout.inset, divSpan.left),
                      right: math.max(0.0, width - divSpan.right),
                      top: divY,
                      height: 1,
                      child: ColoredBox(color: ink.withValues(alpha: .09)),
                    ),
                  );
                }
              }

              final naturalHeight = solved.naturalHeight;
              final targetHeight = bounded
                  ? math.max(naturalHeight, bounds.maxHeight)
                  : math.max(
                      naturalHeight,
                      convergedUnboundedHeight ?? naturalHeight,
                    );
              final canvas = SizedBox(
                width: bounds.maxWidth,
                height: targetHeight,
                child: Stack(children: [...layers, ...controls]),
              );
              if (bounded && naturalHeight > bounds.maxHeight + 0.5) {
                return SingleChildScrollView(child: canvas);
              }
              return canvas;
            },
          ),
        ),
        if (scene != null && scene.overlay.isNotEmpty) art(scene.overlay),
      ],
    );

    final fullStack = (!showStickers || style.stickers.isEmpty)
        ? bodyStack
        : Stack(
            children: [
              interactiveStickers
                  ? RepaintBoundary(child: bodyStack)
                  : bodyStack,
              Positioned.fill(
                child: StickerCanvas(
                  layers: style.stickers,
                  selected: stickerIndex,
                  onSelect: onStickerSelect,
                  onChange: onStickerChange,
                ),
              ),
            ],
          );

    final inner = onTap != null
        ? Material(
            color: Colors.transparent,
            child: InkWell(onTap: onTap, child: fullStack),
          )
        : fullStack;

    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: const Alignment(.35, .27),
            colors: [
              Color.alphaBlend(
                (theme?.bgForTheme(t.pack.base) ?? accent).withValues(
                  alpha: style.fill != null
                      ? 0
                      : theme != null
                      ? .93
                      : .09,
                ),
                base,
              ),
              base,
            ],
          ),
          borderRadius: radius,
          boxShadow: [
            if (style.shadow > 0)
              BoxShadow(
                color: Colors.black.withValues(alpha: t.isDark ? .25 : .055),
                blurRadius: style.shadow,
                offset: Offset(0, style.shadow * .25),
              ),
          ],
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: (hot || style.border > 0
              ? Border.all(
                  color: accent.withValues(alpha: hot ? 1 : .16),
                  width: hot ? 2 : style.border,
                )
              : null),
        ),
        clipBehavior: Clip.antiAlias,
        child: inner,
      ),
    );
  }
}

/// Anchors part dragging to the pointer's starting global position so high-rate
/// pointer moves and slow frames never drop deltas or stall dragging.
class _DraggableCardPart extends StatefulWidget {
  const _DraggableCardPart({
    required this.active,
    required this.accent,
    required this.x,
    required this.rectTop,
    required this.w,
    required this.width,
    required this.font,
    required this.specX,
    required this.onSelect,
    required this.onPlace,
    required this.onMove,
    required this.child,
  });

  final bool active;
  final Color accent;
  final double x;
  final double rectTop;
  final double w;
  final double width;
  final double font;
  final double specX;
  final VoidCallback? onSelect;
  final void Function(double x, double y, double width)? onPlace;
  final void Function(double dx, double dy)? onMove;
  final Widget child;

  @override
  State<_DraggableCardPart> createState() => _DraggableCardPartState();
}

class _DraggableCardPartState extends State<_DraggableCardPart> {
  Offset? _startGlobal;
  Offset? _lastGlobal;
  double _startX = 0;
  double _startTop = 0;
  double _startW = 0;
  double _startWidth = 0;
  double _startSpecX = 0;

  void _begin(Offset globalPosition) {
    _startGlobal = globalPosition;
    _lastGlobal = globalPosition;
    _startX = widget.x;
    _startTop = widget.rectTop;
    _startW = widget.w;
    _startWidth = widget.width;
    _startSpecX = widget.specX;
  }

  void _clear() {
    _startGlobal = null;
    _lastGlobal = null;
  }

  @override
  Widget build(BuildContext context) {
    final canDrag = widget.onPlace != null || widget.onMove != null;
    Widget body = widget.active
        ? DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: Border.all(color: widget.accent, width: 1.5),
              borderRadius: BorderRadius.circular(5),
            ),
            child: widget.child,
          )
        : widget.child;

    body = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onSelect,
      onPanStart: canDrag
          ? (d) {
              _begin(d.globalPosition);
              if (!widget.active) {
                widget.onSelect?.call();
              }
            }
          : null,
      onPanUpdate: canDrag
          ? (d) {
              if (_startGlobal == null) {
                _begin(d.globalPosition - d.delta);
              }
              if (widget.onPlace != null) {
                final total = d.globalPosition - _startGlobal!;
                final availX = _startWidth - _startW;
                final nextX = availX > 1.0
                    ? (_startX + total.dx) / availX
                    : _startSpecX;
                final nextY = (_startTop + total.dy) / widget.font;
                final nextW = _startW / math.max(1.0, _startWidth);
                widget.onPlace!(nextX, nextY, nextW);
              } else if (widget.onMove != null) {
                final prev = _lastGlobal ?? (d.globalPosition - d.delta);
                final step = d.globalPosition - prev;
                _lastGlobal = d.globalPosition;
                widget.onMove!(
                  step.dx / math.max(1.0, widget.width - widget.w),
                  step.dy / widget.font,
                );
              }
            }
          : null,
      onPanEnd: canDrag ? (_) => _clear() : null,
      onPanCancel: canDrag ? _clear : null,
      child: body,
    );

    if (canDrag) {
      body = MouseRegion(cursor: SystemMouseCursors.move, child: body);
    }
    return body;
  }
}

class _ScaleContentHandle extends StatefulWidget {
  const _ScaleContentHandle({
    super.key,
    required this.handleSize,
    required this.color,
    required this.baseSize,
    required this.font,
    required this.onScale,
  });

  final double handleSize;
  final Color color;
  final double baseSize;
  final double font;
  final ValueChanged<double> onScale;

  @override
  State<_ScaleContentHandle> createState() => _ScaleContentHandleState();
}

class _ScaleContentHandleState extends State<_ScaleContentHandle> {
  Offset? _startGlobal;
  double _startSize = 1.0;

  void _begin(Offset globalPosition) {
    _startGlobal = globalPosition;
    _startSize = widget.baseSize;
  }

  void _clear() {
    _startGlobal = null;
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeUpLeftDownRight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (e) => _begin(e.globalPosition),
        onPanUpdate: (e) {
          if (_startGlobal == null) {
            _begin(e.globalPosition - e.delta);
          }
          final total = e.globalPosition - _startGlobal!;
          widget.onScale(_startSize + (total.dx + total.dy) / widget.font / 3);
        },
        onPanEnd: (_) => _clear(),
        onPanCancel: _clear,
        child: Container(
          width: widget.handleSize,
          height: widget.handleSize,
          decoration: BoxDecoration(
            color: widget.color,
            borderRadius: BorderRadius.circular(5),
          ),
          child: const Icon(
            Icons.south_east_rounded,
            color: Colors.white,
            size: 16,
          ),
        ),
      ),
    );
  }
}
