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
    final t = pack.builtIn
        ? ZuoyetieTokens.byId(pack.id)
        : ZuoyetieTokens.fromPack(pack);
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
              fontFamily: pack.font,
              fontFamilyFallback: ZuoyetieTokens.cjkFontFallback,
              bodyColor: t.onSurface,
              displayColor: t.onSurface,
            );

    final isFestive = t.isChristmas;
    const warmBorder = Color(0xFFE2CEB4);
    const warmGold = Color(0xFFD9B266);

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
        color: t.outlineVariant.withValues(alpha: isFestive ? .65 : .5),
        thickness: 1,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 350),
        decoration: BoxDecoration(
          color: t.inverseSurface,
          borderRadius: BorderRadius.circular(10),
          border: isFestive
              ? Border.all(color: warmGold.withValues(alpha: 0.7), width: 1.0)
              : null,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: t.surfaceContainerLow,
        selectedColor: t.primaryContainer,
        side: BorderSide(
          color: isFestive
              ? warmBorder
              : t.outlineVariant.withValues(alpha: .65),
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
          side: isFestive
              ? BorderSide(color: warmGold.withValues(alpha: 0.55), width: 1.1)
              : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              pack.number('chrome', 'buttonRadius', isFestive ? 16 : 14),
            ),
          ),
        ),
      ),
      outlinedButtonTheme: isFestive
          ? OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                backgroundColor: t.surfaceContainerLow,
                foregroundColor: t.onSurface,
                side: const BorderSide(color: warmBorder, width: 1.3),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            )
          : null,
      textButtonTheme: isFestive
          ? TextButtonThemeData(
              style: TextButton.styleFrom(
                foregroundColor: t.primary,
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
          borderRadius: BorderRadius.circular(isFestive ? 22 : 20),
          side: BorderSide(
            color: isFestive
                ? warmBorder
                : t.outlineVariant.withValues(alpha: 0.7),
            width: isFestive ? 1.25 : 1.0,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shadowColor: isFestive
            ? const Color(0xFF7B4A28).withValues(alpha: 0.16)
            : Colors.black.withValues(alpha: t.isDark ? 0.34 : 0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            pack.number('chrome', 'dialogRadius', 28),
          ),
          side: BorderSide(
            color: isFestive
                ? warmBorder
                : t.outlineVariant.withValues(alpha: t.isDark ? 0.65 : 0.8),
            width: isFestive ? 1.5 : 1.0,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: t.inverseSurface,
        contentTextStyle: TextStyle(color: t.inverseOnSurface, fontSize: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: isFestive
              ? BorderSide(color: warmGold.withValues(alpha: 0.6), width: 1.2)
              : BorderSide.none,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isFestive ? t.surfaceContainerLow : t.surfaceContainer,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(
            pack.number('chrome', 'inputRadius', 14),
          ),
          borderSide: BorderSide(
            color: isFestive ? warmBorder : t.outlineVariant,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(
            pack.number('chrome', 'inputRadius', 14),
          ),
          borderSide: BorderSide(
            color: isFestive ? warmBorder : t.outlineVariant,
          ),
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
