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

  String get textureAsset => 'assets/bg-tex/tex-$id.webp';
  String get stickerAsset => 'assets/bg-tex/sticker-$id.webp';

  Color bgForTheme(String themeId) =>
      (themeId == 'dark' || themeId == 'christmas') ? darkBg : lightBg;
}

/// Exact 20 card bubble themes migrated from projects/yitie.
const List<BubbleThemeSpec> kBubbleThemes = <BubbleThemeSpec>[
  // Animal (9)
  BubbleThemeSpec(id: 'mint', name: '薄荷', mascotName: '橘猫', series: BubbleSeries.animal, lightBg: Color(0xFFE9F6E0), darkBg: Color(0xFF1B271B)),
  BubbleThemeSpec(id: 'milk', name: '奶油', mascotName: '奶油熊', series: BubbleSeries.animal, lightBg: Color(0xFFF8EFDD), darkBg: Color(0xFF2A241A)),
  BubbleThemeSpec(id: 'sakura', name: '樱粉', mascotName: '小兔', series: BubbleSeries.animal, lightBg: Color(0xFFFDE9EF), darkBg: Color(0xFF2B1F24)),
  BubbleThemeSpec(id: 'peach', name: '蜜桃', mascotName: '小狐狸', series: BubbleSeries.animal, lightBg: Color(0xFFFDEEE3), darkBg: Color(0xFF2A1F1A)),
  BubbleThemeSpec(id: 'ocean', name: '海盐', mascotName: '小企鹅', series: BubbleSeries.animal, lightBg: Color(0xFFE3F3F4), darkBg: Color(0xFF1B2627)),
  BubbleThemeSpec(id: 'grape', name: '葡萄', mascotName: '小猫头鹰', series: BubbleSeries.animal, lightBg: Color(0xFFF0EAFB), darkBg: Color(0xFF211C2B)),
  BubbleThemeSpec(id: 'matcha', name: '抹茶', mascotName: '抱竹熊猫', series: BubbleSeries.animal, lightBg: Color(0xFFEEF4DC), darkBg: Color(0xFF1E2417)),
  BubbleThemeSpec(id: 'elephant', name: '云象', mascotName: '小象', series: BubbleSeries.animal, lightBg: Color(0xFFEAF0F7), darkBg: Color(0xFF1C222B)),
  BubbleThemeSpec(id: 'corgi', name: '柯基', mascotName: '柯基', series: BubbleSeries.animal, lightBg: Color(0xFFFFF2DF), darkBg: Color(0xFF2A2118)),
  // Food (5)
  BubbleThemeSpec(id: 'lemon', name: '柠檬', mascotName: '小太阳', series: BubbleSeries.food, lightBg: Color(0xFFFCF5D5), darkBg: Color(0xFF2A2718)),
  BubbleThemeSpec(id: 'berry', name: '草莓', mascotName: '草莓', series: BubbleSeries.food, lightBg: Color(0xFFFFE9EC), darkBg: Color(0xFF2A1B1E)),
  BubbleThemeSpec(id: 'cocoa', name: '可可', mascotName: '可可杯', series: BubbleSeries.food, lightBg: Color(0xFFF4E9DF), darkBg: Color(0xFF261F19)),
  BubbleThemeSpec(id: 'soda', name: '汽水', mascotName: '汽水杯', series: BubbleSeries.food, lightBg: Color(0xFFE3F6F7), darkBg: Color(0xFF192628)),
  BubbleThemeSpec(id: 'candy', name: '糖果', mascotName: '糖果', series: BubbleSeries.food, lightBg: Color(0xFFFBE7F6), darkBg: Color(0xFF291B26)),
  // Sky (3)
  BubbleThemeSpec(id: 'sky', name: '晴空', mascotName: '打盹云', series: BubbleSeries.sky, lightBg: Color(0xFFE6F2FB), darkBg: Color(0xFF1B232B)),
  BubbleThemeSpec(id: 'night', name: '夜空', mascotName: '月牙猫', series: BubbleSeries.sky, lightBg: Color(0xFFE8EBF9), darkBg: Color(0xFF1C1F2B)),
  BubbleThemeSpec(id: 'aurora', name: '极光', mascotName: '流星', series: BubbleSeries.sky, lightBg: Color(0xFFE6F7EF), darkBg: Color(0xFF18251F)),
  // Plant (3)
  BubbleThemeSpec(id: 'mushroom', name: '蘑菇', mascotName: '蘑菇', series: BubbleSeries.plant, lightBg: Color(0xFFFDF0E5), darkBg: Color(0xFF2A201A)),
  BubbleThemeSpec(id: 'cactus', name: '仙人掌', mascotName: '仙人掌', series: BubbleSeries.plant, lightBg: Color(0xFFEAF5E3), darkBg: Color(0xFF1E2718)),
  BubbleThemeSpec(id: 'clover', name: '四叶草', mascotName: '四叶草', series: BubbleSeries.plant, lightBg: Color(0xFFE9F7E6), darkBg: Color(0xFF1B271A)),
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
