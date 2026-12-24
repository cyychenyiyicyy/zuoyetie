import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../core/theme/zuoyetie_tokens.dart';

/// Shared style & asset resolvers allowing plugins to create completely
/// free-form visual designs on board cards, pages, and modals safely.
class PluginStyleUtils {
  const PluginStyleUtils._();

  static const int _maxInlineImageBytes = 2 * 1024 * 1024;

  static Color? parseColor(dynamic raw, ZuoyetieTokens t) {
    if (raw == null) return null;
    if (raw is int) return Color(raw);
    if (raw is! String) return null;
    final s = raw.trim();
    if (s.isEmpty) return null;

    // Semantic design tokens
    switch (s) {
      case 'transparent':
        return Colors.transparent;
      case 'white':
        return Colors.white;
      case 'black':
        return Colors.black;
      case 'primary':
        return t.primary;
      case 'onPrimary':
        return t.onPrimary;
      case 'primaryContainer':
        return t.primaryContainer;
      case 'onPrimaryContainer':
        return t.onPrimaryContainer;
      case 'secondary':
        return t.onSecondaryContainer;
      case 'secondaryContainer':
        return t.secondaryContainer;
      case 'onSecondaryContainer':
        return t.onSecondaryContainer;
      case 'tertiary':
        return t.onTertiaryContainer;
      case 'tertiaryContainer':
        return t.tertiaryContainer;
      case 'onTertiaryContainer':
        return t.onTertiaryContainer;
      case 'error':
        return t.error;
      case 'errorContainer':
        return t.errorContainer;
      case 'onErrorContainer':
        return t.onErrorContainer;
      case 'surface':
        return t.surface;
      case 'surfaceContainer':
        return t.surfaceContainer;
      case 'surfaceContainerLow':
        return t.surfaceContainerLow;
      case 'surfaceContainerHigh':
        return t.surfaceContainerHigh;
      case 'surfaceContainerHighest':
        return t.surfaceContainerHighest;
      case 'onSurface':
        return t.onSurface;
      case 'onSurfaceVariant':
        return t.onSurfaceVariant;
      case 'outline':
        return t.outline;
      case 'outlineVariant':
        return t.outlineVariant;
    }

    // Hex: #RGB, #RRGGBB, #AARRGGBB
    if (s.startsWith('#')) {
      final hex = s.substring(1);
      if (hex.length == 3 && RegExp(r'^[0-9a-fA-F]{3}$').hasMatch(hex)) {
        final expanded =
            'ff${hex[0]}${hex[0]}${hex[1]}${hex[1]}${hex[2]}${hex[2]}';
        return Color(int.parse(expanded, radix: 16));
      }
      if (hex.length == 6 && RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) {
        return Color(int.parse('ff$hex', radix: 16));
      }
      if (hex.length == 8 && RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(hex)) {
        return Color(int.parse(hex, radix: 16));
      }
      return null;
    }

    // rgb(r, g, b) / rgba(r, g, b, a)
    final rgbMatch = RegExp(
      r'^rgba?\(\s*(\d{1,3})\s*,\s*(\d{1,3})\s*,\s*(\d{1,3})(?:\s*,\s*([0-9]*\.?[0-9]+))?\s*\)$',
      caseSensitive: false,
    ).firstMatch(s);
    if (rgbMatch != null) {
      final r = int.parse(rgbMatch.group(1)!).clamp(0, 255);
      final g = int.parse(rgbMatch.group(2)!).clamp(0, 255);
      final b = int.parse(rgbMatch.group(3)!).clamp(0, 255);
      final a = rgbMatch.group(4) != null
          ? (double.tryParse(rgbMatch.group(4)!) ?? 1.0).clamp(0.0, 1.0)
          : 1.0;
      return Color.fromRGBO(r, g, b, a);
    }
    return null;
  }

  static double? parseDouble(
    dynamic raw, {
    double min = -4096,
    double max = 4096,
  }) {
    if (raw is num && raw.isFinite) {
      return raw.toDouble().clamp(min, max);
    }
    if (raw is String) {
      final parsed = double.tryParse(raw.trim());
      if (parsed != null && parsed.isFinite) {
        return parsed.clamp(min, max);
      }
    }
    return null;
  }

  static EdgeInsets parseEdgeInsets(
    dynamic raw, {
    EdgeInsets fallback = EdgeInsets.zero,
    double max = 80,
  }) {
    if (raw == null) return fallback;
    final single = parseDouble(raw, min: 0, max: max);
    if (single != null) return EdgeInsets.all(single);
    if (raw is List) {
      final nums = raw
          .map((e) => parseDouble(e, min: 0, max: max))
          .whereType<double>()
          .toList();
      if (nums.length == 1) return EdgeInsets.all(nums[0]);
      if (nums.length == 2) {
        return EdgeInsets.symmetric(horizontal: nums[0], vertical: nums[1]);
      }
      if (nums.length >= 4) {
        return EdgeInsets.fromLTRB(nums[0], nums[1], nums[2], nums[3]);
      }
    }
    if (raw is Map) {
      final all = parseDouble(raw['all'], min: 0, max: max);
      final h = parseDouble(raw['horizontal'] ?? raw['h'], min: 0, max: max);
      final v = parseDouble(raw['vertical'] ?? raw['v'], min: 0, max: max);
      final l =
          parseDouble(raw['left'] ?? raw['l'], min: 0, max: max) ??
          h ??
          all ??
          fallback.left;
      final top =
          parseDouble(raw['top'] ?? raw['t'], min: 0, max: max) ??
          v ??
          all ??
          fallback.top;
      final r =
          parseDouble(raw['right'] ?? raw['r'], min: 0, max: max) ??
          h ??
          all ??
          fallback.right;
      final b =
          parseDouble(raw['bottom'] ?? raw['b'], min: 0, max: max) ??
          v ??
          all ??
          fallback.bottom;
      return EdgeInsets.fromLTRB(l, top, r, b);
    }
    return fallback;
  }

  static BorderRadius parseBorderRadius(
    dynamic raw, {
    double fallback = 0,
    double max = 999,
  }) {
    if (raw == null) return BorderRadius.circular(fallback);
    final single = parseDouble(raw, min: 0, max: max);
    if (single != null) return BorderRadius.circular(single);
    if (raw is List && raw.length >= 4) {
      final tl = parseDouble(raw[0], min: 0, max: max) ?? fallback;
      final tr = parseDouble(raw[1], min: 0, max: max) ?? fallback;
      final br = parseDouble(raw[2], min: 0, max: max) ?? fallback;
      final bl = parseDouble(raw[3], min: 0, max: max) ?? fallback;
      return BorderRadius.only(
        topLeft: Radius.circular(tl),
        topRight: Radius.circular(tr),
        bottomRight: Radius.circular(br),
        bottomLeft: Radius.circular(bl),
      );
    }
    return BorderRadius.circular(fallback);
  }

  static Gradient? parseGradient(
    dynamic rawGradient,
    ZuoyetieTokens t, {
    double angleDeg = 135,
    bool radial = false,
  }) {
    List<dynamic>? rawColors;
    List<double>? stops;
    var isRadial = radial;
    Alignment? explicitBegin;
    Alignment? explicitEnd;
    Alignment? explicitCenter;
    var radialRadius = 0.9;
    var resolvedAngle = angleDeg;

    if (rawGradient is List) {
      rawColors = rawGradient;
    } else if (rawGradient is Map) {
      final rawC = rawGradient['colors'];
      if (rawC is List) rawColors = rawC;
      final typeStr = (rawGradient['type'] ?? '').toString().trim().toLowerCase();
      if (typeStr == 'radial' || rawGradient['radial'] == true) {
        isRadial = true;
      }
      final mapAngle = parseDouble(rawGradient['angle'], min: -360, max: 360);
      if (mapAngle != null) resolvedAngle = mapAngle;
      if (rawGradient['begin'] != null) {
        explicitBegin = parseAlignment(
          rawGradient['begin'],
          fallback: Alignment.topLeft,
        );
      }
      if (rawGradient['end'] != null) {
        explicitEnd = parseAlignment(
          rawGradient['end'],
          fallback: Alignment.bottomRight,
        );
      }
      if (rawGradient['center'] != null) {
        explicitCenter = parseAlignment(
          rawGradient['center'],
          fallback: Alignment.center,
        );
      }
      final mapRadius = parseDouble(rawGradient['radius'], min: 0.1, max: 3.0);
      if (mapRadius != null) radialRadius = mapRadius;
      if (rawGradient['stops'] is List) {
        final parsedStops = <double>[
          for (final s in rawGradient['stops'] as List)
            if (parseDouble(s, min: 0, max: 1) != null)
              parseDouble(s, min: 0, max: 1)!,
        ];
        if (parsedStops.length >= 2) stops = parsedStops;
      }
    }

    if (rawColors == null || rawColors.length < 2) return null;
    final colors = <Color>[];
    for (final c in rawColors.take(12)) {
      final parsed = parseColor(c, t);
      if (parsed != null) colors.add(parsed);
    }
    if (colors.length < 2) return null;
    final validStops = (stops != null && stops.length == colors.length)
        ? stops
        : null;
    if (isRadial) {
      return RadialGradient(
        center: explicitCenter ?? Alignment.center,
        radius: radialRadius,
        colors: colors,
        stops: validStops,
      );
    }
    if (explicitBegin != null || explicitEnd != null) {
      return LinearGradient(
        begin: explicitBegin ?? Alignment.topLeft,
        end: explicitEnd ?? Alignment.bottomRight,
        colors: colors,
        stops: validStops,
      );
    }
    final rad = resolvedAngle * math.pi / 180.0;
    final dx = math.cos(rad);
    final dy = math.sin(rad);
    return LinearGradient(
      begin: Alignment(-dx, -dy),
      end: Alignment(dx, dy),
      colors: colors,
      stops: validStops,
    );
  }

  static Alignment parseAlignment(
    dynamic raw, {
    Alignment fallback = Alignment.centerLeft,
  }) {
    return switch ((raw ?? '').toString().trim()) {
      'topLeft' => Alignment.topLeft,
      'topCenter' => Alignment.topCenter,
      'topRight' => Alignment.topRight,
      'centerLeft' => Alignment.centerLeft,
      'center' => Alignment.center,
      'centerRight' => Alignment.centerRight,
      'bottomLeft' => Alignment.bottomLeft,
      'bottomCenter' => Alignment.bottomCenter,
      'bottomRight' => Alignment.bottomRight,
      _ => fallback,
    };
  }

  static MainAxisAlignment parseMainAxisAlignment(
    dynamic raw, {
    MainAxisAlignment fallback = MainAxisAlignment.start,
  }) {
    return switch ((raw ?? '').toString().trim()) {
      'start' => MainAxisAlignment.start,
      'center' => MainAxisAlignment.center,
      'end' => MainAxisAlignment.end,
      'spaceBetween' || 'between' => MainAxisAlignment.spaceBetween,
      'spaceAround' || 'around' => MainAxisAlignment.spaceAround,
      'spaceEvenly' || 'evenly' => MainAxisAlignment.spaceEvenly,
      _ => fallback,
    };
  }

  static CrossAxisAlignment parseCrossAxisAlignment(
    dynamic raw, {
    CrossAxisAlignment fallback = CrossAxisAlignment.stretch,
  }) {
    return switch ((raw ?? '').toString().trim()) {
      'start' => CrossAxisAlignment.start,
      'center' => CrossAxisAlignment.center,
      'end' => CrossAxisAlignment.end,
      'stretch' => CrossAxisAlignment.stretch,
      _ => fallback,
    };
  }

  static BoxFit parseBoxFit(dynamic raw, {BoxFit fallback = BoxFit.cover}) {
    return switch ((raw ?? '').toString().trim()) {
      'contain' => BoxFit.contain,
      'fill' => BoxFit.fill,
      'fitWidth' => BoxFit.fitWidth,
      'fitHeight' => BoxFit.fitHeight,
      'none' => BoxFit.none,
      'cover' => BoxFit.cover,
      _ => fallback,
    };
  }

  static FontWeight parseFontWeight(
    dynamic raw, {
    bool bold = false,
    FontWeight fallback = FontWeight.w500,
  }) {
    if (raw is int) {
      final idx = ((raw / 100).round() - 1).clamp(0, FontWeight.values.length - 1);
      return FontWeight.values[idx];
    }
    if (raw is String) {
      switch (raw.trim().toLowerCase()) {
        case 'thin' || '100':
          return FontWeight.w100;
        case 'extralight' || '200':
          return FontWeight.w200;
        case 'light' || '300':
          return FontWeight.w300;
        case 'normal' || 'regular' || '400':
          return FontWeight.w400;
        case 'medium' || '500':
          return FontWeight.w500;
        case 'semibold' || '600':
          return FontWeight.w600;
        case 'bold' || '700':
          return FontWeight.w700;
        case 'extrabold' || '800':
          return FontWeight.w800;
        case 'black' || '900':
          return FontWeight.w900;
      }
    }
    return bold ? FontWeight.w700 : fallback;
  }

  static TextAlign parseTextAlign(dynamic raw) {
    return switch ((raw ?? '').toString().trim().toLowerCase()) {
      'center' => TextAlign.center,
      'right' || 'end' => TextAlign.right,
      'justify' => TextAlign.justify,
      _ => TextAlign.left,
    };
  }

  /// Safely resolves an inline base64 data URI image OR a local file image
  /// strictly contained inside [pluginSourceDir] (blocking path traversal).
  static ImageProvider? resolveImage(String? rawSrc, String? pluginSourceDir) {
    final src = (rawSrc ?? '').trim();
    if (src.isEmpty) return null;

    if (src.startsWith('data:image/')) {
      final m = RegExp(
        r'^data:image/(png|jpeg|jpg|webp|gif);base64,(.+)$',
        caseSensitive: false,
      ).firstMatch(src);
      if (m == null) return null;
      try {
        final bytes = base64Decode(m.group(2)!.replaceAll(RegExp(r'\s+'), ''));
        if (bytes.isEmpty || bytes.length > _maxInlineImageBytes) return null;
        return MemoryImage(bytes);
      } catch (_) {
        return null;
      }
    }

    if (kIsWeb || pluginSourceDir == null || pluginSourceDir.trim().isEmpty) {
      return null;
    }
    if (src.startsWith('/') ||
        src.startsWith('\\') ||
        src.contains('..') ||
        src.contains(':')) {
      return null;
    }
    try {
      final root = p.canonicalize(pluginSourceDir);
      final target = p.canonicalize(p.join(root, src));
      if (!p.isWithin(root, target)) return null;
      final file = File(target);
      if (!file.existsSync()) return null;
      return FileImage(file);
    } catch (_) {
      return null;
    }
  }

  /// Builds a rich [BoxDecoration] from arbitrary plugin style properties.
  static BoxDecoration buildBoxDecoration(
    Map<String, dynamic> style,
    ZuoyetieTokens t, {
    Color? defaultBackground,
    Color? defaultBorderColor,
    double defaultBorderWidth = 0,
    double defaultRadius = 0,
    String? pluginSourceDir,
  }) {
    final gradient = parseGradient(
      style['gradient'],
      t,
      angleDeg: parseDouble(style['gradientAngle'], min: -360, max: 360) ?? 135,
      radial: style['gradientRadial'] == true,
    );
    final bgColor = gradient == null
        ? (parseColor(style['background'] ?? style['bg'] ?? style['color'], t) ??
              defaultBackground)
        : null;
    final borderColor =
        parseColor(style['borderColor'], t) ?? defaultBorderColor;
    final borderWidth =
        parseDouble(style['borderWidth'], min: 0, max: 16) ??
        (style.containsKey('borderColor') ? 1.0 : defaultBorderWidth);
    final radius = parseBorderRadius(
      style['radius'] ?? style['borderRadius'],
      fallback: defaultRadius,
    );
    final shadows = <BoxShadow>[];
    final rawShadow = style['shadow'];
    void addShadowMap(Map<dynamic, dynamic> m) {
      final blur = parseDouble(m['blur'] ?? m['blurRadius'], min: 0, max: 64) ?? 0;
      final spread = parseDouble(m['spread'] ?? m['spreadRadius'], min: -16, max: 32) ?? 0;
      if (blur <= 0 && spread <= 0) return;
      final color =
          parseColor(m['color'], t) ??
          Colors.black.withValues(alpha: t.isDark ? 0.34 : 0.14);
      final dx = parseDouble(m['dx'] ?? m['offsetX'], min: -32, max: 32) ?? 0;
      final dy = parseDouble(m['dy'] ?? m['offsetY'], min: -32, max: 32) ?? 4;
      shadows.add(
        BoxShadow(
          color: color,
          blurRadius: blur,
          spreadRadius: spread,
          offset: Offset(dx, dy),
        ),
      );
    }
    if (rawShadow is Map) {
      addShadowMap(rawShadow);
    } else if (rawShadow is List) {
      for (final item in rawShadow.take(4)) {
        if (item is Map) addShadowMap(item);
      }
    }
    final shadowBlur = parseDouble(style['shadowBlur'], min: 0, max: 64) ?? 0;
    if (shadows.isEmpty && shadowBlur > 0) {
      final shadowColor =
          parseColor(style['shadowColor'], t) ??
          Colors.black.withValues(alpha: t.isDark ? 0.34 : 0.14);
      final shadowOffsetX =
          parseDouble(style['shadowOffsetX'], min: -32, max: 32) ?? 0;
      final shadowOffsetY =
          parseDouble(style['shadowOffsetY'], min: -32, max: 32) ?? 4;
      shadows.add(
        BoxShadow(
          color: shadowColor,
          blurRadius: shadowBlur,
          offset: Offset(shadowOffsetX, shadowOffsetY),
        ),
      );
    }

    final imgProvider = resolveImage(
      style['backgroundImage']?.toString(),
      pluginSourceDir,
    );
    final imgOpacity =
        parseDouble(style['backgroundOpacity'], min: 0, max: 1) ?? 1.0;

    return BoxDecoration(
      color: bgColor,
      gradient: gradient,
      borderRadius: radius,
      border: borderColor != null && borderWidth > 0
          ? Border.all(color: borderColor, width: borderWidth)
          : null,
      boxShadow: shadows.isNotEmpty ? shadows : null,
      image: imgProvider != null
          ? DecorationImage(
              image: imgProvider,
              fit: parseBoxFit(style['backgroundFit']),
              opacity: imgOpacity,
            )
          : null,
    );
  }
}
