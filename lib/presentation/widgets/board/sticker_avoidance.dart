import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../domain/entities/card_style.dart';

/// Available horizontal writing span `[left, right]` in a card's inner
/// (padded) coordinate space for a given vertical band.
class HorizontalSpan {
  const HorizontalSpan({required this.left, required this.right});

  final double left;
  final double right;

  double get width => math.max(0.0, right - left);
}

/// Computes exact per-band horizontal text spans that wrap cleanly around
/// stickers based on each sticker's actual position, size, and rotation—leaving
/// rows above and below the sticker free to use 100% of the card width.
class StickerAvoidancePlanner {
  const StickerAvoidancePlanner({
    required this.innerWidth,
    required this.innerHeight,
    required this.padding,
    required this.font,
    required this.stickers,
  });

  final double innerWidth;
  final double innerHeight;
  final double padding;
  final double font;
  final List<CardSticker> stickers;

  /// Sticker rectangles mapped into the card's inner padded coordinate space.
  List<Rect> computeInnerStickerRects() {
    final outerW = innerWidth + 2 * padding;
    final outerH = innerHeight + 2 * padding;
    if (outerW <= 0 || outerH <= 0) return const <Rect>[];
    final rects = <Rect>[];
    for (final s in stickers) {
      if (!s.visible) continue;
      final side = math.min(outerW * s.scale, outerH);
      final leftOut = (outerW - side) * s.x;
      final topOut = (outerH - side) * s.y;
      final deg = s.rotation.abs() % 90;
      final rotExtra = deg > 1.0
          ? side *
                (math.cos(deg * math.pi / 180) +
                    math.sin(deg * math.pi / 180) -
                    1.0) *
                0.35
          : 0.0;
      final left = leftOut - padding - rotExtra;
      final top = topOut - padding - rotExtra;
      final size = side + 2 * rotExtra;
      rects.add(Rect.fromLTWH(left, top, size, size));
    }
    return rects;
  }

  /// Returns the unobstructed horizontal span `[left, right]` for a row or line
  /// occupying `[bandTop, bandBottom]` in inner card coordinates.
  HorizontalSpan safeSpanForBand(
    double bandTop,
    double bandBottom, {
    List<Rect>? cachedRects,
  }) {
    if (innerWidth <= 0) {
      return const HorizontalSpan(left: 0, right: 0);
    }
    final rects = cachedRects ?? computeInnerStickerRects();
    if (rects.isEmpty) {
      return HorizontalSpan(left: 0, right: innerWidth);
    }

    final marginX = font * 0.42;
    final marginY = font * 0.16;
    final minReadable = math.min(
      innerWidth,
      math.max(innerWidth * 0.42, font * 6.5),
    );

    var left = 0.0;
    var right = innerWidth;

    for (final r in rects) {
      // No vertical overlap -> this sticker does not constrain this band.
      if (r.bottom + marginY <= bandTop || r.top - marginY >= bandBottom) {
        continue;
      }
      // Completely outside the inner text column horizontally.
      if (r.right + marginX <= 0 || r.left - marginX >= innerWidth) {
        continue;
      }

      if (r.center.dx >= innerWidth * 0.5) {
        final candidateRight = (r.left - marginX).clamp(0.0, innerWidth);
        right = math.min(right, candidateRight);
      } else {
        final candidateLeft = (r.right + marginX).clamp(0.0, innerWidth);
        left = math.max(left, candidateLeft);
      }
    }

    left = left.clamp(0.0, innerWidth);
    right = right.clamp(left, innerWidth);

    // Never collapse text below readable width if opposing stickers collide.
    if (right - left < minReadable && innerWidth >= minReadable) {
      final mid = (left + right) * 0.5;
      left = (mid - minReadable * 0.5).clamp(0.0, innerWidth - minReadable);
      right = left + minReadable;
    }

    return HorizontalSpan(left: left, right: right);
  }
}
