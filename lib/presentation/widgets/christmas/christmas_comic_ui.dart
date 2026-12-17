import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Shared cozy Scandinavian-storybook palette for the light Christmas theme.
/// Soft warm cream, pine evergreen, berry crimson, gingerbread, and champagne
/// gold — NO harsh black comic borders, zero AI images, zero emoji.
class ChristmasComicPalette {
  const ChristmasComicPalette._();

  // Warm deep espresso-pine text & subtle biscuit/gold framing
  static const Color ink = Color(0xFF2D231C);
  static const Color inkSoft = Color(0xFF6B5A4C);
  static const Color warmBorder = Color(0xFFE3D0B7);
  static const Color goldBorder = Color(0xFFDFBC72);
  static const Color warmShadow = Color(0xFF7A4B2A);

  // Warm snow & cream surfaces
  static const Color snowWhite = Color(0xFFFFFFFF);
  static const Color snowCream = Color(0xFFFFFDF8);
  static const Color snowShade = Color(0xFFEDE1D0);
  static const Color iceSky = Color(0xFFEDF6FB);

  // Rich cozy Christmas accents
  static const Color crimson = Color(0xFFC93832);
  static const Color crimsonDark = Color(0xFF9E231E);
  static const Color crimsonSoft = Color(0xFFFDECEB);
  static const Color hollyGreen = Color(0xFF276645);
  static const Color hollyLight = Color(0xFF3E8B5F);
  static const Color hollySoft = Color(0xFFE5F3EA);
  static const Color starGold = Color(0xFFEAB845);
  static const Color goldDeep = Color(0xFF945E0C);
  static const Color goldSoft = Color(0xFFFDF2D6);

  // Cohesive warm holiday pastel fills & matching subtle borders for dock tools
  static const Color keySkyBg = Color(0xFFEDF6FB);
  static const Color keySkyFg = Color(0xFF286387);
  static const Color keySkyBorder = Color(0xFFC8E0EE);

  static const Color keyCoralBg = Color(0xFFFDEEEC);
  static const Color keyCoralFg = Color(0xFFB8322C);
  static const Color keyCoralBorder = Color(0xFFF0C9C4);

  static const Color keyGoldBg = Color(0xFFFDF4DE);
  static const Color keyGoldFg = Color(0xFF9D610E);
  static const Color keyGoldBorder = Color(0xFFEAD4A3);

  static const Color keyMintBg = Color(0xFFE6F4EB);
  static const Color keyMintFg = Color(0xFF1F633F);
  static const Color keyMintBorder = Color(0xFFBBDCC7);

  static const Color keyLavenderBg = Color(0xFFFAF0E4);
  static const Color keyLavenderFg = Color(0xFF945121);
  static const Color keyLavenderBorder = Color(0xFFE6CCB0);

  static const Color keyAquaBg = Color(0xFFE7F5F2);
  static const Color keyAquaFg = Color(0xFF1E6A60);
  static const Color keyAquaBorder = Color(0xFFBEE0D9);

  static const Color keyApricotBg = Color(0xFFFDF0E4);
  static const Color keyApricotFg = Color(0xFFAB4E1A);
  static const Color keyApricotBorder = Color(0xFFECCEB5);

  static const Color keyPeriwinkleBg = Color(0xFFEEF2FA);
  static const Color keyPeriwinkleFg = Color(0xFF3A5795);
  static const Color keyPeriwinkleBorder = Color(0xFFCCD7EC);

  static const Color keyRoseBg = Color(0xFFFCECF1);
  static const Color keyRoseFg = Color(0xFFA62D53);
  static const Color keyRoseBorder = Color(0xFFEEC5D3);
}

/// Plush, tactile, cozy storybook Christmas button with soft warm elevation,
/// subtle tinted rim, delicate glossy frosting highlight, and optional festive
/// accents (soft snow-icing cap, holly leaves & berries, golden star, candy sheen).
class ComicChristmasSurface extends StatefulWidget {
  const ComicChristmasSurface({
    super.key,
    required this.child,
    required this.backgroundColor,
    this.gradientColors,
    this.borderColor = ChristmasComicPalette.warmBorder,
    this.borderRadius = 15,
    this.borderWidth = 1.25,
    this.shadowOffset = const Offset(0, 3),
    this.shadowColor = ChristmasComicPalette.warmShadow,
    this.showGloss = true,
    this.showSnowCap = false,
    this.showHolly = false,
    this.showGoldStar = false,
    this.showCandyRibbon = false,
    this.onTap,
    this.padding,
    this.height,
    this.width,
    this.constraints,
  });

  final Widget child;
  final Color backgroundColor;
  final List<Color>? gradientColors;
  final Color borderColor;
  final double borderRadius;
  final double borderWidth;
  final Offset shadowOffset;
  final Color shadowColor;
  final bool showGloss;
  final bool showSnowCap;
  final bool showHolly;
  final bool showGoldStar;
  final bool showCandyRibbon;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final double? height;
  final double? width;
  final BoxConstraints? constraints;

  @override
  State<ComicChristmasSurface> createState() => _ComicChristmasSurfaceState();
}

class _ComicChristmasSurfaceState extends State<ComicChristmasSurface> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null;
    final dy = !interactive
        ? 0.0
        : _pressed
        ? 1.2
        : (_hovered ? -1.2 : 0.0);
    final blur = !interactive
        ? 8.0
        : _pressed
        ? 3.0
        : (_hovered ? 13.0 : 8.0);
    final shadowAlpha = !interactive
        ? 0.14
        : _pressed
        ? 0.10
        : (_hovered ? 0.24 : 0.16);

    final radius = BorderRadius.circular(widget.borderRadius);

    Widget box = AnimatedContainer(
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, dy, 0),
      width: widget.width,
      height: widget.height,
      constraints: widget.constraints,
      decoration: BoxDecoration(
        color: widget.gradientColors == null ? widget.backgroundColor : null,
        gradient: widget.gradientColors != null
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: widget.gradientColors!,
              )
            : null,
        borderRadius: radius,
        border: Border.all(
          color: widget.borderColor,
          width: widget.borderWidth,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: widget.shadowColor.withValues(alpha: shadowAlpha),
            offset: widget.shadowOffset,
            blurRadius: blur,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          math.max(0, widget.borderRadius - widget.borderWidth),
        ),
        child: Stack(
          fit: StackFit.passthrough,
          children: <Widget>[
            if (widget.showCandyRibbon)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _CandyRibbonStripesPainter(
                      color: Colors.white.withValues(alpha: 0.10),
                    ),
                  ),
                ),
              ),
            if (widget.showGloss)
              Positioned(
                top: 1.5,
                left: 10,
                right: 10,
                height: 3.0,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.42),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
            Material(
              color: Colors.transparent,
              child: interactive
                  ? InkWell(
                      onTap: widget.onTap,
                      onHighlightChanged: (v) {
                        if (_pressed != v) setState(() => _pressed = v);
                      },
                      borderRadius: radius,
                      splashColor: ChristmasComicPalette.crimson.withValues(
                        alpha: 0.12,
                      ),
                      hoverColor: Colors.white.withValues(alpha: 0.18),
                      child: widget.padding != null
                          ? Padding(
                              padding: widget.padding!,
                              child: widget.child,
                            )
                          : widget.child,
                    )
                  : (widget.padding != null
                        ? Padding(padding: widget.padding!, child: widget.child)
                        : widget.child),
            ),
            if (widget.showSnowCap)
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 9,
                child: IgnorePointer(
                  child: CustomPaint(painter: _SoftSnowIcingPainter()),
                ),
              ),
            if (widget.showHolly)
              const Positioned(
                top: 3,
                right: 6,
                width: 20,
                height: 15,
                child: IgnorePointer(
                  child: CustomPaint(painter: _SoftHollyBadgePainter()),
                ),
              ),
            if (widget.showGoldStar)
              const Positioned(
                top: 3,
                right: 4,
                width: 11,
                height: 11,
                child: IgnorePointer(
                  child: CustomPaint(painter: _GoldStarBadgePainter()),
                ),
              ),
          ],
        ),
      ),
    );

    if (interactive) {
      box = MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: box,
      );
    }
    return box;
  }
}

/// Delicate diagonal peppermint shimmer inside velvet red Christmas CTAs.
class _CandyRibbonStripesPainter extends CustomPainter {
  const _CandyRibbonStripesPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    const stripeW = 9.0;
    const step = 22.0;
    for (double x = -size.height; x < size.width + size.height; x += step) {
      final path = Path()
        ..moveTo(x, size.height)
        ..lineTo(x + stripeW, size.height)
        ..lineTo(x + stripeW + size.height * 0.65, 0)
        ..lineTo(x + size.height * 0.65, 0)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CandyRibbonStripesPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Soft whipped-cream / fresh-snow icing accent hugging the top of hero pills.
class _SoftSnowIcingPainter extends CustomPainter {
  const _SoftSnowIcingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 28) return;
    final w = size.width;
    final snowPath = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, 3.0)
      ..quadraticBezierTo(w * 0.86, 7.6, w * 0.72, 3.8)
      ..quadraticBezierTo(w * 0.56, 8.4, w * 0.42, 4.2)
      ..quadraticBezierTo(w * 0.25, 8.0, w * 0.12, 3.8)
      ..quadraticBezierTo(w * 0.05, 6.4, 0, 3.2)
      ..close();

    canvas.drawPath(
      snowPath,
      Paint()..color = const Color(0xFFFFFCF7).withValues(alpha: 0.92),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Delicate painterly holly leaf pair + glossy crimson berries (no heavy black ink).
class _SoftHollyBadgePainter extends CustomPainter {
  const _SoftHollyBadgePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.56;
    final cy = size.height * 0.52;

    final leafLeft = Paint()..color = const Color(0xFF2E784E);
    final leafRight = Paint()..color = const Color(0xFF429866);

    final leftPath = Path()
      ..moveTo(cx, cy)
      ..quadraticBezierTo(cx - 5.0, cy - 5.2, cx - 9.5, cy - 1.0)
      ..quadraticBezierTo(cx - 5.5, cy + 3.8, cx, cy)
      ..close();
    canvas.drawPath(leftPath, leafLeft);

    final rightPath = Path()
      ..moveTo(cx, cy)
      ..quadraticBezierTo(cx + 4.5, cy - 4.2, cx + 8.0, cy + 1.4)
      ..quadraticBezierTo(cx + 3.2, cy + 4.8, cx, cy)
      ..close();
    canvas.drawPath(rightPath, leafRight);

    final berry = Paint()..color = const Color(0xFFFFD878);
    final berryRed = Paint()..color = const Color(0xFFEA4640);
    canvas.drawCircle(Offset(cx - 1.5, cy - 0.5), 2.2, berryRed);
    canvas.drawCircle(Offset(cx + 1.8, cy + 0.2), 2.2, berryRed);
    canvas.drawCircle(Offset(cx + 0.1, cy + 2.3), 2.1, berry);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Delicate warm gold 4-point sparkle star accent.
class _GoldStarBadgePainter extends CustomPainter {
  const _GoldStarBadgePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width * 0.46;
    final ri = r * 0.32;
    final path = Path()
      ..moveTo(cx, cy - r)
      ..lineTo(cx + ri, cy - ri)
      ..lineTo(cx + r, cy)
      ..lineTo(cx + ri, cy + ri)
      ..lineTo(cx, cy + r)
      ..lineTo(cx - ri, cy + ri)
      ..lineTo(cx - r, cy)
      ..lineTo(cx - ri, cy - ri)
      ..close();
    canvas.drawPath(path, Paint()..color = ChristmasComicPalette.starGold);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Paints a refined pearlescent bauble ornament cap + soft glass reflection arc
/// for circular dual-ring subject buttons in Christmas mode.
class ChristmasBaubleOverlayPainter extends CustomPainter {
  const ChristmasBaubleOverlayPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    // Soft frosted glass reflection arc
    final glossPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(
        center: Offset(cx, size.height / 2),
        radius: size.width * 0.40,
      ),
      math.pi * 1.12,
      math.pi * 0.26,
      false,
      glossPaint,
    );

    // Champagne-gold ornament clasp crown at top center
    final crownRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, 5.2), width: 15, height: 6.5),
      const Radius.circular(3),
    );
    canvas.drawRRect(
      crownRect,
      Paint()
        ..shader = const LinearGradient(
          colors: <Color>[Color(0xFFF6D57C), Color(0xFFD5A035)],
        ).createShader(crownRect.outerRect),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Tiny painterly Christmas pine tree emblem for the title bar.
class ChristmasMiniTreeEmblem extends StatelessWidget {
  const ChristmasMiniTreeEmblem({super.key, this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: const CustomPaint(painter: _MiniTreePainter()),
    );
  }
}

class _MiniTreePainter extends CustomPainter {
  const _MiniTreePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(w * 0.5, h * 0.87),
          width: w * 0.20,
          height: h * 0.18,
        ),
        const Radius.circular(1.5),
      ),
      Paint()..color = const Color(0xFF8C5530),
    );

    final tree = Path()
      ..moveTo(w * 0.5, h * 0.14)
      ..lineTo(w * 0.78, h * 0.50)
      ..lineTo(w * 0.64, h * 0.50)
      ..lineTo(w * 0.88, h * 0.80)
      ..lineTo(w * 0.12, h * 0.80)
      ..lineTo(w * 0.36, h * 0.50)
      ..lineTo(w * 0.22, h * 0.50)
      ..close();
    canvas.drawPath(tree, Paint()..color = ChristmasComicPalette.hollyGreen);

    // Gold star tip & tiny red ornament
    canvas.drawCircle(
      Offset(w * 0.5, h * 0.13),
      w * 0.11,
      Paint()..color = ChristmasComicPalette.starGold,
    );
    canvas.drawCircle(
      Offset(w * 0.43, h * 0.63),
      w * 0.08,
      Paint()..color = ChristmasComicPalette.crimson,
    );
    canvas.drawCircle(
      Offset(w * 0.60, h * 0.70),
      w * 0.07,
      Paint()..color = const Color(0xFFF6D277),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
