import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/frame_pressure.dart';
import '../../../core/theme/theme_canvas.dart';
import '../../../core/theme/zuoyetie_tokens.dart';

/// Decorative layers never intercept clicks or replace the semantic homework.
class ThemeBackdrop extends StatelessWidget {
  const ThemeBackdrop({
    super.key,
    required this.child,
    this.bindings = const {},
  });
  final Widget child;
  final Map<String, String> bindings;
  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final pack = t.pack;
    final scene = pack.canvas;
    final top = pack.color('board', 'top'),
        bottom = pack.color('board', 'bottom');
    final image = pack.background;
    if (top == null && bottom == null && image == null && scene == null) {
      return child;
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        if (top != null || bottom != null)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [top ?? t.surface, bottom ?? t.surface],
              ),
            ),
          ),
        if (image != null)
          IgnorePointer(
            child: Image.memory(
              image,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              opacity: AlwaysStoppedAnimation(
                pack.number('board', 'opacity', 1),
              ),
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        if (scene != null && scene.back.isNotEmpty)
          ArtSurface(layers: scene.back, view: scene.size, bindings: bindings),
        child,
        if (scene != null && scene.front.isNotEmpty)
          ArtSurface(layers: scene.front, view: scene.size, bindings: bindings),
      ],
    );
  }
}

class ArtSurface extends StatelessWidget {
  const ArtSurface({
    super.key,
    required this.layers,
    required this.view,
    required this.bindings,
  });
  final List<ArtLayer> layers;
  final Size view;
  final Map<String, String> bindings;
  @override
  Widget build(BuildContext context) {
    final font = ZuoyetieTokens.of(context).pack.font;
    final animated = layers.any((l) => l.animated);
    // Static and moving batches preserve z order without repainting all
    // the detailed illustrations whenever a small decoration moves.
    final batches = <List<ArtLayer>>[];
    for (final layer in layers) {
      if (batches.isEmpty || batches.last.first.animated != layer.animated) {
        batches.add([]);
      }
      batches.last.add(layer);
    }
    if (!animated || batches.length > 12) {
      return _Batch(
        layers: layers,
        view: view,
        bindings: bindings,
        font: font,
        animated: animated,
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final batch in batches)
          _Batch(
            layers: batch,
            view: view,
            bindings: bindings,
            font: font,
            animated: batch.first.animated,
          ),
      ],
    );
  }
}

class _Batch extends StatefulWidget {
  const _Batch({
    required this.layers,
    required this.view,
    required this.bindings,
    required this.font,
    required this.animated,
  });
  final List<ArtLayer> layers;
  final Size view;
  final Map<String, String> bindings;
  final String? font;
  final bool animated;
  @override
  State<_Batch> createState() => _BatchState();
}

class _BatchState extends State<_Batch>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final time = ValueNotifier<double>(0);
  late final Ticker ticker = createTicker(_tick);
  final pressure = FramePressure();
  bool reduced = false;
  int painted = 0;
  static const interval = 40000;

  void _tick(Duration elapsed) {
    if (pressure.sample(elapsed)) {
      // Freeze the decorative batch. Never keep animating a full-screen
      // backdrop after the foreground has yielded to compositor pressure.
      reduced = true;
      ticker.stop();
      return;
    }
    final step = elapsed.inMicroseconds ~/ interval;
    if (step <= painted) return;
    time.value += (step - painted) * .04;
    painted = step;
  }

  bool visible = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sync();
  }

  @override
  void didUpdateWidget(_Batch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animated != widget.animated ||
        oldWidget.layers.firstOrNull != widget.layers.firstOrNull) {
      reduced = false;
      sync();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    visible = state == AppLifecycleState.resumed;
    sync();
  }

  void sync() {
    final play =
        widget.animated &&
        visible &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (play && !reduced) {
      if (!ticker.isActive) {
        pressure.reset();
        painted = 0;
        ticker.start();
      }
    } else {
      ticker.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker.dispose();
    time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        isComplex: true,
        willChange: widget.animated,
        painter: _ArtPainter(widget, time),
      ),
    ),
  );
}

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.batch, this.time) : super(repaint: time);
  final _Batch batch;
  final ValueNotifier<double> time;
  static final fields = RegExp(
    r'\{(date|subjects|total|subject|count|index)\}',
  );
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(
      size.width / batch.view.width,
      size.height / batch.view.height,
    );
    for (final layer in batch.layers) {
      draw(canvas, layer, 1);
    }
    canvas.restore();
  }

  void draw(Canvas c, ArtLayer layer, double opacity) {
    final v = layer.value;
    final duration = layer.duration;
    for (var i = 0; i < layer.repeat; i++) {
      var p = duration == 0
          ? 0.0
          : ((time.value - v('delay')) / duration + i * v('phase')) % 1;
      if (layer.alternate) p = 1 - (2 * p - 1).abs();
      final alpha =
          opacity *
          ui.lerpDouble(v('opacity', 1), v('fade', v('opacity', 1)), p)!;
      if (alpha <= 0) continue;
      c.save();
      c.translate(
        v('x') + i * v('stepX') + p * v('moveX'),
        v('y') + i * v('stepY') + p * v('moveY'),
      );
      c.rotate(
        (v('rotate') + i * v('stepRotate') + p * v('turn')) * math.pi / 180,
      );
      c.scale(v('scaleX', 1), v('scaleY', 1));
      if (layer.clip) {
        c.clipRect(Rect.fromLTWH(0, 0, v('width', 100), v('height', 100)));
      }
      if (layer.children.isNotEmpty) {
        for (final child in layer.children) {
          draw(c, child, alpha);
        }
      } else if (layer.text != null) {
        if (fields
            .allMatches(layer.text!)
            .any((m) => !batch.bindings.containsKey(m[1]))) {
          c.restore();
          continue;
        }
        final text = layer.text!.replaceAllMapped(
          fields,
          (m) => batch.bindings[m[1]] ?? '',
        );
        final color = layer.colors.first;
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              color: color.withValues(alpha: alpha * color.a),
              fontFamily: batch.font,
              fontFamilyFallback: ZuoyetieTokens.cjkFontFallback,
              fontSize: v('size', 24),
              fontWeight:
                  FontWeight.values[(v('weight', 500) / 100).round() - 1],
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: v('width', batch.view.width));
        painter.paint(c, Offset.zero);
        painter.dispose();
      } else {
        paintShape(c, layer, alpha);
      }
      c.restore();
    }
  }

  void paintShape(Canvas c, ArtLayer layer, double alpha) {
    final path = layer.shape!;
    if (layer.colors.isNotEmpty) {
      final paint = Paint();
      final colors = layer.colors
          .map((color) => color.withValues(alpha: alpha * color.a))
          .toList();
      if (colors.length == 1) {
        paint.color = colors.first;
      } else {
        final rect = path.getBounds();
        final r = math.max(.01, rect.longestSide / 2);
        final axis = Offset.fromDirection(
          layer.value('angle', 90) * math.pi / 180,
        );
        final delta =
            axis *
            math.max(
              .01,
              (axis.dx.abs() * rect.width + axis.dy.abs() * rect.height) / 2,
            );
        final stops = List<double>.generate(
          colors.length,
          (i) => i / (colors.length - 1),
        );
        paint.shader = layer.radial
            ? ui.Gradient.radial(rect.center, r, colors, stops)
            : ui.Gradient.linear(
                rect.center - delta,
                rect.center + delta,
                colors,
                stops,
              );
      }
      c.drawPath(path, paint);
    }
    final stroke = layer.stroke;
    if (stroke != null) {
      c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..strokeWidth = layer.value('strokeWidth', 1)
          ..color = stroke.withValues(alpha: alpha * stroke.a),
      );
    }
  }

  @override
  bool shouldRepaint(_ArtPainter old) =>
      old.batch.view != batch.view ||
      old.batch.font != batch.font ||
      old.batch.layers != batch.layers ||
      !mapEquals(old.batch.bindings, batch.bindings);
}
