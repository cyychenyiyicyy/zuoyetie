import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Ten cozy hand-crafted light Christmas card themes that override standard
/// subject card appearances when the app is in the `christmas` theme.
/// Every illustration & watermark is pure Flutter vector art (zero AI images,
/// zero emoji).
enum ChristmasCardMascot {
  gingerbread,
  snowman,
  reindeer,
  santa,
  pineTree,
  wreath,
  stocking,
  giftBox,
  snowGlobe,
  hotCocoa,
}

class ChristmasCardThemeSpec {
  const ChristmasCardThemeSpec({
    required this.mascot,
    required this.bgTop,
    required this.bgBottom,
    required this.borderColor,
    required this.trimColor,
    required this.watermarkColor,
    required this.accentColor,
    required this.badgeBg,
  });

  final ChristmasCardMascot mascot;
  final Color bgTop;
  final Color bgBottom;
  final Color borderColor;
  final Color trimColor;
  final Color watermarkColor;
  final Color accentColor;
  final Color badgeBg;
}

const Map<String, ChristmasCardThemeSpec> _kSubjectChristmasMap =
    <String, ChristmasCardThemeSpec>{
      // 语文: Warm Gingerbread Bakery
      'chinese': ChristmasCardThemeSpec(
        mascot: ChristmasCardMascot.gingerbread,
        bgTop: Color(0xFFFFFAF2),
        bgBottom: Color(0xFFFCECD9),
        borderColor: Color(0xFFE6C8A5),
        trimColor: Color(0xFFC47B3D),
        watermarkColor: Color(0xFFC9854B),
        accentColor: Color(0xFFB5362E),
        badgeBg: Color(0xFFF9E2CC),
      ),
      // 数学: Frosted Cozy Snowman
      'math': ChristmasCardThemeSpec(
        mascot: ChristmasCardMascot.snowman,
        bgTop: Color(0xFFF9FCFF),
        bgBottom: Color(0xFFE8F3FB),
        borderColor: Color(0xFFC2DAEC),
        trimColor: Color(0xFF4D88B5),
        watermarkColor: Color(0xFF6AA1CA),
        accentColor: Color(0xFF1F5D99),
        badgeBg: Color(0xFFDCEEFB),
      ),
      // 英语: Golden Rudolph Reindeer
      'english': ChristmasCardThemeSpec(
        mascot: ChristmasCardMascot.reindeer,
        bgTop: Color(0xFFFFFBF2),
        bgBottom: Color(0xFFFBF0D5),
        borderColor: Color(0xFFE8D09E),
        trimColor: Color(0xFFC78F28),
        watermarkColor: Color(0xFFD1A043),
        accentColor: Color(0xFF9C5B0A),
        badgeBg: Color(0xFFF8E6BE),
      ),
      // 物理: Cozy Velvet Santa
      'physics': ChristmasCardThemeSpec(
        mascot: ChristmasCardMascot.santa,
        bgTop: Color(0xFFFFF9F8),
        bgBottom: Color(0xFFFCE7E5),
        borderColor: Color(0xFFEDC2BE),
        trimColor: Color(0xFFC93E3A),
        watermarkColor: Color(0xFFD45D59),
        accentColor: Color(0xFFB52B27),
        badgeBg: Color(0xFFFADAD7),
      ),
      // 化学: Evergreen Pine Tree
      'chemistry': ChristmasCardThemeSpec(
        mascot: ChristmasCardMascot.pineTree,
        bgTop: Color(0xFFF7FCF9),
        bgBottom: Color(0xFFE3F2E8),
        borderColor: Color(0xFFBCDAC6),
        trimColor: Color(0xFF2D6E4B),
        watermarkColor: Color(0xFF458763),
        accentColor: Color(0xFF1E5C3B),
        badgeBg: Color(0xFFD5ECDE),
      ),
      // 生物: Lush Holly Wreath
      'biology': ChristmasCardThemeSpec(
        mascot: ChristmasCardMascot.wreath,
        bgTop: Color(0xFFF8FCF6),
        bgBottom: Color(0xFFE6F3E0),
        borderColor: Color(0xFFC3DCBA),
        trimColor: Color(0xFF3E7A45),
        watermarkColor: Color(0xFF55915C),
        accentColor: Color(0xFF2B6832),
        badgeBg: Color(0xFFD9EED2),
      ),
      // 政治: Knitted Christmas Stocking
      'politics': ChristmasCardThemeSpec(
        mascot: ChristmasCardMascot.stocking,
        bgTop: Color(0xFFFFF8FA),
        bgBottom: Color(0xFFFBE7ED),
        borderColor: Color(0xFFEBC3CF),
        trimColor: Color(0xFFB83D5E),
        watermarkColor: Color(0xFFC85D7A),
        accentColor: Color(0xFFA0274A),
        badgeBg: Color(0xFFF7D8E2),
      ),
      // 历史: Ribbon Gift Box
      'history': ChristmasCardThemeSpec(
        mascot: ChristmasCardMascot.giftBox,
        bgTop: Color(0xFFFFFAF4),
        bgBottom: Color(0xFFF7EADF),
        borderColor: Color(0xFFE2C9B4),
        trimColor: Color(0xFF9C5E3B),
        watermarkColor: Color(0xFFB27958),
        accentColor: Color(0xFF7B4326),
        badgeBg: Color(0xFFF0DCCB),
      ),
      // 地理: Magical Snow Globe
      'geography': ChristmasCardThemeSpec(
        mascot: ChristmasCardMascot.snowGlobe,
        bgTop: Color(0xFFF6FCFC),
        bgBottom: Color(0xFFE0F2F4),
        borderColor: Color(0xFFBADAE0),
        trimColor: Color(0xFF2B7A8C),
        watermarkColor: Color(0xFF4794A6),
        accentColor: Color(0xFF1B6476),
        badgeBg: Color(0xFFD3EBEE),
      ),
      // 其他: Steaming Hot Cocoa
      'other': ChristmasCardThemeSpec(
        mascot: ChristmasCardMascot.hotCocoa,
        bgTop: Color(0xFFFDF9F4),
        bgBottom: Color(0xFFF4E7DA),
        borderColor: Color(0xFFDFC8B4),
        trimColor: Color(0xFF8C5A3C),
        watermarkColor: Color(0xFFA67658),
        accentColor: Color(0xFF6B3F26),
        badgeBg: Color(0xFFECDAC9),
      ),
    };

final List<ChristmasCardThemeSpec> _kFallbackThemes =
    _kSubjectChristmasMap.values.toList(growable: false);

ChristmasCardThemeSpec christmasThemeForSubject(String subjectId) {
  final direct = _kSubjectChristmasMap[subjectId];
  if (direct != null) return direct;
  var hash = 0;
  for (final code in subjectId.codeUnits) {
    hash = (hash * 31 + code) & 0x7fffffff;
  }
  return _kFallbackThemes[hash % _kFallbackThemes.length];
}

/// Renders the cozy festive background layer inside a SubjectCard when
/// `theme == 'christmas'`:
/// - Soft warm paper gradient + delicate repeating seasonal watermark motifs
/// - Refined festive top trim (peppermint ribbon or frosted scallop icing)
/// - Large charming vector Christmas character illustration tucked softly in
///   the bottom-right corner so text remains 100% crisp and legible.
class ChristmasCardBackdropPainter extends CustomPainter {
  const ChristmasCardBackdropPainter({required this.spec});

  final ChristmasCardThemeSpec spec;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final rect = Offset.zero & size;

    // 1. Warm storybook holiday paper gradient
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[spec.bgTop, spec.bgBottom],
        ).createShader(rect),
    );

    // 2. Soft festive top glow wash
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.85, 0.9),
          radius: 0.95,
          colors: <Color>[
            spec.trimColor.withValues(alpha: 0.08),
            Colors.transparent,
          ],
        ).createShader(rect),
    );

    // 3. Delicate repeating seasonal watermark pattern (low alpha, super clean)
    _drawWatermarkPattern(canvas, size);

    // 4. Refined top festive trim (subtle peppermint stripe or gold-stitched ribbon)
    _drawTopFestiveTrim(canvas, size);

    // 5. Charming illustrated Christmas mascot tucked into the bottom-right corner
    final mascotSize = math.min(
      math.min(size.width * 0.30, size.height * 0.42),
      104.0,
    );
    if (mascotSize >= 44) {
      final origin = Offset(
        size.width - mascotSize - 10,
        size.height - mascotSize - 8,
      );
      canvas.save();
      canvas.translate(origin.dx, origin.dy);
      _drawMascot(canvas, Size(mascotSize, mascotSize), spec.mascot, 0.88);
      canvas.restore();
    }
  }

  void _drawWatermarkPattern(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = spec.watermarkColor.withValues(alpha: 0.085)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = spec.watermarkColor.withValues(alpha: 0.065);

    const stepX = 76.0;
    const stepY = 72.0;
    var row = 0;
    for (double y = 34; y < size.height - 16; y += stepY) {
      final offsetX = row.isOdd ? stepX * 0.5 : 0.0;
      for (double x = 28 + offsetX; x < size.width - 16; x += stepX) {
        final center = Offset(x, y);
        if ((row + (x ~/ stepX)) % 2 == 0) {
          // 6-spoke Nordic snowflake
          const r = 9.0;
          for (var k = 0; k < 3; k++) {
            final a = k * math.pi / 3;
            final dx = math.cos(a) * r;
            final dy = math.sin(a) * r;
            canvas.drawLine(
              center - Offset(dx, dy),
              center + Offset(dx, dy),
              stroke,
            );
          }
          canvas.drawCircle(center, 2.0, fill);
        } else {
          // Tiny 4-point Nordic star + dot pair
          const r = 6.0;
          final star = Path()
            ..moveTo(center.dx, center.dy - r)
            ..quadraticBezierTo(center.dx, center.dy, center.dx + r, center.dy)
            ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + r)
            ..quadraticBezierTo(center.dx, center.dy, center.dx - r, center.dy)
            ..close();
          canvas.drawPath(star, fill);
          canvas.drawCircle(center + const Offset(13, -6), 1.8, fill);
        }
      }
      row++;
    }
  }

  void _drawTopFestiveTrim(Canvas canvas, Size size) {
    // Soft translucent ribbon band across very top (5px tall)
    final bandRect = Rect.fromLTWH(0, 0, size.width, 5.0);
    canvas.drawRect(
      bandRect,
      Paint()..color = spec.trimColor.withValues(alpha: 0.22),
    );

    // Subtle candy-cane diagonal ticks along the 5px top band
    final stripePaint = Paint()..color = spec.trimColor.withValues(alpha: 0.42);
    for (double x = -10; x < size.width + 10; x += 22) {
      final p = Path()
        ..moveTo(x, 5.0)
        ..lineTo(x + 9, 5.0)
        ..lineTo(x + 14, 0)
        ..lineTo(x + 5, 0)
        ..close();
      canvas.drawPath(p, stripePaint);
    }

    // Delicate inner stitched dashed accent line at y=9 for handcrafted postcard feel
    final dashPaint = Paint()
      ..color = spec.borderColor.withValues(alpha: 0.55)
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;
    for (double x = 16; x < size.width - 16; x += 12) {
      canvas.drawLine(Offset(x, 9.5), Offset(math.min(x + 5, size.width - 16), 9.5), dashPaint);
    }
  }

  @override
  bool shouldRepaint(covariant ChristmasCardBackdropPainter oldDelegate) =>
      oldDelegate.spec != spec;
}

/// Compact inline vector mascot badge placed beside the subject title in
/// Christmas mode (replaces everyday bubble stickers like bunny/cat/sun).
class ChristmasMascotBadge extends StatelessWidget {
  const ChristmasMascotBadge({
    super.key,
    required this.mascot,
    this.size = 34,
  });

  final ChristmasCardMascot mascot;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _MascotWidgetPainter(mascot: mascot)),
    );
  }
}

class _MascotWidgetPainter extends CustomPainter {
  const _MascotWidgetPainter({required this.mascot});

  final ChristmasCardMascot mascot;

  @override
  void paint(Canvas canvas, Size size) {
    _drawMascot(canvas, size, mascot, 1.0);
  }

  @override
  bool shouldRepaint(covariant _MascotWidgetPainter oldDelegate) =>
      oldDelegate.mascot != mascot;
}

/// Shared cozy storybook vector renderer for all 10 Christmas mascots.
/// Uses soft warm shading, subtle outlines, and layered highlights — zero harsh
/// black wireframe borders and zero external/AI images.
void _drawMascot(
  Canvas canvas,
  Size size,
  ChristmasCardMascot mascot,
  double opacity,
) {
  if (opacity < 0.999) {
    canvas.saveLayer(
      Offset.zero & size,
      Paint()..color = Colors.white.withValues(alpha: opacity),
    );
  }
  switch (mascot) {
    case ChristmasCardMascot.gingerbread:
      _paintGingerbread(canvas, size);
    case ChristmasCardMascot.snowman:
      _paintSnowman(canvas, size);
    case ChristmasCardMascot.reindeer:
      _paintReindeer(canvas, size);
    case ChristmasCardMascot.santa:
      _paintSanta(canvas, size);
    case ChristmasCardMascot.pineTree:
      _paintPineTree(canvas, size);
    case ChristmasCardMascot.wreath:
      _paintWreath(canvas, size);
    case ChristmasCardMascot.stocking:
      _paintStocking(canvas, size);
    case ChristmasCardMascot.giftBox:
      _paintGiftBox(canvas, size);
    case ChristmasCardMascot.snowGlobe:
      _paintSnowGlobe(canvas, size);
    case ChristmasCardMascot.hotCocoa:
      _paintHotCocoa(canvas, size);
  }
  if (opacity < 0.999) {
    canvas.restore();
  }
}

// 1. Smiling Gingerbread Man (姜饼人)
void _paintGingerbread(Canvas canvas, Size s) {
  final w = s.width;
  final h = s.height;
  final cookieFill = Paint()
    ..shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: <Color>[Color(0xFFD99552), Color(0xFFBC7435)],
    ).createShader(Offset.zero & s);
  final cookieEdge = Paint()
    ..color = const Color(0xFF8C5121).withValues(alpha: 0.55)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w * 0.025;
  final icing = Paint()
    ..color = const Color(0xFFFFFCF7)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w * 0.042
    ..strokeCap = StrokeCap.round;

  // Soft ground shadow
  canvas.drawOval(
    Rect.fromCenter(center: Offset(w * 0.5, h * 0.93), width: w * 0.56, height: h * 0.08),
    Paint()..color = const Color(0xFF8C5121).withValues(alpha: 0.14),
  );

  // Arms
  final arms = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset(w * 0.5, h * 0.53), width: w * 0.78, height: h * 0.16),
    Radius.circular(w * 0.09),
  );
  canvas.drawRRect(arms, cookieFill);
  canvas.drawRRect(arms, cookieEdge);

  // Legs
  for (final sign in const <double>[-1, 1]) {
    canvas.save();
    canvas.translate(w * (0.5 + sign * 0.13), h * 0.78);
    canvas.rotate(sign * 0.18);
    final leg = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: w * 0.19, height: h * 0.30),
      Radius.circular(w * 0.09),
    );
    canvas.drawRRect(leg, cookieFill);
    canvas.drawRRect(leg, cookieEdge);
    canvas.restore();
  }

  // Torso
  final torso = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset(w * 0.5, h * 0.62), width: w * 0.38, height: h * 0.34),
    Radius.circular(w * 0.14),
  );
  canvas.drawRRect(torso, cookieFill);
  canvas.drawRRect(torso, cookieEdge);

  // Head
  final headCenter = Offset(w * 0.5, h * 0.30);
  canvas.drawCircle(headCenter, w * 0.21, cookieFill);
  canvas.drawCircle(headCenter, w * 0.21, cookieEdge);

  // White icing cuffs on arms & legs
  canvas.drawLine(Offset(w * 0.19, h * 0.48), Offset(w * 0.19, h * 0.58), icing);
  canvas.drawLine(Offset(w * 0.81, h * 0.48), Offset(w * 0.81, h * 0.58), icing);
  canvas.drawLine(Offset(w * 0.31, h * 0.84), Offset(w * 0.43, h * 0.86), icing);
  canvas.drawLine(Offset(w * 0.57, h * 0.86), Offset(w * 0.69, h * 0.84), icing);

  // Rosy cheeks
  final cheek = Paint()..color = const Color(0xFFEF7E7A).withValues(alpha: 0.55);
  canvas.drawOval(
    Rect.fromCenter(center: Offset(w * 0.38, h * 0.32), width: w * 0.08, height: h * 0.05),
    cheek,
  );
  canvas.drawOval(
    Rect.fromCenter(center: Offset(w * 0.62, h * 0.32), width: w * 0.08, height: h * 0.05),
    cheek,
  );

  // Eyes & warm smile
  final eye = Paint()..color = const Color(0xFF3E2212);
  canvas.drawCircle(Offset(w * 0.43, h * 0.27), w * 0.028, eye);
  canvas.drawCircle(Offset(w * 0.57, h * 0.27), w * 0.028, eye);
  canvas.drawCircle(Offset(w * 0.438, h * 0.262), w * 0.01, Paint()..color = Colors.white);
  canvas.drawCircle(Offset(w * 0.578, h * 0.262), w * 0.01, Paint()..color = Colors.white);

  final smile = Path()
    ..moveTo(w * 0.42, h * 0.35)
    ..quadraticBezierTo(w * 0.50, h * 0.41, w * 0.58, h * 0.35);
  canvas.drawPath(
    smile,
    Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.028
      ..strokeCap = StrokeCap.round,
  );

  // Cute festive red bowtie
  final bowPaint = Paint()..color = const Color(0xFFC93832);
  final bowLeft = Path()
    ..moveTo(w * 0.50, h * 0.48)
    ..lineTo(w * 0.38, h * 0.43)
    ..lineTo(w * 0.38, h * 0.53)
    ..close();
  final bowRight = Path()
    ..moveTo(w * 0.50, h * 0.48)
    ..lineTo(w * 0.62, h * 0.43)
    ..lineTo(w * 0.62, h * 0.53)
    ..close();
  canvas.drawPath(bowLeft, bowPaint);
  canvas.drawPath(bowRight, bowPaint);
  canvas.drawCircle(Offset(w * 0.50, h * 0.48), w * 0.032, Paint()..color = const Color(0xFFE0524C));

  // Two gumdrop buttons (pine green & crimson)
  canvas.drawCircle(Offset(w * 0.50, h * 0.60), w * 0.04, Paint()..color = const Color(0xFF2E7D52));
  canvas.drawCircle(Offset(w * 0.50, h * 0.71), w * 0.04, Paint()..color = const Color(0xFFD64540));
}

// 2. Cozy Winter Snowman (圣诞雪人)
void _paintSnowman(Canvas canvas, Size s) {
  final w = s.width;
  final h = s.height;

  canvas.drawOval(
    Rect.fromCenter(center: Offset(w * 0.5, h * 0.92), width: w * 0.62, height: h * 0.09),
    Paint()..color = const Color(0xFF5A8FB8).withValues(alpha: 0.16),
  );

  final snowFill = Paint()
    ..shader = const RadialGradient(
      center: Alignment(-0.3, -0.35),
      radius: 1.0,
      colors: <Color>[Color(0xFFFFFFFF), Color(0xFFEAF4FC)],
    ).createShader(Offset.zero & s);
  final snowStroke = Paint()
    ..color = const Color(0xFFA7C7DF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w * 0.022;

  // Twig arms
  final twig = Paint()
    ..color = const Color(0xFF8C5B36)
    ..strokeWidth = w * 0.032
    ..strokeCap = StrokeCap.round;
  canvas.drawLine(Offset(w * 0.25, h * 0.62), Offset(w * 0.10, h * 0.50), twig);
  canvas.drawLine(Offset(w * 0.75, h * 0.62), Offset(w * 0.90, h * 0.50), twig);

  // Lower & upper snowballs
  canvas.drawCircle(Offset(w * 0.5, h * 0.70), w * 0.25, snowFill);
  canvas.drawCircle(Offset(w * 0.5, h * 0.70), w * 0.25, snowStroke);
  canvas.drawCircle(Offset(w * 0.5, h * 0.39), w * 0.18, snowFill);
  canvas.drawCircle(Offset(w * 0.5, h * 0.39), w * 0.18, snowStroke);

  // Knitted crimson scarf + hanging tail
  final scarfPaint = Paint()..color = const Color(0xFFC93832);
  final scarfTail = RRect.fromRectAndRadius(
    Rect.fromLTWH(w * 0.56, h * 0.51, w * 0.11, h * 0.20),
    Radius.circular(w * 0.04),
  );
  canvas.drawRRect(scarfTail, scarfPaint);
  final scarfNeck = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset(w * 0.5, h * 0.52), width: w * 0.36, height: h * 0.095),
    Radius.circular(w * 0.05),
  );
  canvas.drawRRect(scarfNeck, scarfPaint);
  // Gold stripe on scarf
  canvas.drawLine(
    Offset(w * 0.57, h * 0.66),
    Offset(w * 0.66, h * 0.66),
    Paint()
      ..color = const Color(0xFFF2C864)
      ..strokeWidth = w * 0.025,
  );

  // Cozy knitted beanie with white pom-pom
  final hat = Path()
    ..moveTo(w * 0.33, h * 0.27)
    ..quadraticBezierTo(w * 0.50, h * 0.07, w * 0.67, h * 0.27)
    ..close();
  canvas.drawPath(hat, Paint()..color = const Color(0xFF2D6E4B));
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.27), width: w * 0.37, height: h * 0.065),
      Radius.circular(w * 0.03),
    ),
    Paint()..color = const Color(0xFFC93832),
  );
  canvas.drawCircle(Offset(w * 0.5, h * 0.13), w * 0.055, Paint()..color = Colors.white);

  // Eyes, rosy cheeks & carrot nose
  final ink = Paint()..color = const Color(0xFF2E3C4C);
  canvas.drawCircle(Offset(w * 0.43, h * 0.36), w * 0.025, ink);
  canvas.drawCircle(Offset(w * 0.57, h * 0.36), w * 0.025, ink);
  final cheek = Paint()..color = const Color(0xFFF28E8A).withValues(alpha: 0.48);
  canvas.drawCircle(Offset(w * 0.38, h * 0.41), w * 0.035, cheek);
  canvas.drawCircle(Offset(w * 0.62, h * 0.41), w * 0.035, cheek);

  final carrot = Path()
    ..moveTo(w * 0.50, h * 0.39)
    ..lineTo(w * 0.64, h * 0.42)
    ..lineTo(w * 0.50, h * 0.44)
    ..close();
  canvas.drawPath(carrot, Paint()..color = const Color(0xFFE87A24));

  // Buttons
  canvas.drawCircle(Offset(w * 0.50, h * 0.65), w * 0.026, ink);
  canvas.drawCircle(Offset(w * 0.50, h * 0.75), w * 0.026, ink);
}

// 3. Cute Red-Nosed Reindeer (圣诞驯鹿)
void _paintReindeer(Canvas canvas, Size s) {
  final w = s.width;
  final h = s.height;

  // Antlers
  final antler = Paint()
    ..color = const Color(0xFF7B4A28)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w * 0.048
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  for (final sign in const <double>[-1, 1]) {
    final p = Path()
      ..moveTo(w * (0.5 + sign * 0.12), h * 0.33)
      ..lineTo(w * (0.5 + sign * 0.24), h * 0.14)
      ..moveTo(w * (0.5 + sign * 0.19), h * 0.22)
      ..lineTo(w * (0.5 + sign * 0.32), h * 0.20)
      ..moveTo(w * (0.5 + sign * 0.17), h * 0.24)
      ..lineTo(w * (0.5 + sign * 0.14), h * 0.13);
    canvas.drawPath(p, antler);
  }

  // Ears
  final fur = Paint()
    ..shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: <Color>[Color(0xFFC88A56), Color(0xFFA86A3A)],
    ).createShader(Offset.zero & s);
  for (final sign in const <double>[-1, 1]) {
    canvas.save();
    canvas.translate(w * (0.5 + sign * 0.26), h * 0.42);
    canvas.rotate(sign * 0.45);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: w * 0.18, height: h * 0.10),
      fur,
    );
    canvas.restore();
  }

  // Head
  canvas.drawOval(
    Rect.fromCenter(center: Offset(w * 0.5, h * 0.54), width: w * 0.52, height: h * 0.46),
    fur,
  );
  // Warm cream snout
  canvas.drawOval(
    Rect.fromCenter(center: Offset(w * 0.5, h * 0.63), width: w * 0.32, height: h * 0.21),
    Paint()..color = const Color(0xFFFCEBD6),
  );

  // Festive collar + golden jingle bell
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.79), width: w * 0.42, height: h * 0.085),
      Radius.circular(w * 0.04),
    ),
    Paint()..color = const Color(0xFFC93832),
  );
  canvas.drawCircle(Offset(w * 0.5, h * 0.85), w * 0.068, Paint()..color = const Color(0xFFEAB845));
  canvas.drawCircle(Offset(w * 0.48, h * 0.835), w * 0.02, Paint()..color = Colors.white.withValues(alpha: 0.7));

  // Eyes
  final eye = Paint()..color = const Color(0xFF331D10);
  canvas.drawCircle(Offset(w * 0.40, h * 0.48), w * 0.032, eye);
  canvas.drawCircle(Offset(w * 0.60, h * 0.48), w * 0.032, eye);
  canvas.drawCircle(Offset(w * 0.41, h * 0.47), w * 0.011, Paint()..color = Colors.white);
  canvas.drawCircle(Offset(w * 0.61, h * 0.47), w * 0.011, Paint()..color = Colors.white);

  // Glowing Rudolph crimson nose
  canvas.drawCircle(Offset(w * 0.50, h * 0.59), w * 0.072, Paint()..color = const Color(0xFFD93632));
  canvas.drawCircle(Offset(w * 0.475, h * 0.568), w * 0.022, Paint()..color = Colors.white.withValues(alpha: 0.78));
}

// 4. Jolly Santa Claus (圣诞老人)
void _paintSanta(Canvas canvas, Size s) {
  final w = s.width;
  final h = s.height;

  // Red Santa hat
  final hat = Path()
    ..moveTo(w * 0.22, h * 0.40)
    ..quadraticBezierTo(w * 0.48, h * 0.05, w * 0.80, h * 0.26)
    ..quadraticBezierTo(w * 0.70, h * 0.36, w * 0.74, h * 0.40)
    ..close();
  canvas.drawPath(hat, Paint()..color = const Color(0xFFC93832));

  // Face
  canvas.drawCircle(
    Offset(w * 0.48, h * 0.52),
    w * 0.23,
    Paint()..color = const Color(0xFFFFDEC8),
  );

  // Fluffy beard
  final beard = Paint()..color = const Color(0xFFFFFCF7);
  canvas.drawCircle(Offset(w * 0.48, h * 0.68), w * 0.22, beard);
  canvas.drawCircle(Offset(w * 0.34, h * 0.62), w * 0.13, beard);
  canvas.drawCircle(Offset(w * 0.62, h * 0.62), w * 0.13, beard);

  // Fluffy hat cuff & pom-pom
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(w * 0.48, h * 0.39), width: w * 0.56, height: h * 0.11),
      Radius.circular(w * 0.06),
    ),
    beard,
  );
  canvas.drawCircle(Offset(w * 0.81, h * 0.28), w * 0.075, beard);

  // Rosy cheeks & twinkle eyes
  final cheek = Paint()..color = const Color(0xFFEF7A7A).withValues(alpha: 0.48);
  canvas.drawCircle(Offset(w * 0.36, h * 0.54), w * 0.045, cheek);
  canvas.drawCircle(Offset(w * 0.60, h * 0.54), w * 0.045, cheek);

  final eye = Paint()..color = const Color(0xFF332620);
  canvas.drawCircle(Offset(w * 0.41, h * 0.49), w * 0.025, eye);
  canvas.drawCircle(Offset(w * 0.55, h * 0.49), w * 0.025, eye);

  // Cute round nose & mustache
  canvas.drawOval(
    Rect.fromCenter(center: Offset(w * 0.42, h * 0.58), width: w * 0.16, height: h * 0.08),
    beard,
  );
  canvas.drawOval(
    Rect.fromCenter(center: Offset(w * 0.54, h * 0.58), width: w * 0.16, height: h * 0.08),
    beard,
  );
  canvas.drawCircle(Offset(w * 0.48, h * 0.55), w * 0.046, Paint()..color = const Color(0xFFEA7C72));
}

// 5. Decorated Christmas Pine Tree (圣诞树)
void _paintPineTree(Canvas canvas, Size s) {
  final w = s.width;
  final h = s.height;

  // Trunk
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.85), width: w * 0.14, height: h * 0.16),
      Radius.circular(w * 0.03),
    ),
    Paint()..color = const Color(0xFF8C5834),
  );

  // Three layered lush evergreen boughs
  const greens = <Color>[
    Color(0xFF235C3E),
    Color(0xFF2E734E),
    Color(0xFF3C8C60),
  ];
  for (var i = 0; i < 3; i++) {
    final topY = h * (0.44 - i * 0.14);
    final botY = h * (0.80 - i * 0.16);
    final hw = w * (0.37 - i * 0.075);
    final p = Path()
      ..moveTo(w * 0.5, topY)
      ..lineTo(w * 0.5 + hw, botY)
      ..quadraticBezierTo(w * 0.5, botY + h * 0.05, w * 0.5 - hw, botY)
      ..close();
    canvas.drawPath(p, Paint()..color = greens[i]);
  }

  // Golden garland curve
  final garland = Paint()
    ..color = const Color(0xFFF2C864).withValues(alpha: 0.85)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w * 0.025
    ..strokeCap = StrokeCap.round;
  canvas.drawPath(
    Path()
      ..moveTo(w * 0.33, h * 0.47)
      ..quadraticBezierTo(w * 0.52, h * 0.56, w * 0.69, h * 0.49),
    garland,
  );
  canvas.drawPath(
    Path()
      ..moveTo(w * 0.24, h * 0.66)
      ..quadraticBezierTo(w * 0.50, h * 0.77, w * 0.77, h * 0.68),
    garland,
  );

  // Crimson & gold baubles
  const ornaments = <(double, double, Color)>[
    (0.45, 0.40, Color(0xFFD63C38)),
    (0.58, 0.53, Color(0xFFF2C864)),
    (0.39, 0.61, Color(0xFFD63C38)),
    (0.62, 0.71, Color(0xFFD63C38)),
    (0.47, 0.72, Color(0xFFF2C864)),
  ];
  for (final (ox, oy, c) in ornaments) {
    canvas.drawCircle(Offset(w * ox, h * oy), w * 0.042, Paint()..color = c);
    canvas.drawCircle(
      Offset(w * ox - w * 0.012, h * oy - h * 0.012),
      w * 0.013,
      Paint()..color = Colors.white.withValues(alpha: 0.75),
    );
  }

  // Star topper
  _drawFivePointStar(canvas, Offset(w * 0.5, h * 0.16), w * 0.11, const Color(0xFFEAB845));
}

// 6. Lush Holly Christmas Wreath (圣诞花环)
void _paintWreath(Canvas canvas, Size s) {
  final w = s.width;
  final h = s.height;
  final c = Offset(w * 0.5, h * 0.52);
  final r = w * 0.30;

  // Leafy ring of alternating pine tones
  for (var i = 0; i < 12; i++) {
    final a = i * (2 * math.pi / 12);
    final pos = c + Offset(math.cos(a) * r, math.sin(a) * r);
    canvas.drawCircle(
      pos,
      w * 0.11,
      Paint()..color = i.isEven ? const Color(0xFF2B6E49) : const Color(0xFF3E8B5F),
    );
  }

  // Tiny crimson berries & gold flecks around wreath
  for (var i = 0; i < 6; i++) {
    final a = i * (2 * math.pi / 6) + 0.3;
    final pos = c + Offset(math.cos(a) * r, math.sin(a) * r);
    canvas.drawCircle(
      pos,
      w * 0.036,
      Paint()..color = i.isEven ? const Color(0xFFD63C38) : const Color(0xFFEAB845),
    );
  }

  // Velvet red ribbon bow at top
  final bow = Paint()..color = const Color(0xFFC93832);
  canvas.drawOval(
    Rect.fromCenter(center: Offset(w * 0.38, h * 0.23), width: w * 0.22, height: h * 0.14),
    bow,
  );
  canvas.drawOval(
    Rect.fromCenter(center: Offset(w * 0.62, h * 0.23), width: w * 0.22, height: h * 0.14),
    bow,
  );
  canvas.drawCircle(Offset(w * 0.5, h * 0.24), w * 0.055, Paint()..color = const Color(0xFFE0524C));
}

// 7. Cozy Knitted Christmas Stocking (圣诞袜)
void _paintStocking(Canvas canvas, Size s) {
  final w = s.width;
  final h = s.height;

  // Candy cane peeking out of stocking
  final cane = Paint()
    ..color = const Color(0xFFD63C38)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w * 0.065
    ..strokeCap = StrokeCap.round;
  canvas.drawPath(
    Path()
      ..moveTo(w * 0.63, h * 0.28)
      ..lineTo(w * 0.63, h * 0.15)
      ..arcToPoint(Offset(w * 0.78, h * 0.16), radius: Radius.circular(w * 0.08)),
    cane,
  );

  // Main red stocking leg + toe
  final red = Paint()..color = const Color(0xFFC93832);
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.35, h * 0.24, w * 0.32, h * 0.45),
      Radius.circular(w * 0.08),
    ),
    red,
  );
  canvas.drawOval(
    Rect.fromLTWH(w * 0.22, h * 0.57, w * 0.46, h * 0.26),
    red,
  );

  // Cream heel & toe patches
  final cream = Paint()..color = const Color(0xFFFFF6EA);
  canvas.drawCircle(Offset(w * 0.31, h * 0.70), w * 0.09, cream);

  // Fluffy white top cuff
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.31, h * 0.19, w * 0.40, h * 0.14),
      Radius.circular(w * 0.06),
    ),
    Paint()..color = const Color(0xFFFFFCF7),
  );

  // Tiny gold embroidered star on stocking
  _drawFivePointStar(canvas, Offset(w * 0.51, h * 0.48), w * 0.075, const Color(0xFFF2C864));
}

// 8. Wrapped Holiday Gift Box (圣诞礼盒)
void _paintGiftBox(Canvas canvas, Size s) {
  final w = s.width;
  final h = s.height;

  final boxFill = Paint()..color = const Color(0xFFC93832);
  final lidFill = Paint()..color = const Color(0xFFD94A44);
  final ribbon = Paint()..color = const Color(0xFFEAB845);

  // Box body
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.18, h * 0.40, w * 0.64, h * 0.46),
      Radius.circular(w * 0.07),
    ),
    boxFill,
  );
  // Lid
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.14, h * 0.31, w * 0.72, h * 0.14),
      Radius.circular(w * 0.05),
    ),
    lidFill,
  );

  // Satin gold ribbons
  canvas.drawRect(Rect.fromLTWH(w * 0.44, h * 0.31, w * 0.12, h * 0.55), ribbon);
  canvas.drawRect(Rect.fromLTWH(w * 0.18, h * 0.58, w * 0.64, h * 0.09), ribbon);

  // Plump ribbon bow loops
  canvas.drawOval(
    Rect.fromCenter(center: Offset(w * 0.39, h * 0.24), width: w * 0.22, height: h * 0.14),
    ribbon,
  );
  canvas.drawOval(
    Rect.fromCenter(center: Offset(w * 0.61, h * 0.24), width: w * 0.22, height: h * 0.14),
    ribbon,
  );
  canvas.drawCircle(Offset(w * 0.5, h * 0.28), w * 0.06, Paint()..color = const Color(0xFFF6D277));
}

// 9. Magical Winter Snow Globe (水晶雪球)
void _paintSnowGlobe(Canvas canvas, Size s) {
  final w = s.width;
  final h = s.height;
  final c = Offset(w * 0.5, h * 0.44);
  final r = w * 0.33;

  // Glass sphere
  canvas.drawCircle(
    c,
    r,
    Paint()
      ..shader = const RadialGradient(
        center: Alignment(-0.3, -0.35),
        radius: 1.0,
        colors: <Color>[Color(0xFFFFFFFF), Color(0xFFD2ECF5)],
      ).createShader(Rect.fromCircle(center: c, radius: r)),
  );

  // Tiny snowy pine inside globe
  final tree = Path()
    ..moveTo(w * 0.5, h * 0.25)
    ..lineTo(w * 0.64, h * 0.56)
    ..lineTo(w * 0.36, h * 0.56)
    ..close();
  canvas.drawPath(tree, Paint()..color = const Color(0xFF2E734E));
  canvas.drawCircle(Offset(w * 0.5, h * 0.25), w * 0.032, Paint()..color = const Color(0xFFEAB845));

  // Swirling snowflakes inside globe
  final dot = Paint()..color = Colors.white.withValues(alpha: 0.92);
  for (final pt in <Offset>[
    Offset(w * 0.34, h * 0.36),
    Offset(w * 0.65, h * 0.34),
    Offset(w * 0.32, h * 0.48),
    Offset(w * 0.68, h * 0.47),
  ]) {
    canvas.drawCircle(pt, w * 0.022, dot);
  }

  // Soft glass rim
  canvas.drawCircle(
    c,
    r,
    Paint()
      ..color = const Color(0xFF9AC5D4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.025,
  );

  // Warm wooden pedestal base
  final base = Path()
    ..moveTo(w * 0.27, h * 0.72)
    ..lineTo(w * 0.73, h * 0.72)
    ..lineTo(w * 0.78, h * 0.87)
    ..lineTo(w * 0.22, h * 0.87)
    ..close();
  canvas.drawPath(base, Paint()..color = const Color(0xFFB54338));
  canvas.drawRect(
    Rect.fromCenter(center: Offset(w * 0.5, h * 0.80), width: w * 0.24, height: h * 0.05),
    Paint()..color = const Color(0xFFEAB845),
  );
}

// 10. Steaming Hot Cocoa with Marshmallows (热可可杯)
void _paintHotCocoa(Canvas canvas, Size s) {
  final w = s.width;
  final h = s.height;

  // Soft steam curls
  final steam = Paint()
    ..color = const Color(0xFFD2B49A).withValues(alpha: 0.65)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w * 0.028
    ..strokeCap = StrokeCap.round;
  for (final x in const <double>[0.38, 0.52]) {
    canvas.drawPath(
      Path()
        ..moveTo(w * x, h * 0.30)
        ..quadraticBezierTo(w * (x - 0.05), h * 0.22, w * x, h * 0.14),
      steam,
    );
  }

  // Mug handle
  canvas.drawArc(
    Rect.fromCenter(center: Offset(w * 0.74, h * 0.60), width: w * 0.22, height: h * 0.24),
    -math.pi / 2,
    math.pi,
    false,
    Paint()
      ..color = const Color(0xFFC93832)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.065,
  );

  // Mug body
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.20, h * 0.38, w * 0.54, h * 0.47),
      Radius.circular(w * 0.09),
    ),
    Paint()..color = const Color(0xFFC93832),
  );

  // Cocoa rim + marshmallows
  canvas.drawOval(
    Rect.fromLTWH(w * 0.22, h * 0.35, w * 0.50, h * 0.11),
    Paint()..color = const Color(0xFF6B3E26),
  );
  final marsh = Paint()..color = const Color(0xFFFFFCF7);
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.30, h * 0.33, w * 0.12, h * 0.09),
      Radius.circular(w * 0.03),
    ),
    marsh,
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.47, h * 0.32, w * 0.13, h * 0.09),
      Radius.circular(w * 0.03),
    ),
    marsh,
  );

  // Tiny snowflake emblem on mug
  _drawFivePointStar(canvas, Offset(w * 0.47, h * 0.62), w * 0.085, const Color(0xFFFFF2D6));
}

void _drawFivePointStar(Canvas canvas, Offset center, double r, Color color) {
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final radius = i.isEven ? r : r * 0.46;
    final angle = -math.pi / 2 + i * math.pi / 5;
    final pt = center + Offset(math.cos(angle) * radius, math.sin(angle) * radius);
    if (i == 0) {
      path.moveTo(pt.dx, pt.dy);
    } else {
      path.lineTo(pt.dx, pt.dy);
    }
  }
  path.close();
  canvas.drawPath(path, Paint()..color = color);
}
