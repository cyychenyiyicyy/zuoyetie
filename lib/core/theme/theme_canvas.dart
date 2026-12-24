import 'dart:ui';

import 'package:path_parsing/path_parsing.dart';

typedef LayerFields = Map<String, dynamic>;

/// The board and each bound card have their own coordinate system. All
/// geometry is compiled once, before a new package can replace a working one.
class ThemeCanvas {
  ThemeCanvas._(
    this.size,
    this.slots,
    this.back,
    this.front,
    this.paper,
    this.overlay,
    this.inset,
    this.gap,
  );
  final Size size;
  final List<Rect> slots;
  final List<ArtLayer> back, front, paper, overlay;
  final double inset, gap;
  bool get placesCards => slots.isNotEmpty;
  static const cardSize = Size(400, 200);

  /// Safely compiles arbitrary declarative vector layers for plugin cards/widgets
  /// while enforcing the same node/segment/depth caps as theme packs.
  static List<ArtLayer> tryParseLayers(dynamic raw, {int maxCopies = 16}) {
    if (raw is! List || raw.isEmpty) return const <ArtLayer>[];
    try {
      return _Compiler().layers(
        <String, dynamic>{'layers': raw},
        'layers',
        copies: maxCopies.clamp(1, 16),
      );
    } catch (_) {
      return const <ArtLayer>[];
    }
  }

  factory ThemeCanvas.parse(LayerFields data) {
    _keys(data, {
      'width',
      'height',
      'slots',
      'back',
      'front',
      'paper',
      'overlay',
      'inset',
      'gap',
    });
    final width = _num(data, 'width', 1600, 100, 8192);
    final height = _num(data, 'height', 900, 100, 8192);
    final slots = <Rect>[];
    for (final item in _list(data, 'slots', 64)) {
      if (item is! LayerFields) throw const FormatException('slots 应为位置对象列表');
      _keys(item, {'x', 'y', 'width'});
      final x = _num(item, 'x', 0, 0, width);
      final y = _num(item, 'y', 0, 0, height);
      final w = _num(item, 'width', width, 1, width);
      if (x + w > width + .001) throw const FormatException('作业卡片超出画布宽度');
      slots.add(Rect.fromLTWH(x, y, w, 0));
    }
    final compiler = _Compiler();
    return ThemeCanvas._(
      Size(width, height),
      slots,
      compiler.layers(data, 'back'),
      compiler.layers(data, 'front'),
      compiler.layers(data, 'paper', copies: 16),
      compiler.layers(data, 'overlay', copies: 16),
      _num(data, 'inset', 0, 0, 120),
      _num(data, 'gap', 12, 0, 80),
    );
  }
}

void _keys(LayerFields data, Set<String> keys) {
  for (final key in data.keys) {
    if (!keys.contains(key)) throw FormatException('画布不支持字段 $key');
  }
}

List<dynamic> _list(LayerFields data, String key, int limit) {
  if (!data.containsKey(key)) return const [];
  final value = data[key];
  if (value is! List || value.length > limit) {
    throw FormatException('$key 必须是最多 $limit 项的数组');
  }
  return value;
}

double _num(
  LayerFields data,
  String key,
  double fallback, [
  double min = -32768,
  double max = 32768,
]) {
  if (!data.containsKey(key)) return fallback;
  final n = data[key];
  if (n is! num || !n.isFinite || n < min || n > max) {
    throw FormatException('画布 $key 超出范围 $min 到 $max');
  }
  return n.toDouble();
}

Color _color(dynamic value) {
  if (value is! String ||
      !RegExp(r'^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$').hasMatch(value)) {
    throw const FormatException('图层颜色应为 #RRGGBB 或 #AARRGGBB');
  }
  return Color(
    int.parse(
      value.length == 7 ? 'ff${value.substring(1)}' : value.substring(1),
      radix: 16,
    ),
  );
}

class ArtLayer {
  ArtLayer._(
    this.data,
    this.shape,
    this.children,
    this.colors,
    this.stroke,
    this.repeat,
    this.duration,
  );
  final LayerFields data;
  final Path? shape;
  final List<ArtLayer> children;
  final List<Color> colors;
  final Color? stroke;
  final int repeat;
  final double duration;
  bool get animated => duration > 0 || children.any((l) => l.animated);
  double value(String key, [double fallback = 0]) =>
      (data[key] as num?)?.toDouble() ?? fallback;
  String? get text => data['text'] as String?;
  bool get radial => data['radial'] == true;
  bool get alternate => data['alternate'] == true;
  bool get clip => data['clip'] == true;
}

class _Compiler {
  int remaining = 4096;
  int segments = 60000;
  List<ArtLayer> layers(
    LayerFields root,
    String key, {
    int depth = 0,
    int copies = 1,
  }) {
    if (depth > 8) throw const FormatException('图层分组最多嵌套 8 层');
    return [
      for (final obj in _list(root, key, 1024)) _layer(obj, depth, copies),
    ];
  }

  ArtLayer _layer(dynamic raw, int depth, int copies) {
    if (raw is! LayerFields) throw const FormatException('无效的图层');
    final m = raw;
    final type = m['type'];
    final specific = switch (type) {
      'group' => {'children', 'clip', 'width', 'height'},
      'path' => {'d'},
      'rect' => {'width', 'height', 'radius'},
      'ellipse' => {'width', 'height'},
      'text' => {'text', 'size', 'width', 'weight'},
      _ => throw const FormatException('图层类型应为 group、path、rect、ellipse 或 text'),
    };
    _keys(m, {
      'type',
      'x',
      'y',
      'rotate',
      'scaleX',
      'scaleY',
      'opacity',
      'repeat',
      'stepX',
      'stepY',
      'stepRotate',
      'duration',
      'delay',
      'phase',
      'moveX',
      'moveY',
      'turn',
      'fade',
      'alternate',
      if (type != 'group') 'fill',
      if (type != 'group' && type != 'text') ...[
        'stroke',
        'strokeWidth',
        'radial',
        'angle',
      ],
      ...specific,
    });
    for (final k in [
      'x',
      'y',
      'rotate',
      'stepX',
      'stepY',
      'stepRotate',
      'moveX',
      'moveY',
      'turn',
      'delay',
      'phase',
      'angle',
    ]) {
      _num(m, k, 0);
    }
    for (final k in ['scaleX', 'scaleY']) {
      _num(m, k, 1, -20, 20);
    }
    for (final k in ['opacity', 'fade']) {
      _num(m, k, 1, 0, 1);
    }
    for (final k in ['clip', 'radial', 'alternate']) {
      if (m.containsKey(k) && m[k] is! bool) throw FormatException('$k 应为布尔值');
    }
    final duration = _num(m, 'duration', 0, 0, 600);
    if (duration > 0 && duration < .25) {
      throw const FormatException('动画周期至少 0.25 秒');
    }
    final repeat = m['repeat'] ?? 1;
    if (repeat is! int || repeat < 1 || repeat > 256) {
      throw const FormatException('重复次数须为 1–256 的整数');
    }
    final count = copies * repeat;
    remaining -= count * (type == 'text' ? 8 : 1);
    if (remaining < 0) throw const FormatException('展开后的图层过多');
    final width = _num(m, 'width', 100, 0.01, 16384);
    final height = _num(m, 'height', 100, 0.01, 16384);
    final rect = Rect.fromLTWH(0, 0, width, height);
    _num(m, 'strokeWidth', 1, .01, 512);
    final stroke = m.containsKey('stroke') ? _color(m['stroke']) : null;
    final fill = m['fill'];
    final colors = <Color>[];
    if (fill is List) {
      if (fill.length < 2 || fill.length > 12 || type == 'text') {
        throw const FormatException('渐变需要 2–12 个颜色，文字仅支持纯色');
      }
      colors.addAll(fill.map(_color));
    } else if (m.containsKey('fill')) {
      colors.add(_color(fill));
    } else if (stroke == null && type != 'group') {
      colors.add(const Color(0xff000000));
    }
    Path? path;
    List<ArtLayer> children = const [];
    switch (type) {
      case 'group':
        children = layers(m, 'children', depth: depth + 1, copies: count);
        if (children.isEmpty) throw const FormatException('分组缺少 children');
      case 'path':
        final d = m['d'];
        if (d is! String ||
            d.length > 65536 ||
            !RegExp(r'^\s*[Mm]').hasMatch(d)) {
          throw const FormatException('d 应为 SVG 路径');
        }
        final proxy = _Proxy();
        try {
          writeSvgPathDataToPath(d, proxy);
        } catch (_) {
          throw const FormatException('无法读取 SVG 路径 d');
        }
        segments -= proxy.count * count;
        if (proxy.count < 2 || segments < 0) {
          throw const FormatException('路径为空或过于复杂');
        }
        path = proxy.path;
      case 'ellipse':
        path = Path()..addOval(rect);
      case 'rect':
        path = Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              rect,
              Radius.circular(_num(m, 'radius', 0, 0, 8192)),
            ),
          );
      case 'text':
        if (m['text'] is! String || (m['text'] as String).length > 256) {
          throw const FormatException('图层文本限 256 字符');
        }
        _num(m, 'size', 24, 1, 512);
        _num(m, 'weight', 500, 100, 900);
    }
    return ArtLayer._(m, path, children, colors, stroke, repeat, duration);
  }
}

class _Proxy implements PathProxy {
  final path = Path();
  int count = 0;
  void check(List<double> values) {
    if (++count > 10000 || values.any((v) => !v.isFinite || v.abs() > 65536)) {
      throw const FormatException('无效的路径坐标');
    }
  }

  @override
  void moveTo(double x, double y) {
    check([x, y]);
    path.moveTo(x, y);
  }

  @override
  void lineTo(double x, double y) {
    check([x, y]);
    path.lineTo(x, y);
  }

  @override
  void cubicTo(double a, double b, double c, double d, double x, double y) {
    check([a, b, c, d, x, y]);
    path.cubicTo(a, b, c, d, x, y);
  }

  @override
  void close() {
    path.close();
  }
}
