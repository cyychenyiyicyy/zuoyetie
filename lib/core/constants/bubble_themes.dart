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

  String get stickerAssetPath => 'assets/stickers/$id.png';

  Widget texture(double opacity) => Opacity(
    opacity: opacity,
    child: CustomPaint(painter: _BubbleTexture(this), size: Size.infinite),
  );

  Widget sticker([double opacity = 1, int? cacheSize]) => Image.asset(
    stickerAssetPath,
    fit: BoxFit.contain,
    cacheWidth: cacheSize,
    opacity: opacity < 0.999 ? AlwaysStoppedAnimation<double>(opacity) : null,
    filterQuality: FilterQuality.medium,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) => const Icon(Icons.auto_awesome_rounded),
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

/// Draws the subtle translucent floating-bubble texture for themed cards.
/// Built-in stickers themselves are rendered from transparent PNG assets in
/// `assets/stickers/<id>.png`.
class _BubbleTexture extends CustomPainter {
  _BubbleTexture(this.spec);
  final BubbleThemeSpec spec;

  @override
  void paint(Canvas c, Size size) {
    if (size.isEmpty) return;
    final i = kBubbleThemes.indexOf(spec);
    if (i < 0) return;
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
    final paint = Paint();
    void oval(double x, double y, double w, double h, Color color) {
      c.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: w, height: h),
        paint..color = color,
      );
    }

    c.save();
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
  }

  @override
  bool shouldRepaint(_BubbleTexture oldDelegate) => spec != oldDelegate.spec;
}
