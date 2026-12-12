import 'dart:convert';
import 'dart:typed_data';

/// x and width are fractions of the inner width. y and size are in em.
/// The homework row repeats for every item so added work remains visible.
enum CardPart {
  sticker('贴纸', .99, 1.55, .18, 4, false),
  icon('图标', 0, 0, .1, 1.85, false),
  title('科目', .255, .1, .49, 1.23, false),
  count('数量', 1, .25, .19, .8, false),
  caption('自定文字', .5, 2, .8, .84, false),
  number('序号', 0, .12, .08, .81, true),
  book('作业本', .17, 0, .38, 1, true),
  detail('内容', .95, 0, .46, 1, true),
  lesson('课时名', .65, 1.52, .84, .88, true),
  due('截止时间', .17, 2.91, .36, .8, true),
  source('来源', .88, 2.91, .36, .78, true),
  note('备注', .67, 4.25, .85, .85, true);

  const CardPart(this.label, this.x, this.y, this.width, this.size, this.row);
  final String label;
  final double x, y, width, size;
  final bool row;
}

double _limit(dynamic value, double min, double max, double fallback) =>
    value is num && value.isFinite
    ? value.toDouble().clamp(min, max)
    : fallback;
int? _color(dynamic v) =>
    v is int && v >= 0 && v <= 0xffffffff ? v | 0xff000000 : null;

class PartStyle {
  const PartStyle(
    this.x,
    this.y,
    this.width,
    this.size, {
    this.visible = true,
    this.bold = false,
    this.color,
    this.align = 0,
    this.opacity = 1,
    this.layer = 0,
  });
  final double x, y, width, size, opacity;
  final int align, layer;
  final bool visible, bold;
  final int? color;

  factory PartStyle.read(CardPart part, dynamic json) {
    final m = json is Map ? json : const <String, dynamic>{};
    return PartStyle(
      _limit(m['x'], 0, 1, part.x),
      _limit(m['y'], 0, 16, part.y),
      _limit(m['width'], .05, 1, part.width),
      _limit(m['size'], .5, 6, part.size),
      visible: m['visible'] != false,
      bold: m['bold'] is bool
          ? m['bold'] as bool
          : [CardPart.title, CardPart.book, CardPart.count].contains(part),
      align: _limit(
        m['align'],
        0,
        2,
        [
              CardPart.count,
              CardPart.number,
              CardPart.due,
              CardPart.source,
            ].contains(part)
            ? 2
            : 0,
      ).round(),
      opacity: _limit(m['opacity'], .1, 1, 1),
      color: _color(m['color']),
      layer: _limit(m['layer'], 0, 12, part.index.toDouble()).round(),
    );
  }
  Map<String, dynamic> toJson() => {
    'x': x,
    'y': y,
    'size': size,
    'width': width,
    'visible': visible,
    'bold': bold,
    'align': align,
    'color': color,
    'opacity': opacity,
    'layer': layer,
  };
}

/// All entry points, including imported backups, go through the same bounds.
class CardStyle {
  CardStyle.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    final parts = m['parts'];
    elements = {
      for (final p in CardPart.values)
        p: PartStyle.read(p, parts is Map ? parts[p.name] : null),
    };
    radius = _limit(m['radius'], 0, 48, 24);
    border = _limit(m['border'], 0, 6, 1);
    shadow = _limit(m['shadow'], 0, 30, 12);
    padding = _limit(m['padding'], .2, 2, .9);
    gap = _limit(m['gap'], 0, 3, .62);
    texture = _limit(m['texture'], 0, 1, .32);
    heading = _limit(m['heading'], 0, 18, 2.4);
    divider = m['divider'] != false;
    stripe = m['stripe'] != false;
    fill = _color(m['fill']);
    accent = _color(m['accent']);
    caption = (m['caption'] ?? '').toString().split('\n').first;
    final encoded = m['image'];
    if (encoded is String && encoded.length <= 2400000) {
      try {
        image = base64Decode(encoded);
      } on FormatException {
        image = null;
      }
    }
  }
  late final Map<CardPart, PartStyle> elements;
  late final double radius, border, shadow, padding, gap, texture, heading;
  late final bool divider, stripe;
  late final int? fill, accent;
  late final String caption;
  Uint8List? image;

  Map<String, dynamic> toJson({bool withImage = true}) => {
    'parts': {for (final e in elements.entries) e.key.name: e.value.toJson()},
    'radius': radius,
    'border': border,
    'shadow': shadow,
    'padding': padding,
    'gap': gap,
    'texture': texture,
    'heading': heading,
    'divider': divider,
    'stripe': stripe,
    'fill': fill,
    'accent': accent,
    'caption': caption,
    if (withImage && image != null) 'image': base64Encode(image!),
  };

  CardStyle change(String key, dynamic value, {CardPart? part}) {
    final json = toJson(withImage: false);
    if (part == null) {
      json[key] = value;
    } else {
      json['parts'] = {
        for (final e in elements.entries)
          e.key.name: {...e.value.toJson(), if (e.key == part) key: value},
      };
    }
    return CardStyle.fromJson(json)..image = image;
  }
}
