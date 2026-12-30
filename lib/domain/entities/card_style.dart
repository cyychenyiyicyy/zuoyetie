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
  PartStyle copyWith({
    double? x,
    double? y,
    double? width,
    double? size,
    bool? visible,
    bool? bold,
    Object? color = _sentinel,
    int? align,
    double? opacity,
    int? layer,
    bool? locked,
    double? rotation,
  }) => PartStyle(
    _limit(x, 0, 1, this.x),
    _limit(y, 0, 16, this.y),
    _limit(width, .05, 1, this.width),
    _limit(size, .5, 6, this.size),
    visible: visible ?? this.visible,
    bold: bold ?? this.bold,
    color: identical(color, _sentinel) ? this.color : _color(color),
    align: _limit(align, 0, 2, this.align.toDouble()).round(),
    opacity: _limit(opacity, .1, 1, this.opacity),
    layer: _limit(layer, 0, 12, this.layer.toDouble()).round(),
    locked: locked ?? this.locked,
    rotation: _limit(rotation, -180, 180, this.rotation),
  );

  PartStyle withField(String key, dynamic value) => switch (key) {
    'x' => copyWith(x: value is num ? value.toDouble() : null),
    'y' => copyWith(y: value is num ? value.toDouble() : null),
    'width' => copyWith(width: value is num ? value.toDouble() : null),
    'size' => copyWith(size: value is num ? value.toDouble() : null),
    'visible' => copyWith(visible: value is bool ? value : value != false),
    'bold' => copyWith(bold: value is bool ? value : bold),
    'align' => copyWith(align: value is num ? value.round() : null),
    'color' => copyWith(color: value),
    'opacity' => copyWith(opacity: value is num ? value.toDouble() : null),
    'layer' => copyWith(layer: value is num ? value.round() : null),
    'locked' => copyWith(locked: value == true),
    'rotation' => copyWith(rotation: value is num ? value.toDouble() : null),
    _ => this,
  };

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

const Object _sentinel = Object();

/// A photo is embedded locally. Built-ins store only their theme key.
/// x/y describe the remaining travel inside the card after sizing.
class CardSticker {
  static const maxCount = 16;
  final Uint8List? bytes;
  final String? asset;
  final double x, y, scale, rotation, opacity;
  final bool visible, locked, themeArt;
  String? _encodedPng;
  CardSticker._(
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
    this._encodedPng,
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
    _encodedPng,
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
        sticker = CardSticker._(bytes, null, .97, .92, .16, 0, 1, true, false, false, data);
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
    if (bytes != null) 'png': _encodedPng ??= base64Encode(bytes!),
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
  static const int maxCaptionLength = 40;

  /// Validates PNG, JPEG, or WebP magic headers so malformed files never enter storage (L8).
  static bool isValidImageBytes(Uint8List bytes) {
    if (bytes.length < 12) return false;
    // PNG: 89 50 4E 47 0D 0A 1A 0A
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return true;
    }
    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return true;
    }
    // WebP: RIFF....WEBP
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true;
    }
    return false;
  }

  static String _sanitizeCaption(dynamic raw) {
    final line = (raw ?? '').toString().split('\n').first;
    return line.length > maxCaptionLength
        ? line.substring(0, maxCaptionLength)
        : line;
  }

  /// Built-in flexible school / holiday card style presets for Central Control (A2 / M13).
  static CardStyle? presetById(String presetId) {
    switch (presetId.trim()) {
      case 'classic_green':
        return defaultStyle
            .change('radius', 20.0)
            .change('stripe', true)
            .change('divider', true)
            .change('fill', 0xFFF7FBF8)
            .change('accent', 0xFF1F7A4C);
      case 'warm_paper':
        return defaultStyle
            .change('radius', 18.0)
            .change('stripe', false)
            .change('divider', true)
            .change('fill', 0xFFFFFBF2)
            .change('accent', 0xFFB06D22);
      case 'ocean_blue':
        return defaultStyle
            .change('radius', 22.0)
            .change('stripe', true)
            .change('divider', true)
            .change('fill', 0xFFF2F8FF)
            .change('accent', 0xFF1D62A6);
      case 'holiday_christmas':
        return defaultStyle
            .change('radius', 24.0)
            .change('stripe', true)
            .change('divider', true)
            .change('fill', 0xFFFFF7F4)
            .change('accent', 0xFFC62828)
            .change('caption', '节日快乐 · 认真完成作业');
      default:
        return null;
    }
  }

  static final CardStyle defaultStyle = CardStyle.fromJson(null);

  CardStyle._({
    required this.elements,
    required this.radius,
    required this.border,
    required this.shadow,
    required this.padding,
    required this.gap,
    required this.texture,
    required this.heading,
    required this.divider,
    required this.stripe,
    required this.reserveSpace,
    required this.fill,
    required this.accent,
    required this.caption,
    required this.image,
    required this.imageFile,
    required this.stickers,
  });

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
    radius = _limit(m['radius'], 0, 48, 13);
    border = _limit(m['border'], 0, 6, .8);
    shadow = _limit(m['shadow'], 0, 30, 5);
    padding = _limit(m['padding'], .2, 2, 1.04);
    gap = _limit(m['gap'], 0, 3, 1.26);
    texture = _limit(m['texture'], 0, 1, .125);
    heading = _limit(m['heading'], 0, 18, 2.72);
    divider = m['divider'] != false;
    reserveSpace = m['reserveSpace'] != false;
    stripe = m['stripe'] == true;
    fill = _color(m['fill']);
    accent = _color(m['accent']);
    caption = _sanitizeCaption(m['caption']);
    final rawFile = (m['imageFile'] ?? '').toString().trim();
    imageFile =
        rawFile.isNotEmpty &&
            !rawFile.contains('..') &&
            !rawFile.contains('/') &&
            !rawFile.contains('\\')
        ? rawFile
        : null;
    final encoded = m['image'];
    if (encoded is String && encoded.length <= 2400000) {
      try {
        final decoded = base64Decode(encoded);
        image = isValidImageBytes(decoded) ? decoded : null;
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
  String? imageFile;
  late List<CardSticker> stickers;

  CardStyle _copy({
    Map<CardPart, PartStyle>? elements,
    double? radius,
    double? border,
    double? shadow,
    double? padding,
    double? gap,
    double? texture,
    double? heading,
    bool? divider,
    bool? stripe,
    bool? reserveSpace,
    Object? fill = _sentinel,
    Object? accent = _sentinel,
    String? caption,
    Object? image = _sentinel,
    Object? imageFile = _sentinel,
    List<CardSticker>? stickers,
  }) => CardStyle._(
    elements: elements ?? this.elements,
    radius: _limit(radius, 0, 48, this.radius),
    border: _limit(border, 0, 6, this.border),
    shadow: _limit(shadow, 0, 30, this.shadow),
    padding: _limit(padding, .2, 2, this.padding),
    gap: _limit(gap, 0, 3, this.gap),
    texture: _limit(texture, 0, 1, this.texture),
    heading: _limit(heading, 0, 18, this.heading),
    divider: divider ?? this.divider,
    stripe: stripe ?? this.stripe,
    reserveSpace: reserveSpace ?? this.reserveSpace,
    fill: identical(fill, _sentinel) ? this.fill : _color(fill),
    accent: identical(accent, _sentinel) ? this.accent : _color(accent),
    caption: caption != null ? _sanitizeCaption(caption) : this.caption,
    image: identical(image, _sentinel) ? this.image : image as Uint8List?,
    imageFile: identical(imageFile, _sentinel)
        ? this.imageFile
        : imageFile as String?,
    stickers: stickers ?? this.stickers,
  );

  CardStyle withExternalizedImage({
    required Uint8List? bytes,
    required String? fileName,
  }) => _copy(image: bytes, imageFile: fileName);

  /// Tightens card padding, inter-item gap, and heading height for dense
  /// short-viewport layouts without altering theme fill, border, or stickers.
  CardStyle compactLayout({
    required double maxPadding,
    required double maxGap,
    required double maxHeading,
  }) => _copy(
    padding: padding < maxPadding ? padding : maxPadding,
    gap: gap < maxGap ? gap : maxGap,
    heading: heading < maxHeading ? heading : maxHeading,
  );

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
  CardStyle autoLayout() => _copy(
    elements: {
      for (final p in CardPart.values)
        p: elements[p]!.copyWith(
          x: p.x,
          y: p.y,
          width: p.width,
          align: PartStyle.defaultAlign(p),
          rotation: 0.0,
        ),
    },
  );

  CardStyle withStickers(Iterable<CardSticker> next) =>
      _copy(stickers: List.unmodifiable(next.take(CardSticker.maxCount)));

  /// Fast single-allocation batch update used during continuous part dragging.
  CardStyle placePart(
    CardPart part, {
    double? x,
    double? y,
    double? width,
  }) {
    final current = elements[part]!;
    final updated = current.copyWith(x: x, y: y, width: width);
    return _copy(elements: {...elements, part: updated});
  }

  Map<String, dynamic> toJson({
    bool withImage = true,
    bool externalizeImages = false,
  }) => {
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
    if (withImage && imageFile != null && imageFile!.isNotEmpty)
      'imageFile': imageFile,
    if (withImage &&
        image != null &&
        (!externalizeImages || imageFile == null || imageFile!.isEmpty))
      'image': base64Encode(image!),
  };

  CardStyle change(String key, dynamic value, {CardPart? part}) {
    if (part != null) {
      final updated = elements[part]!.withField(key, value);
      return _copy(elements: {...elements, part: updated});
    }
    return switch (key) {
      'radius' => _copy(radius: value is num ? value.toDouble() : null),
      'border' => _copy(border: value is num ? value.toDouble() : null),
      'shadow' => _copy(shadow: value is num ? value.toDouble() : null),
      'padding' => _copy(padding: value is num ? value.toDouble() : null),
      'gap' => _copy(gap: value is num ? value.toDouble() : null),
      'texture' => _copy(texture: value is num ? value.toDouble() : null),
      'heading' => _copy(heading: value is num ? value.toDouble() : null),
      'divider' => _copy(divider: value != false),
      'reserveSpace' => _copy(reserveSpace: value != false),
      'stripe' => _copy(stripe: value == true),
      'fill' => _copy(fill: value),
      'accent' => _copy(accent: value),
      'caption' => _copy(caption: (value ?? '').toString()),
      _ => _copy(),
    };
  }
}
