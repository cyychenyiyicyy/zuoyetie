import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/theme/theme_pack.dart';

/// The moving layer is bounded by the viewport, independent of the number
/// of assignments. Never repaint a picture of the village or the fir on tick.
class WinterSky extends StatefulWidget {
  const WinterSky({
    super.key,
    this.village = true,
    this.density = 1,
    this.color = Colors.white,
  });
  final bool village;
  final double density;
  final Color color;
  @override
  State<WinterSky> createState() => _WinterSkyState();
}

class _WinterSkyState extends State<WinterSky> with WidgetsBindingObserver {
  final time = ValueNotifier<double>(0);
  Timer? timer;
  bool _appVisible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(WinterSky oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.density != oldWidget.density) _syncTimer();
  }

  void _syncTimer() {
    final enabled =
        widget.density > 0 &&
        _appVisible &&
        mounted &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    timer?.cancel();
    timer = null;
    if (enabled) {
      timer = Timer.periodic(
        const Duration(milliseconds: 40),
        (_) => time.value += .04,
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible = state == AppLifecycleState.resumed;
    if (visible == _appVisible) return;
    _appVisible = visible;
    _syncTimer();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTimer();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Stack(
      fit: StackFit.expand,
      children: [
        if (widget.village)
          const RepaintBoundary(
            child: CustomPaint(painter: _Village(), isComplex: true),
          ),
        if (widget.density > 0)
          RepaintBoundary(
            child: CustomPaint(
              painter: _Snow(time, widget.density, widget.color),
              willChange: true,
            ),
          ),
      ],
    ),
  );
}

class WinterFir extends StatelessWidget {
  const WinterFir({super.key, required this.width, required this.crown});
  final double width, crown;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _Fir(width, crown, ZuoyetieTokens.of(context).pack),
        isComplex: true,
      ),
    ),
  );
}

void _halo(Canvas c, Offset o, double radius, Color color) {
  c.drawCircle(
    o,
    radius,
    Paint()
      ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: o, radius: radius)),
  );
}

void _spark(Canvas c, Offset o, double r, Color color) {
  final path = Path();
  for (int i = 0; i < 8; i++) {
    final a = i * math.pi / 4;
    final p =
        o + Offset(math.cos(a) * .72, math.sin(a)) * (i.isEven ? r : r * .24);
    if (i == 0) {
      path.moveTo(p.dx, p.dy);
    } else {
      path.lineTo(p.dx, p.dy);
    }
  }
  c.drawPath(path..close(), Paint()..color = color);
}

class _Snow extends CustomPainter {
  final double density;
  final Color color;
  _Snow(this.time, this.density, this.color) : super(repaint: time);
  final ValueNotifier<double> time;
  @override
  void paint(Canvas c, Size s) {
    final t = time.value, p = Paint();
    final n = ((s.width * s.height / 9000).clamp(20, 165) * density).round();
    for (int i = 0; i < n; i++) {
      final r = .7 + (i * 17 % 23) * .075;
      final x =
          (s.width * (i * .618034 % 1) + math.sin(i + t * .42) * 14) % s.width;
      final y = (s.height * (i * .37821 % 1) + t * (8 + r * 7)) % s.height;
      p.color = color.withValues(alpha: .42 + .26 * math.sin(i + t * 1.6));
      c.drawCircle(Offset(x, y), r, p);
    }
  }

  @override
  bool shouldRepaint(_Snow old) =>
      old.time != time || old.color != color || old.density != density;
}

class _Village extends CustomPainter {
  const _Village();
  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height, rand = math.Random(42), p = Paint();
    c.drawRect(
      Offset.zero & s,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xff07172e),
            Color(0xff15395c),
            Color(0xff52738c),
            Color(0xffefb690),
            Color(0xffaecadb),
          ],
          stops: [0, .38, .62, .795, 1],
        ).createShader(Offset.zero & s),
    );
    final moon = Offset(.862 * w, .164 * h), r = math.min(w * .038, h * .051);
    _halo(c, moon, r * 3.8, const Color(0x46ffe6b1));
    final disc = Path()..addOval(Rect.fromCircle(center: moon, radius: r));
    c.drawPath(
      Path.combine(
        PathOperation.difference,
        disc,
        Path()..addOval(
          Rect.fromCircle(
            center: moon + Offset(r * .42, -r * .35),
            radius: r * .97,
          ),
        ),
      ),
      p..color = const Color(0xffffefd0),
    );
    for (int i = 0; i < 285; i++) {
      final o = Offset(rand.nextDouble() * w, rand.nextDouble() * h * .72);
      if ((o - moon).distance < r * 1.2) continue;
      if (i % 14 == 0) {
        _halo(c, o, 15, const Color(0x34ffdf9b));
        _spark(c, o, 4 + rand.nextDouble() * 6, const Color(0xffffe4a0));
      } else {
        c.drawCircle(
          o,
          .4 + rand.nextDouble(),
          p..color = const Color(0x9ed9f2ff),
        );
      }
    }
    // Irregular ridges with a second, cool face on each summit.
    for (int i = 0; i <= 10; i++) {
      final x = w * i / 10,
          y = h * (.53 + rand.nextDouble() * .14),
          d = w * .15;
      c.drawPath(
        Path()
          ..moveTo(x - d, h * .81)
          ..lineTo(x - d * .31, y + h * .054)
          ..lineTo(x, y)
          ..lineTo(x + d * .36, y + h * .064)
          ..lineTo(x + d, h * .81)
          ..close(),
        p..color = const Color(0xff496685),
      );
      c.drawPath(
        Path()
          ..moveTo(x - d * .65, y + h * .144)
          ..lineTo(x - d * .31, y + h * .054)
          ..lineTo(x, y)
          ..lineTo(x + d * .36, y + h * .064)
          ..lineTo(x + d * .12, y + h * .045)
          ..lineTo(x + d * .16, y + h * .088)
          ..lineTo(x - d * .08, y + h * .055)
          ..lineTo(x - d * .35, y + h * .105)
          ..lineTo(x - d * .29, y + h * .079)
          ..close(),
        p..color = const Color(0xffa7c1d5),
      );
    }
    for (int k = 0; k < 3; k++) {
      final base = h * (.76 + .053 * k);
      final color = [
        const Color(0xff355472),
        const Color(0xff234564),
        const Color(0xff10304b),
      ][k];
      c.drawRect(Rect.fromLTRB(0, base, w, h), p..color = color);
      for (int i = 0; i < 140; i++) {
        final x = w * i / 139;
        _pine(
          c,
          x,
          base + 4,
          h * (.045 + rand.nextDouble() * .112 + .028 * math.sin(i * .21 + k)),
          color,
        );
      }
    }
    c.drawPath(
      Path()
        ..moveTo(0, h * .81)
        ..quadraticBezierTo(w * .32, h * .94, w * .64, h * .855)
        ..quadraticBezierTo(w * .87, h * .78, w, h * .818)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      p..color = const Color(0xffc6dceb),
    );
    for (final side in [1.0, -1.0]) {
      c.save();
      if (side < 0) {
        c.translate(w, 0);
        c.scale(-1, 1);
      }
      _cottage(c, w * .157, h * .846, h * .072);
      _cottage(c, w * .065, h * .848, h * (side == 1 ? .112 : .093));
      _pine(c, w * .012, h * .882, h * .272, const Color(0xff0b283d));
      _pine(c, w * .122, h * .886, h * .145, const Color(0xff16394d));
      _pine(c, w * .19, h * .86, h * .1, const Color(0xff173c51));
      c.restore();
    }
    c.drawPath(
      Path()
        ..moveTo(0, h * .872)
        ..cubicTo(w * .25, h * .946, w * .58, h * .86, w, h * .892)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      p..color = const Color(0xffecf5fa),
    );
  }

  void _pine(Canvas c, double x, double y, double h, Color ink) {
    c.save();
    c.translate(x, y);
    c.scale(h / 100);
    final path = Path()
      ..moveTo(0, -100)
      ..quadraticBezierTo(4, -78, 13, -68)
      ..lineTo(6, -70)
      ..quadraticBezierTo(12, -56, 20, -51)
      ..lineTo(10, -53)
      ..quadraticBezierTo(17, -38, 25, -34)
      ..lineTo(13, -36)
      ..quadraticBezierTo(19, -22, 33, -14)
      ..lineTo(3, -16)
      ..lineTo(3, 0)
      ..lineTo(-1, 0)
      ..lineTo(-1, -100)
      ..close();
    final paint = Paint()..color = ink;
    c.drawPath(path, paint);
    c.scale(-1, 1);
    c.drawPath(path, paint);
    c.restore();
  }

  void _cottage(Canvas c, double x, double y, double h) {
    c.save();
    c.translate(x, y);
    c.scale(h / 100);
    final p = Paint()..color = const Color(0xff522e32);
    c.drawRect(const Rect.fromLTWH(22, -94, 11, 36), p);
    c.drawRect(const Rect.fromLTWH(-47, -55, 94, 55), p);
    c.drawPath(
      Path()
        ..moveTo(-60, -49)
        ..lineTo(0, -102)
        ..lineTo(60, -49)
        ..close(),
      p,
    );
    c.drawPath(
      Path()
        ..moveTo(-58, -51)
        ..lineTo(0, -102)
        ..lineTo(58, -51),
      p
        ..color = const Color(0xfff2f7f8)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 10,
    );
    p.style = PaintingStyle.fill;
    for (final o in [
      const Offset(0, -65),
      const Offset(-24, -29),
      const Offset(24, -29),
    ]) {
      _halo(c, o, 35, const Color(0xafffa036));
      for (int i = 0; i < 4; i++) {
        c.drawRect(
          Rect.fromLTWH(
            o.dx - 8 + (i % 2) * 9,
            o.dy - 10 + (i ~/ 2) * 11,
            7,
            9,
          ),
          p..color = const Color(0xffffdc85),
        );
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_Village old) => false;
}

class _Fir extends CustomPainter {
  const _Fir(this.width, this.crown, this.pack);
  final ThemePack pack;
  final double width, crown;
  @override
  void paint(Canvas c, Size s) {
    final top = crown * .36, h = s.height - top, w = width * .466;
    if (h <= 0 || w <= 0) return;
    c.translate(s.width / 2, top);
    final rng = math.Random(1225), p = Paint();
    c.drawOval(
      Rect.fromCenter(center: Offset(0, h * .982), width: w * 1.32, height: 26),
      p..color = const Color(0x33213e50),
    );
    final branchDarkColor =
        pack.color('tree', 'branchDark') ?? const Color(0xff063635);
    final branchLightColor =
        pack.color('tree', 'branchLight') ?? const Color(0xff137062);
    final wireColor = pack.color('tree', 'wire') ?? const Color(0xffd9a959);
    final glowColor = pack.color('tree', 'glow') ?? const Color(0xafffa53b);
    final bulbColor = pack.color('tree', 'bulb') ?? const Color(0xffffed98);
    final starColor = pack.color('tree', 'star') ?? const Color(0xffffdf71);
    final starShadeColor =
        pack.color('tree', 'starShade') ?? const Color(0xffe79829);
    // Overlapping fans of drooping boughs. Generate once per size, from
    // trunk to tip so that the upper needles catch the moonlight.
    for (int i = 7; i >= 1; i--) {
      final t = i / 7,
          span = w * (.052 + .94 * t),
          bottom = h * (.02 + .89 * t);
      final start = math.max(0.0, bottom - h * (.22 + .15 * t));
      final body = Path()
        ..moveTo(0, start)
        ..lineTo(span, bottom)
        ..quadraticBezierTo(0, bottom + h * .147, -span, bottom)
        ..close();
      c.drawPath(
        body,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xff062933), Color(0xff0e564b), Color(0xff042a30)],
          ).createShader(body.getBounds()),
      );
      for (final side in [-1.0, 1.0]) {
        c.save();
        c.scale(side, 1);
        for (int j = 0; j < 22; j++) {
          final u = j / 21;
          final extent = span * (1 - u * .81) * (.91 + .14 * rng.nextDouble());
          final end = bottom - (bottom - start) * u * .72;
          final anchor =
              end - (bottom - start) * (.33 + .18 * rng.nextDouble());
          final bough = Path()
            ..moveTo(-5, anchor)
            ..quadraticBezierTo(extent * .54, end + 15, extent, end - 6)
            ..quadraticBezierTo(extent * .7, end + 18, -5, end + 10)
            ..close();
          c.drawPath(
            bough,
            p
              ..color = Color.lerp(
                branchDarkColor,
                branchLightColor,
                rng.nextDouble(),
              )!,
          );
          final needles = Path();
          for (int k = 0; k < 36; k++) {
            final v = k / 35;
            final x = extent * v, y = anchor + (end - anchor) * (2 * v - v * v);
            final d = (7 + 16 * rng.nextDouble()) * math.min(1.0, width / 850);
            needles
              ..moveTo(x, y)
              ..lineTo(x + d, y + d * (rng.nextDouble() - .42))
              ..lineTo(x - 6, y + 3);
          }
          c.drawPath(
            needles,
            p
              ..color = j % 4 == 0
                  ? const Color(0x8857ae8b)
                  : const Color(0x8031846a),
          );
          if (j % 4 == 0) {
            c.drawPath(
              Path()
                ..moveTo(extent * .63, end - 5)
                ..quadraticBezierTo(extent * .85, end - 3, extent + 6, end - 12)
                ..quadraticBezierTo(
                  extent * .9,
                  end + 7,
                  extent * .63,
                  end - 5,
                ),
              p..color = const Color(0xc3d5f0e9),
            );
          }
        }
        c.restore();
      }
    }
    for (int i = 1; i <= 7; i++) {
      final t = i / 7, span = w * t * .969, level = h * (.89 * t - .018);
      final count = math.max(6, (2 * span / 28).round());
      Offset bulb(double x) => Offset(
        x * span,
        level + h * .057 * (1 - x * x) + math.sin(x * 6 + i) * 9,
      );
      final wire = Path();
      for (int j = 0; j <= count; j++) {
        final o = bulb(j * 2 / count - 1);
        if (j == 0) {
          wire.moveTo(o.dx, o.dy);
        } else {
          wire.lineTo(o.dx, o.dy);
        }
      }
      c.drawPath(
        wire,
        Paint()
          ..color = wireColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      for (int j = 0; j <= count; j++) {
        final o = bulb(j * 2 / count - 1);
        _halo(c, o, 16, glowColor);
        c.drawCircle(o, 3.4, p..color = bulbColor);
        c.drawCircle(o, 2, p..color = const Color(0xfffffff4));
        if (j % 4 == 0) _spark(c, o, 9, const Color(0xfffff9bc));
        if (j % 6 == 1 || j == count) {
          final radius = 7 + 5 * rng.nextDouble();
          final center = o + Offset(0, 17 + radius + 10 * rng.nextDouble());
          c.drawLine(
            o,
            center,
            p
              ..color = const Color(0xfff4c16d)
              ..strokeWidth = 1.2,
          );
          c.drawRect(
            Rect.fromCenter(
              center: center - Offset(0, radius + 1),
              width: 7,
              height: 5,
            ),
            p,
          );
          c.drawCircle(
            center,
            radius,
            Paint()
              ..shader = RadialGradient(
                center: const Alignment(-.38, -.48),
                radius: .78,
                colors: (j + i) % 3 == 0
                    ? const [
                        Color(0xfffff9be),
                        Color(0xfff6b344),
                        Color(0xff995122),
                      ]
                    : const [
                        Color(0xffffab82),
                        Color(0xffde2734),
                        Color(0xff741329),
                      ],
              ).createShader(Rect.fromCircle(center: center, radius: radius)),
          );
          c.drawCircle(
            center - Offset(radius * .31, radius * .43),
            radius * .19,
            p..color = const Color(0xceffffff),
          );
        }
      }
    }
    final radius = crown * .279;
    _halo(c, Offset.zero, radius * 2.3, const Color(0x80ffb744));
    Offset point(int i) => Offset.fromDirection(
      i * math.pi / 5 - math.pi / 2,
      radius * (i.isEven ? 1 : .46),
    );
    for (int i = 0; i < 10; i++) {
      final a = point(i), b = point(i + 1);
      c.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy)
          ..close(),
        p..color = i.isEven ? starColor : starShadeColor,
      );
      c.drawLine(
        a,
        b,
        p
          ..color = const Color(0xfffff4c8)
          ..strokeWidth = 1.7,
      );
    }
    _spark(c, Offset.zero, radius * .47, const Color(0xfffffbd5));
  }

  @override
  bool shouldRepaint(_Fir old) =>
      old.width != width || old.crown != crown || old.pack != pack;
}
