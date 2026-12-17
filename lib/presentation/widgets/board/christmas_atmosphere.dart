import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../christmas/christmas_comic_ui.dart';

/// Light-mode comic winter Christmas atmosphere layer rendered behind and along
/// the top edge of the workspace when `theme == 'christmas'`:
/// - Bright snowy morning sky with subtle comic halftone print texture
/// - Rolling illustrated snowbanks, snow-frosted comic pine trees, snowman, and
///   wrapped gift box along the bottom margins
/// - Crisp vector 6-point snowflakes & manga sparkles
/// - Comic-inked evergreen Christmas garland, holly berries, bunting, and
///   chunky outlined fairy-light bulbs draped across the top edge
/// 100% pure Flutter vector paths (zero AI-generated images, zero emoji).
class ChristmasAtmosphereBackdrop extends StatelessWidget {
  const ChristmasAtmosphereBackdrop({
    super.key,
    required this.child,
    this.topContentInset = 24,
  });

  final Widget child;
  final double topContentInset;

  @override
  Widget build(BuildContext context) {
    return Stack(
      key: const ValueKey('christmas-atmosphere-board'),
      fit: StackFit.expand,
      children: <Widget>[
        // Background snowy morning comic winter landscape
        const IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _LightComicWinterScenePainter(),
              size: Size.infinite,
            ),
          ),
        ),

        // Foreground workspace shifted slightly below the comic garland
        Padding(
          padding: EdgeInsets.only(top: topContentInset),
          child: child,
        ),

        // Draped comic evergreen garland, holly berries & outlined Christmas bulbs
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 54,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _ComicChristmasGarlandPainter(),
                size: Size.infinite,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LightComicWinterScenePainter extends CustomPainter {
  const _LightComicWinterScenePainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final rect = Offset.zero & size;

    // 1. Bright frosty winter morning sky gradient (light, airy, cheerful)
    final skyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color(0xFFCDE9FC),
          Color(0xFFE7F4FD),
          Color(0xFFF6FAFF),
          Color(0xFFFFFDF8),
        ],
        stops: <double>[0.0, 0.34, 0.74, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, skyPaint);

    // 2. Soft cozy morning winter sun glow in upper-right sky
    final sunGlow = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0.78, -0.82),
        radius: 0.75,
        colors: <Color>[
          const Color(0xFFFFF7D6).withValues(alpha: 0.78),
          const Color(0xFFFFF4CC).withValues(alpha: 0.24),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, sunGlow);

    // 3. Classic comic Ben-Day halftone dot screen along the upper sky
    final dotPaint = Paint()
      ..color = const Color(0xFF7CB9E8).withValues(alpha: 0.16);
    const spacing = 22.0;
    final maxHalftoneY = math.min(size.height * 0.34, 260.0);
    for (double y = 14; y < maxHalftoneY; y += spacing) {
      final t = 1.0 - (y / maxHalftoneY);
      final r = 1.2 + 1.5 * t;
      final rowOffset = ((y / spacing).round().isOdd) ? spacing * 0.5 : 0.0;
      for (double x = rowOffset; x < size.width; x += spacing) {
        canvas.drawCircle(Offset(x, y), r, dotPaint);
      }
    }

    // 4. Crisp hand-drawn vector snowflakes & comic 4-point sparkles
    _drawSnowflakesAndSparkles(canvas, size);

    // 5. Layered comic snow hills along the bottom horizon
    final farHill = Path()
      ..moveTo(0, size.height * 0.86)
      ..quadraticBezierTo(
        size.width * 0.22,
        size.height * 0.79,
        size.width * 0.48,
        size.height * 0.85,
      )
      ..quadraticBezierTo(
        size.width * 0.76,
        size.height * 0.90,
        size.width,
        size.height * 0.82,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(farHill, Paint()..color = const Color(0xFFD8EEFD));
    canvas.drawPath(
      farHill,
      Paint()
        ..color = ChristmasComicPalette.ink.withValues(alpha: 0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    final nearHill = Path()
      ..moveTo(0, size.height * 0.91)
      ..quadraticBezierTo(
        size.width * 0.28,
        size.height * 0.87,
        size.width * 0.56,
        size.height * 0.91,
      )
      ..quadraticBezierTo(
        size.width * 0.82,
        size.height * 0.94,
        size.width,
        size.height * 0.89,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(nearHill, Paint()..color = const Color(0xFFFFFDF9));
    canvas.drawPath(
      nearHill,
      Paint()
        ..color = ChristmasComicPalette.ink.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    // 6. Illustrated snow-frosted comic Christmas pine trees in bottom margins
    final baseY = size.height * 0.94;
    _drawComicPineTree(canvas, Offset(size.width * 0.032, baseY), 74, 48);
    _drawComicPineTree(canvas, Offset(size.width * 0.072, baseY + 6), 52, 34);
    _drawComicPineTree(canvas, Offset(size.width * 0.968, baseY), 76, 50);
    _drawComicPineTree(canvas, Offset(size.width * 0.926, baseY + 6), 54, 36);

    // 7. Cute comic snowman on bottom-left & wrapped gift box on bottom-right
    if (size.width >= 900) {
      _drawComicSnowman(canvas, Offset(size.width * 0.115, baseY + 5), 0.92);
      _drawComicGiftBox(canvas, Offset(size.width * 0.885, baseY + 4), 28);
    }
  }

  void _drawSnowflakesAndSparkles(Canvas canvas, Size size) {
    final flakeStroke = Paint()
      ..color = const Color(0xFF7CBCEB).withValues(alpha: 0.52)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final flakeCore = Paint()..color = Colors.white.withValues(alpha: 0.92);
    final starFill = Paint()
      ..color = ChristmasComicPalette.starGold.withValues(alpha: 0.72);
    final snowDot = Paint()..color = Colors.white.withValues(alpha: 0.88);
    final snowDotRing = Paint()
      ..color = const Color(0xFF8CC4EC).withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // 14 crisp 6-spoke vector snowflakes distributed gracefully across canvas
    const flakes = <(double, double, double)>[
      (0.04, 0.14, 9.5),
      (0.11, 0.09, 6.5),
      (0.24, 0.12, 7.5),
      (0.39, 0.08, 6.0),
      (0.54, 0.11, 8.5),
      (0.71, 0.09, 7.0),
      (0.86, 0.13, 9.0),
      (0.95, 0.18, 7.5),
      (0.02, 0.44, 8.0),
      (0.98, 0.48, 8.5),
      (0.03, 0.72, 7.0),
      (0.97, 0.74, 7.5),
      (0.33, 0.87, 6.5),
      (0.67, 0.86, 6.5),
    ];

    for (final (fx, fy, r) in flakes) {
      final c = Offset(fx * size.width, fy * size.height);
      for (var k = 0; k < 3; k++) {
        final angle = k * math.pi / 3.0;
        final dx = math.cos(angle) * r;
        final dy = math.sin(angle) * r;
        canvas.drawLine(c - Offset(dx, dy), c + Offset(dx, dy), flakeStroke);
      }
      canvas.drawCircle(c, r * 0.25, flakeCore);
    }

    // Gentle snow puff dots + tiny 4-point comic sparkles
    for (var i = 0; i < 42; i++) {
      final fx = ((i * 83 + 19) % 1000) / 1000.0;
      final fy = ((i * 157 + 41) % 920) / 1000.0;
      final pos = Offset(fx * size.width, fy * size.height);
      if (i % 7 == 0) {
        const sr = 5.2;
        final p = Path()
          ..moveTo(pos.dx, pos.dy - sr)
          ..quadraticBezierTo(pos.dx, pos.dy, pos.dx + sr, pos.dy)
          ..quadraticBezierTo(pos.dx, pos.dy, pos.dx, pos.dy + sr)
          ..quadraticBezierTo(pos.dx, pos.dy, pos.dx - sr, pos.dy)
          ..quadraticBezierTo(pos.dx, pos.dy, pos.dx, pos.dy - sr)
          ..close();
        canvas.drawPath(p, starFill);
      } else {
        final r = (i % 4 == 0) ? 3.2 : 2.0;
        canvas.drawCircle(pos, r, snowDot);
        if (r > 2.5) canvas.drawCircle(pos, r, snowDotRing);
      }
    }
  }

  void _drawComicPineTree(Canvas canvas, Offset base, double h, double w) {
    final ink = Paint()
      ..color = ChristmasComicPalette.ink.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeJoin = StrokeJoin.round;

    // Trunk
    final trunk = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(base.dx, base.dy - h * 0.08),
        width: w * 0.22,
        height: h * 0.18,
      ),
      const Radius.circular(3),
    );
    canvas.drawRRect(trunk, Paint()..color = const Color(0xFF9E6238));
    canvas.drawRRect(trunk, ink);

    // Three snow-frosted tiered comic pine boughs
    final tierColors = <Color>[
      const Color(0xFF2B8450),
      const Color(0xFF359A5E),
      const Color(0xFF43AE6E),
    ];

    for (var tier = 0; tier < 3; tier++) {
      final topY = base.dy - h * (0.48 + tier * 0.26);
      final botY = base.dy - h * (0.14 + tier * 0.23);
      final hw = w * (0.52 - tier * 0.11);

      final bough = Path()
        ..moveTo(base.dx, topY)
        ..lineTo(base.dx + hw, botY)
        ..quadraticBezierTo(base.dx, botY + 5, base.dx - hw, botY)
        ..close();
      canvas.drawPath(bough, Paint()..color = tierColors[tier]);

      // Fluffy snow cap near peak of each tier
      final snowH = (botY - topY) * 0.42;
      final snowW = hw * 0.44;
      final snowCap = Path()
        ..moveTo(base.dx, topY)
        ..lineTo(base.dx + snowW, topY + snowH)
        ..quadraticBezierTo(
          base.dx + snowW * 0.35,
          topY + snowH + 4.5,
          base.dx,
          topY + snowH - 1,
        )
        ..quadraticBezierTo(
          base.dx - snowW * 0.35,
          topY + snowH + 4.5,
          base.dx - snowW,
          topY + snowH,
        )
        ..close();
      canvas.drawPath(snowCap, Paint()..color = Colors.white);
      canvas.drawPath(bough, ink);
    }

    // Tiny comic crimson & gold ornaments
    canvas.drawCircle(
      Offset(base.dx - w * 0.16, base.dy - h * 0.32),
      3.0,
      Paint()..color = ChristmasComicPalette.crimson,
    );
    canvas.drawCircle(
      Offset(base.dx + w * 0.14, base.dy - h * 0.54),
      2.8,
      Paint()..color = ChristmasComicPalette.starGold,
    );
    // Tiny star topper
    canvas.drawCircle(
      Offset(base.dx, base.dy - h * 1.0),
      4.2,
      Paint()..color = ChristmasComicPalette.starGold,
    );
    canvas.drawCircle(Offset(base.dx, base.dy - h * 1.0), 4.2, ink);
  }

  void _drawComicSnowman(Canvas canvas, Offset base, double s) {
    final ink = Paint()
      ..color = ChristmasComicPalette.ink.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final white = Paint()..color = Colors.white;

    final bodyC = Offset(base.dx, base.dy - 14 * s);
    final headC = Offset(base.dx, base.dy - 34 * s);

    canvas.drawCircle(bodyC, 14 * s, white);
    canvas.drawCircle(bodyC, 14 * s, ink);
    canvas.drawCircle(headC, 10 * s, white);
    canvas.drawCircle(headC, 10 * s, ink);

    // Festive red comic scarf
    final scarf = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(base.dx, base.dy - 24 * s),
        width: 19 * s,
        height: 5.5 * s,
      ),
      const Radius.circular(4),
    );
    canvas.drawRRect(scarf, Paint()..color = ChristmasComicPalette.crimson);
    canvas.drawRRect(scarf, ink);

    // Eyes & carrot nose
    final eyePaint = Paint()..color = ChristmasComicPalette.ink;
    canvas.drawCircle(Offset(headC.dx - 3.2 * s, headC.dy - 2 * s), 1.4, eyePaint);
    canvas.drawCircle(Offset(headC.dx + 3.2 * s, headC.dy - 2 * s), 1.4, eyePaint);
    final nose = Path()
      ..moveTo(headC.dx, headC.dy)
      ..lineTo(headC.dx + 6.5 * s, headC.dy + 1.5 * s)
      ..lineTo(headC.dx, headC.dy + 3.0 * s)
      ..close();
    canvas.drawPath(nose, Paint()..color = const Color(0xFFFF8C24));

    // Tiny comic winter hat
    final brim = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(headC.dx, headC.dy - 9.5 * s),
        width: 18 * s,
        height: 3.6 * s,
      ),
      const Radius.circular(2),
    );
    final top = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(headC.dx, headC.dy - 15 * s),
        width: 12 * s,
        height: 9 * s,
      ),
      const Radius.circular(2),
    );
    final hatFill = Paint()..color = ChristmasComicPalette.ink;
    canvas.drawRRect(top, hatFill);
    canvas.drawRRect(brim, hatFill);
  }

  void _drawComicGiftBox(Canvas canvas, Offset base, double size) {
    final ink = Paint()
      ..color = ChristmasComicPalette.ink.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round;

    final boxRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(base.dx - size / 2, base.dy - size, size, size * 0.88),
      const Radius.circular(5),
    );
    canvas.drawRRect(boxRect, Paint()..color = const Color(0xFFFF6B6B));
    canvas.drawRRect(boxRect, ink);

    // Golden vertical & horizontal comic ribbons
    final ribbonPaint = Paint()..color = ChristmasComicPalette.starGold;
    final vRibbon = Rect.fromCenter(
      center: Offset(base.dx, base.dy - size * 0.56),
      width: 5.5,
      height: size * 0.88,
    );
    final hRibbon = Rect.fromCenter(
      center: Offset(base.dx, base.dy - size * 0.56),
      width: size,
      height: 5.5,
    );
    canvas.drawRect(vRibbon, ribbonPaint);
    canvas.drawRect(hRibbon, ribbonPaint);
    canvas.drawRect(vRibbon, ink);

    // Comic bow loops on top
    final leftBow = Rect.fromCenter(
      center: Offset(base.dx - 5.5, base.dy - size - 2),
      width: 9,
      height: 6,
    );
    final rightBow = Rect.fromCenter(
      center: Offset(base.dx + 5.5, base.dy - size - 2),
      width: 9,
      height: 6,
    );
    canvas.drawOval(leftBow, ribbonPaint);
    canvas.drawOval(leftBow, ink);
    canvas.drawOval(rightBow, ribbonPaint);
    canvas.drawOval(rightBow, ink);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Paints a cheerful comic-outlined evergreen Christmas garland with holly
/// clusters, miniature striped pennants, and chunky outlined fairy bulbs
/// across the top edge of the board.
class _ComicChristmasGarlandPainter extends CustomPainter {
  const _ComicChristmasGarlandPainter();

  static const List<Color> _bulbPalette = <Color>[
    Color(0xFFEF4444), // Comic Santa Crimson
    Color(0xFFFBBF24), // Butter Star Gold
    Color(0xFF22C55E), // Holly Mint Green
    Color(0xFF38BDF8), // Frost Sky Blue
    Color(0xFFFF7A90), // Candy Berry Pink
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;

    final swagCount = math.max(3, (size.width / 235).round());
    final swagWidth = size.width / swagCount;

    final inkStroke = Paint()
      ..color = ChristmasComicPalette.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final pineOutline = Paint()
      ..color = ChristmasComicPalette.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7.4
      ..strokeCap = StrokeCap.round;

    final pineFill = Paint()
      ..color = ChristmasComicPalette.hollyGreen
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.6
      ..strokeCap = StrokeCap.round;

    final pineHighlight = Paint()
      ..color = ChristmasComicPalette.hollyLight
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    final socketPaint = Paint()..color = ChristmasComicPalette.ink;

    var bulbIndex = 0;
    for (var s = 0; s < swagCount; s++) {
      final x0 = s * swagWidth;
      final x1 = (s + 1) * swagWidth;
      final midX = (x0 + x1) * 0.5;
      const topY = 4.0;
      const sagY = 23.0;

      // Chunky comic-inked pine garland swag
      final wire = Path()
        ..moveTo(x0, topY)
        ..quadraticBezierTo(midX, sagY, x1, topY);
      canvas.drawPath(wire, pineOutline);
      canvas.drawPath(wire, pineFill);
      canvas.drawPath(wire, pineHighlight);

      // 4 comic outlined bulbs per swag
      const bulbsPerSwag = 4;
      for (var b = 1; b <= bulbsPerSwag; b++) {
        final t = b / (bulbsPerSwag + 1);
        final bx = x0 + swagWidth * t;
        final by =
            (1 - t) * (1 - t) * topY +
            2 * (1 - t) * t * sagY +
            t * t * topY;

        final color = _bulbPalette[bulbIndex % _bulbPalette.length];
        bulbIndex++;

        // Soft bright halo behind each bulb (looks crisp on light sky)
        final glowCenter = Offset(bx, by + 11.5);
        final glowPaint = Paint()
          ..shader = RadialGradient(
            colors: <Color>[
              color.withValues(alpha: 0.28),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: glowCenter, radius: 14));
        canvas.drawCircle(glowCenter, 14, glowPaint);

        // Dark socket cap
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(bx, by + 3.2), width: 6.2, height: 4.8),
            const Radius.circular(1.6),
          ),
          socketPaint,
        );

        // Chunky comic teardrop bulb with ink outline
        final bulbPath = Path()
          ..moveTo(bx - 3.6, by + 5.2)
          ..quadraticBezierTo(bx - 6.0, by + 13.0, bx, by + 17.2)
          ..quadraticBezierTo(bx + 6.0, by + 13.0, bx + 3.6, by + 5.2)
          ..close();
        canvas.drawPath(bulbPath, Paint()..color = color);
        canvas.drawPath(bulbPath, inkStroke);

        // Crisp white comic shine oval
        canvas.drawCircle(
          Offset(bx - 1.5, by + 9.6),
          1.5,
          Paint()..color = Colors.white.withValues(alpha: 0.92),
        );
      }

      // Comic holly leaves + crimson berries pinned at each swag junction
      if (s > 0) {
        _drawHollyCluster(canvas, Offset(x0, topY + 2), inkStroke);
      }
    }
    // Corner holly clusters at far left & right
    _drawHollyCluster(canvas, const Offset(14, 7), inkStroke);
    _drawHollyCluster(canvas, Offset(size.width - 14, 7), inkStroke);
  }

  void _drawHollyCluster(Canvas canvas, Offset center, Paint inkStroke) {
    final leafFill = Paint()..color = ChristmasComicPalette.hollyLight;
    final leftLeaf = Path()
      ..moveTo(center.dx, center.dy)
      ..quadraticBezierTo(center.dx - 7, center.dy - 6, center.dx - 13, center.dy + 2)
      ..quadraticBezierTo(center.dx - 7, center.dy + 7, center.dx, center.dy)
      ..close();
    final rightLeaf = Path()
      ..moveTo(center.dx, center.dy)
      ..quadraticBezierTo(center.dx + 7, center.dy - 6, center.dx + 13, center.dy + 2)
      ..quadraticBezierTo(center.dx + 7, center.dy + 7, center.dx, center.dy)
      ..close();
    canvas.drawPath(leftLeaf, leafFill);
    canvas.drawPath(leftLeaf, inkStroke);
    canvas.drawPath(rightLeaf, leafFill);
    canvas.drawPath(rightLeaf, inkStroke);

    final berryFill = Paint()..color = ChristmasComicPalette.crimson;
    for (final offset in const <Offset>[
      Offset(-2.4, 0.5),
      Offset(2.4, 0.5),
      Offset(0, 3.8),
    ]) {
      final p = center + offset;
      canvas.drawCircle(p, 2.8, berryFill);
      canvas.drawCircle(p, 2.8, inkStroke);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
