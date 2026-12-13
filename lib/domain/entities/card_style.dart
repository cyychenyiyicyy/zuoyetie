import 'dart:convert';
import 'dart:typed_data';

/// x and width are fractions of the inner width. y and size are in em.
/// The homework row repeats for every item so added work remains visible.
enum CardPart {
  sticker('主题插画', 1, 0, .15, 1.88, false),
  icon('图标', 0, 0, .11, 1.76, false),
  title('科目', .28, .14, .49, 1.22, false),
  count('数量', .82, .48, .18, .78, false),
  caption('自定文字', .5, 2.22, .8, .84, false),
  number('序号', 0, .1, .072, .8, true),
  book('作业本', .15, 0, .36, 1, true),
  detail('内容', 1, 0, .5, 1, true),
  lesson('课时名', .96, 1.52, .90, .88, true),
  due('截止时间', .26, 2.91, .63, .78, true),
  source('来源', 1, 2.91, .24, .72, true),
  note('备注', .96, 4.25, .90, .84, true);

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
    this.locked = false,
    this.rotation = 0,
  });
  final double x, y, width, size, opacity;
  final int align, layer;
  final bool visible, bold, locked;
  final double rotation;
  final int? color;

  static int defaultAlign(CardPart p) => switch (p) {
    CardPart.count || CardPart.source || CardPart.due => 1,
    CardPart.number => 2,
    _ => 0,
  };

  factory PartStyle.read(CardPart part, dynamic json) {
    final m = json is Map ? json : const <String, dynamic>{};
    return PartStyle(
      _limit(m['x'], 0, 1, part.x),
      _limit(m['y'], 0, 16, part.y),
      _limit(m['width'], .05, 1, part.width),
      _limit(m['size'], .5, 6, part.size),
      visible: m['visible'] != false,
      locked: m['locked'] == true,
      rotation: _limit(m['rotation'], -180, 180, 0),
      bold: m['bold'] is bool
          ? m['bold'] as bool
          : [CardPart.title, CardPart.book, CardPart.count].contains(part),
      align: _limit(m['align'], 0, 2, defaultAlign(part).toDouble()).round(),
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
    'locked': locked,
    'rotation': rotation,
  };
}

/// A photo is embedded locally. Built-ins store only their theme key.
/// x/y describe the remaining travel inside the card after sizing.
class CardSticker {
  static const maxCount = 16;
  final Uint8List? bytes;
  final String? asset;
  final double x, y, scale, rotation, opacity;
  final bool visible, locked, themeArt;
  const CardSticker._(
    this.bytes,
    this.asset,
    this.x,
    this.y,
    this.scale,
    this.rotation,
    this.opacity, [
    this.visible = true,
    this.locked = false,
    this.themeArt = false,
  ]);

  factory CardSticker.photo(Uint8List data) =>
      CardSticker._(data, null, .97, .92, .16, 0, 1);
  factory CardSticker.builtin(String key) =>
      CardSticker._(null, key, .97, .92, .16, 0, 1);

  CardSticker move({
    double? x,
    double? y,
    double? scale,
    double? rotation,
    double? opacity,
    bool? visible,
    bool? locked,
    bool? themeArt,
  }) => CardSticker._(
    bytes,
    asset,
    _limit(x, 0, 1, this.x),
    _limit(y, 0, 1, this.y),
    _limit(scale, .06, .8, this.scale),
    _limit(rotation, -180, 180, this.rotation),
    _limit(opacity, .05, 1, this.opacity),
    visible ?? this.visible,
    locked ?? this.locked,
    themeArt ?? this.themeArt,
  );

  static CardSticker? read(dynamic value) {
    if (value is! Map) return null;
    final data = value['png'];
    final key = value['asset'];
    final CardSticker sticker;
    if (data is String && data.length <= 1000000) {
      try {
        final bytes = base64Decode(data);
        if (bytes.length < 24 ||
            ByteData.sublistView(bytes).getUint32(0) != 0x89504e47) {
          return null;
        }
        final header = ByteData.sublistView(bytes);
        if (header.getUint32(16) > 512 || header.getUint32(20) > 512) {
          return null;
        }
        sticker = CardSticker.photo(bytes);
      } on FormatException {
        return null;
      }
    } else if (key is String && RegExp(r'^[a-z]{1,24}$').hasMatch(key)) {
      sticker = CardSticker.builtin(key);
    } else {
      return null;
    }
    return sticker.move(
      x: _limit(value['x'], 0, 1, sticker.x),
      y: _limit(value['y'], 0, 1, sticker.y),
      scale: _limit(value['scale'], .06, .8, sticker.scale),
      rotation: _limit(value['rotation'], -180, 180, 0),
      opacity: _limit(value['opacity'], .05, 1, 1),
      visible: value['visible'] != false,
      locked: value['locked'] == true,
      themeArt: value['themeArt'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    if (bytes != null) 'png': base64Encode(bytes!),
    if (asset != null) 'asset': asset,
    'x': x,
    'y': y,
    'scale': scale,
    'rotation': rotation,
    'opacity': opacity,
    'visible': visible,
    'locked': locked,
    'themeArt': themeArt,
  };
}

/// All entry points, including imported backups, go through the same bounds.
class CardStyle {
  CardStyle.fromJson(dynamic raw) {
    final m = raw is Map ? raw : const <String, dynamic>{};
    final parts = m['parts'];
    final layers = m['stickers'];
    stickers = layers is List
        ? List.unmodifiable(
            layers
                .take(CardSticker.maxCount)
                .map(CardSticker.read)
                .whereType<CardSticker>(),
          )
        : const [];

    elements = {
      for (final p in CardPart.values)
        p: PartStyle.read(p, parts is Map ? parts[p.name] : null),
    };
    radius = _limit(m['radius'], 0, 48, 20);
    border = _limit(m['border'], 0, 6, .8);
    shadow = _limit(m['shadow'], 0, 30, 16);
    padding = _limit(m['padding'], .2, 2, 1.04);
    gap = _limit(m['gap'], 0, 3, 1.26);
    texture = _limit(m['texture'], 0, 1, .125);
    heading = _limit(m['heading'], 0, 18, 2.72);
    divider = m['divider'] != false;
    reserveSpace = m['reserveSpace'] != false;
    stripe = m['stripe'] == true;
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
  late final bool divider, stripe, reserveSpace;
  late final int? fill, accent;
  late final String caption;
  Uint8List? image;
  late List<CardSticker> stickers;

  // Convert the old fixed header art only when the studio opens. Marking
  // the old slot invisible prevents deleted stickers reappearing on reopen.
  CardStyle editableTheme(String? theme, {bool replace = false}) {
    final old = elements[CardPart.sticker]!;
    if (!replace && (!old.visible || theme == null)) return this;
    final layers = stickers.where((v) => !v.themeArt).toList();
    if (theme != null && layers.length < CardSticker.maxCount) {
      final art = stickers.where((v) => v.themeArt).firstOrNull;
      layers.insert(
        0,
        CardSticker.builtin(theme).move(
          themeArt: true,
          x: art?.x ?? old.x,
          y: art?.y ?? old.y / 12,
          scale: art?.scale ?? old.size * .065,
          opacity: art?.opacity ?? old.opacity,
          rotation: art?.rotation ?? old.rotation,
          visible: art?.visible,
          locked: art?.locked,
        ),
      );
    }
    return change(
      'visible',
      false,
      part: CardPart.sticker,
    ).withStickers(layers);
  }

  /// Restore type flow and alignment while preserving the artwork, visibility
  /// and typography selected by the teacher.
  CardStyle autoLayout() {
    final json = toJson(withImage: false);
    json['parts'] = {
      for (final p in CardPart.values)
        p.name: {
          ...elements[p]!.toJson(),
          'x': p.x,
          'y': p.y,
          'width': p.width,
          'align': PartStyle.defaultAlign(p),
          'rotation': 0.0,
        },
    };
    return CardStyle.fromJson(json)
      ..image = image
      ..stickers = stickers;
  }

  CardStyle withStickers(Iterable<CardSticker> next) =>
      CardStyle.fromJson(toJson(withImage: false))
        ..image = image
        ..stickers = List.unmodifiable(next.take(CardSticker.maxCount));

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
    'reserveSpace': reserveSpace,
    'stripe': stripe,
    'fill': fill,
    'accent': accent,
    'caption': caption,
    if (stickers.isNotEmpty && withImage)
      'stickers': [for (final layer in stickers) layer.toJson()],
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
    return CardStyle.fromJson(json)
      ..image = image
      ..stickers = stickers;
  }
}
