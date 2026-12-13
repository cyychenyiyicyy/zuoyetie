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

class DesignedCard extends StatelessWidget {
  const DesignedCard({
    super.key,
    required this.style,
    required this.subject,
    required this.items,
    required this.font,
    this.theme,
    this.selected,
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
    final accent = style.accent == null
        ? subject.accentForTheme(t.themeId)
        : Color(style.accent!);
    final base = style.fill == null
        ? (t.isDark ? const Color(0xff1d2927) : Colors.white)
        : Color(style.fill!);
    final ink = base.computeLuminance() < .38
        ? Colors.white
        : const Color(0xff172620);
    final radius = BorderRadius.circular(style.radius);
    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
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
          border: hot || style.border > 0
              ? Border.all(
                  color: accent.withValues(alpha: hot ? 1 : .16),
                  width: hot ? 2 : style.border,
                )
              : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                if (style.image != null || theme != null)
                  Positioned.fill(
                    child: Opacity(
                      opacity: style.texture,
                      child: style.image != null
                          ? Image.memory(
                              style.image!,
                              fit: BoxFit.cover,
                              cacheWidth: 900,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            )
                          : Image.asset(theme!.textureAsset, fit: BoxFit.cover),
                    ),
                  ),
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
                      // Keep new stickers clear of text even when a different board
                      // width or a print preview changes the row wrapping.
                      final reserved =
                          style.reserveSpace &&
                          style.stickers.any((v) => v.visible);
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
                      for (var row = -1; row < items.length; row++) {
                        final item = row < 0 ? null : items[row];
                        final texts = <CardPart, String>{
                          CardPart.icon: 'icon',
                          CardPart.title: subject.name,
                          CardPart.count: '${items.length} 项',
                          CardPart.caption: style.caption,
                          CardPart.sticker: theme == null ? '' : 'sticker',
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
                          if (p.row != (row >= 0) ||
                              !spec.visible ||
                              text.isEmpty) {
                            continue;
                          }
                          final color = spec.color != null
                              ? Color(spec.color!)
                              : [
                                  CardPart.title,
                                  CardPart.icon,
                                  CardPart.number,
                                ].contains(p)
                              ? accent
                              : p == CardPart.due
                              ? t.dueColor(DetailParser.classifyDue(text))
                              : [
                                  CardPart.note,
                                  CardPart.source,
                                  CardPart.count,
                                ].contains(p)
                              ? ink.withValues(alpha: .66)
                              : ink;
                          final size = font * spec.size;
                          styles[p] = DefaultTextStyle.of(context).style
                              .copyWith(
                                fontSize: size,
                                color: color,
                                fontWeight: spec.bold
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                height: 1.32,
                              );
                        }
                        final layout = CardRowLayout(
                          width: width,
                          font: font,
                          scaler: MediaQuery.textScalerOf(context),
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
                          late final Widget child;
                          if (p == CardPart.sticker || p == CardPart.icon) {
                            child = p == CardPart.sticker
                                ? Image.asset(
                                    theme!.stickerAsset,
                                    fit: BoxFit.contain,
                                  )
                                : DecoratedBox(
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
                          } else {
                            final clock = layout.clock(p, w);
                            final label = Text(
                              text,
                              style: ts,
                              textAlign: align,
                            );
                            child = clock > 0
                                ? Row(
                                    children: [
                                      Icon(
                                        Icons.schedule_rounded,
                                        size: size * 1.1,
                                        color: color,
                                      ),
                                      SizedBox(width: size * .3),
                                      Expanded(child: label),
                                    ],
                                  )
                                : p == CardPart.number
                                ? DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: .09),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: label,
                                  )
                                : label;
                          }
                          final active =
                              p == selected && row <= 0 && !spec.locked;
                          if (active && onTransform != null) {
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
                                child: GestureDetector(
                                  key: const ValueKey('scale-content'),
                                  onPanUpdate: (event) => onTransform!(
                                    p,
                                    'size',
                                    spec.size +
                                        (event.delta.dx + event.delta.dy) /
                                            font /
                                            3,
                                  ),
                                  child: Container(
                                    width: handle,
                                    height: handle,
                                    decoration: BoxDecoration(
                                      color: t.primary,
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: const Icon(
                                      Icons.south_east_rounded,
                                      color: Colors.white,
                                      size: 16,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }
                          placed[p] = Positioned(
                            key: ValueKey('$row-${p.name}'),
                            left: x,
                            top: y,
                            width: w,
                            height: h,
                            child: IgnorePointer(
                              ignoring: spec.locked,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: onSelect == null
                                    ? null
                                    : () => onSelect!(p),
                                onPanStart: onSelect == null
                                    ? null
                                    : (_) => onSelect!(p),
                                onPanUpdate: onPlace != null
                                    ? (d) => onPlace!(
                                        p,
                                        (x + d.delta.dx) /
                                            math.max(1, width - w),
                                        (rect.top + d.delta.dy) / font,
                                        w / math.max(1, width),
                                      )
                                    : onMove == null
                                    ? null
                                    : (d) => onMove!(
                                        p,
                                        d.delta.dx / math.max(1, width - w),
                                        d.delta.dy / font,
                                      ),
                                child: Container(
                                  foregroundDecoration: active
                                      ? BoxDecoration(
                                          border: Border.all(
                                            color: t.primary,
                                            width: 1.5,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            5,
                                          ),
                                        )
                                      : null,
                                  child: Opacity(
                                    opacity: spec.opacity,
                                    child: Transform.rotate(
                                      angle: spec.rotation * math.pi / 180,
                                      child: child,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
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
                        if (style.divider &&
                            row >= 0 &&
                            row < items.length - 1) {
                          layers.add(
                            Positioned(
                              left: layout.inset,
                              right: bounds.maxWidth - width,
                              top: (end + top) / 2,
                              height: 1,
                              child: ColoredBox(
                                color: ink.withValues(alpha: .09),
                              ),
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
                if (style.stickers.isNotEmpty)
                  Positioned.fill(
                    child: StickerCanvas(
                      layers: style.stickers,
                      selected: stickerIndex,
                      onSelect: onStickerSelect,
                      onChange: onStickerChange,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
