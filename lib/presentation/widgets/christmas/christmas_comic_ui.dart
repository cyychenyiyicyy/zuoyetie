import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Shared palette and geometry tokens for the light comic winter Christmas theme.
/// All decorations are pure Flutter vector paths (zero raster/AI images, zero emoji).
class ChristmasComicPalette {
  const ChristmasComicPalette._();

  // Crisp comic outline ink (warm winter navy-slate, softer than harsh black)
  static const Color ink = Color(0xFF233042);
  static const Color inkSoft = Color(0xFF3E526A);

  // Snowy light surfaces
  static const Color snowWhite = Color(0xFFFFFFFF);
  static const Color snowCream = Color(0xFFFFFCF7);
  static const Color snowShade = Color(0xFFD6EAFB);
  static const Color iceSky = Color(0xFFDFF1FF);

  // Festive comic accents
  static const Color crimson = Color(0xFFE03A3E);
  static const Color crimsonDark = Color(0xFFB32024);
  static const Color crimsonSoft = Color(0xFFFFE2E2);
  static const Color hollyGreen = Color(0xFF248A51);
  static const Color hollyLight = Color(0xFF3BB26F);
  static const Color hollySoft = Color(0xFFD4F3DF);
  static const Color starGold = Color(0xFFFFC845);
  static const Color goldDeep = Color(0xFF9C5700);
  static const Color goldSoft = Color(0xFFFFF2C4);

  // Per-button pastel sticker fills for dock tool keycaps
  static const Color keySkyBg = Color(0xFFDFF2FF);
  static const Color keySkyFg = Color(0xFF0E5E9C);
  static const Color keyCoralBg = Color(0xFFFFE4E4);
  static const Color keyCoralFg = Color(0xFFC4282C);
  static const Color keyGoldBg = Color(0xFFFFF3C6);
  static const Color keyGoldFg = Color(0xFF9A5600);
  static const Color keyMintBg = Color(0xFFD4F4E0);
  static const Color keyMintFg = Color(0xFF146B3A);
  static const Color keyLavenderBg = Color(0xFFEEE8FF);
  static const Color keyLavenderFg = Color(0xFF5634AE);
  static const Color keyAquaBg = Color(0xFFD8F7F4);
  static const Color keyAquaFg = Color(0xFF0B6E7E);
  static const Color keyApricotBg = Color(0xFFFFEAD4);
  static const Color keyApricotFg = Color(0xFFB24B00);
  static const Color keyPeriwinkleBg = Color(0xFFE2EBFF);
  static const Color keyPeriwinkleFg = Color(0xFF284CA4);
  static const Color keyRoseBg = Color(0xFFFFE2EE);
  static const Color keyRoseFg = Color(0xFFB21B58);
}

/// Tactile comic-book style winter Christmas button container with:
/// - Crisp dark ink outline
/// - Solid offset comic drop shadow that compresses on press
/// - Subtle glossy comic highlight bar along the top-left inner rim
/// - Optional hand-drawn vector snow cap, holly berries, gold star, or candy stripes
class ComicChristmasSurface extends StatefulWidget {
  const ComicChristmasSurface({
    super.key,
    required this.child,
    required this.backgroundColor,
    this.borderRadius = 14,
    this.borderWidth = 1.9,
    this.shadowOffset = const Offset(0, 3),
    this.shadowColor = ChristmasComicPalette.ink,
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
        ? math.max(1.5, widget.shadowOffset.dy - 1.0)
        : (_hovered ? -1.0 : 0.0);
    final effectiveShadow = !interactive
        ? widget.shadowOffset
        : _pressed
        ? Offset(widget.shadowOffset.dx * 0.4, 1.0)
        : (_hovered
              ? Offset(widget.shadowOffset.dx, widget.shadowOffset.dy + 1.0)
              : widget.shadowOffset);

    final radius = BorderRadius.circular(widget.borderRadius);

    Widget box = AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, dy, 0),
      width: widget.width,
      height: widget.height,
      constraints: widget.constraints,
      decoration: BoxDecoration(
        color: widget.backgroundColor,
        borderRadius: radius,
        border: Border.all(
          color: ChristmasComicPalette.ink,
          width: widget.borderWidth,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: widget.shadowColor,
            offset: effectiveShadow,
            blurRadius: 0,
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
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                ),
              ),
            if (widget.showGloss)
              Positioned(
                top: 3,
                left: 8,
                right: 16,
                height: 4,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.55),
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
                        alpha: 0.14,
                      ),
                      hoverColor: Colors.white.withValues(alpha: 0.16),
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
                height: 11,
                child: IgnorePointer(
                  child: CustomPaint(painter: _MiniSnowCapPainter()),
                ),
              ),
            if (widget.showHolly)
              const Positioned(
                top: 2,
                right: 4,
                width: 22,
                height: 16,
                child: IgnorePointer(
                  child: CustomPaint(painter: _ComicHollyBadgePainter()),
                ),
              ),
            if (widget.showGoldStar)
              const Positioned(
                top: 3,
                right: 4,
                width: 12,
                height: 12,
                child: IgnorePointer(
                  child: CustomPaint(painter: _ComicStarBadgePainter()),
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

/// Subtle diagonal candy-cane glossy sheen inside primary Christmas buttons.
class _CandyRibbonStripesPainter extends CustomPainter {
  const _CandyRibbonStripesPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    const stripeW = 10.0;
    const step = 22.0;
    for (double x = -size.height; x < size.width + size.height; x += step) {
      final path = Path()
        ..moveTo(x, size.height)
        ..lineTo(x + stripeW, size.height)
        ..lineTo(x + stripeW + size.height * 0.7, 0)
        ..lineTo(x + size.height * 0.7, 0)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CandyRibbonStripesPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Paints a plump comic snow-drift crest tucked inside the top rim of a button.
class _MiniSnowCapPainter extends CustomPainter {
  const _MiniSnowCapPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 24) return;
    final w = size.width;
    final snowPath = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, 4.0)
      ..quadraticBezierTo(w * 0.88, 9.5, w * 0.76, 5.2)
      ..quadraticBezierTo(w * 0.64, 10.2, w * 0.50, 5.8)
      ..quadraticBezierTo(w * 0.34, 10.0, w * 0.20, 5.4)
      ..quadraticBezierTo(w * 0.10, 9.0, 0, 4.6)
      ..close();

    // Soft icy shadow underside
    canvas.save();
    canvas.translate(0, 1.5);
    canvas.drawPath(
      snowPath,
      Paint()..color = ChristmasComicPalette.snowShade.withValues(alpha: 0.9),
    );
    canvas.restore();

    // Crisp white snow fill
    canvas.drawPath(
      snowPath,
      Paint()..color = ChristmasComicPalette.snowWhite,
    );

    // Thin comic ink bottom contour
    final edge = Path()
      ..moveTo(0, 4.6)
      ..quadraticBezierTo(w * 0.10, 9.0, w * 0.20, 5.4)
      ..quadraticBezierTo(w * 0.34, 10.0, w * 0.50, 5.8)
      ..quadraticBezierTo(w * 0.64, 10.2, w * 0.76, 5.2)
      ..quadraticBezierTo(w * 0.88, 9.5, w, 4.0);
    canvas.drawPath(
      edge,
      Paint()
        ..color = ChristmasComicPalette.ink.withValues(alpha: 0.38)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Paints a charming comic holly leaf pair + 3 crimson berries in a top-right corner.
class _ComicHollyBadgePainter extends CustomPainter {
  const _ComicHollyBadgePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.56;
    final cy = size.height * 0.52;

    final leafFill = Paint()..color = ChristmasComicPalette.hollyLight;
    final leafInk = Paint()
      ..color = ChristmasComicPalette.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeJoin = StrokeJoin.round;

    // Left holly leaf
    final leftLeaf = Path()
      ..moveTo(cx, cy)
      ..quadraticBezierTo(cx - 5.5, cy - 5.5, cx - 10.5, cy - 1.5)
      ..quadraticBezierTo(cx - 6.0, cy + 4.0, cx, cy)
      ..close();
    canvas.drawPath(leftLeaf, leafFill);
    canvas.drawPath(leftLeaf, leafInk);

    // Right holly leaf
    final rightLeaf = Path()
      ..moveTo(cx, cy)
      ..quadraticBezierTo(cx + 4.8, cy - 4.5, cx + 8.5, cy + 1.2)
      ..quadraticBezierTo(cx + 3.5, cy + 5.2, cx, cy)
      ..close();
    canvas.drawPath(rightLeaf, leafFill);
    canvas.drawPath(rightLeaf, leafInk);

    // Three tiny comic red berries with dark outline
    final berryFill = Paint()..color = ChristmasComicPalette.crimson;
    final berries = <Offset>[
      Offset(cx - 1.5, cy - 0.8),
      Offset(cx + 2.0, cy - 0.2),
      Offset(cx + 0.2, cy + 2.4),
    ];
    for (final b in berries) {
      canvas.drawCircle(b, 2.3, berryFill);
      canvas.drawCircle(b, 2.3, leafInk);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Paints a cute 4-point comic golden star badge.
class _ComicStarBadgePainter extends CustomPainter {
  const _ComicStarBadgePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width * 0.45;
    final ri = r * 0.36;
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
    canvas.drawPath(
      path,
      Paint()
        ..color = ChristmasComicPalette.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Lightweight top snow-cap + corner holly accent painted cleanly over cards
/// in the light comic Christmas theme (never obscures homework content).
class ChristmasCardSnowCapPainter extends CustomPainter {
  const ChristmasCardSnowCapPainter({required this.accent});

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 80) return;

    // Soft comic snow drift ribbon hugging the very top edge (max 8.5px tall)
    final w = size.width;
    final drift = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, 4.5)
      ..quadraticBezierTo(w * 0.90, 9.5, w * 0.78, 5.0)
      ..quadraticBezierTo(w * 0.64, 10.5, w * 0.48, 5.2)
      ..quadraticBezierTo(w * 0.32, 9.8, w * 0.16, 4.8)
      ..quadraticBezierTo(w * 0.07, 8.2, 0, 4.2)
      ..close();

    canvas.save();
    canvas.translate(0, 1.4);
    canvas.drawPath(
      drift,
      Paint()..color = ChristmasComicPalette.snowShade.withValues(alpha: 0.75),
    );
    canvas.restore();

    canvas.drawPath(
      drift,
      Paint()..color = ChristmasComicPalette.snowWhite.withValues(alpha: 0.96),
    );

    final contour = Path()
      ..moveTo(0, 4.2)
      ..quadraticBezierTo(w * 0.07, 8.2, w * 0.16, 4.8)
      ..quadraticBezierTo(w * 0.32, 9.8, w * 0.48, 5.2)
      ..quadraticBezierTo(w * 0.64, 10.5, w * 0.78, 5.0)
      ..quadraticBezierTo(w * 0.90, 9.5, w, 4.5);
    canvas.drawPath(
      contour,
      Paint()
        ..color = ChristmasComicPalette.ink.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..strokeCap = StrokeCap.round,
    );

    // Subtle candy-colored accent pip on the top-left snow ridge
    canvas.drawCircle(
      const Offset(18, 4.5),
      2.2,
      Paint()..color = accent.withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(covariant ChristmasCardSnowCapPainter oldDelegate) =>
      oldDelegate.accent != accent;
}

/// Paints a comic Christmas bauble cap + glossy highlight arc for circular
/// dual-ring subject picker buttons when the Christmas theme is active.
class ChristmasBaubleOverlayPainter extends CustomPainter {
  const ChristmasBaubleOverlayPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    // Glossy comic shine crescent in upper-left quadrant
    final glossPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(
        center: Offset(cx, size.height / 2),
        radius: size.width * 0.39,
      ),
      math.pi * 1.12,
      math.pi * 0.28,
      false,
      glossPaint,
    );

    // Tiny golden ornament clasp crown at very top center
    final crownRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, 5.2), width: 15, height: 7.2),
      const Radius.circular(3),
    );
    canvas.drawRRect(
      crownRect,
      Paint()..color = ChristmasComicPalette.starGold,
    );
    canvas.drawRRect(
      crownRect,
      Paint()
        ..color = ChristmasComicPalette.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Tiny hand-drawn vector comic Christmas pine tree emblem (used in window title bar).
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
    final ink = Paint()
      ..color = ChristmasComicPalette.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.35
      ..strokeJoin = StrokeJoin.round;

    // Trunk
    final trunk = Rect.fromCenter(
      center: Offset(w * 0.5, h * 0.87),
      width: w * 0.22,
      height: h * 0.2,
    );
    canvas.drawRect(trunk, Paint()..color = const Color(0xFFA05A2C));
    canvas.drawRect(trunk, ink);

    // Tree silhouette
    final tree = Path()
      ..moveTo(w * 0.5, h * 0.12)
      ..lineTo(w * 0.78, h * 0.48)
      ..lineTo(w * 0.65, h * 0.48)
      ..lineTo(w * 0.88, h * 0.78)
      ..lineTo(w * 0.12, h * 0.78)
      ..lineTo(w * 0.35, h * 0.48)
      ..lineTo(w * 0.22, h * 0.48)
      ..close();
    canvas.drawPath(tree, Paint()..color = ChristmasComicPalette.hollyLight);
    canvas.drawPath(tree, ink);

    // Tiny gold star tip & crimson ornament dot
    canvas.drawCircle(
      Offset(w * 0.5, h * 0.12),
      w * 0.11,
      Paint()..color = ChristmasComicPalette.starGold,
    );
    canvas.drawCircle(
      Offset(w * 0.44, h * 0.62),
      w * 0.075,
      Paint()..color = ChristmasComicPalette.crimson,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
