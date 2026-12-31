import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show AssetBundle, AssetManifest;

import '../../domain/entities/card_style.dart';
import 'theme_canvas.dart';

typedef _Object = Map<String, dynamic>;

/// One portable manifest. Only validated values enter the renderer.
class ThemePack {
  ThemePack._(this._data, this.background, this.canvas, this.builtIn);
  final ThemeCanvas? canvas;
  final bool builtIn;
  final _Object _data;
  final Uint8List? background;
  static const maxBytes = 2 * 1024 * 1024;
  static Iterable<String> get builtInIds => builtIns.map((p) => p.id);
  static bool validId(String id) =>
      RegExp(r'^[a-z][a-z0-9_-]{0,47}$').hasMatch(id) && id != 'winter';

  String get id => _data['id'] as String;
  String get name => _data['name'] as String;
  String get author => _data['author'] as String? ?? '';
  String get version => _data['version'] as String? ?? '1.0';
  String get description => _data['description'] as String? ?? '';
  String get base => _data['base'] as String? ?? 'light';
  String? get font => _group('chrome')['font'] as String?;
  _Object _group(String section) => _data[section] as _Object? ?? const {};
  double number(String section, String key, double fallback) =>
      (_group(section)[key] as num?)?.toDouble() ?? fallback;
  ui.Color? color(String section, String key) => _color(_group(section)[key]);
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
        if (e.key == 'ink') continue;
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

  static ThemePack fromExtension(Map<String,dynamic> data) => _parse(data, builtIn:false);

  static Future<ThemePack> decode(Uint8List bytes) =>
      _decode(bytes, builtIn: false);
  static Future<ThemePack> _decode(
    Uint8List bytes, {
    required bool builtIn,
  }) async {
    if (bytes.length > maxBytes) throw const FormatException('主题包不能超过 2 MiB');
    final dynamic data;
    try {
      data = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const FormatException('请使用 UTF-8 编码的 JSON 主题包');
    }
    final pack = _parse(_object(data, '主题包'), builtIn: builtIn);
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
    if (id is! String ||
        !validId(id) ||
        (!builtIn && builtInIds.contains(id))) {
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
      'canvas': 'map',
    });
    _Object group(String key) => data[key] as _Object? ?? const {};
    _check('colors.', group('colors'), {
      for (final key in _colors) key: 'color',
    });
    _check('chrome.', group('chrome'), const {
      'font': 64,
      'dock': 'color',
      'dockRadius': (0, 100),
      'buttonRadius': (0, 40),
      'dialogRadius': (0, 48),
      'chipRadius': (0, 40),
      'inputRadius': (0, 40),
    });
    _check('board.', group('board'), const {
      'layout': ['columns'],
      'top': 'color',
      'bottom': 'color',
      'png': 'png',
      'opacity': (0, 1),
      'gutter': (4, 32),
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
    _check('card.', group('card'), cardRules);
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
    return ThemePack._(
      data,
      png,
      data.containsKey('canvas') ? ThemeCanvas.parse(group('canvas')) : null,
      builtIn,
    );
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
  ];

  /// Bundled artwork and user imports share the decoder and the renderer.
  static Future<void> loadBundled(AssetBundle bundle) async {
    final assets = await AssetManifest.loadFromAssetBundle(bundle);
    final paths =
        assets
            .listAssets()
            .where(
              (p) => p.startsWith('assets/themes/') && p.endsWith('.zytheme'),
            )
            .toList()
          ..sort();
    final loaded = <ThemePack>[];
    for (final path in paths) {
      final bytes = await bundle.load(path);
      final pack = await _decode(Uint8List.sublistView(bytes), builtIn: true);
      if (['light', 'dark', ...loaded.map((p) => p.id)].contains(pack.id)) {
        throw FormatException('内置主题 ID 重复 $path');
      }
      loaded.add(pack);
    }
    builtIns.replaceRange(2, builtIns.length, loaded);
  }
}
