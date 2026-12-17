import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Lightweight Christmas atmosphere layer rendered behind and along the top
/// edge of the standard LPT 3-column homework board when `theme == 'christmas'`:
/// - Cozy winter night pine-teal gradient + gentle falling snow bokeh
/// - Festive draped fairy-light string with glowing crimson, gold, mint, and
///   ice-blue Christmas bulbs along the top margin
/// Zero layout disruption: every SubjectCard keeps its original layout,
/// CardStudio styling, and full classroom legibility.
class ChristmasAtmosphereBackdrop extends StatelessWidget {
  const ChristmasAtmosphereBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      key: const ValueKey('christmas-atmosphere-board'),
      fit: StackFit.expand,
      children: <Widget>[
        // Background winter night sky + subtle snow bokeh + snowy bottom horizon
        const IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _ChristmasAtmospherePainter(),
              size: Size.infinite,
            ),
          ),
        ),

        // Standard full-size homework board (shifted slightly below the lights)
        Padding(padding: const EdgeInsets.only(top: 18), child: child),

        // Draped Christmas fairy-light bulbs along the very top edge
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 52,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _ChristmasStringLightsPainter(),
                size: Size.infinite,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ChristmasAtmospherePainter extends CustomPainter {
  const _ChristmasAtmospherePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // Deep cozy winter evergreen night sky gradient
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(0xFF081412),
          Color(0xFF0B1C17),
          Color(0xFF0F241D),
          Color(0xFF0A1814),
        ],
        stops: <double>[0.0, 0.35, 0.78, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    // Subtle warm golden festive glow near the top string lights
    final topWarmGlow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, -1.05),
        radius: 0.95,
        colors: <Color>[
          const Color(0xFFF5C451).withValues(alpha: 0.14),
          const Color(0xFFD94343).withValues(alpha: 0.05),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, topWarmGlow);

    // Soft snow-covered rolling hills along the very bottom behind the dock
    final hillPath = Path()
      ..moveTo(0, size.height * 0.90)
      ..quadraticBezierTo(
        size.width * 0.25,
        size.height * 0.85,
        size.width * 0.50,
        size.height * 0.89,
      )
      ..quadraticBezierTo(
        size.width * 0.78,
        size.height * 0.93,
        size.width,
        size.height * 0.87,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      hillPath,
      Paint()..color = const Color(0xFFE6F4EE).withValues(alpha: 0.07),
    );

    // Subtle distant pine tree silhouettes at left & right bottom corners
    final pinePaint = Paint()
      ..color = const Color(0xFF1A4233).withValues(alpha: 0.35);
    void drawMiniPine(double x, double baseY, double h, double w) {
      for (var tier = 0; tier < 3; tier++) {
        final ty = baseY - h * (0.45 + tier * 0.28);
        final by = baseY - h * (tier * 0.24);
        final hw = w * (0.52 - tier * 0.12);
        final p = Path()
          ..moveTo(x, ty)
          ..lineTo(x + hw, by)
          ..lineTo(x - hw, by)
          ..close();
        canvas.drawPath(p, pinePaint);
      }
    }

    drawMiniPine(size.width * 0.04, size.height * 0.92, 76, 46);
    drawMiniPine(size.width * 0.08, size.height * 0.93, 54, 34);
    drawMiniPine(size.width * 0.96, size.height * 0.92, 78, 48);
    drawMiniPine(size.width * 0.92, size.height * 0.93, 52, 32);

    // Deterministic gentle snow bokeh & twinkling star dots (zero CPU spin)
    final dotPaint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < 68; i++) {
      final fx = ((i * 79 + 23) % 1000) / 1000.0;
      final fy = ((i * 149 + 37) % 940) / 1000.0;
      final r = (i % 7 == 0) ? 2.6 : ((i % 3 == 0) ? 1.7 : 1.1);
      final alpha = (i % 5 == 0) ? 0.34 : 0.16;
      dotPaint.color = (i % 8 == 0)
          ? const Color(0xFFFFE59A).withValues(alpha: alpha)
          : Colors.white.withValues(alpha: alpha);
      canvas.drawCircle(
        Offset(fx * size.width, fy * size.height),
        r,
        dotPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Paints a cozy draped string of glowing Christmas fairy-light bulbs across
/// the top edge of the board.
class _ChristmasStringLightsPainter extends CustomPainter {
  const _ChristmasStringLightsPainter();

  static const List<Color> _bulbPalette = <Color>[
    Color(0xFFFF6B6B), // Warm Christmas crimson
    Color(0xFFFFD166), // Warm golden amber
    Color(0xFF6EE7B7), // Pine emerald mint
    Color(0xFF7DD3FC), // Frosty winter blue
    Color(0xFFFFB703), // Lantern gold
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;

    // Divide width into graceful scalloped swags (~220px each)
    final swagCount = math.max(3, (size.width / 230).round());
    final swagWidth = size.width / swagCount;

    final wirePaint = Paint()
      ..color = const Color(0xFF2B4A3E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final socketPaint = Paint()..color = const Color(0xFF1F3B30);

    var bulbIndex = 0;
    for (var s = 0; s < swagCount; s++) {
      final x0 = s * swagWidth;
      final x1 = (s + 1) * swagWidth;
      final midX = (x0 + x1) * 0.5;
      const topY = 2.0;
      const sagY = 20.0;

      // Draped dark evergreen wire
      final wire = Path()
        ..moveTo(x0, topY)
        ..quadraticBezierTo(midX, sagY, x1, topY);
      canvas.drawPath(wire, wirePaint);

      // 4 glowing Christmas teardrop bulbs per swag
      const bulbsPerSwag = 4;
      for (var b = 1; b <= bulbsPerSwag; b++) {
        final t = b / (bulbsPerSwag + 1);
        final bx = x0 + swagWidth * t;
        // Quadratic Bezier Y at t: (1-t)^2*y0 + 2(1-t)t*yc + t^2*y1
        final by =
            (1 - t) * (1 - t) * topY +
            2 * (1 - t) * t * sagY +
            t * t * topY;

        final color = _bulbPalette[bulbIndex % _bulbPalette.length];
        bulbIndex++;

        // Soft radial warm glow halo behind the bulb
        final glowCenter = Offset(bx, by + 10);
        final glowPaint = Paint()
          ..shader = RadialGradient(
            colors: <Color>[
              color.withValues(alpha: 0.42),
              color.withValues(alpha: 0.12),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: glowCenter, radius: 18));
        canvas.drawCircle(glowCenter, 18, glowPaint);

        // Tiny dark lamp socket cap
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(bx, by + 2.5), width: 5, height: 4.5),
            const Radius.circular(1.5),
          ),
          socketPaint,
        );

        // Teardrop glass bulb
        final bulbPath = Path()
          ..moveTo(bx - 3.0, by + 4.5)
          ..quadraticBezierTo(bx - 4.8, by + 11.5, bx, by + 15.0)
          ..quadraticBezierTo(bx + 4.8, by + 11.5, bx + 3.0, by + 4.5)
          ..close();
        canvas.drawPath(bulbPath, Paint()..color = color);

        // Specular highlight dot inside the bulb
        canvas.drawCircle(
          Offset(bx - 1.2, by + 8.5),
          1.2,
          Paint()..color = Colors.white.withValues(alpha: 0.85),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
