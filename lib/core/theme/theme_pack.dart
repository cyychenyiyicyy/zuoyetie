import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../domain/entities/card_style.dart';

typedef _Object = Map<String, dynamic>;

/// One portable manifest. Only validated values enter the renderer.
class ThemePack {
  ThemePack._(this._data, this.background);
  final _Object _data;
  final Uint8List? background;
  static const maxBytes = 2 * 1024 * 1024;
  static const builtInIds = ['light', 'dark', 'christmas'];
  static bool validId(String id) =>
      RegExp(r'^[a-z][a-z0-9_-]{0,47}$').hasMatch(id) && id != 'winter';

  String get id => _data['id'] as String;
  String get name => _data['name'] as String;
  String get author => _data['author'] as String? ?? '';
  String get version => _data['version'] as String? ?? '1.0';
  String get description => _data['description'] as String? ?? '';
  String get base => _data['base'] as String? ?? 'light';
  bool get builtIn => builtInIds.contains(id);
  bool get tree => _group('board')['layout'] == 'tree';
  bool get festive => _group('chrome')['style'] == 'festive';
  bool get illustrated => _group('card')['illustrations'] == true;
  String get scene => _group('board')['scene'] as String? ?? 'plain';
  String? get font => _group('chrome')['font'] as String?;
  _Object _group(String section) => _data[section] as _Object? ?? const {};
  double number(String section, String key, double fallback) =>
      (_group(section)[key] as num?)?.toDouble() ?? fallback;
  ui.Color? color(String section, String key) => _color(_group(section)[key]);
  double subjectNumber(String id, String key, double fallback) =>
      ((_group('subjects')[id] as _Object?)?[key] as num?)?.toDouble() ??
      number('card', key, fallback);
  ui.Color? subjectColor(String id, String key) =>
      _color((_group('subjects')[id] as _Object?)?[key]) ?? color('card', key);

  static ui.Color? _color(dynamic value) {
    if (value == null) return null;
    final hex = (value as String).substring(1);
    return ui.Color(int.parse(hex.length == 6 ? 'ff$hex' : hex, radix: 16));
  }

  /// Transient overrides leave the user's Card Studio data intact.
  CardStyle styleFor(String subject, CardStyle original) {
    if (_group('card').isEmpty &&
        _group('parts').isEmpty &&
        _group('subjects').isEmpty) {
      return original;
    }
    var style = original;
    for (final group in [
      _group('card'),
      _group('subjects')[subject] as _Object? ?? const <String, dynamic>{},
    ]) {
      for (final e in group.entries) {
        if (e.key == 'illustrations' || e.key == 'ink') continue;
        style = style.change(
          e.key,
          _cardColors.contains(e.key) ? _color(e.value)!.toARGB32() : e.value,
        );
      }
    }
    for (final part in CardPart.values) {
      final spec = _group('parts')[part.name] as _Object?;
      if (spec == null) continue;
      for (final e in spec.entries) {
        style = style.change(
          e.key,
          e.key == 'color' ? _color(e.value)!.toARGB32() : e.value,
          part: part,
        );
      }
    }
    return style;
  }

  Uint8List encode({bool editableCopy = false}) => utf8.encode(
    editableCopy && builtIn
        ? const JsonEncoder.withIndent('  ').convert({..._data, 'id': 'my-$id'})
        : jsonEncode(_data),
  );

  static Future<ThemePack> decode(Uint8List bytes) async {
    if (bytes.length > maxBytes) throw const FormatException('主题包不能超过 2 MiB');
    final dynamic data;
    try {
      data = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const FormatException('请使用 UTF-8 编码的 JSON 主题包');
    }
    final pack = _parse(_object(data, '主题包'), builtIn: false);
    final png = pack.background;
    if (png != null) {
      try {
        final codec = await ui.instantiateImageCodec(png);
        try {
          if (codec.frameCount != 1) throw const FormatException();
          final frame = await codec.getNextFrame();
          frame.image.dispose();
        } finally {
          codec.dispose();
        }
      } catch (_) {
        throw const FormatException('背景必须是可读取的静态 PNG');
      }
    }
    return pack;
  }

  static _Object _object(dynamic value, String field) {
    if (value is! _Object) throw FormatException('$field 应为对象');
    return value;
  }

  static const _colors = <String>{
    'surface',
    'surfaceContainerLow',
    'surfaceContainer',
    'surfaceContainerHigh',
    'surfaceContainerHighest',
    'onSurface',
    'onSurfaceVariant',
    'primary',
    'onPrimary',
    'primaryContainer',
    'onPrimaryContainer',
    'secondaryContainer',
    'onSecondaryContainer',
    'tertiaryContainer',
    'onTertiaryContainer',
    'error',
    'errorContainer',
    'onErrorContainer',
    'outline',
    'outlineVariant',
    'inverseSurface',
    'inverseOnSurface',
    'scrim',
    'stateLayer',
    'stateLayerStrong',
    'dueToday',
    'dueNight',
    'dueTomorrow',
    'dueLater',
    'dueCustom',
  };
  static const _cardColors = {'accent', 'fill', 'ink'};
  static void _check(String path, _Object fields, Map<String, Object> rules) {
    for (final e in fields.entries) {
      final value = e.value;
      final rule = rules[e.key];
      final valid = switch (rule) {
        (num low, num high) => value is num && value >= low && value <= high,
        List<String> choices => choices.contains(value),
        int limit =>
          value is String &&
              value.trim().isNotEmpty &&
              value.length <= limit &&
              !RegExp(r'[\x00-\x1f]').hasMatch(value),
        'color' =>
          value is String &&
              RegExp(r'^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$').hasMatch(value),
        'bool' => value is bool,
        'map' => value is _Object,
        'png' => value is String,
        _ => false,
      };
      if (!valid) {
        throw FormatException(
          '$path${e.key} ${rule == null ? "不是支持的字段" : "格式或取值不正确"}',
        );
      }
    }
  }

  static ThemePack _parse(_Object data, {required bool builtIn}) {
    if (data['schema'] != 1) {
      throw const FormatException('仅支持 schema 1 的作业帖主题包');
    }
    final id = data['id'];
    if (id is! String || !validId(id) || builtInIds.contains(id) != builtIn) {
      throw const FormatException('请使用独立的小写主题 ID，不能覆盖内置主题');
    }
    if (!data.containsKey('name')) throw const FormatException('缺少主题名称 name');
    _check('', data, const {
      'schema': (1, 1),
      'id': 48,
      'name': 40,
      'author': 50,
      'version': 24,
      'description': 160,
      'base': ['light', 'dark'],
      'colors': 'map',
      'board': 'map',
      'chrome': 'map',
      'card': 'map',
      'parts': 'map',
      'subjects': 'map',
      'tree': 'map',
    });
    _Object group(String key) => data[key] as _Object? ?? const {};
    _check('colors.', group('colors'), {
      for (final key in _colors) key: 'color',
    });
    _check('chrome.', group('chrome'), const {
      'style': ['standard', 'festive'],
      'font': 64,
      'dock': 'color',
      'dockRadius': (0, 100),
      'buttonRadius': (0, 40),
      'dialogRadius': (0, 48),
      'chipRadius': (0, 40),
      'inputRadius': (0, 40),
    });
    _check('board.', group('board'), const {
      'layout': ['columns', 'tree'],
      'scene': ['plain', 'winter', 'village'],
      'top': 'color',
      'bottom': 'color',
      'png': 'png',
      'opacity': (0, 1),
      'snow': (0, 2),
      'snowColor': 'color',
      'gutter': (4, 32),
    });
    _check('tree.', group('tree'), const {
      'date': 'color',
      'summary': 'color',
      'border': 'color',
      'highlight': 'color',
      'due': 'color',
      'note': 'color',
      'icon': 'color',
      'red': 'color',
      'green': 'color',
      'blue': 'color',
      'branchDark': 'color',
      'branchLight': 'color',
      'wire': 'color',
      'glow': 'color',
      'bulb': 'color',
      'star': 'color',
      'starShade': 'color',
    });
    final cardRules = <String, Object>{
      for (final k in _cardColors) k: 'color',
      'radius': (0, 48),
      'shadow': (0, 30),
      'border': (0, 6),
      'padding': (.2, 2),
      'gap': (0, 3),
      'heading': (0, 18),
      'texture': (0, 1),
      'stripe': 'bool',
      'divider': 'bool',
    };
    _check('card.', group('card'), {...cardRules, 'illustrations': 'bool'});
    if (group('subjects').length > 64) {
      throw const FormatException('最多支持 64 个科目');
    }
    for (final e in group('subjects').entries) {
      if (e.key.isEmpty || e.key.length > 64) {
        throw const FormatException('科目 ID 长度应为 1–64');
      }
      _check('subjects.${e.key}.', _object(e.value, e.key), cardRules);
    }
    for (final e in group('parts').entries) {
      if (!CardPart.values.any((p) => p.name == e.key)) {
        throw FormatException('未知卡片元素 ${e.key}');
      }
      _check('parts.${e.key}.', _object(e.value, e.key), const {
        'color': 'color',
        'size': (.5, 3),
        'bold': 'bool',
        'align': (0, 2),
      });
      final align = (e.value as _Object)['align'];
      if (align != null && align is! int) {
        throw const FormatException('align 应为整数');
      }
    }
    Uint8List? png;
    final image = group('board')['png'];
    if (image is String) {
      try {
        png = base64Decode(image);
      } on FormatException {
        throw const FormatException('背景 PNG 编码无效');
      }
      final header = ByteData.sublistView(png);
      if (png.length < 33 ||
          header.getUint32(0) != 0x89504e47 ||
          header.getUint32(4) != 0x0d0a1a0a ||
          header.getUint32(8) != 13 ||
          header.getUint32(12) != 0x49484452 ||
          header.getUint32(16) < 1 ||
          header.getUint32(20) < 1 ||
          header.getUint32(16) > 4096 ||
          header.getUint32(20) > 4096 ||
          header.getUint32(16) * header.getUint32(20) > 8388608) {
        throw const FormatException('PNG 边长不得超过 4096，像素总数不得超过 8388608');
      }
    }
    return ThemePack._(data, png);
  }

  static final builtIns = [
    _parse(const {
      'schema': 1,
      'id': 'light',
      'name': '白板',
      'description': '日间护眼绿',
    }, builtIn: true),
    _parse(const {
      'schema': 1,
      'id': 'dark',
      'name': '黑板',
      'base': 'dark',
      'description': '低眩光深色板面',
    }, builtIn: true),
    _parse(const {
      'schema': 1,
      'id': 'christmas',
      'name': '暖冬圣诞',
      'author': '作业帖',
      'description': '雪夜村庄、圣诞树与蝴蝶结礼物卡',
      'chrome': {'style': 'festive'},
      'board': {'layout': 'tree', 'scene': 'village', 'snow': 1},
      'card': {'illustrations': true},
      'tree': {
        'date': '#ffedc2',
        'summary': '#d4e8ef',
        'border': '#ffdc95',
        'highlight': '#f5ac32',
        'due': '#a32833',
        'note': '#485446',
        'icon': '#fff4d9',
        'red': '#a22d37',
        'green': '#106054',
        'blue': '#305378',
        'branchDark': '#063635',
        'branchLight': '#137062',
        'wire': '#d9a959',
        'glow': '#afffa53b',
        'bulb': '#ffed98',
        'star': '#ffdf71',
        'starShade': '#e79829',
      },
      'colors': {
        'surface': '#FAF2E7',
        'surfaceContainerLow': '#FFFDF9',
        'surfaceContainer': '#FBF5EC',
        'surfaceContainerHigh': '#FFFBF4',
        'surfaceContainerHighest': '#F3E7D7',
        'onSurface': '#2B221B',
        'onSurfaceVariant': '#6B5A4C',
        'primary': '#C43632',
        'onPrimary': '#FFFFFF',
        'primaryContainer': '#FCE2DF',
        'onPrimaryContainer': '#6E1815',
        'secondaryContainer': '#DCF0E2',
        'onSecondaryContainer': '#1A4B30',
        'tertiaryContainer': '#FDF0CE',
        'onTertiaryContainer': '#664207',
        'error': '#B82622',
        'errorContainer': '#FFDAD6',
        'onErrorContainer': '#5C0B0D',
        'outline': '#BFA88F',
        'outlineVariant': '#E5D4BE',
        'inverseSurface': '#2D4336',
        'inverseOnSurface': '#FFFCF7',
        'scrim': '#3d382416',
        'stateLayer': '#12c43632',
        'stateLayerStrong': '#24c43632',
        'dueToday': '#B82622',
        'dueNight': '#B85D00',
        'dueTomorrow': '#964B00',
        'dueLater': '#1F6638',
        'dueCustom': '#155E75',
      },
    }, builtIn: true),
  ];
}
