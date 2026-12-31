import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/theme_canvas.dart';
import '../../../domain/entities/extension_scene.dart';

typedef SceneAction = void Function(String action, String key, dynamic value);

Rect sceneBox(dynamic input, SceneScope scope) {
  final box = input as List;
  final p = box.map((x) => scope.number(x)).toList();
  return Rect.fromLTWH(p[0], p[1], p[2], p[3]);
}

/// One bounded canvas per contribution. The board never rebuilds on a frame.
class ExtensionSurface extends StatefulWidget {
  const ExtensionSurface({
    super.key,
    required this.scene,
    required this.view,
    required this.inputs,
    required this.action,
    required this.onFault,
  });
  final ExtensionScene scene;
  final Fields view, inputs;
  final SceneAction action;
  final VoidCallback onFault;
  @override
  State<ExtensionSurface> createState() => _SurfaceState();
}

class _SurfaceState extends State<ExtensionSurface>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker ticker = createTicker(_tick);
  late final _Resources resources = _Resources(_fault);
  final repaint = ValueNotifier(0);
  Duration last = Duration.zero;
  // Measure every ticker callback, including frames skipped by fps/animate.
  // Dart paint time alone misses raster and compositor stalls.
  Duration? previousFrame;
  int sampleFrames = 0, stalledFrames = 0;
  bool adaptiveReduce = false;
  Timer? second;
  bool visible = true, enabled = false, reduce = false, failed = false;
  int fps = 0, slow = 0;
  Size get design => Size(
    (widget.view['size'][0] as num).toDouble(),
    (widget.view['size'][1] as num).toDouble(),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.view['slot'] != 'card' && widget.scene.assets.isNotEmpty) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    var pixels = 0;
    try {
      for (final entry in widget.scene.assets.entries) {
        if (!mounted || failed) return;
        final codec = await ui.instantiateImageCodec(entry.value);
        try {
          ExtensionScene.check(codec.frameCount == 1);
          final image = (await codec.getNextFrame()).image;
          pixels += image.width * image.height;
          if (!mounted || pixels > 4000000) {
            image.dispose();
            if (mounted) _fault();
            return;
          }
          resources.images[entry.key] = image;
          repaint.value++;
        } finally {
          codec.dispose();
        }
      }
    } catch (_) {
      _fault();
    }
  }

  void _fault() {
    if (!mounted || failed) return;
    failed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onFault();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    enabled =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    reduce =
        MediaQuery.disableAnimationsOf(context) || widget.inputs['reduce'] == 1;
    _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    visible = state == AppLifecycleState.resumed;
    _schedule();
  }

  void _schedule() {
    second?.cancel();
    ticker.stop();
    last = Duration.zero;
    previousFrame = null;
    sampleFrames = stalledFrames = 0;
    fps = widget.view['fps'] as int? ?? 0;
    if (!enabled || !visible || fps == 0 || failed) return;
    stamp = -1;
    if (reduce || adaptiveReduce || fps == 1) {
      second = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!failed) repaint.value++;
      });
    } else {
      ticker.start();
    }
  }

  SceneScope _scope() {
    final time = DateTime.now();
    return widget.scene.scope({
      ...widget.inputs,
      'now': time.millisecondsSinceEpoch,
      'hour': time.hour,
      'minute': time.minute,
      'weekday': time.weekday,
      'reduce': reduce || adaptiveReduce ? 1 : 0,
    });
  }

  bool wasAnimating = false;
  int stamp = -1;
  void _tick(Duration elapsed) {
    final previous = previousFrame;
    previousFrame = elapsed;
    if (previous != null) {
      if ((elapsed - previous).inMilliseconds >= 85) stalledFrames++;
      if (++sampleFrames == 20) {
        if (stalledFrames >= 12) {
          // Remain on the low-motion path until the contribution remounts.
          adaptiveReduce = true;
          _schedule();
          repaint.value++;
          return;
        }
        sampleFrames = stalledFrames = 0;
      }
    }
    if (failed || (elapsed - last).inMicroseconds < 1000000 / fps - 1000) {
      return;
    }
    last = elapsed;
    try {
      final cond = widget.view['animate'];
      if (cond != null) {
        final frame = _scope();
        final sec = frame.number('@now') ~/ 1000;
        final moving = frame.number(cond) != 0;
        if (!moving && !wasAnimating && sec == stamp) return;
        wasAnimating = moving;
        stamp = sec;
      }
      repaint.value++;
    } catch (_) {
      _fault();
    }
  }

  void _measure(int micros) {
    slow = micros > 16000 ? slow + 1 : 0;
    if (slow >= 3) fps = math.min(fps, 12);
    if (slow >= 8) _fault();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    second?.cancel();
    ticker.dispose();
    repaint.dispose();
    resources.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final taps = view['taps'] as List? ?? [];
    Widget child = CustomPaint(
      size: design,
      painter: _ScenePainter(view, _scope, repaint, resources, _measure),
    );
    if (taps.isNotEmpty) {
      child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (event) {
          try {
            final frame = _scope();
            for (final tap in taps) {
              if (sceneBox(tap['box'], frame).contains(event.localPosition)) {
                final cmd = tap['command'] == null
                    ? tap
                    : widget.scene.source['commands'][tap['command']];
                widget.action(
                  cmd['action'] as String,
                  cmd['key'] as String? ?? '',
                  frame.eval(cmd['value']),
                );
                break;
              }
            }
          } catch (_) {
            _fault();
          }
        },
        child: child,
      );
    } else {
      child = IgnorePointer(child: child);
    }
    return RepaintBoundary(
      child: ClipRect(
        child: FittedBox(
          fit: view['fit'] == 'stretch' ? BoxFit.fill : BoxFit.contain,
          child: SizedBox.fromSize(size: design, child: child),
        ),
      ),
    );
  }
}

class _Resources {
  _Resources(this.fault);
  final VoidCallback fault;
  final images = <String, ui.Image>{};
  final text = <String, TextPainter>{};
  final paths = <String, Path>{};
  void dispose() {
    for (final image in images.values) {
      image.dispose();
    }
    for (final tp in text.values) {
      tp.dispose();
    }
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(
    this.view,
    this.scope,
    Listenable repaint,
    this.cache,
    this.measure,
  ) : super(repaint: repaint);
  final Fields view;
  final SceneScope Function() scope;
  final _Resources cache;
  final ValueChanged<int> measure;

  @override
  void paint(Canvas canvas, Size size) {
    final watch = Stopwatch()..start();
    final start = canvas.getSaveCount();
    try {
      final frame = scope();
      canvas.save();
      canvas.clipRect(Offset.zero & size);
      void draw(dynamic input, double opacity) {
        final layers = input as List;
        for (final layer in layers.cast<Fields>()) {
          double n(String name, [double def = 0]) =>
              frame.number(layer[name], def).clamp(-8192.0, 8192.0);
          if (n('when', 1) == 0) continue;
          final alpha = opacity * n('alpha', 1).clamp(0.0, 1.0);
          if (alpha <= 0) continue;
          canvas.save();
          canvas.translate(n('x'), n('y'));
          if (layer['angle'] != null) canvas.rotate(n('angle'));
          if (layer['rx'] != null) {
            final matrix = Matrix4.identity()
              ..setEntry(3, 2, -.001)
              ..rotateX(n('rx'));
            canvas.transform(matrix.storage);
          }
          if (layer['scale'] != null) canvas.scale(n('scale').clamp(.01, 4.0));
          if (layer['clip'] != null) {
            canvas.clipRect(
              sceneBox(
                layer['clip'],
                frame,
              ).intersect(const Rect.fromLTWH(-8192, -8192, 16384, 16384)),
            );
          }
          final rect = Rect.fromLTWH(
            0,
            0,
            math.max(0, n('w')),
            math.max(0, n('h')),
          );
          final hex = (frame.eval(layer['fill']) ?? '#ffffff')
              .toString()
              .replaceFirst('#', '');
          final base = Color(
            int.parse(hex.length == 6 ? 'ff$hex' : hex, radix: 16),
          );
          final ink = base.withValues(alpha: alpha * base.a);
          final paint = Paint()..color = ink;
          if (n('stroke') > 0) {
            paint.style = PaintingStyle.stroke;
            paint.strokeWidth = n('stroke').clamp(.1, 100.0);
          }
          switch (layer['kind']) {
            case 'group':
              draw(layer['children'] ?? <dynamic>[], alpha);
            case 'rect':
              canvas.drawRRect(
                RRect.fromRectAndRadius(
                  rect,
                  Radius.circular(n('radius').abs()),
                ),
                paint,
              );
            case 'ellipse':
              canvas.drawOval(rect, paint);
            case 'path':
              final d = frame.eval(layer['d']) as String;
              if (cache.paths.length >= 32) cache.paths.clear();
              canvas.drawPath(
                cache.paths.putIfAbsent(d, () => scenePath(d)),
                paint,
              );
            case 'image':
              final img = cache.images[frame.eval(layer['asset'])];
              if (img != null && !rect.isEmpty) {
                final src = Size(img.width.toDouble(), img.height.toDouble());
                final fit = applyBoxFit(BoxFit.contain, src, rect.size);
                canvas.drawImageRect(
                  img,
                  Offset.zero & src,
                  Alignment.center.inscribe(fit.destination, rect),
                  paint..filterQuality = FilterQuality.medium,
                );
              }
            case 'text':
              if (rect.isEmpty) break;
              final value = '${frame.eval(layer['text'])}';
              ExtensionScene.check(value.length <= 512);
              final font = n('font', 18).clamp(4.0, 256.0);
              final weight = n('weight', 500).toInt() ~/ 100;
              final key = '$font/$weight/${ink.toARGB32()}/$value';
              if (cache.text.length >= 96) {
                cache.text.remove(cache.text.keys.first)?.dispose();
              }
              final tp = cache.text.putIfAbsent(
                key,
                () => TextPainter(
                  text: TextSpan(
                    text: value,
                    style: TextStyle(
                      fontFamily: 'Board Sans',
                      fontSize: font,
                      fontWeight: FontWeight.values[(weight - 1).clamp(0, 8)],
                      height: 1.1,
                      color: ink,
                    ),
                  ),
                  textDirection: TextDirection.ltr,
                  maxLines: 1,
                )..layout(),
              );
              final scale = math.min(
                1.0,
                math.min(
                  rect.width / math.max(1, tp.width),
                  rect.height / tp.height,
                ),
              );
              final align = n('align', .5).clamp(0, 1);
              canvas.translate(
                (rect.width - tp.width * scale) * align,
                (rect.height - tp.height * scale) / 2,
              );
              canvas.scale(scale);
              tp.paint(canvas, Offset.zero);
          }
          canvas.restore();
        }
      }

      draw(view['draw'], 1);
    } catch (_) {
      cache.fault();
    } finally {
      canvas.restoreToCount(start);
      measure(watch.elapsedMicroseconds);
    }
  }

  @override
  bool shouldRepaint(_ScenePainter oldDelegate) => true;
}
