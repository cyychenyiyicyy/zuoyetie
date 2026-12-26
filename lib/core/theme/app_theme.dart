import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import 'zuoyetie_tokens.dart';
import 'theme_pack.dart';

class AppTheme {
  const AppTheme._();

  static final _cache = Expando<ThemeData>();

  static ThemeData build(String themeId) =>
      forPack(ZuoyetieTokens.byId(themeId).pack);
  static ThemeData forPack(ThemePack pack) {
    final cached = _cache[pack];
    if (cached != null) return cached;
    final t = ZuoyetieTokens.fromPack(pack);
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
              fontFamily: pack.font ?? (kIsWeb ? 'Noto Sans CJK SC' : null),
              fontFamilyFallback: ZuoyetieTokens.cjkFontFallback,
              bodyColor: t.onSurface,
              displayColor: t.onSurface,
            );

    final theme = ThemeData(
      fontFamily: pack.font ?? (kIsWeb ? 'Noto Sans CJK SC' : null),
      useMaterial3: true,
      // Use lightweight ripple instead of InkSparkle fragment shaders so
      // button taps stay instant on software-rendered Linux/UOS and iGPUs.
      splashFactory: InkRipple.splashFactory,
      colorScheme: scheme,
      scaffoldBackgroundColor: t.surface,
      textTheme: baseText,
      dividerTheme: DividerThemeData(
        color: t.outlineVariant.withValues(alpha: .5),
        thickness: 1,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 350),
        decoration: BoxDecoration(
          color: t.inverseSurface,
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: t.surfaceContainerLow,
        selectedColor: t.primaryContainer,
        side: BorderSide(
          color: t.outlineVariant.withValues(alpha: .65),
          width: 1.1,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            pack.number('chrome', 'chipRadius', 13),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              pack.number('chrome', 'buttonRadius', 14),
            ),
          ),
        ),
      ),

      cardTheme: CardThemeData(
        color: t.surfaceContainerLow,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: t.outlineVariant.withValues(alpha: 0.7),
            width: 1.0,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shadowColor: Colors.black.withValues(alpha: t.isDark ? 0.34 : 0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            pack.number('chrome', 'dialogRadius', 28),
          ),
          side: BorderSide(
            color: t.outlineVariant.withValues(alpha: t.isDark ? 0.65 : 0.8),
            width: 1.0,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: t.inverseSurface,
        contentTextStyle: TextStyle(color: t.inverseOnSurface, fontSize: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide.none,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.surfaceContainer,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(
            pack.number('chrome', 'inputRadius', 14),
          ),
          borderSide: BorderSide(color: t.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(
            pack.number('chrome', 'inputRadius', 14),
          ),
          borderSide: BorderSide(color: t.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(
            pack.number('chrome', 'inputRadius', 14),
          ),
          borderSide: BorderSide(color: t.primary, width: 1.8),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[t],
    );
    _cache[pack] = theme;
    return theme;
  }
}
