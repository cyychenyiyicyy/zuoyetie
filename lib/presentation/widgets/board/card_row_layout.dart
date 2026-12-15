import 'dart:collection';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../domain/entities/card_style.dart';

/// Measures the actual glyphs at the board's font scale before pairing fields.
/// Positions are relative to the top of a header or one homework entry.
class CardRowLayout {
  static const int _maxCacheEntries = 512;
  static final LinkedHashMap<_MeasureKey, Size> _measureCache =
      LinkedHashMap<_MeasureKey, Size>();

  CardRowLayout({
    required this.width,
    required this.font,
    required this.scaler,
    required this.style,
    required this.texts,
    required this.styles,
  });

  final double width, font;
  final TextScaler scaler;
  final CardStyle style;
  final Map<CardPart, String> texts;
  final Map<CardPart, TextStyle> styles;
  final boxes = <CardPart, Rect>{};
  double get iconSide =>
      math.min(width * .17, font * style.elements[CardPart.icon]!.size);
  double get inset =>
      style.elements[CardPart.icon]!.visible ||
          style.elements[CardPart.number]!.visible
      ? math.min(width * .23, iconSide + font * .52)
      : 0;
  double get usable => width - inset;
  double get gap => font * .48;
  bool has(CardPart p) =>
      (texts[p] ?? '').isNotEmpty && style.elements[p]!.visible;
  double clock(CardPart p, double max) {
    final size = font * style.elements[p]!.size;
    return p == CardPart.due && max > size * 4 ? size * 1.4 : 0;
  }

  Size measure(CardPart p, double limit) {
    if (!has(p)) return Size.zero;
    final size = font * style.elements[p]!.size;
    if (p == CardPart.icon || p == CardPart.sticker) {
      return Size(math.min(size, limit), size);
    }
    final prefix = clock(p, limit);
    final text = texts[p]!;
    final ts = styles[p]!;
    final effectiveMax = math.max(.01, limit - prefix);
    final key = _MeasureKey(
      text: text,
      fontSize: ((ts.fontSize ?? 14.0) * 100).round(),
      fontWeightValue: (ts.fontWeight ?? FontWeight.w400).value,
      heightTenths: ((ts.height ?? 0.0) * 100).round(),
      fontFamily: ts.fontFamily ?? '',
      scaledProbe: (scaler.scale(100.0) * 10).round(),
      maxWidthTenths: (effectiveMax * 10).round(),
      limitTenths: (limit * 10).round(),
      prefixTenths: (prefix * 10).round(),
    );
    final cached = _measureCache.remove(key);
    if (cached != null) {
      _measureCache[key] = cached;
      return cached;
    }
    final painter = TextPainter(
      text: TextSpan(text: text, style: ts),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: effectiveMax);
    final result = Size(
      math.min(limit, painter.width.ceilToDouble() + prefix + 1),
      painter.height,
    );
    painter.dispose();
    if (_measureCache.length >= _maxCacheEntries) {
      _measureCache.remove(_measureCache.keys.first);
    }
    _measureCache[key] = result;
    return result;
  }

  void place(
    CardPart p,
    double x,
    double y,
    Size dimensions,
    double lineHeight,
  ) {
    if (!has(p)) return;
    boxes[p] = Offset(x, y + (lineHeight - dimensions.height) / 2) & dimensions;
  }

  void header() {
    final icon = has(CardPart.icon) ? Size.square(iconSide) : Size.zero;
    final count = measure(CardPart.count, usable * .33);
    final right = width - (count.isEmpty ? 0 : count.width + gap);
    final available = math.max(1.0, right - inset);
    final art = measure(CardPart.sticker, available * .23);
    final title = measure(
      CardPart.title,
      math.max(1, available - (art.isEmpty ? 0 : art.width + gap)),
    );
    final h = [
      icon.height,
      title.height,
      count.height,
      art.height,
    ].reduce(math.max);
    place(CardPart.icon, 0, 0, icon, h);
    place(CardPart.title, inset, 0, title, h);
    place(CardPart.sticker, inset + title.width + gap, 0, art, h);
    place(CardPart.count, width - count.width, 0, count, h);
    final caption = measure(CardPart.caption, usable);
    place(CardPart.caption, inset, h + font * .16, caption, caption.height);
  }

  void entry() {
    final number = measure(CardPart.number, iconSide);
    final badge = Size(
      math.min(iconSide, math.max(number.width, 1.13 * font)),
      number.height,
    );
    final book = measure(CardPart.book, usable);
    final detail = measure(CardPart.detail, usable);
    final due = measure(CardPart.due, usable);
    final lesson = measure(CardPart.lesson, usable);
    final note = measure(CardPart.note, usable);
    final source = measure(CardPart.source, usable);
    final afterBook = book.isEmpty ? 0.0 : book.width + gap;
    final inline = detail.isEmpty || afterBook + detail.width <= usable;
    final span = inline && !detail.isEmpty
        ? afterBook + detail.width
        : book.width;
    final fitsDue = inline && span + gap + due.width <= usable;
    final first = [
      number.height,
      book.height,
      if (inline) detail.height,
      if (fitsDue) due.height,
    ].reduce(math.max);
    place(CardPart.number, (iconSide - badge.width) / 2, 0, badge, first);
    place(CardPart.book, inset, 0, book, first);
    if (inline) place(CardPart.detail, inset + afterBook, 0, detail, first);
    if (fitsDue) place(CardPart.due, width - due.width, 0, due, first);
    var bottom = first;
    final trailing = [
      if (!fitsDue && !due.isEmpty) (CardPart.due, due),
      if (!source.isEmpty) (CardPart.source, source),
    ];
    for (final (p, size) in [
      if (!inline) (CardPart.detail, detail),
      (CardPart.lesson, lesson),
      (CardPart.note, note),
    ]) {
      if (size.isEmpty) continue;
      final pair =
          trailing.isNotEmpty &&
          size.width + gap + trailing.first.$2.width <= usable;
      final h = pair
          ? math.max(size.height, trailing.first.$2.height)
          : size.height;
      if (bottom > 0) bottom += font * .24;
      place(p, inset, bottom, size, h);
      if (pair) {
        final (key, box) = trailing.removeAt(0);
        place(key, width - box.width, bottom, box, h);
      }
      bottom += h;
    }
    for (final (p, size) in trailing) {
      if (bottom > 0) bottom += font * .24;
      place(
        p,
        p == CardPart.source ? inset : width - size.width,
        bottom,
        size,
        size.height,
      );
      bottom += size.height;
    }
  }

  Rect box(CardPart p) {
    final spec = style.elements[p]!;
    final rect = boxes[p]!;
    if (spec.x == p.x && spec.y == p.y && spec.width == p.width) {
      if (spec.align == PartStyle.defaultAlign(p)) return rect;
      final x = switch (spec.align) {
        1 => width - rect.width,
        2 => (width - rect.width) / 2,
        _ => inset,
      };
      var aligned = rect.shift(Offset(x - rect.left, 0));
      final rest = boxes.entries.where((e) => e.key != p).map((e) => e.value);
      if (rest.any(aligned.overlaps)) {
        final next = rest.map((e) => e.bottom).reduce(math.max) + font * .24;
        aligned = aligned.shift(Offset(0, next - aligned.top));
      }
      boxes[p] = aligned;
      return aligned;
    }
    final w = width * spec.width;
    return Rect.fromLTWH(
      (width - w) * spec.x,
      spec.y * font,
      w,
      measure(p, w).height,
    );
  }
}

class _MeasureKey {
  const _MeasureKey({
    required this.text,
    required this.fontSize,
    required this.fontWeightValue,
    required this.heightTenths,
    required this.fontFamily,
    required this.scaledProbe,
    required this.maxWidthTenths,
    required this.limitTenths,
    required this.prefixTenths,
  });

  final String text;
  final int fontSize;
  final int fontWeightValue;
  final int heightTenths;
  final String fontFamily;
  final int scaledProbe;
  final int maxWidthTenths;
  final int limitTenths;
  final int prefixTenths;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _MeasureKey &&
          other.fontSize == fontSize &&
          other.fontWeightValue == fontWeightValue &&
          other.heightTenths == heightTenths &&
          other.scaledProbe == scaledProbe &&
          other.maxWidthTenths == maxWidthTenths &&
          other.limitTenths == limitTenths &&
          other.prefixTenths == prefixTenths &&
          other.fontFamily == fontFamily &&
          other.text == text;

  @override
  int get hashCode => Object.hash(
    text,
    fontSize,
    fontWeightValue,
    heightTenths,
    fontFamily,
    scaledProbe,
    maxWidthTenths,
    limitTenths,
    prefixTenths,
  );
}
