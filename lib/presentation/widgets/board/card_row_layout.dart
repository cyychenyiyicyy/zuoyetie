import 'dart:collection';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../domain/entities/card_style.dart';
import 'sticker_avoidance.dart';

/// Measures the actual glyphs at the board's font scale before pairing fields.
/// Positions are relative to the top of a header or one homework entry, with
/// optional per-line horizontal band avoidance for stickers.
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
    this.bandSpanFor,
  });

  final double width, font;
  final TextScaler scaler;
  final CardStyle style;
  final Map<CardPart, String> texts;
  final Map<CardPart, TextStyle> styles;

  /// Optional callback returning the unobstructed `[left, right]` span for a
  /// line occupying relative `[relTop, relBottom]` inside this row.
  final HorizontalSpan Function(double relTop, double relBottom)? bandSpanFor;

  final boxes = <CardPart, Rect>{};

  HorizontalSpan _spanFor(double relTop, double relBottom) {
    final fn = bandSpanFor;
    if (fn == null) return HorizontalSpan(left: 0, right: width);
    return fn(relTop, relBottom);
  }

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

  /// Resolves a band's effective `(bandLeft, contentLeft, bandRight, bandUsable)`
  /// while preserving the natural left `inset` alignment whenever a left-side
  /// sticker does not push past `inset`.
  ({double bandLeft, double contentLeft, double bandRight, double bandUsable})
  _lineBounds(double relTop, double relBottom) {
    final span = _spanFor(relTop, relBottom);
    final bandLeft = span.left;
    final bandRight = math.max(bandLeft + font * 4.0, span.right);
    final contentLeft = math.max(inset, bandLeft);
    final bandUsable = math.max(1.0, bandRight - contentLeft);
    return (
      bandLeft: bandLeft,
      contentLeft: contentLeft,
      bandRight: bandRight,
      bandUsable: bandUsable,
    );
  }

  void header() {
    final icon = has(CardPart.icon) ? Size.square(iconSide) : Size.zero;
    final approxHeaderH = math.max(
      icon.height,
      font * style.elements[CardPart.title]!.size * 1.35,
    );
    var b = _lineBounds(0, approxHeaderH);
    var count = measure(CardPart.count, b.bandUsable * .33);
    var right = b.bandRight - (count.isEmpty ? 0 : count.width + gap);
    var available = math.max(1.0, right - b.contentLeft);
    var art = measure(CardPart.sticker, available * .23);
    var title = measure(
      CardPart.title,
      math.max(1, available - (art.isEmpty ? 0 : art.width + gap)),
    );
    var h = [
      icon.height,
      title.height,
      count.height,
      art.height,
    ].reduce(math.max);

    // Re-check band span if wrapped header grew taller and entered a sticker band.
    if (bandSpanFor != null && h > approxHeaderH + 1.0) {
      final b2 = _lineBounds(0, h);
      if ((b2.bandLeft - b.bandLeft).abs() > 0.5 ||
          (b2.bandRight - b.bandRight).abs() > 0.5) {
        b = b2;
        count = measure(CardPart.count, b.bandUsable * .33);
        right = b.bandRight - (count.isEmpty ? 0 : count.width + gap);
        available = math.max(1.0, right - b.contentLeft);
        art = measure(CardPart.sticker, available * .23);
        title = measure(
          CardPart.title,
          math.max(1, available - (art.isEmpty ? 0 : art.width + gap)),
        );
        h = [
          icon.height,
          title.height,
          count.height,
          art.height,
        ].reduce(math.max);
      }
    }

    final iconX = b.bandLeft > 0.5
        ? math.max(0.0, b.contentLeft - iconSide - font * .35)
        : 0.0;
    place(CardPart.icon, iconX, 0, icon, h);
    place(CardPart.title, b.contentLeft, 0, title, h);
    place(CardPart.sticker, b.contentLeft + title.width + gap, 0, art, h);
    place(CardPart.count, b.bandRight - count.width, 0, count, h);

    if (has(CardPart.caption)) {
      final capTop = h + font * .16;
      final capApproxH = font * style.elements[CardPart.caption]!.size * 1.4;
      final cb = _lineBounds(capTop, capTop + capApproxH);
      final caption = measure(CardPart.caption, cb.bandUsable);
      place(CardPart.caption, cb.contentLeft, capTop, caption, caption.height);
    }
  }

  void entry() {
    final approxFirstH = font *
        math.max(
          style.elements[CardPart.book]!.size,
          style.elements[CardPart.detail]!.size,
        ) *
        1.4;
    var b1 = _lineBounds(0, approxFirstH);

    // Helper to lay out line 1 within b1
    ({
      Size number,
      Size badge,
      Size book,
      Size detail,
      Size due,
      double afterBook,
      bool inline,
      bool fitsDue,
      double firstH,
    }) solveLine1(
      ({double bandLeft, double contentLeft, double bandRight, double bandUsable})
      bounds,
    ) {
      final number = measure(CardPart.number, iconSide);
      final badge = Size(
        math.min(iconSide, math.max(number.width, 1.13 * font)),
        number.height,
      );
      final book = measure(CardPart.book, bounds.bandUsable);
      final detail = measure(CardPart.detail, bounds.bandUsable);
      final due = measure(CardPart.due, bounds.bandUsable);
      final afterBook = book.isEmpty ? 0.0 : book.width + gap;
      final inline =
          detail.isEmpty || afterBook + detail.width <= bounds.bandUsable;
      final span = inline && !detail.isEmpty
          ? afterBook + detail.width
          : book.width;
      final fitsDue = inline && span + gap + due.width <= bounds.bandUsable;
      final firstH = [
        number.height,
        book.height,
        if (inline) detail.height,
        if (fitsDue) due.height,
      ].reduce(math.max);
      return (
        number: number,
        badge: badge,
        book: book,
        detail: detail,
        due: due,
        afterBook: afterBook,
        inline: inline,
        fitsDue: fitsDue,
        firstH: firstH,
      );
    }

    var l1 = solveLine1(b1);
    if (bandSpanFor != null && l1.firstH > approxFirstH + 1.0) {
      final b1Next = _lineBounds(0, l1.firstH);
      if ((b1Next.bandLeft - b1.bandLeft).abs() > 0.5 ||
          (b1Next.bandRight - b1.bandRight).abs() > 0.5) {
        b1 = b1Next;
        l1 = solveLine1(b1);
      }
    }

    final badgeX = b1.bandLeft > 0.5
        ? b1.bandLeft
        : (iconSide - l1.badge.width) / 2;
    final line1ContentLeft = b1.bandLeft > 0.5 && has(CardPart.number)
        ? math.max(b1.contentLeft, badgeX + l1.badge.width + font * .35)
        : b1.contentLeft;
    place(CardPart.number, badgeX, 0, l1.badge, l1.firstH);
    place(CardPart.book, line1ContentLeft, 0, l1.book, l1.firstH);
    if (l1.inline) {
      place(
        CardPart.detail,
        line1ContentLeft + l1.afterBook,
        0,
        l1.detail,
        l1.firstH,
      );
    }
    if (l1.fitsDue) {
      place(
        CardPart.due,
        b1.bandRight - l1.due.width,
        0,
        l1.due,
        l1.firstH,
      );
    }

    var bottom = l1.firstH;
    final trailingKeys = <CardPart>[
      if (!l1.fitsDue && has(CardPart.due)) CardPart.due,
      if (has(CardPart.source)) CardPart.source,
    ];
    final bodyParts = <CardPart>[
      if (!l1.inline && has(CardPart.detail)) CardPart.detail,
      if (has(CardPart.lesson)) CardPart.lesson,
      if (has(CardPart.note)) CardPart.note,
    ];

    for (final p in bodyParts) {
      final lineTop = bottom > 0 ? bottom + font * .24 : 0.0;
      final approxH = font * style.elements[p]!.size * 1.4;
      var lb = _lineBounds(lineTop, lineTop + approxH);
      var size = measure(p, lb.bandUsable);
      if (bandSpanFor != null && size.height > approxH + 1.0) {
        final lb2 = _lineBounds(lineTop, lineTop + size.height);
        if ((lb2.bandLeft - lb.bandLeft).abs() > 0.5 ||
            (lb2.bandRight - lb.bandRight).abs() > 0.5) {
          lb = lb2;
          size = measure(p, lb.bandUsable);
        }
      }
      if (size.isEmpty) continue;

      Size? trailSize;
      if (trailingKeys.isNotEmpty) {
        trailSize = measure(trailingKeys.first, lb.bandUsable);
      }
      final pair =
          trailSize != null &&
          !trailSize.isEmpty &&
          size.width + gap + trailSize.width <= lb.bandUsable;
      final h = pair ? math.max(size.height, trailSize.height) : size.height;
      bottom = lineTop;
      place(p, lb.contentLeft, bottom, size, h);
      if (pair) {
        final key = trailingKeys.removeAt(0);
        place(key, lb.bandRight - trailSize.width, bottom, trailSize, h);
      }
      bottom += h;
    }

    for (final p in trailingKeys) {
      final lineTop = bottom > 0 ? bottom + font * .24 : 0.0;
      final approxH = font * style.elements[p]!.size * 1.4;
      var lb = _lineBounds(lineTop, lineTop + approxH);
      var size = measure(p, lb.bandUsable);
      if (bandSpanFor != null && size.height > approxH + 1.0) {
        final lb2 = _lineBounds(lineTop, lineTop + size.height);
        if ((lb2.bandLeft - lb.bandLeft).abs() > 0.5 ||
            (lb2.bandRight - lb.bandRight).abs() > 0.5) {
          lb = lb2;
          size = measure(p, lb.bandUsable);
        }
      }
      if (size.isEmpty) continue;
      bottom = lineTop;
      place(
        p,
        p == CardPart.source ? lb.contentLeft : lb.bandRight - size.width,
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
      final lb = _lineBounds(rect.top, rect.bottom);
      final x = switch (spec.align) {
        1 => lb.bandRight - rect.width,
        2 => lb.bandLeft + (lb.bandRight - lb.bandLeft - rect.width) / 2,
        _ => lb.contentLeft,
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
