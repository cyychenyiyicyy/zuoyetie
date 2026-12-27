import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../constants/bubble_themes.dart';
import '../constants/subjects.dart';
import '../theme/zuoyetie_tokens.dart';
import '../../domain/entities/card_style.dart';

/// Overall readability verdict for a subject card style.
enum ReadabilityLevel {
  excellent,
  good,
  warning,
  poor,
}

/// Sampled brightness and visual complexity of a custom background image.
class ImageLuminanceStats {
  const ImageLuminanceStats({
    required this.meanColor,
    required this.darkColor,
    required this.lightColor,
    required this.luminanceStdDev,
  });

  final Color meanColor;
  final Color darkColor;
  final Color lightColor;
  final double luminanceStdDev;

  /// High-contrast / busy photos make text harder to read when opacity is high.
  bool get isBusy => luminanceStdDev >= 0.19;
}

class ReadabilityIssue {
  const ReadabilityIssue({
    required this.label,
    required this.contrastRatio,
    required this.requiredRatio,
    required this.message,
    this.part,
    this.foreground,
  });

  final String label;
  final double contrastRatio;
  final double requiredRatio;
  final String message;
  final CardPart? part;

  /// Resolved text colour of [part] (null for non-text issues such as images).
  final Color? foreground;
}

class CardReadabilityReport {
  const CardReadabilityReport({
    required this.level,
    required this.minContrastRatio,
    required this.primaryContrastRatio,
    required this.issues,
    required this.suggestions,
    required this.effectiveBackground,
    required this.hasBusyImage,
  });

  final ReadabilityLevel level;
  final double minContrastRatio;
  final double primaryContrastRatio;
  final List<ReadabilityIssue> issues;
  final List<String> suggestions;
  final Color effectiveBackground;
  final bool hasBusyImage;

  bool get passed =>
      level == ReadabilityLevel.excellent || level == ReadabilityLevel.good;

  String get badgeLabel => switch (level) {
    ReadabilityLevel.excellent => '清晰度极佳',
    ReadabilityLevel.good => '可读性良好',
    ReadabilityLevel.warning => '清晰度偏低',
    ReadabilityLevel.poor => '可读性不达标',
  };

  String get contrastSummary =>
      '最低对比度 ${minContrastRatio.toStringAsFixed(1)}:1';
}

/// WCAG 2.1 contrast & background legibility analyzer for Zuoyetie card styles.
class CardReadabilityAnalyzer {
  const CardReadabilityAnalyzer._();

  static const double minBodyContrast = 4.5;
  static const double minLargeContrast = 3.0;
  static const double excellentContrast = 7.0;

  /// Computes WCAG 2.1 relative contrast ratio between two opaque colors (1.0 - 21.0).
  static double contrastRatio(Color a, Color b) {
    final l1 = a.computeLuminance();
    final l2 = b.computeLuminance();
    final lighter = math.max(l1, l2);
    final darker = math.min(l1, l2);
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// Composites a possibly translucent foreground over an opaque background and
  /// computes the effective WCAG contrast ratio.
  static double effectiveContrast(Color fg, Color bg) {
    final opaqueBg = bg.withValues(alpha: 1.0);
    final blendedFg = Color.alphaBlend(fg, opaqueBg);
    return contrastRatio(blendedFg, opaqueBg);
  }

  /// Samples a compressed image (PNG/JPEG/WebP) down to a tiny grid to measure
  /// its mean, dark-region (15th percentile), light-region (85th percentile),
  /// and luminance standard deviation without heavy memory usage.
  static Future<ImageLuminanceStats?> sampleImageStats(Uint8List? bytes) async {
    if (bytes == null || bytes.length < 12) return null;
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 24,
        targetHeight: 24,
      );
      final frame = await codec.getNextFrame();
      image = frame.image;
      final byteData = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (byteData == null || byteData.lengthInBytes < 4) return null;
      final rgba = byteData.buffer.asUint8List();
      final pixels = <(double lum, Color color)>[];
      var rSum = 0.0;
      var gSum = 0.0;
      var bSum = 0.0;
      var lumSum = 0.0;
      var count = 0;

      for (var i = 0; i + 3 < rgba.length; i += 4) {
        final a = rgba[i + 3];
        if (a < 16) continue;
        final c = Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2]);
        final lum = c.computeLuminance();
        pixels.add((lum, c));
        rSum += rgba[i];
        gSum += rgba[i + 1];
        bSum += rgba[i + 2];
        lumSum += lum;
        count++;
      }
      if (count == 0) return null;
      pixels.sort((a, b) => a.$1.compareTo(b.$1));
      final meanLum = lumSum / count;
      var variance = 0.0;
      for (final p in pixels) {
        final d = p.$1 - meanLum;
        variance += d * d;
      }
      final stdDev = math.sqrt(variance / count);
      final p15 = pixels[(count * 0.15).floor().clamp(0, count - 1)].$2;
      final p85 = pixels[(count * 0.85).floor().clamp(0, count - 1)].$2;
      final meanColor = Color.fromARGB(
        255,
        (rSum / count).round().clamp(0, 255),
        (gSum / count).round().clamp(0, 255),
        (bSum / count).round().clamp(0, 255),
      );
      return ImageLuminanceStats(
        meanColor: meanColor,
        darkColor: p15,
        lightColor: p85,
        luminanceStdDev: stdDev,
      );
    } catch (_) {
      return null;
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }

  /// Synchronous evaluation (uses [imageStats] when pre-sampled).
  static CardReadabilityReport evaluate({
    required CardStyle style,
    required SubjectConfig subject,
    required ZuoyetieTokens tokens,
    BubbleThemeSpec? bubbleTheme,
    ImageLuminanceStats? imageStats,
  }) {
    final accent = style.accent == null
        ? tokens.accent(subject)
        : Color(style.accent!);
    final base = style.fill == null
        ? (tokens.isDark ? const Color(0xff1d2927) : Colors.white)
        : Color(style.fill!);
    final ink =
        tokens.pack.subjectColor(subject.id, 'ink') ??
        (base.computeLuminance() < .38
            ? Colors.white
            : const Color(0xff172620));

    // Candidate surface colors across the card (gradient top-right & bottom-left,
    // plus blended background image dark/mean/light regions if present).
    final topRightBg = Color.alphaBlend(
      (bubbleTheme?.bgForTheme(tokens.pack.base) ?? accent).withValues(
        alpha: style.fill != null
            ? 0.0
            : bubbleTheme != null
            ? 0.93
            : 0.025,
      ),
      base,
    );
    final candidateBgs = <Color>[base, topRightBg];
    var effectiveBg = topRightBg;

    final hasImage = style.image != null && style.texture > 0.01;
    var hasBusyImage = false;
    if (hasImage) {
      final alpha = style.texture.clamp(0.0, 1.0);
      if (imageStats != null) {
        final blendedMean = Color.alphaBlend(
          imageStats.meanColor.withValues(alpha: alpha),
          base,
        );
        final blendedDark = Color.alphaBlend(
          imageStats.darkColor.withValues(alpha: alpha),
          base,
        );
        final blendedLight = Color.alphaBlend(
          imageStats.lightColor.withValues(alpha: alpha),
          base,
        );
        effectiveBg = blendedMean;
        candidateBgs
          ..clear()
          ..addAll(<Color>[blendedMean, blendedDark, blendedLight]);
        hasBusyImage = imageStats.isBusy && alpha >= 0.42;
      } else {
        // Conservative worst-case envelope before async pixel sampling completes.
        final blendedDark = Color.alphaBlend(
          const Color(0xff202422).withValues(alpha: alpha),
          base,
        );
        final blendedLight = Color.alphaBlend(
          const Color(0xfff4f6f5).withValues(alpha: alpha),
          base,
        );
        candidateBgs.addAll(<Color>[blendedDark, blendedLight]);
        hasBusyImage = alpha >= 0.55;
      }
    }

    double worstContrastAcrossBgs(Color fg) {
      var worst = double.infinity;
      for (final bg in candidateBgs) {
        final ratio = effectiveContrast(fg, bg);
        if (ratio < worst) worst = ratio;
      }
      return worst.isFinite ? worst : 1.0;
    }

    Color resolvedPartColor(CardPart p) {
      final spec = style.elements[p]!;
      final raw = spec.color != null
          ? Color(spec.color!)
          : (p == CardPart.title || p == CardPart.icon || p == CardPart.number)
          ? accent
          : (p == CardPart.note || p == CardPart.source || p == CardPart.count)
          ? ink.withValues(alpha: .66)
          : ink;
      return spec.opacity < 0.999
          ? raw.withValues(alpha: raw.a * spec.opacity)
          : raw;
    }

    final issues = <ReadabilityIssue>[];
    final suggestions = <String>{};

    // Inspect key visible text parts.
    final checks = <(CardPart part, String label, double requiredRatio)>[
      (CardPart.title, '科目标题', minLargeContrast),
      (CardPart.book, '作业本文字', minBodyContrast),
      (CardPart.detail, '作业内容', minBodyContrast),
      (CardPart.note, '备注文字', minLargeContrast),
      if (style.caption.trim().isNotEmpty)
        (CardPart.caption, '自定标语', minLargeContrast),
    ];

    var minRatio = 21.0;
    var primaryRatio = 21.0;

    for (final (part, label, req) in checks) {
      final spec = style.elements[part]!;
      if (!spec.visible) continue;
      final fg = resolvedPartColor(part);
      final ratio = worstContrastAcrossBgs(fg);
      if (ratio < minRatio) minRatio = ratio;
      if (part == CardPart.book || part == CardPart.detail) {
        if (ratio < primaryRatio) primaryRatio = ratio;
      }

      if (spec.opacity < 0.55) {
        issues.add(
          ReadabilityIssue(
            label: label,
            contrastRatio: ratio,
            requiredRatio: req,
            part: part,
            foreground: fg,
            message: '$label不透明度过低（${(spec.opacity * 100).round()}%），远距不易辨认',
          ),
        );
        suggestions.add('将「$label」不透明度提高至 80% 以上');
      } else if (ratio < req) {
        issues.add(
          ReadabilityIssue(
            label: label,
            contrastRatio: ratio,
            requiredRatio: req,
            part: part,
            foreground: fg,
            message:
                '$label与背景对比度偏低（${ratio.toStringAsFixed(1)}:1，建议 ≥ ${req.toStringAsFixed(1)}:1）',
          ),
        );
        if (spec.color != null) {
          suggestions.add('调整「$label」颜色或恢复默认高对比度文字色');
        } else if (part == CardPart.title && style.accent != null) {
          suggestions.add('加深或提亮卡片强调色，让科目标题更醒目');
        } else {
          suggestions.add('调整卡片底色与文字明暗反差，保证教室后排清晰可读');
        }
      }
    }

    if (hasImage && style.texture >= 0.45) {
      if (hasBusyImage || minRatio < minBodyContrast) {
        issues.add(
          ReadabilityIssue(
            label: '背景图片',
            contrastRatio: minRatio,
            requiredRatio: minBodyContrast,
            message:
                '背景图片浓度较高（${(style.texture * 100).round()}%），花纹或亮暗反差会干扰看字',
          ),
        );
        suggestions.add('将「背景浓度」降至 25% 以下，保留底色遮罩提升清晰度');
      }
    }

    if (minRatio == 21.0 && primaryRatio == 21.0) {
      minRatio = worstContrastAcrossBgs(ink);
      primaryRatio = minRatio;
    }

    late final ReadabilityLevel level;
    if (minRatio < 3.0 ||
        primaryRatio < 3.2 ||
        (hasBusyImage && minRatio < 3.8)) {
      level = ReadabilityLevel.poor;
    } else if (issues.isNotEmpty || minRatio < minBodyContrast) {
      level = ReadabilityLevel.warning;
    } else if (minRatio >= excellentContrast) {
      level = ReadabilityLevel.excellent;
    } else {
      level = ReadabilityLevel.good;
    }

    if (! (level == ReadabilityLevel.excellent || level == ReadabilityLevel.good) &&
        suggestions.isEmpty) {
      suggestions.add('点击「一键优化配色」自动修复对比度与背景浓度');
    }

    return CardReadabilityReport(
      level: level,
      minContrastRatio: minRatio,
      primaryContrastRatio: primaryRatio,
      issues: List.unmodifiable(issues),
      suggestions: List.unmodifiable(suggestions),
      effectiveBackground: effectiveBg,
      hasBusyImage: hasBusyImage,
    );
  }

  /// Async evaluation that also samples custom background image pixels.
  static Future<CardReadabilityReport> evaluateAsync({
    required CardStyle style,
    required SubjectConfig subject,
    required ZuoyetieTokens tokens,
    BubbleThemeSpec? bubbleTheme,
  }) async {
    final stats = style.image != null && style.texture > 0.01
        ? await sampleImageStats(style.image)
        : null;
    return evaluate(
      style: style,
      subject: subject,
      tokens: tokens,
      bubbleTheme: bubbleTheme,
      imageStats: stats,
    );
  }

  /// One-click safe readability auto-fix: lowers overly strong background image
  /// texture, raises faint text opacity, and clears or replaces low-contrast
  /// custom text/accent overrides while preserving layout & stickers.
  static CardStyle autoFix({
    required CardStyle style,
    required SubjectConfig subject,
    required ZuoyetieTokens tokens,
    BubbleThemeSpec? bubbleTheme,
    ImageLuminanceStats? imageStats,
  }) {
    var next = style;

    // 1. Cap custom photo texture so the base fill acts as a clean readable veil.
    if (next.image != null && next.texture > 0.24) {
      next = next.change('texture', 0.22);
    }

    final base = next.fill == null
        ? (tokens.isDark ? const Color(0xff1d2927) : Colors.white)
        : Color(next.fill!);
    final isDarkCard = base.computeLuminance() < 0.38;
    final highContrastInk = isDarkCard ? 0xFFF4F7F5 : 0xFF172620;
    final highContrastAccent = isDarkCard ? 0xFF8BE2B6 : 0xFF006D40;

    // 2. Fix low-contrast custom accent if it clashes with card fill.
    final activeAccent = next.accent == null
        ? tokens.accent(subject)
        : Color(next.accent!);
    if (effectiveContrast(activeAccent, base) < minLargeContrast) {
      next = next.change('accent', highContrastAccent);
    }

    // 3. Fix low-opacity or low-contrast custom text parts.
    for (final part in const <CardPart>[
      CardPart.title,
      CardPart.book,
      CardPart.detail,
      CardPart.lesson,
      CardPart.note,
      CardPart.caption,
      CardPart.count,
      CardPart.source,
      CardPart.number,
    ]) {
      final spec = next.elements[part]!;
      if (!spec.visible) continue;
      if (spec.opacity < 0.85) {
        next = next.change('opacity', 0.95, part: part);
      }
      if (spec.color != null) {
        final req = (part == CardPart.book || part == CardPart.detail)
            ? minBodyContrast
            : minLargeContrast;
        if (effectiveContrast(Color(spec.color!), base) < req) {
          next = next.change(
            'color',
            part == CardPart.title ? highContrastAccent : highContrastInk,
            part: part,
          );
        }
      }
    }

    // 4. Verify; if custom fill itself made everything murky with theme/ink, clear fill.
    final check = evaluate(
      style: next,
      subject: subject,
      tokens: tokens,
      bubbleTheme: bubbleTheme,
      imageStats: imageStats,
    );
    if (!check.passed && next.fill != null) {
      next = next.change('fill', null);
    }

    return next;
  }
}
