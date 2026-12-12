import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class _SnowFlake {
  _SnowFlake({
    required this.x,
    required this.y,
    required this.r,
    required this.vy,
    required this.vx,
    required this.alpha,
    required this.phase,
    required this.isCrystal,
    required this.spin,
  });

  double x;
  double y;
  final double r;
  final double vy;
  final double vx;
  final double alpha;
  double phase;
  final bool isCrystal;
  final double spin;
}

class _BurstParticle {
  _BurstParticle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.r,
    required this.life,
  });

  double x;
  double y;
  double vx;
  double vy;
  final double r;
  double life;
}

/// Controller allowing interactive snowman clicks to emit snow bursts on the canvas.
class WinterSnowController extends ChangeNotifier {
  final List<Offset> _pendingBursts = <Offset>[];

  void emitBurstAt(Offset normalizedOrGlobal) {
    _pendingBursts.add(normalizedOrGlobal);
    notifyListeners();
  }

  List<Offset> drainBursts() {
    if (_pendingBursts.isEmpty) return const <Offset>[];
    final out = List<Offset>.from(_pendingBursts);
    _pendingBursts.clear();
    return out;
  }
}

/// Throttled ~30fps Flutter CustomPainter winter scene (aurora gradient, soft snow,
/// 6-arm ice crystals, 4-point star glints, bokeh, and interactive snowman bursts).
class WinterSnowLayer extends StatefulWidget {
  const WinterSnowLayer({
    super.key,
    required this.enabled,
    required this.hasBoardContent,
    this.controller,
  });

  final bool enabled;
  final bool hasBoardContent;
  final WinterSnowController? controller;

  @override
  State<WinterSnowLayer> createState() => _WinterSnowLayerState();
}

class _WinterSnowLayerState extends State<WinterSnowLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ticker;
  final math.Random _rand = math.Random(20261212);
  final List<_SnowFlake> _flakes = <_SnowFlake>[];
  final List<_BurstParticle> _bursts = <_BurstParticle>[];
  Size _lastSize = Size.zero;
  int _lastTickMs = 0;

  @override
  void initState() {
    super.initState();
    _ticker = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    )..addListener(_onFrame);
    widget.controller?.addListener(_onBurstRequest);
    if (widget.enabled) {
      _ticker.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant WinterSnowLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onBurstRequest);
      widget.controller?.addListener(_onBurstRequest);
    }
    if (widget.enabled && !_ticker.isAnimating) {
      _ticker.repeat();
    } else if (!widget.enabled && _ticker.isAnimating) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onBurstRequest);
    _ticker.dispose();
    super.dispose();
  }

  void _onBurstRequest() {
    final bursts = widget.controller?.drainBursts() ?? const <Offset>[];
    for (final origin in bursts) {
      for (var i = 0; i < 10 && _bursts.length < 30; i++) {
        final angle = _rand.nextDouble() * math.pi * 2;
        final speed = 1.4 + _rand.nextDouble() * 3.0;
        _bursts.add(_BurstParticle(
          x: origin.dx,
          y: origin.dy,
          vx: math.cos(angle) * speed,
          vy: math.sin(angle) * speed - 1.6,
          r: 2.0 + _rand.nextDouble() * 3.0,
          life: 1.0,
        ));
      }
    }
  }

  void _ensureFlakes(Size size) {
    if (size.isEmpty) return;
    final wide = size.width >= 1100;
    final targetCount = wide ? 44 : 30;
    final crystalCount = wide ? 8 : 5;
    if (_flakes.length == targetCount && _lastSize == size) return;
    _lastSize = size;
    _flakes.clear();
    for (var i = 0; i < targetCount; i++) {
      final isCrystal = i < crystalCount;
      _flakes.add(_SnowFlake(
        x: _rand.nextDouble() * size.width,
        y: _rand.nextDouble() * size.height,
        r: isCrystal
            ? (5.0 + _rand.nextDouble() * 4.5)
            : (2.0 + _rand.nextDouble() * 3.8),
        vy: isCrystal
            ? (0.55 + _rand.nextDouble() * 0.65)
            : (0.45 + _rand.nextDouble() * 0.95),
        vx: -0.25 + _rand.nextDouble() * 0.5,
        alpha: isCrystal
            ? (0.52 + _rand.nextDouble() * 0.30)
            : (0.38 + _rand.nextDouble() * 0.42),
        phase: _rand.nextDouble() * math.pi * 2,
        isCrystal: isCrystal,
        spin: (_rand.nextBool() ? 1 : -1) * (0.01 + _rand.nextDouble() * 0.015),
      ));
    }
  }

  void _onFrame() {
    if (!widget.enabled || _lastSize.isEmpty) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    // Throttle to ~30fps (>= 30ms per frame) for ultra-low CPU usage on software rendering
    if (nowMs - _lastTickMs < 32) return;
    _lastTickMs = nowMs;

    for (final f in _flakes) {
      f.phase += f.isCrystal ? f.spin : 0.025;
      f.y += f.vy;
      f.x += f.vx + math.sin(f.phase) * 0.35;
      if (f.y > _lastSize.height + 12) {
        f.y = -12;
        f.x = _rand.nextDouble() * _lastSize.width;
      }
      if (f.x < -12) f.x = _lastSize.width + 12;
      if (f.x > _lastSize.width + 12) f.x = -12;
    }

    for (var i = _bursts.length - 1; i >= 0; i--) {
      final b = _bursts[i];
      b.x += b.vx;
      b.y += b.vy;
      b.vy += 0.09;
      b.life -= 0.038;
      if (b.life <= 0) {
        _bursts.removeAt(i);
      }
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          _ensureFlakes(size);
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              // Subtle winter aurora sky gradient
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Color(0xFFD8ECFC),
                      Color(0xFFE7F2FC),
                      Color(0xFFF3F8FD),
                    ],
                  ),
                ),
              ),
              if (widget.enabled)
                IgnorePointer(
                  child: CustomPaint(
                    size: size,
                    painter: _WinterSnowPainter(
                      flakes: _flakes,
                      bursts: _bursts,
                      dimFactor: widget.hasBoardContent ? 0.72 : 1.0,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _WinterSnowPainter extends CustomPainter {
  const _WinterSnowPainter({
    required this.flakes,
    required this.bursts,
    required this.dimFactor,
  });

  final List<_SnowFlake> flakes;
  final List<_BurstParticle> bursts;
  final double dimFactor;

  @override
  void paint(Canvas canvas, Size size) {
    final softPaint = Paint()..style = PaintingStyle.fill;
    final crystalPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;

    for (final f in flakes) {
      final a = (f.alpha * dimFactor).clamp(0.08, 0.95);
      if (f.isCrystal) {
        crystalPaint.color = const Color(0xFF90C8F2).withValues(alpha: a);
        canvas.save();
        canvas.translate(f.x, f.y);
        canvas.rotate(f.phase);
        for (var arm = 0; arm < 6; arm++) {
          final rad = arm * math.pi / 3;
          final dx = math.cos(rad) * f.r;
          final dy = math.sin(rad) * f.r;
          canvas.drawLine(Offset.zero, Offset(dx, dy), crystalPaint);
        }
        canvas.restore();
      } else {
        softPaint.color = Colors.white.withValues(alpha: a);
        canvas.drawCircle(Offset(f.x, f.y), f.r, softPaint);
      }
    }

    for (final b in bursts) {
      softPaint.color = Colors.white.withValues(alpha: b.life.clamp(0.0, 1.0));
      canvas.drawCircle(Offset(b.x, b.y), b.r, softPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _WinterSnowPainter oldDelegate) => true;
}
