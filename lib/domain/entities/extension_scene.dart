import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../core/theme/theme_pack.dart';

typedef Fields = Map<String, dynamic>;

/// Pure, finite prefix expressions. No source compilation, callbacks or loops.
/// A variable is a value, never recursively evaluated as an expression.
class SceneScope {
  SceneScope(this.values, this.tables, {this.fuel = 6000});
  final Fields values, tables;
  int fuel;

  double number(dynamic expr, [double fallback = 0]) {
    final value = eval(expr);
    final n = value is num
        ? value.toDouble()
        : double.tryParse('$value') ?? fallback;
    if (!n.isFinite || n.abs() > 1e15) throw const FormatException('表达式超限');
    return n;
  }

  dynamic eval(dynamic expr) {
    if (--fuel < 0) throw const FormatException('场景计算预算已耗尽');
    if (expr is String && expr.startsWith('@')) {
      return values[expr.substring(1)] ?? 0;
    }
    if (expr is! List) return expr;
    double a() => number(expr[1]);
    double b() => number(expr[2]);
    return switch (expr.first) {
      'if' => a() != 0 ? eval(expr[2]) : eval(expr[3]),
      'at' => pick(tables[expr[1]], b().floor()),
      'format' => a().floor().toString().padLeft(b().toInt().clamp(1, 12), '0'),
      'iso' =>
        DateTime.tryParse('${eval(expr[1])}')?.millisecondsSinceEpoch ?? 0,
      '+' => a() + b(),
      '-' => a() - b(),
      '*' => a() * b(),
      '/' => a() / b(),
      '%' => a() % b(),
      'min' => math.min(a(), b()),
      'max' => math.max(a(), b()),
      'lt' => a() < b() ? 1 : 0,
      'eq' => eval(expr[1]) == eval(expr[2]) ? 1 : 0,
      'floor' => a().floor(),
      'ceil' => a().ceil(),
      'abs' => a().abs(),
      'cos' => math.cos(a()),
      'sin' => math.sin(a()),
      'ease' => ease(a()),
      _ => throw const FormatException('未知表达式'),
    };
  }

  static dynamic pick(dynamic list, int i) =>
      list is List && list.isNotEmpty ? list[i % list.length] : '';
  static double ease(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  void bind(Fields? vars) {
    vars?.forEach((key, value) {
      values[key] = eval(value);
    });
  }
}

class ExtensionScene {
  ExtensionScene._(this.source, this.digest, this.theme, this.assets);
  final Fields source;
  final String digest;
  final ThemePack? theme;
  final Map<String, Uint8List> assets;
  int get priority => source['priority'] as int? ?? 0;
  List<Fields> get views => (source['views'] as List? ?? []).cast<Fields>();
  List<Fields> get layouts => (source['layout'] as List? ?? []).cast<Fields>();
  SceneScope scope(Fields inputs) =>
      SceneScope({...inputs}, source['data'] as Fields? ?? {})
        ..bind(source['vars'] as Fields?);

  static const permissions = {
    'ui:slots',
    'ui:override',
    'theme:write',
    'theme:read',
    'homework:read',
    'subjects:read',
    'storage:kv',
    'settings:register',
    'settings:read',
    'ui:modal',
    'dock:page',
  };
  static const slots = {
    'stage',
    'before',
    'after',
    'background',
    'foreground',
    'overlay',
    'card',
    'modal',
    'page',
  };
  static const actions = {
    'set': 'storage:kv',
    'highlight': 'subjects:read',
    'open': 'subjects:read',
    'filter': 'ui:override',
    'modal': 'ui:modal',
    'page': 'dock:page',
    'view': 'ui:override',
  };
  static const operators = {
    'if': 3,
    'at': 2,
    'format': 2,
    'iso': 1,
    '+': 2,
    '-': 2,
    '*': 2,
    '/': 2,
    '%': 2,
    'min': 2,
    'max': 2,
    'lt': 2,
    'eq': 2,
    'floor': 1,
    'ceil': 1,
    'abs': 1,
    'cos': 1,
    'sin': 1,
    'ease': 1,
  };
  static void check(bool ok) {
    if (!ok) throw const FormatException('扩展格式、权限或预算不符');
  }

  /// Read dimensions before invoking a codec. The Web implementation of
  /// ImageDescriptor doesn't expose encoded dimensions.
  static int imagePixels(Uint8List bytes) {
    final b = ByteData.sublistView(bytes);
    check(bytes.length >= 30);
    int w, h;
    if (b.getUint32(0) == 0x89504e47 &&
        b.getUint32(4) == 0x0d0a1a0a &&
        b.getUint32(12) == 0x49484452) {
      w = b.getUint32(16);
      h = b.getUint32(20);
    } else {
      check(b.getUint32(0) == 0x52494646 && b.getUint32(8) == 0x57454250);
      switch (b.getUint32(12)) {
        case 0x56503820:
          w = b.getUint16(26, Endian.little) & 0x3fff;
          h = b.getUint16(28, Endian.little) & 0x3fff;
        case 0x5650384c:
          final bits = b.getUint32(21, Endian.little);
          w = (bits & 0x3fff) + 1;
          h = ((bits >>> 14) & 0x3fff) + 1;
        case 0x56503858:
          check(bytes[20] & 2 == 0);
          w = b.getUint16(24, Endian.little) + bytes[26] * 65536 + 1;
          h = b.getUint16(27, Endian.little) + bytes[29] * 65536 + 1;
        default:
          throw const FormatException('仅支持静态 PNG 或 WebP');
      }
    }
    check(w >= 1 && w <= 2048 && h >= 1 && h <= 2048);
    return w * h;
  }

  static ExtensionScene parse(Fields manifest) {
    final e = manifest['extension'] as Fields;
    final perms = (manifest['permissions'] as List).cast<String>();
    check(
      e['api'] == 1 && perms.isNotEmpty && perms.every(permissions.contains),
    );
    check(
      RegExp(r'^[a-z0-9][a-z0-9._-]{2,64}$')
              .hasMatch((manifest['id'] as String)) &&
          !(manifest['id'] as String).contains('..'),
    );
    check(
      RegExp(r'^\d{1,6}\.\d{1,6}\.\d{1,6}$')
          .hasMatch(manifest['version'] as String),
    );
    for (final key in [
      'runtimeScript',
      'backgroundServices',
      'hooks',
      'uiSlots',
      'uiOverrides',
      'dockPages',
      'dockCapsules',
      'dockButtons',
      'syncProviders',
      'boardCards',
      'settingsPages',
    ]) {
      check(
        !manifest.containsKey(key) ||
            (manifest[key] is List && (manifest[key] as List).isEmpty),
      );
    }
    check(
      e.keys.every(
        const {
          'api',
          'priority',
          'theme',
          'assets',
          'resources',
          'commands',
          'data',
          'vars',
          'views',
          'layout',
        }.contains,
      ),
    );
    check(
      (e['priority'] ?? 0) is int && (e['priority'] as int? ?? 0).abs() <= 100,
    );
    final settings = manifest['settings'] as List? ?? [];
    check(
      settings.length <= 32 &&
          (settings.isEmpty || perms.contains('settings:register')),
    );
    for (final setting in settings) {
      check(
        RegExp(r'^[a-zA-Z][\w.-]{0,47}$').hasMatch(setting['key'] as String) &&
            setting['type'] != 'action',
      );
    }
    var count = 0;
    void budget(dynamic v, int depth) {
      check(++count <= 12000 && depth <= 32);
      if (v is List) {
        for (final sub in v) {
          budget(sub, depth + 1);
        }
      } else if (v is Map) {
        for (final sub in v.values) {
          budget(sub, depth + 1);
        }
      } else if (v is num) {
        check(v.isFinite && v.abs() <= 1e15);
      }
    }

    budget(manifest, 0);
    final encoded = utf8.encode(jsonEncode(manifest));
    check(encoded.length <= 2 * 1024 * 1024);
    final skin = e['theme'];
    if (skin != null) check(perms.contains('theme:write'));
    // Transport only. Never pass untrusted font/media bytes to a platform
    // loader, browser, filesystem or external URL handler.
    final resources = e['resources'] as Fields? ?? <String, dynamic>{};
    check(resources.length <= 12);
    resources.forEach((name, v) {
      check(
        RegExp(r'^[a-zA-Z][\w-]{0,47}\.(ttf|otf|mp3|ogg|mp4|webm|svg)$')
            .hasMatch(name),
      );
      final payload = base64Decode(v as String);
      check(
        payload.isNotEmpty &&
            payload.length <= 524288 &&
            base64Encode(payload) == v,
      );
    });
    var pixels = 0;
    final assets = <String, Uint8List>{};
    (e['assets'] as Fields? ?? {}).forEach((name, value) {
      check(assets.length < 16 && name.length <= 64 && value is String);
      final bytes = base64Decode(value as String);
      pixels += imagePixels(bytes);
      check(bytes.length <= 512 * 1024 && pixels <= 4000000);
      assets[name] = bytes;
    });
    void expr(dynamic v) {
      if (v is List) {
        check(v.isNotEmpty && operators[v.first] == v.length - 1);
        for (final sub in v.skip(1)) {
          expr(sub);
        }
      } else {
        check(v is num || v is String && v.length <= 512);
      }
    }

    void rect(dynamic box) {
      final l = box as List;
      check(l.length == 4);
      l.forEach(expr);
    }

    (e['vars'] as Fields? ?? {}).values.forEach(expr);
    (e['data'] as Fields? ?? {}).forEach((k, v) {
      check(
        v is List &&
            v.length <= 256 &&
            v.every((x) => x is String && x.length <= 512 || x is num),
      );
    });
    final layouts = e['layout'] as List? ?? [];
    check(
      layouts.length <= 16 &&
          (layouts.isEmpty || perms.contains('ui:override')),
    );
    for (final rule in layouts) {
      check(
        rule['min'] is int &&
            rule['max'] is int &&
            (rule['min'] as int) >= 1 &&
            (rule['min'] as int) <= (rule['max'] as int) &&
            (rule['max'] as int) <= 32,
      );
      rect(rule['card']);
      if (rule['stage'] != null) rect(rule['stage']);
    }
    var nodes = 0;
    void draw(dynamic source, int depth) {
      final layers = source as List;
      check(depth <= 10);
      for (final layer in layers.cast<Fields>()) {
        check(
          ++nodes <= 220 &&
              const {
                'group',
                'rect',
                'ellipse',
                'text',
                'path',
                'image',
              }.contains(layer['kind']),
        );
        for (final entry in layer.entries) {
          switch (entry.key) {
            case 'children':
              draw(entry.value, depth + 1);
            case 'clip':
              rect(entry.value);
            case 'kind':
              break;
            case 'x':
            case 'y':
            case 'w':
            case 'h':
            case 'angle':
            case 'rx':
            case 'scale':
            case 'alpha':
            case 'when':
            case 'fill':
            case 'stroke':
            case 'radius':
            case 'text':
            case 'font':
            case 'weight':
            case 'asset':
            case 'd':
            case 'align':
              expr(entry.value);
            default:
              throw const FormatException('未知绘制字段');
          }
        }
      }
    }

    void command(Fields action) {
      check(
        actions.containsKey(action['action']) &&
            perms.contains(actions[action['action']]),
      );
      if (action['action'] == 'set') {
        check(
          RegExp(r'^[a-zA-Z][\w.-]{0,47}$').hasMatch(action['key'] as String),
        );
      }
      expr(action['value']);
    }

    final commands = e['commands'] as Fields? ?? <String, dynamic>{};
    check(commands.length <= 32);
    for (final spec in commands.values) {
      command(spec as Fields);
    }
    final views = e['views'] as List? ?? [];
    check(views.length <= 8 && (views.isEmpty || perms.contains('ui:slots')));
    check(views.isNotEmpty || skin != null || layouts.isNotEmpty);
    for (final view in views) {
      final slot = view['slot'];
      check(
        slots.contains(slot) &&
            (view['fps'] ?? 0) is int &&
            (view['fps'] as int? ?? 0) >= 0 &&
            (view['fps'] as int? ?? 0) <= 60,
      );
      if (slot == 'modal' || slot == 'page') {
        check(perms.contains(actions[slot]));
      }
      if (slot == 'card') {
        check((view['fps'] ?? 0) == 0 && (view['draw'] as List).length <= 12);
      }
      final size = view['size'] as List;
      check(
        size.length == 2 && size.every((x) => x is num && x >= 1 && x <= 4096),
      );
      if (view['box'] != null) rect(view['box']);
      if (view['animate'] != null) expr(view['animate']);
      final before = nodes;
      draw(view['draw'], 0);
      if (slot == 'card') check(nodes - before <= 12);
      final taps = view['taps'] as List? ?? [];
      check(
        taps.length <= 16 &&
            (taps.isEmpty ||
                !['card', 'background', 'foreground'].contains(slot)),
      );
      for (final tap in taps) {
        rect(tap['box']);
        if (tap['command'] != null) {
          check(commands.containsKey(tap['command']) && tap['action'] == null);
        } else {
          command(tap as Fields);
        }
      }
    }
    return ExtensionScene._(
      e,
      sha256.convert(encoded).toString(),
      skin == null ? null : ThemePack.fromExtension(skin as Fields),
      assets,
    );
  }
}
