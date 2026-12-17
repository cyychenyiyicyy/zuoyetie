import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Cozy Scandinavian-storybook light winter Christmas atmosphere backdrop:
/// - Warm sunlit cream-snow gradient with soft glowing winter bokeh & snowflakes
/// - Soft watercolor rolling snowbanks, frosted pine forest, and tiny warm-lit
///   holiday chalet silhouettes framing the lower horizon
/// - Refined corner frosted pine-bough swags with holly berries, velvet crimson
///   ribbon bows, and a delicate champagne-gold starlight thread across the top
///   (completely replaces heavy dark bulbs with an airy, refined holiday frame!)
/// 100% pure Flutter vector art (zero AI images, zero emoji).
class ChristmasAtmosphereBackdrop extends StatelessWidget {
  const ChristmasAtmosphereBackdrop({
    super.key,
    required this.child,
    this.topContentInset = 18,
  });

  final Widget child;
  final double topContentInset;

  @override
  Widget build(BuildContext context) {
    return Stack(
      key: const ValueKey('christmas-atmosphere-board'),
      fit: StackFit.expand,
      children: <Widget>[
        // Warm sunlit Nordic winter wonderland canvas
        const IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _NordicWinterWonderlandPainter(),
              size: Size.infinite,
            ),
          ),
        ),

        // Foreground homework cards / check-in / plugin page
        Padding(
          padding: EdgeInsets.only(top: topContentInset),
          child: child,
        ),

        // Airy frosted pine corners + champagne gold starlight thread at top
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 68,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _PineAndStarlightTopFramePainter(),
                size: Size.infinite,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NordicWinterWonderlandPainter extends CustomPainter {
  const _NordicWinterWonderlandPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final rect = Offset.zero & size;

    // 1. Cozy sunlit winter morning cream-to-soft-blush gradient
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Color(0xFFFDF7EE),
            Color(0xFFFAF0E3),
            Color(0xFFF6EBDC),
            Color(0xFFFCF7F0),
          ],
          stops: <double>[0.0, 0.38, 0.78, 1.0],
        ).createShader(rect),
    );

    // 2. Warm festive candlelight/sunbeam radial glow in upper center-right
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.65, -0.75),
          radius: 0.95,
          colors: <Color>[
            const Color(0xFFFFF3D4).withValues(alpha: 0.72),
            const Color(0xFFFCE2CE).withValues(alpha: 0.22),
            Colors.transparent,
          ],
        ).createShader(rect),
    );

    // Subtle soft evergreen mist tint near bottom corners for visual depth
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.85, 0.95),
          radius: 0.65,
          colors: <Color>[
            const Color(0xFFCDE2D3).withValues(alpha: 0.35),
            Colors.transparent,
          ],
        ).createShader(rect),
    );

    // 3. Soft drifting snow bokeh + delicate crystalline Nordic snowflakes
    _drawDelicateSnowAndGoldDust(canvas, size);

    // 4. Layered soft watercolor snowdrifts along the lower horizon
    final backHill = Path()
      ..moveTo(0, size.height * 0.86)
      ..quadraticBezierTo(
        size.width * 0.24,
        size.height * 0.80,
        size.width * 0.50,
        size.height * 0.85,
      )
      ..quadraticBezierTo(
        size.width * 0.78,
        size.height * 0.90,
        size.width,
        size.height * 0.83,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(backHill, Paint()..color = const Color(0xFFEEE4D6));

    final frontHill = Path()
      ..moveTo(0, size.height * 0.91)
      ..quadraticBezierTo(
        size.width * 0.30,
        size.height * 0.87,
        size.width * 0.58,
        size.height * 0.91,
      )
      ..quadraticBezierTo(
        size.width * 0.84,
        size.height * 0.94,
        size.width,
        size.height * 0.89,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(frontHill, Paint()..color = const Color(0xFFFFFDF9));

    // 5. Soft watercolor frosted pines + cozy winter chalets in lower corners
    final baseY = size.height * 0.94;
    _drawSoftPine(canvas, Offset(size.width * 0.030, baseY), 76, 46, const Color(0xFF3E7857));
    _drawSoftPine(canvas, Offset(size.width * 0.068, baseY + 5), 54, 34, const Color(0xFF56906F));
    _drawSoftPine(canvas, Offset(size.width * 0.970, baseY), 78, 48, const Color(0xFF3E7857));
    _drawSoftPine(canvas, Offset(size.width * 0.930, baseY + 5), 56, 36, const Color(0xFF56906F));

    if (size.width >= 960) {
      _drawCozyChalet(canvas, Offset(size.width * 0.118, baseY + 2), 44);
      _drawCozyChalet(canvas, Offset(size.width * 0.882, baseY + 2), 40);
    }
  }

  void _drawDelicateSnowAndGoldDust(Canvas canvas, Size size) {
    final flakePaint = Paint()
      ..color = const Color(0xFFD5B78E).withValues(alpha: 0.34)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;
    final snowPuff = Paint()..color = Colors.white.withValues(alpha: 0.78);
    final goldDust = Paint()
      ..color = const Color(0xFFE3B14B).withValues(alpha: 0.42);

    const flakes = <(double, double, double)>[
      (0.05, 0.16, 10.0),
      (0.16, 0.11, 7.0),
      (0.32, 0.09, 8.0),
      (0.50, 0.10, 7.5),
      (0.68, 0.09, 8.5),
      (0.84, 0.12, 7.5),
      (0.95, 0.18, 9.5),
      (0.025, 0.46, 8.0),
      (0.975, 0.48, 8.5),
      (0.03, 0.73, 7.0),
      (0.97, 0.72, 7.5),
      (0.28, 0.87, 6.5),
      (0.72, 0.86, 6.5),
    ];

    for (final (fx, fy, r) in flakes) {
      final c = Offset(fx * size.width, fy * size.height);
      for (var k = 0; k < 3; k++) {
        final angle = k * math.pi / 3.0;
        final dx = math.cos(angle) * r;
        final dy = math.sin(angle) * r;
        canvas.drawLine(c - Offset(dx, dy), c + Offset(dx, dy), flakePaint);
      }
      canvas.drawCircle(c, 2.0, snowPuff);
    }

    for (var i = 0; i < 48; i++) {
      final fx = ((i * 89 + 17) % 1000) / 1000.0;
      final fy = ((i * 151 + 31) % 920) / 1000.0;
      final pos = Offset(fx * size.width, fy * size.height);
      if (i % 6 == 0) {
        const sr = 4.6;
        final p = Path()
          ..moveTo(pos.dx, pos.dy - sr)
          ..quadraticBezierTo(pos.dx, pos.dy, pos.dx + sr, pos.dy)
          ..quadraticBezierTo(pos.dx, pos.dy, pos.dx, pos.dy + sr)
          ..quadraticBezierTo(pos.dx, pos.dy, pos.dx - sr, pos.dy)
          ..close();
        canvas.drawPath(p, goldDust);
      } else {
        final r = (i % 5 == 0) ? 4.2 : ((i % 3 == 0) ? 2.6 : 1.8);
        canvas.drawCircle(pos, r, snowPuff);
      }
    }
  }

  void _drawSoftPine(
    Canvas canvas,
    Offset base,
    double h,
    double w,
    Color baseGreen,
  ) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(base.dx, base.dy - h * 0.08),
          width: w * 0.18,
          height: h * 0.16,
        ),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFF9C6D49).withValues(alpha: 0.72),
    );

    for (var tier = 0; tier < 3; tier++) {
      final topY = base.dy - h * (0.48 + tier * 0.25);
      final botY = base.dy - h * (0.14 + tier * 0.22);
      final hw = w * (0.50 - tier * 0.10);
      final alpha = 0.65 + tier * 0.11;

      final bough = Path()
        ..moveTo(base.dx, topY)
        ..lineTo(base.dx + hw, botY)
        ..quadraticBezierTo(base.dx, botY + 5, base.dx - hw, botY)
        ..close();
      canvas.drawPath(bough, Paint()..color = baseGreen.withValues(alpha: alpha));

      // Soft dusted snow tip
      final snowH = (botY - topY) * 0.36;
      final snowW = hw * 0.38;
      final snow = Path()
        ..moveTo(base.dx, topY)
        ..lineTo(base.dx + snowW, topY + snowH)
        ..quadraticBezierTo(base.dx, topY + snowH + 4, base.dx - snowW, topY + snowH)
        ..close();
      canvas.drawPath(snow, Paint()..color = Colors.white.withValues(alpha: 0.85));
    }

    // Tiny golden star topper
    canvas.drawCircle(
      Offset(base.dx, base.dy - h * 0.99),
      3.4,
      Paint()..color = const Color(0xFFEAB845).withValues(alpha: 0.90),
    );
  }

  void _drawCozyChalet(Canvas canvas, Offset base, double w) {
    final h = w * 0.72;
    // Cottage wall (warm gingerbread tone)
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(base.dx - w * 0.42, base.dy - h * 0.62, w * 0.84, h * 0.62),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFFD69F6E).withValues(alpha: 0.65),
    );
    // Warm glowing amber window
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(base.dx, base.dy - h * 0.32),
          width: w * 0.26,
          height: h * 0.26,
        ),
        const Radius.circular(2.5),
      ),
      Paint()..color = const Color(0xFFFFD875),
    );
    // Cozy crimson pitched roof + snow blanket
    final roof = Path()
      ..moveTo(base.dx, base.dy - h * 1.05)
      ..lineTo(base.dx + w * 0.56, base.dy - h * 0.54)
      ..lineTo(base.dx - w * 0.56, base.dy - h * 0.54)
      ..close();
    canvas.drawPath(roof, Paint()..color = const Color(0xFFC94A44).withValues(alpha: 0.75));

    final snowRoof = Path()
      ..moveTo(base.dx, base.dy - h * 1.08)
      ..lineTo(base.dx + w * 0.56, base.dy - h * 0.56)
      ..lineTo(base.dx + w * 0.44, base.dy - h * 0.50)
      ..lineTo(base.dx, base.dy - h * 0.88)
      ..lineTo(base.dx - w * 0.44, base.dy - h * 0.50)
      ..lineTo(base.dx - w * 0.56, base.dy - h * 0.56)
      ..close();
    canvas.drawPath(snowRoof, Paint()..color = Colors.white.withValues(alpha: 0.92));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Refined airy top holiday frame:
/// - Delicate champagne-gold scalloped thread with miniature hanging golden
///   stars, tiny frosted snowflakes, and crimson berries
/// - Soft layered watercolor evergreen pine sprigs & velvet red bows framing
///   the left and right top corners (zero clunky cartoon bulbs!)
class _PineAndStarlightTopFramePainter extends CustomPainter {
  const _PineAndStarlightTopFramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;

    // 1. Delicate golden starlight swags across the top margin
    final swagCount = math.max(3, (size.width / 290).round());
    final swagWidth = size.width / swagCount;
    final threadPaint = Paint()
      ..color = const Color(0xFFD5A94E).withValues(alpha: 0.52)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;

    for (var s = 0; s < swagCount; s++) {
      final x0 = s * swagWidth;
      final x1 = (s + 1) * swagWidth;
      final midX = (x0 + x1) * 0.5;
      const topY = 2.0;
      const sagY = 17.0;

      final curve = Path()
        ..moveTo(x0, topY)
        ..quadraticBezierTo(midX, sagY, x1, topY);
      canvas.drawPath(curve, threadPaint);

      // Three delicate hanging ornaments per swag (alternating tiny gold star,
      // pearl snow-dot, and tiny crimson bauble)
      for (var k = 1; k <= 3; k++) {
        final t = k / 4.0;
        final ox = x0 + swagWidth * t;
        final oy =
            (1 - t) * (1 - t) * topY +
            2 * (1 - t) * t * sagY +
            t * t * topY;

        final dropLen = k == 2 ? 9.5 : 5.5;
        canvas.drawLine(
          Offset(ox, oy),
          Offset(ox, oy + dropLen),
          Paint()
            ..color = const Color(0xFFD5A94E).withValues(alpha: 0.45)
            ..strokeWidth = 0.9,
        );

        final p = Offset(ox, oy + dropLen + 3.2);
        if (k == 2) {
          // Soft golden star glow + crisp 4-point star
          canvas.drawCircle(
            p,
            8.0,
            Paint()
              ..shader = RadialGradient(
                colors: <Color>[
                  const Color(0xFFF5C95D).withValues(alpha: 0.32),
                  Colors.transparent,
                ],
              ).createShader(Rect.fromCircle(center: p, radius: 8.0)),
          );
          _drawMiniStar(canvas, p, 4.8, const Color(0xFFE5B13E));
        } else if ((s + k).isEven) {
          // Delicate crimson velvet pearl berry
          canvas.drawCircle(p, 3.0, Paint()..color = const Color(0xFFCF3C36));
          canvas.drawCircle(
            p + const Offset(-0.8, -0.8),
            1.0,
            Paint()..color = Colors.white.withValues(alpha: 0.8),
          );
        } else {
          // Frosted white snowdrop bead
          canvas.drawCircle(p, 2.8, Paint()..color = Colors.white);
          canvas.drawCircle(
            p,
            2.8,
            Paint()
              ..color = const Color(0xFFD5B78E).withValues(alpha: 0.55)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.9,
          );
        }
      }

      // Small holly sprig pinned cleanly at each swag peak
      if (s > 0) {
        _drawMiniHollyPin(canvas, Offset(x0, topY + 4.5));
      }
    }

    // 2. Soft lush corner pine sprigs + satin red ribbon bows on top-left & top-right
    _drawCornerPineSprig(canvas, const Offset(16, 6), flipX: false);
    _drawCornerPineSprig(canvas, Offset(size.width - 16, 6), flipX: true);
  }

  void _drawMiniStar(Canvas canvas, Offset c, double r, Color color) {
    final ri = r * 0.36;
    final p = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + ri, c.dy - ri)
      ..lineTo(c.dx + r, c.dy)
      ..lineTo(c.dx + ri, c.dy + ri)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - ri, c.dy + ri)
      ..lineTo(c.dx - r, c.dy)
      ..lineTo(c.dx - ri, c.dy - ri)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  void _drawMiniHollyPin(Canvas canvas, Offset c) {
    final leaf1 = Paint()..color = const Color(0xFF337A52);
    final leaf2 = Paint()..color = const Color(0xFF4C996D);
    canvas.drawOval(
      Rect.fromCenter(center: c + const Offset(-6, 0), width: 11, height: 5.5),
      leaf1,
    );
    canvas.drawOval(
      Rect.fromCenter(center: c + const Offset(6, 0), width: 11, height: 5.5),
      leaf2,
    );
    final berry = Paint()..color = const Color(0xFFCF3C36);
    canvas.drawCircle(c + const Offset(-1.8, 0.5), 2.3, berry);
    canvas.drawCircle(c + const Offset(1.8, 0.5), 2.3, berry);
    canvas.drawCircle(c + const Offset(0, 2.5), 2.2, berry);
  }

  void _drawCornerPineSprig(
    Canvas canvas,
    Offset origin, {
    required bool flipX,
  }) {
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    if (flipX) canvas.scale(-1, 1);

    // Three layered soft pine leaf fronds fanning gently outward
    const frondSpecs = <(double, double, double, Color)>[
      (0.12, 46, 13, Color(0xFF286645)),
      (0.42, 38, 11, Color(0xFF3E875E)),
      (0.75, 28, 9, Color(0xFF5FA37B)),
    ];
    for (final (angle, len, width, color) in frondSpecs) {
      canvas.save();
      canvas.rotate(angle);
      final leaf = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(len * 0.52, -width * 0.65, len, 0)
        ..quadraticBezierTo(len * 0.52, width * 0.65, 0, 0)
        ..close();
      canvas.drawPath(leaf, Paint()..color = color.withValues(alpha: 0.88));
      canvas.restore();
    }

    // Satin crimson bow + tiny golden berry cluster at the corner knot
    final bow = Paint()..color = const Color(0xFFC93832);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(2, 4), width: 13, height: 8),
      bow,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(14, 7), width: 13, height: 8),
      bow,
    );
    canvas.drawCircle(
      const Offset(8, 5.5),
      3.5,
      Paint()..color = const Color(0xFFE5534C),
    );
    canvas.drawCircle(
      const Offset(22, 13),
      2.6,
      Paint()..color = const Color(0xFFCF3C36),
    );
    canvas.drawCircle(
      const Offset(26, 10),
      2.3,
      Paint()..color = const Color(0xFFEAB845),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
