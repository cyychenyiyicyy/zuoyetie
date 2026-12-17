import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'zuoyetie_tokens.dart';

class AppTheme {
  const AppTheme._();

  static final Map<String, ThemeData> _cache = <String, ThemeData>{};

  static ThemeData build(String themeId) {
    final t = ZuoyetieTokens.byId(themeId);
    final cached = _cache[t.themeId];
    if (cached != null) return cached;
    final scheme = ColorScheme(
      brightness: t.isDark ? Brightness.dark : Brightness.light,
      primary: t.primary,
      onPrimary: t.onPrimary,
      primaryContainer: t.primaryContainer,
      onPrimaryContainer: t.onPrimaryContainer,
      secondary: t.primary,
      onSecondary: t.onPrimary,
      secondaryContainer: t.secondaryContainer,
      onSecondaryContainer: t.onSecondaryContainer,
      tertiary: t.primary,
      onTertiary: t.onPrimary,
      tertiaryContainer: t.tertiaryContainer,
      onTertiaryContainer: t.onTertiaryContainer,
      error: t.error,
      onError: t.isDark ? const Color(0xFF690005) : Colors.white,
      errorContainer: t.errorContainer,
      onErrorContainer: t.onErrorContainer,
      surface: t.surface,
      onSurface: t.onSurface,
      onSurfaceVariant: t.onSurfaceVariant,
      outline: t.outline,
      outlineVariant: t.outlineVariant,
      shadow: Colors.black,
      scrim: t.scrim,
      inverseSurface: t.inverseSurface,
      onInverseSurface: t.inverseOnSurface,
      inversePrimary: t.primary,
      surfaceContainerLowest: t.surface,
      surfaceContainerLow: t.surfaceContainerLow,
      surfaceContainer: t.surfaceContainer,
      surfaceContainerHigh: t.surfaceContainerHigh,
      surfaceContainerHighest: t.surfaceContainerHighest,
    );

    final baseText =
        (t.isDark ? Typography.whiteMountainView : Typography.blackMountainView)
            .apply(
              fontFamilyFallback: ZuoyetieTokens.cjkFontFallback,
              bodyColor: t.onSurface,
              displayColor: t.onSurface,
            );

    final isComic = t.isChristmas;
    const comicInk = Color(0xFF233042);

    final theme = ThemeData(
      fontFamily: kIsWeb ? 'Noto Sans CJK SC' : null,
      useMaterial3: true,
      // Use lightweight ripple instead of InkSparkle fragment shaders so
      // button taps stay instant on software-rendered Linux/UOS and iGPUs.
      splashFactory: InkRipple.splashFactory,
      colorScheme: scheme,
      scaffoldBackgroundColor: t.surface,
      textTheme: baseText,
      dividerTheme: DividerThemeData(
        color: t.outlineVariant.withValues(alpha: isComic ? .75 : .5),
        thickness: isComic ? 1.4 : 1,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 350),
        decoration: BoxDecoration(
          color: t.inverseSurface,
          borderRadius: BorderRadius.circular(10),
          border: isComic
              ? Border.all(color: const Color(0xFFFFD166), width: 1.4)
              : null,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: t.surfaceContainerLow,
        selectedColor: t.primaryContainer,
        side: BorderSide(
          color: isComic ? comicInk : t.outlineVariant.withValues(alpha: .65),
          width: isComic ? 1.6 : 1.0,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          textStyle: isComic
              ? const TextStyle(fontWeight: FontWeight.w800)
              : null,
          side: isComic
              ? const BorderSide(color: comicInk, width: 2.0)
              : null,
          elevation: isComic ? 0 : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(isComic ? 16 : 14),
          ),
        ),
      ),
      outlinedButtonTheme: isComic
          ? OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                backgroundColor: t.surfaceContainerLow,
                foregroundColor: comicInk,
                textStyle: const TextStyle(fontWeight: FontWeight.w800),
                side: const BorderSide(color: comicInk, width: 1.9),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            )
          : null,
      textButtonTheme: isComic
          ? TextButtonThemeData(
              style: TextButton.styleFrom(
                foregroundColor: t.primary,
                textStyle: const TextStyle(fontWeight: FontWeight.w800),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            )
          : null,
      cardTheme: CardThemeData(
        color: t.surfaceContainerLow,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(isComic ? 22 : 20),
          side: BorderSide(
            color: isComic
                ? comicInk
                : t.outlineVariant.withValues(alpha: 0.7),
            width: isComic ? 2.0 : 1.0,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: isComic ? 0 : 2,
        shadowColor: Colors.black.withValues(alpha: t.isDark ? 0.34 : 0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(
            color: isComic
                ? comicInk
                : t.outlineVariant.withValues(alpha: t.isDark ? 0.65 : 0.8),
            width: isComic ? 2.4 : 1.0,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: t.inverseSurface,
        contentTextStyle: TextStyle(color: t.inverseOnSurface, fontSize: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: isComic
              ? const BorderSide(color: Color(0xFFFFD166), width: 1.6)
              : BorderSide.none,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isComic ? t.surfaceContainerLow : t.surfaceContainer,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: isComic ? comicInk : t.outlineVariant,
            width: isComic ? 1.6 : 1.0,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: isComic ? comicInk.withValues(alpha: 0.75) : t.outlineVariant,
            width: isComic ? 1.6 : 1.0,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: t.primary, width: isComic ? 2.2 : 1.8),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[t],
    );
    _cache[t.themeId] = theme;
    return theme;
  }
}
