import 'package:material_ui/material_ui.dart';
import 'package:path_parsing/path_parsing.dart';

/// Official Mortise v2 icon mark rendered directly from the official
/// `mortise-v2-light.svg` / `mortise-v2-dark.svg` vector geometry (512x512).
class MortiseBrandMark extends StatelessWidget {
  const MortiseBrandMark({super.key, this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _MortiseMarkPainter(isDark: isDark),
        isComplex: true,
        willChange: false,
      ),
    );
  }
}

class _SvgPathSink extends PathProxy {
  final Path path = Path();

  @override
  void moveTo(double x, double y) => path.moveTo(x, y);

  @override
  void lineTo(double x, double y) => path.lineTo(x, y);

  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => path.cubicTo(x1, y1, x2, y2, x3, y3);

  @override
  void close() => path.close();
}

class _MortiseMarkPainter extends CustomPainter {
  const _MortiseMarkPainter({required this.isDark});

  final bool isDark;

  // Exact official M cradle path from projects/mortise/assets/mortise-v2-light.svg
  static final Path _mPath = (() {
    final sink = _SvgPathSink();
    writeSvgPathDataToPath(
      'M124 166 H172 C178 166 184 168.4 188.2 172.6 L256 240.4 '
      'L323.8 172.6 C328 168.4 334 166 340 166 H388 C399 166 408 175 408 186 '
      'V368 C408 379 399 388 388 388 H348 C337 388 328 379 328 368 V284 '
      'L268.7 343.3 C261.7 350.3 250.3 350.3 243.3 343.3 L184 284 V368 '
      'C184 379 175 388 164 388 H124 C113 388 104 379 104 368 V186 '
      'C104 175 113 166 124 166 Z',
      sink,
    );
    return sink.path;
  })();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 512.0;
    canvas.save();
    canvas.scale(scale, scale);

    const bgRect = Rect.fromLTWH(0, 0, 512, 512);
    final bgRRect = RRect.fromRectAndRadius(bgRect, const Radius.circular(112));

    if (isDark) {
      canvas.drawRRect(
        bgRRect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[Color(0xFF171A22), Color(0xFF0B0D11)],
          ).createShader(bgRect),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(1.5, 1.5, 509, 509),
          const Radius.circular(110.5),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0x14FFFFFF),
      );
    } else {
      canvas.drawRRect(bgRRect, Paint()..color = const Color(0xFFF6F6F4));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(2, 2, 508, 508),
          const Radius.circular(110),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = const Color(0x14111318),
      );
    }

    canvas.translate(0, 12);

    // Host Mortise M
    canvas.drawPath(
      _mPath,
      Paint()..color = isDark ? const Color(0xFFF4F5F7) : const Color(0xFF111318),
    );

    // Floating Tenon Diamond rotated 45 deg around (256, 149)
    canvas.save();
    canvas.translate(256, 149);
    canvas.rotate(0.7853981633974483);
    const diamondRect = Rect.fromLTWH(-43, -43, 86, 86);
    final diamondPaint = Paint();
    if (isDark) {
      diamondPaint.shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[Color(0xFF55C6FF), Color(0xFF1178FF)],
      ).createShader(diamondRect);
    } else {
      diamondPaint.color = const Color(0xFF0B7DFF);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(diamondRect, const Radius.circular(18)),
      diamondPaint,
    );
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MortiseMarkPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
