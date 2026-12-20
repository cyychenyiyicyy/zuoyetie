import 'package:material_ui/material_ui.dart';

enum BubbleSeries {
  all('all', '全部'),
  animal('animal', '动物'),
  food('food', '食物'),
  sky('sky', '天空'),
  plant('plant', '植物');

  const BubbleSeries(this.id, this.label);
  final String id;
  final String label;
}

class BubbleThemeSpec {
  const BubbleThemeSpec({
    required this.id,
    required this.name,
    required this.mascotName,
    required this.series,
    required this.lightBg,
    required this.darkBg,
  });

  final String id;
  final String name;
  final String mascotName;
  final BubbleSeries series;
  final Color lightBg;
  final Color darkBg;

  Widget texture(double opacity) => Opacity(
    opacity: opacity,
    child: CustomPaint(painter: _BubbleArt(this, false), size: Size.infinite),
  );
  Widget sticker([double opacity = 1]) => Opacity(
    opacity: opacity,
    child: CustomPaint(painter: _BubbleArt(this, true), size: Size.infinite),
  );
  Color bgForTheme(String themeId) => themeId == 'dark' ? darkBg : lightBg;
}

/// Exact 20 card bubble themes migrated from projects/yitie.
const List<BubbleThemeSpec> kBubbleThemes = <BubbleThemeSpec>[
  // Animal (9)
  BubbleThemeSpec(
    id: 'mint',
    name: '薄荷',
    mascotName: '橘猫',
    series: BubbleSeries.animal,
    lightBg: Color(0xFFE9F6E0),
    darkBg: Color(0xFF1B271B),
  ),
  BubbleThemeSpec(
    id: 'milk',
    name: '奶油',
    mascotName: '奶油熊',
    series: BubbleSeries.animal,
    lightBg: Color(0xFFF8EFDD),
    darkBg: Color(0xFF2A241A),
  ),
  BubbleThemeSpec(
    id: 'sakura',
    name: '樱粉',
    mascotName: '小兔',
    series: BubbleSeries.animal,
    lightBg: Color(0xFFFDE9EF),
    darkBg: Color(0xFF2B1F24),
  ),
  BubbleThemeSpec(
    id: 'peach',
    name: '蜜桃',
    mascotName: '小狐狸',
    series: BubbleSeries.animal,
    lightBg: Color(0xFFFDEEE3),
    darkBg: Color(0xFF2A1F1A),
  ),
  BubbleThemeSpec(
    id: 'ocean',
    name: '海盐',
    mascotName: '小企鹅',
    series: BubbleSeries.animal,
    lightBg: Color(0xFFE3F3F4),
    darkBg: Color(0xFF1B2627),
  ),
  BubbleThemeSpec(
    id: 'grape',
    name: '葡萄',
    mascotName: '小猫头鹰',
    series: BubbleSeries.animal,
    lightBg: Color(0xFFF0EAFB),
    darkBg: Color(0xFF211C2B),
  ),
  BubbleThemeSpec(
    id: 'matcha',
    name: '抹茶',
    mascotName: '抱竹熊猫',
    series: BubbleSeries.animal,
    lightBg: Color(0xFFEEF4DC),
    darkBg: Color(0xFF1E2417),
  ),
  BubbleThemeSpec(
    id: 'elephant',
    name: '云象',
    mascotName: '小象',
    series: BubbleSeries.animal,
    lightBg: Color(0xFFEAF0F7),
    darkBg: Color(0xFF1C222B),
  ),
  BubbleThemeSpec(
    id: 'corgi',
    name: '柯基',
    mascotName: '柯基',
    series: BubbleSeries.animal,
    lightBg: Color(0xFFFFF2DF),
    darkBg: Color(0xFF2A2118),
  ),
  // Food (5)
  BubbleThemeSpec(
    id: 'lemon',
    name: '柠檬',
    mascotName: '小太阳',
    series: BubbleSeries.food,
    lightBg: Color(0xFFFCF5D5),
    darkBg: Color(0xFF2A2718),
  ),
  BubbleThemeSpec(
    id: 'berry',
    name: '草莓',
    mascotName: '草莓',
    series: BubbleSeries.food,
    lightBg: Color(0xFFFFE9EC),
    darkBg: Color(0xFF2A1B1E),
  ),
  BubbleThemeSpec(
    id: 'cocoa',
    name: '可可',
    mascotName: '可可杯',
    series: BubbleSeries.food,
    lightBg: Color(0xFFF4E9DF),
    darkBg: Color(0xFF261F19),
  ),
  BubbleThemeSpec(
    id: 'soda',
    name: '汽水',
    mascotName: '汽水杯',
    series: BubbleSeries.food,
    lightBg: Color(0xFFE3F6F7),
    darkBg: Color(0xFF192628),
  ),
  BubbleThemeSpec(
    id: 'candy',
    name: '糖果',
    mascotName: '糖果',
    series: BubbleSeries.food,
    lightBg: Color(0xFFFBE7F6),
    darkBg: Color(0xFF291B26),
  ),
  // Sky (3)
  BubbleThemeSpec(
    id: 'sky',
    name: '晴空',
    mascotName: '打盹云',
    series: BubbleSeries.sky,
    lightBg: Color(0xFFE6F2FB),
    darkBg: Color(0xFF1B232B),
  ),
  BubbleThemeSpec(
    id: 'night',
    name: '夜空',
    mascotName: '月牙猫',
    series: BubbleSeries.sky,
    lightBg: Color(0xFFE8EBF9),
    darkBg: Color(0xFF1C1F2B),
  ),
  BubbleThemeSpec(
    id: 'aurora',
    name: '极光',
    mascotName: '流星',
    series: BubbleSeries.sky,
    lightBg: Color(0xFFE6F7EF),
    darkBg: Color(0xFF18251F),
  ),
  // Plant (3)
  BubbleThemeSpec(
    id: 'mushroom',
    name: '蘑菇',
    mascotName: '蘑菇',
    series: BubbleSeries.plant,
    lightBg: Color(0xFFFDF0E5),
    darkBg: Color(0xFF2A201A),
  ),
  BubbleThemeSpec(
    id: 'cactus',
    name: '仙人掌',
    mascotName: '仙人掌',
    series: BubbleSeries.plant,
    lightBg: Color(0xFFEAF5E3),
    darkBg: Color(0xFF1E2718),
  ),
  BubbleThemeSpec(
    id: 'clover',
    name: '四叶草',
    mascotName: '四叶草',
    series: BubbleSeries.plant,
    lightBg: Color(0xFFE9F7E6),
    darkBg: Color(0xFF1B271A),
  ),
];

final Map<String, BubbleThemeSpec> kBubbleThemeMap = <String, BubbleThemeSpec>{
  for (final t in kBubbleThemes) t.id: t,
};

/// Legacy Beta `art` -> `theme` migration mapping.
const Map<String, String> kLegacyBubbleThemeMap = <String, String>{
  'cat': 'mint',
  'photo-dog': 'mint',
  'fox': 'mint',
  'tiger': 'mint',
  'raccoon': 'mint',
  'hedgehog': 'mint',
  'dog': 'mint',
  'bear': 'milk',
  'photo-bear': 'milk',
  'panda': 'milk',
  'koala': 'milk',
  'seal': 'milk',
  'hamster': 'milk',
  'bunny': 'sakura',
  'photo-bunny': 'sakura',
  'photo-penguin': 'sky',
  'cloud': 'sky',
  'moon': 'night',
};

String? resolveBubbleThemeId(String? theme, String? legacyArt) {
  if (theme != null && kBubbleThemeMap.containsKey(theme)) {
    return theme;
  }
  if (legacyArt != null) {
    final mapped = kLegacyBubbleThemeMap[legacyArt];
    if (mapped != null && kBubbleThemeMap.containsKey(mapped)) {
      return mapped;
    }
  }
  return null;
}

// The 100-unit drawing space keeps badges crisp at card, picker and poster sizes.
class _BubbleArt extends CustomPainter {
  _BubbleArt(this.spec, this.badge);
  final BubbleThemeSpec spec;
  final bool badge;
  @override
  void paint(Canvas c, Size size) {
    if (size.isEmpty) return;
    final i = kBubbleThemes.indexOf(spec);
    const colors = [
      0xffec9952,
      0xffb17b51,
      0xffefaac1,
      0xffed8245,
      0xff4784a2,
      0xff937ac1,
      0xff465753,
      0xff87aaca,
      0xffdd934a,
      0xffffbf35,
      0xfff46672,
      0xffa97051,
      0xff61c3ce,
      0xffd888c0,
      0xff95c8ee,
      0xff8e90d4,
      0xff7bcbb0,
      0xffe57154,
      0xff5ca981,
      0xff6ac273,
    ];
    final hue = Color(colors[i]);
    const ink = Color(0xff473e43);
    final paint = Paint();
    void oval(double x, double y, double w, double h, Color color) {
      c.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: w, height: h),
        paint..color = color,
      );
    }

    void shape(Path path, Color color) =>
        c.drawPath(path, paint..color = color);
    c.save();
    if (!badge) {
      c.clipRect(Offset.zero & size);
      final unit = size.shortestSide;
      for (var n = 0; n < 16; n++) {
        final x = ((i * 19 + n * 71) % 101) / 100 * size.width;
        final y = ((i * 43 + n * 29) % 103) / 102 * size.height;
        final d = unit * (.09 + ((i + n * 7) % 8) * .065);
        oval(
          x,
          y,
          d,
          d,
          n.isEven
              ? hue.withValues(alpha: .17)
              : Colors.white.withValues(alpha: .53),
        );
        oval(
          x - d * .2,
          y - d * .25,
          d * .17,
          d * .11,
          Colors.white.withValues(alpha: .55),
        );
      }
      c.restore();
      return;
    }
    final scale = size.shortestSide / 100;
    c.translate(
      (size.width - 100 * scale) / 2,
      (size.height - 100 * scale) / 2,
    );
    c.scale(scale);
    oval(50, 89, 65, 8, ink.withValues(alpha: .11));
    const cream = Color(0xfffff8e8);
    final id = spec.id;
    if (spec.series == BubbleSeries.animal || id == 'night') {
      for (final sign in [-1, 1]) {
        final x = 50 + sign * 25.0;
        if (['mint', 'peach', 'corgi', 'night', 'grape'].contains(id)) {
          shape(
            Path()
              ..moveTo(x - sign * 18, 37)
              ..quadraticBezierTo(x + sign * 11, 0, x + sign * 10, 19)
              ..lineTo(x + sign * 10, 49)
              ..close(),
            hue,
          );
          oval(x + sign * 3, 29, 10, 12, const Color(0xffffc4aa));
        } else if (id != 'ocean') {
          final bunny = id == 'sakura';
          oval(
            x,
            bunny ? 25 : 39,
            id == 'elephant'
                ? 44
                : bunny
                ? 18
                : 29,
            bunny
                ? 48
                : id == 'elephant'
                ? 50
                : 30,
            hue,
          );
          oval(
            x,
            bunny ? 25 : 39,
            bunny ? 8 : 17,
            bunny ? 29 : 17,
            const Color(0xffffc4aa),
          );
        }
      }
      oval(50, 55, 76, 66, id == 'matcha' ? cream : hue);
      oval(50, 64, 54, 40, cream);
      if (id == 'mint' || id == 'corgi') oval(50, 42, 12, 32, cream);
      if (id == 'matcha' || id == 'grape') {
        for (final x in [35.0, 65.0]) {
          oval(x, 53, 22, 26, id == 'matcha' ? ink : cream);
        }
      }
      if (id == 'elephant') oval(50, 76, 15, 37, hue);
      if (id == 'ocean') oval(50, 64, 15, 9, Colors.orange);
    } else if (id == 'mushroom') {
      oval(50, 63, 40, 54, cream);
      oval(50, 34, 86, 40, hue);
      for (final x in [26.0, 50.0, 74.0]) {
        oval(x, x == 50 ? 25 : 36, 13, 12, cream);
      }
    } else if (id == 'clover') {
      for (final x in [32.0, 68.0]) {
        for (final y in [34.0, 68.0]) {
          oval(x, y, 45, 45, hue);
        }
      }
    } else if (id == 'sky') {
      oval(47, 41, 50, 52, hue);
      oval(50, 58, 92, 44, hue);
    } else if (id == 'soda' || id == 'cocoa') {
      oval(77, 52, 40, 38, hue);
      oval(77, 52, 24, 22, cream);
      shape(
        Path()
          ..moveTo(14, 24)
          ..lineTo(86, 24)
          ..lineTo(74, 85)
          ..lineTo(26, 85)
          ..close(),
        hue,
      );
      oval(50, 24, 72, 16, cream);
      oval(50, 24, 64, 11, hue);
    } else {
      if (id == 'candy') {
        for (final x in [14.0, 86.0]) {
          oval(x, 51, 25, 43, hue);
        }
      }
      if (id == 'aurora' || id == 'lemon') {
        for (var n = 0; n < 8; n++) {
          c.save();
          c.translate(50, 50);
          c.rotate(n * .7854);
          oval(0, -40, 10, 19, hue);
          c.restore();
        }
      }
      if (id == 'cactus') {
        oval(17, 51, 23, 38, hue);
        oval(84, 43, 22, 47, hue);
      }
      oval(50, 52, 66, 68, hue);
      if (id == 'berry' || id == 'cactus') {
        oval(41, 17, 28, 12, Colors.green);
        oval(60, 14, 21, 16, Colors.green);
      }
    }
    final eyeY = id == 'mushroom' ? 63.0 : 52.0;
    for (final sign in [-1, 1]) {
      final x = 50 + sign * (id == 'mushroom' ? 10.0 : 15.0);
      oval(x, eyeY, 7, 10, id == 'matcha' ? cream : ink);
      oval(x - 1, eyeY - 2, 2, 3, Colors.white);
      oval(x + sign * 4, eyeY + 9, 9, 5, const Color(0x99ff8790));
    }
    if (!['ocean', 'elephant'].contains(id)) {
      shape(
        Path()
          ..moveTo(44, eyeY + 8)
          ..quadraticBezierTo(50, eyeY + 18, 56, eyeY + 8)
          ..close(),
        ink,
      );
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_BubbleArt oldDelegate) =>
      spec != oldDelegate.spec || badge != oldDelegate.badge;
}
