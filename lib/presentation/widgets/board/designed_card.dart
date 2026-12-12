import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/constants/bubble_themes.dart';
import '../../../core/constants/subjects.dart';
import '../../../core/utils/detail_parser.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../domain/entities/homework_item.dart';
import '../../../domain/entities/card_style.dart';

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
    this.onTap,
    this.hot = false,
  });
  final CardStyle style;
  final SubjectConfig subject;
  final List<HomeworkItem> items;
  final BubbleThemeSpec? theme;
  final double font;
  final CardPart? selected;
  final ValueChanged<CardPart>? onSelect;
  final void Function(CardPart part, double dx, double dy)? onMove;
  final VoidCallback? onTap;
  final bool hot;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final accent = style.accent == null
        ? subject.accentForTheme(t.themeId)
        : Color(style.accent!);
    final base = style.fill == null
        ? theme?.bgForTheme(t.themeId) ??
              Color.alphaBlend(
                accent.withValues(alpha: .06),
                t.surfaceContainerLow,
              )
        : Color(style.fill!);
    final ink = base.computeLuminance() < .38
        ? Colors.white
        : const Color(0xff172620);
    final radius = BorderRadius.circular(style.radius);
    return RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          color: base,
          borderRadius: radius,
          boxShadow: [
            if (style.shadow > 0)
              BoxShadow(
                color: Colors.black.withValues(alpha: t.isDark ? .3 : .08),
                blurRadius: style.shadow,
                offset: Offset(0, style.shadow * .25),
              ),
          ],
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: hot || style.border > 0
              ? Border.all(
                  color: accent.withValues(alpha: hot ? 1 : .32),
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
                      final width = bounds.maxWidth;
                      final order = CardPart.values.toList()
                        ..sort((a, b) {
                          final cmp = style.elements[a]!.layer.compareTo(
                            style.elements[b]!.layer,
                          );
                          return cmp == 0 ? a.index.compareTo(b.index) : cmp;
                        });
                      final layers = <Widget>[];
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
                        // Collapse unused default lines, preserving manual coordinates.
                        final missing = <double>{};
                        if (item != null) {
                          for (final y in [1.52, 2.91]) {
                            if (!order.any(
                              (p) =>
                                  p.row &&
                                  style.elements[p]!.y == y &&
                                  style.elements[p]!.visible &&
                                  (texts[p] ?? '').isNotEmpty,
                            )) {
                              missing.add(y);
                            }
                          }
                        }
                        var end = top;
                        final placed = <CardPart, Widget>{};
                        final wraps = <double, double>{};
                        final byY = order.toList()
                          ..sort(
                            (a, b) => style.elements[a]!.y.compareTo(
                              style.elements[b]!.y,
                            ),
                          );
                        for (final p in byY) {
                          final spec = style.elements[p]!;
                          final text = texts[p] ?? '';
                          if (p.row != (row >= 0) ||
                              !spec.visible ||
                              text.isEmpty) {
                            continue;
                          }
                          final w = width * spec.width;
                          final x = (width - w) * spec.x;
                          final isDefault = spec.y == p.y && p.row;
                          final skip = isDefault
                              ? missing.where((v) => v < spec.y).length * 1.35
                              : 0;
                          final offset = isDefault
                              ? wraps.entries
                                    .where((e) => e.key < spec.y)
                                    .fold<double>(0, (v, e) => v + e.value)
                              : 0.0;
                          final y = top + (spec.y - skip) * font + offset;
                          final color = spec.color != null
                              ? Color(spec.color!)
                              : [
                                  CardPart.title,
                                  CardPart.count,
                                  CardPart.icon,
                                  CardPart.number,
                                ].contains(p)
                              ? accent
                              : p == CardPart.due
                              ? t.dueColor(DetailParser.classifyDue(text))
                              : ink;
                          final size = font * spec.size;
                          final align = TextAlign.values[spec.align];
                          final ts = DefaultTextStyle.of(context).style
                              .copyWith(
                                fontSize: size,
                                color: color,
                                fontWeight: spec.bold
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                height: 1.32,
                              );
                          late final Widget child;
                          late final double h;
                          if (p == CardPart.sticker || p == CardPart.icon) {
                            h = size;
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
                            final painter = TextPainter(
                              text: TextSpan(text: text, style: ts),
                              textDirection: TextDirection.ltr,
                              textScaler: MediaQuery.textScalerOf(context),
                            )..layout(maxWidth: w);
                            h = painter.height;
                            painter.dispose();
                            if (isDefault) {
                              wraps[spec.y] = math.max(
                                wraps[spec.y] ?? 0,
                                h - font * 1.32,
                              );
                            }
                            final badge = [
                              CardPart.count,
                              CardPart.due,
                              CardPart.source,
                              CardPart.number,
                            ].contains(p);
                            child = DecoratedBox(
                              decoration: BoxDecoration(
                                color: badge
                                    ? color.withValues(alpha: .1)
                                    : null,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Text(text, style: ts, textAlign: align),
                            );
                          }
                          final active = p == selected && row <= 0;
                          placed[p] = Positioned(
                            key: ValueKey('$row-${p.name}'),
                            left: x,
                            top: y,
                            width: w,
                            height: h,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: onSelect == null
                                  ? null
                                  : () => onSelect!(p),
                              onPanStart: onSelect == null
                                  ? null
                                  : (_) => onSelect!(p),
                              onPanUpdate: onMove == null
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
                                        borderRadius: BorderRadius.circular(5),
                                      )
                                    : null,
                                child: Opacity(
                                  opacity: spec.opacity,
                                  child: child,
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
                            ? math.max(end, style.heading * font)
                            : end + style.gap * font;
                        if (style.divider &&
                            row >= 0 &&
                            row < items.length - 1) {
                          layers.add(
                            Positioned(
                              left: 0,
                              right: 0,
                              top: (end + top) / 2,
                              height: 1,
                              child: ColoredBox(
                                color: ink.withValues(alpha: .13),
                              ),
                            ),
                          );
                        }
                      }
                      return SizedBox(
                        width: width,
                        height: math.max(height, 2 * font),
                        child: Stack(children: layers),
                      );
                    },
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
