import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/constants/bubble_themes.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/utils/detail_parser.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/homework_item.dart';
import '../../../domain/entities/card_style.dart';

import 'sticker_canvas.dart';
import 'card_row_layout.dart';
import '../christmas/christmas_card_themes.dart';
import '../christmas/christmas_comic_ui.dart';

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

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final isChristmas = t.isChristmas;
    final xmasSpec = isChristmas ? christmasThemeForSubject(subject.id) : null;
    final accent = isChristmas
        ? xmasSpec!.accentColor
        : (style.accent == null
              ? subject.accentForTheme(t.themeId)
              : Color(style.accent!));
    final base = isChristmas
        ? xmasSpec!.bgTop
        : (style.fill == null
              ? (t.isDark ? const Color(0xff1d2927) : Colors.white)
              : Color(style.fill!));
    final ink = isChristmas
        ? ChristmasComicPalette.ink
        : (base.computeLuminance() < .38
              ? Colors.white
              : const Color(0xff172620));
    final radius = BorderRadius.circular(style.radius);
    final interactiveParts =
        onSelect != null || onPlace != null || onMove != null;
    final interactiveStickers =
        onStickerSelect != null || onStickerChange != null;

    final bodyStack = Stack(
      children: [
        if (isChristmas)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: ChristmasCardBackdropPainter(spec: xmasSpec!),
              ),
            ),
          )
        else if (style.image != null || theme != null)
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
                : Image.asset(
                    theme!.textureAsset,
                    fit: BoxFit.cover,
                    cacheWidth: 640,
                    opacity: style.texture < 0.999
                        ? AlwaysStoppedAnimation<double>(style.texture)
                        : null,
                    filterQuality: FilterQuality.low,
                    gaplessPlayback: true,
                  ),
          ),
        if (style.stripe && !isChristmas)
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
              // Keep new stickers clear of text even when a different board
              // width or a print preview changes the row wrapping.
              final reserved =
                  style.reserveSpace && style.stickers.any((v) => v.visible);
              final outer = bounds.maxWidth + 2 * style.padding * font;
              final width = reserved
                  ? math.max(
                      bounds.maxWidth * .74,
                      bounds.maxWidth - outer * .18,
                    )
                  : bounds.maxWidth;
              final order = CardPart.values.toList()
                ..sort((a, b) {
                  final cmp = style.elements[a]!.layer.compareTo(
                    style.elements[b]!.layer,
                  );
                  return cmp == 0 ? a.index.compareTo(b.index) : cmp;
                });
              final layers = <Widget>[];
              final controls = <Widget>[];
              var top = 0.0;
              var height = 0.0;
              final baseTextStyle = DefaultTextStyle.of(context).style;
              final scaler = MediaQuery.textScalerOf(context);
              for (var row = -1; row < items.length; row++) {
                final item = row < 0 ? null : items[row];
                final texts = <CardPart, String>{
                  CardPart.icon: 'icon',
                  CardPart.title: subject.name,
                  CardPart.count: '${items.length} 项',
                  CardPart.caption: style.caption,
                  CardPart.sticker: (isChristmas || theme != null)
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
                var end = top;
                final placed = <CardPart, Widget>{};
                final styles = <CardPart, TextStyle>{};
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
                              ? t.dueColor(DetailParser.classifyDue(text))
                              : (p == CardPart.note ||
                                      p == CardPart.source ||
                                      p == CardPart.count)
                                  ? ink.withValues(alpha: .66)
                                  : ink;
                  final size = font * spec.size;
                  styles[p] = baseTextStyle.copyWith(
                    fontSize: size,
                    color: color,
                    fontWeight: spec.bold ? FontWeight.w700 : FontWeight.w500,
                    height: 1.32,
                  );
                }
                final layout = CardRowLayout(
                  width: width,
                  font: font,
                  scaler: scaler,
                  style: style,
                  texts: texts,
                  styles: styles,
                );
                if (row < 0) {
                  layout.header();
                } else {
                  layout.entry();
                }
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
                      if (isChristmas) {
                        needsOpacityLayer = hasAlpha;
                        child = FittedBox(
                          fit: BoxFit.contain,
                          child: ChristmasMascotBadge(
                            mascot: xmasSpec!.mascot,
                            size: 38,
                          ),
                        );
                      } else {
                        child = Image.asset(
                          theme!.stickerAsset,
                          fit: BoxFit.contain,
                          cacheWidth: 256,
                          filterQuality: FilterQuality.low,
                          opacity: hasAlpha
                              ? AlwaysStoppedAnimation<double>(spec.opacity)
                              : null,
                        );
                      }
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
                          color: color.withValues(
                            alpha: .09 * spec.opacity,
                          ),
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
                        .clamp(
                          0.0,
                          math.max(0.0, bounds.maxWidth - handle),
                        )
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
                        top: math.max(
                          handleTop + handle,
                          y + h - handle,
                        ),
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
                  height = math.max(height, y + h);
                  if (p != CardPart.sticker) end = math.max(end, y + h);
                }
                for (final p in order) {
                  if (placed[p] != null) layers.add(placed[p]!);
                }
                top = row < 0
                    ? math.max(
                        end + (style.caption.isEmpty ? 0 : font * .4),
                        style.heading * font,
                      )
                    : end + style.gap * font;
                if (style.divider && row >= 0 && row < items.length - 1) {
                  layers.add(
                    Positioned(
                      left: layout.inset,
                      right: bounds.maxWidth - width,
                      top: (end + top) / 2,
                      height: 1,
                      child: ColoredBox(color: ink.withValues(alpha: .09)),
                    ),
                  );
                }
              }
              final visibleStickers = style.stickers
                  .where((v) => v.visible)
                  .length;
              final naturalHeight = math.max(
                height,
                reserved && visibleStickers > 1
                    ? math.max(
                        font * 2,
                        outer * (visibleStickers > 2 ? .54 : .38) -
                            2 * style.padding * font,
                      )
                    : 2 * font,
              );
              final bounded =
                  bounds.hasBoundedHeight && bounds.maxHeight.isFinite;
              final targetHeight = bounded
                  ? math.max(naturalHeight, bounds.maxHeight)
                  : naturalHeight;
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
      ],
    );

    final fullStack = style.stickers.isEmpty
        ? bodyStack
        : Stack(
            children: [
              interactiveStickers ? RepaintBoundary(child: bodyStack) : bodyStack,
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
          gradient: isChristmas
              ? null
              : LinearGradient(
                  begin: Alignment.topRight,
                  end: const Alignment(.35, .27),
                  colors: [
                    Color.alphaBlend(
                      (theme?.bgForTheme(t.themeId) ?? accent).withValues(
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
          color: isChristmas ? xmasSpec!.bgTop : null,
          borderRadius: radius,
          boxShadow: [
            if (isChristmas) ...<BoxShadow>[
              BoxShadow(
                color: ChristmasComicPalette.warmShadow.withValues(alpha: 0.11),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
              BoxShadow(
                color: xmasSpec!.trimColor.withValues(alpha: 0.06),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ] else if (style.shadow > 0)
              BoxShadow(
                color: Colors.black.withValues(alpha: t.isDark ? .25 : .055),
                blurRadius: style.shadow,
                offset: Offset(0, style.shadow * .25),
              ),
          ],
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: isChristmas
              ? Border.all(
                  color: hot
                      ? ChristmasComicPalette.crimson
                      : xmasSpec!.borderColor,
                  width: hot ? 2.2 : 1.45,
                )
              : (hot || style.border > 0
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
