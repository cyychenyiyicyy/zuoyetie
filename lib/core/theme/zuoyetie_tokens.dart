import 'package:material_ui/material_ui.dart';

import '../utils/detail_parser.dart';

/// Exact MD3 design tokens for Winter (冬日初雪), Light (白板), and Dark (黑板).
class ZuoyetieTokens extends ThemeExtension<ZuoyetieTokens> {
  const ZuoyetieTokens({
    required this.themeId,
    required this.isDark,
    required this.surface,
    required this.surfaceContainerLow,
    required this.surfaceContainer,
    required this.surfaceContainerHigh,
    required this.surfaceContainerHighest,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
    required this.tertiaryContainer,
    required this.onTertiaryContainer,
    required this.error,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.outline,
    required this.outlineVariant,
    required this.inverseSurface,
    required this.inverseOnSurface,
    required this.scrim,
    required this.stateLayer,
    required this.stateLayerStrong,
    required this.dueToday,
    required this.dueNight,
    required this.dueTomorrow,
    required this.dueLater,
    required this.dueCustom,
  });

  final String themeId;
  final bool isDark;
  final Color surface;
  final Color surfaceContainerLow;
  final Color surfaceContainer;
  final Color surfaceContainerHigh;
  final Color surfaceContainerHighest;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color secondaryContainer;
  final Color onSecondaryContainer;
  final Color tertiaryContainer;
  final Color onTertiaryContainer;
  final Color error;
  final Color errorContainer;
  final Color onErrorContainer;
  final Color outline;
  final Color outlineVariant;
  final Color inverseSurface;
  final Color inverseOnSurface;
  final Color scrim;
  final Color stateLayer;
  final Color stateLayerStrong;
  final Color dueToday;
  final Color dueNight;
  final Color dueTomorrow;
  final Color dueLater;
  final Color dueCustom;

  bool get isWinter => themeId == 'winter';

  Color dueColor(DueUrgency urgency) {
    return switch (urgency) {
      DueUrgency.none => Colors.transparent,
      DueUrgency.today => dueToday,
      DueUrgency.night => dueNight,
      DueUrgency.tomorrow => dueTomorrow,
      DueUrgency.later => dueLater,
      DueUrgency.custom => dueCustom,
    };
  }

  /// Responsive classroom screen scale matching yitie's `screenScale(w)`.
  static double screenScaleForWidth(double width) {
    if (width >= 3000) return 2.0;
    if (width >= 1600) return 1.5;
    if (width >= 1200) return 1.3;
    if (width >= 840) return 1.15;
    return 1.0;
  }

  static const Curve emphasizedCurve = Cubic(0.2, 0.0, 0.0, 1.0);
  static const Curve emphasizedDecelCurve = Cubic(0.05, 0.7, 0.1, 1.0);
  static const Duration fastDuration = Duration(milliseconds: 140);
  static const Duration standardDuration = Duration(milliseconds: 240);
  static const Duration slowDuration = Duration(milliseconds: 420);

  static const List<String> cjkFontFallback = <String>[
    'HarmonyOS Sans SC',
    'MiSans',
    'Source Han Sans SC',
    'Noto Sans CJK SC',
    'Noto Sans SC',
    'Microsoft YaHei UI',
    'Microsoft YaHei',
    'PingFang SC',
    'sans-serif',
  ];

  static const StrutStyle cjkStrut = StrutStyle(
    height: 1.45,
    forceStrutHeight: false,
  );

  static const ZuoyetieTokens dark = ZuoyetieTokens(
    themeId: 'dark',
    isDark: true,
    surface: Color.fromRGBO(16, 20, 16, 1),
    surfaceContainerLow: Color.fromRGBO(24, 29, 25, 1),
    surfaceContainer: Color.fromRGBO(28, 33, 29, 1),
    surfaceContainerHigh: Color.fromRGBO(39, 43, 39, 1),
    surfaceContainerHighest: Color.fromRGBO(49, 54, 49, 1),
    onSurface: Color.fromRGBO(224, 228, 222, 1),
    onSurfaceVariant: Color.fromRGBO(191, 201, 191, 1),
    primary: Color.fromRGBO(126, 219, 174, 1),
    onPrimary: Color.fromRGBO(0, 57, 30, 1),
    primaryContainer: Color.fromRGBO(0, 82, 46, 1),
    onPrimaryContainer: Color.fromRGBO(156, 248, 200, 1),
    secondaryContainer: Color.fromRGBO(55, 75, 62, 1),
    onSecondaryContainer: Color.fromRGBO(210, 232, 217, 1),
    tertiaryContainer: Color.fromRGBO(37, 76, 88, 1),
    onTertiaryContainer: Color.fromRGBO(193, 233, 247, 1),
    error: Color.fromRGBO(255, 180, 171, 1),
    errorContainer: Color.fromRGBO(147, 0, 10, 1),
    onErrorContainer: Color.fromRGBO(255, 218, 214, 1),
    outline: Color.fromRGBO(137, 147, 138, 1),
    outlineVariant: Color.fromRGBO(63, 73, 65, 1),
    inverseSurface: Color.fromRGBO(224, 228, 222, 1),
    inverseOnSurface: Color.fromRGBO(45, 50, 45, 1),
    scrim: Color.fromRGBO(0, 0, 0, 0.62),
    stateLayer: Color.fromRGBO(224, 228, 222, 0.08),
    stateLayerStrong: Color.fromRGBO(224, 228, 222, 0.16),
    dueToday: Color.fromRGBO(255, 138, 128, 1),
    dueNight: Color.fromRGBO(255, 179, 71, 1),
    dueTomorrow: Color.fromRGBO(255, 196, 87, 1),
    dueLater: Color.fromRGBO(120, 212, 160, 1),
    dueCustom: Color.fromRGBO(165, 205, 219, 1),
  );

  static const ZuoyetieTokens light = ZuoyetieTokens(
    themeId: 'light',
    isDark: false,
    surface: Color.fromRGBO(245, 251, 244, 1),
    surfaceContainerLow: Color.fromRGBO(239, 245, 238, 1),
    surfaceContainer: Color.fromRGBO(233, 239, 233, 1),
    surfaceContainerHigh: Color.fromRGBO(227, 233, 227, 1),
    surfaceContainerHighest: Color.fromRGBO(221, 227, 221, 1),
    onSurface: Color.fromRGBO(23, 29, 25, 1),
    onSurfaceVariant: Color.fromRGBO(63, 73, 65, 1),
    primary: Color.fromRGBO(0, 109, 64, 1),
    onPrimary: Color.fromRGBO(255, 255, 255, 1),
    primaryContainer: Color.fromRGBO(156, 248, 200, 1),
    onPrimaryContainer: Color.fromRGBO(0, 33, 15, 1),
    secondaryContainer: Color.fromRGBO(210, 232, 217, 1),
    onSecondaryContainer: Color.fromRGBO(11, 31, 21, 1),
    tertiaryContainer: Color.fromRGBO(193, 233, 247, 1),
    onTertiaryContainer: Color.fromRGBO(0, 31, 41, 1),
    error: Color.fromRGBO(186, 26, 26, 1),
    errorContainer: Color.fromRGBO(255, 218, 214, 1),
    onErrorContainer: Color.fromRGBO(65, 0, 1, 1),
    outline: Color.fromRGBO(111, 121, 112, 1),
    outlineVariant: Color.fromRGBO(191, 201, 191, 1),
    inverseSurface: Color.fromRGBO(44, 50, 45, 1),
    inverseOnSurface: Color.fromRGBO(237, 242, 236, 1),
    scrim: Color.fromRGBO(0, 0, 0, 0.40),
    stateLayer: Color.fromRGBO(23, 29, 25, 0.08),
    stateLayerStrong: Color.fromRGBO(23, 29, 25, 0.16),
    dueToday: Color.fromRGBO(183, 38, 28, 1),
    dueNight: Color.fromRGBO(179, 98, 0, 1),
    dueTomorrow: Color.fromRGBO(146, 64, 14, 1),
    dueLater: Color.fromRGBO(27, 94, 32, 1),
    dueCustom: Color.fromRGBO(10, 53, 65, 1),
  );

  static const ZuoyetieTokens winter = ZuoyetieTokens(
    themeId: 'winter',
    isDark: false,
    surface: Color.fromRGBO(228, 240, 251, 1),
    surfaceContainerLow: Color.fromRGBO(247, 251, 255, 1),
    surfaceContainer: Color.fromRGBO(239, 246, 253, 1),
    surfaceContainerHigh: Color.fromRGBO(226, 238, 249, 1),
    surfaceContainerHighest: Color.fromRGBO(213, 230, 246, 1),
    onSurface: Color.fromRGBO(20, 38, 58, 1),
    onSurfaceVariant: Color.fromRGBO(70, 100, 128, 1),
    primary: Color.fromRGBO(24, 110, 176, 1),
    onPrimary: Color.fromRGBO(255, 255, 255, 1),
    primaryContainer: Color.fromRGBO(206, 235, 255, 1),
    onPrimaryContainer: Color.fromRGBO(10, 47, 79, 1),
    secondaryContainer: Color.fromRGBO(214, 232, 248, 1),
    onSecondaryContainer: Color.fromRGBO(20, 46, 68, 1),
    tertiaryContainer: Color.fromRGBO(220, 236, 244, 1),
    onTertiaryContainer: Color.fromRGBO(18, 52, 66, 1),
    error: Color.fromRGBO(194, 45, 45, 1),
    errorContainer: Color.fromRGBO(255, 221, 218, 1),
    onErrorContainer: Color.fromRGBO(74, 8, 10, 1),
    outline: Color.fromRGBO(116, 145, 172, 1),
    outlineVariant: Color.fromRGBO(186, 210, 232, 1),
    inverseSurface: Color.fromRGBO(30, 48, 66, 1),
    inverseOnSurface: Color.fromRGBO(240, 247, 255, 1),
    scrim: Color.fromRGBO(14, 32, 52, 0.42),
    stateLayer: Color.fromRGBO(24, 74, 118, 0.08),
    stateLayerStrong: Color.fromRGBO(24, 74, 118, 0.16),
    dueToday: Color.fromRGBO(183, 38, 28, 1),
    dueNight: Color.fromRGBO(179, 98, 0, 1),
    dueTomorrow: Color.fromRGBO(146, 64, 14, 1),
    dueLater: Color.fromRGBO(27, 94, 32, 1),
    dueCustom: Color.fromRGBO(10, 53, 65, 1),
  );

  static ZuoyetieTokens of(BuildContext context) {
    return Theme.of(context).extension<ZuoyetieTokens>() ?? winter;
  }

  static ZuoyetieTokens byId(String id) {
    return switch (id) {
      'dark' => dark,
      'light' => light,
      _ => winter,
    };
  }

  @override
  ZuoyetieTokens copyWith({String? themeId}) => this;

  @override
  ZuoyetieTokens lerp(ThemeExtension<ZuoyetieTokens>? other, double t) {
    if (other is! ZuoyetieTokens) return this;
    return t < 0.5 ? this : other;
  }
}
