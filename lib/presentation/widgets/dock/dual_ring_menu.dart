import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';

class RingButtonPlacement {
  const RingButtonPlacement({
    required this.subject,
    required this.ringIndex, // 0 = inner, 1 = outer
    required this.orderInRing,
    required this.position,
  });

  final SubjectConfig subject;
  final int ringIndex;
  final int orderInRing;
  final Offset position;
}

class DualRingLayoutResult {
  const DualRingLayoutResult({
    required this.innerRadius,
    required this.outerRadius,
    required this.buttonDiameter,
    required this.placements,
  });

  final double innerRadius;
  final double outerRadius;
  final double buttonDiameter;
  final List<RingButtonPlacement> placements;
}

/// Pure geometric solver for the concentric dual-ring subject menu centered on
/// the stationary bottom-right FAB (`θ ∈ [180°, 360°]`, upper-left visible arc).
class DualRingGeometry {
  const DualRingGeometry._();

  static const double innerRatio = 0.66;
  static const double spacingMultiplier = 2.15;

  /// Scans visible angles in `[180°, 360°]` (1° resolution) whose button sits inside screen bounds.
  static (double, double)? visibleArcRange({
    required Offset center,
    required double radius,
    required Size viewport,
    required double margin,
  }) {
    double? minDeg;
    double? maxDeg;
    for (var deg = 180; deg <= 360; deg++) {
      final rad = deg * math.pi / 180.0;
      final x = center.dx + math.cos(rad) * radius;
      final y = center.dy + math.sin(rad) * radius;
      if (x >= margin &&
          x <= viewport.width - margin &&
          y >= margin &&
          y <= viewport.height - margin) {
        minDeg ??= deg.toDouble();
        maxDeg = deg.toDouble();
      }
    }
    if (minDeg == null || maxDeg == null) return null;
    return (minDeg, maxDeg);
  }

  static int arcCapacity(
    double radius,
    (double, double)? arc,
    double minStepPx,
  ) {
    if (arc == null || radius <= 0) return 0;
    final spanRad = (arc.$2 - arc.$1) * math.pi / 180.0;
    final arcLen = radius * spanRad;
    return (arcLen / minStepPx).floor() + 1;
  }

  static DualRingLayoutResult solve({
    required Offset fabCenter,
    required Size viewport,
    required List<SubjectConfig> subjects,
    double buttonDiameter = 74.0,
  }) {
    final btnR = buttonDiameter / 2.0;
    final margin = btnR + 14.0;
    final minStepPx = btnR * spacingMultiplier;
    final total = subjects.length;

    double chosenOuter = btnR * 4.8;
    double chosenInner = chosenOuter * innerRatio;
    var innerCount = math.min(4, total);
    (double, double) innerArc = (188.0, 278.0);
    (double, double) outerArc = (184.0, 282.0);

    final step = math.max(4.0, btnR * 0.12);
    for (var rOut = btnR * 3.2; rOut <= 900.0; rOut += step) {
      final rIn = rOut * innerRatio;
      if (rOut - rIn < buttonDiameter + 10.0) continue;

      final aIn = visibleArcRange(
        center: fabCenter,
        radius: rIn,
        viewport: viewport,
        margin: margin,
      );
      final aOut = visibleArcRange(
        center: fabCenter,
        radius: rOut,
        viewport: viewport,
        margin: margin,
      );
      final capIn = arcCapacity(rIn, aIn, minStepPx);
      final capOut = arcCapacity(rOut, aOut, minStepPx);
      if (capIn + capOut >= total && capIn >= 2 && aIn != null && aOut != null) {
        chosenOuter = rOut;
        chosenInner = rIn;
        innerCount = math.min(capIn, (total / 2).ceil()).clamp(1, total - 1);
        if (total - innerCount > capOut) {
          innerCount = total - capOut;
        }
        innerArc = aIn;
        outerArc = aOut;
        break;
      }
    }

    final placements = <RingButtonPlacement>[];

    void placeRing(
      int ringIndex,
      double radius,
      (double, double) arc,
      List<SubjectConfig> list,
    ) {
      final n = list.length;
      for (var i = 0; i < n; i++) {
        final t = n == 1 ? 0.5 : i / (n - 1);
        final deg = arc.$1 + (arc.$2 - arc.$1) * t;
        final rad = deg * math.pi / 180.0;
        final pos = Offset(
          fabCenter.dx + math.cos(rad) * radius,
          fabCenter.dy + math.sin(rad) * radius,
        );
        placements.add(RingButtonPlacement(
          subject: list[i],
          ringIndex: ringIndex,
          orderInRing: i,
          position: pos,
        ));
      }
    }

    final innerSubjects = subjects.take(innerCount).toList();
    final outerSubjects = subjects.skip(innerCount).toList();
    placeRing(0, chosenInner, innerArc, innerSubjects);
    placeRing(1, chosenOuter, outerArc, outerSubjects);

    return DualRingLayoutResult(
      innerRadius: chosenInner,
      outerRadius: chosenOuter,
      buttonDiameter: buttonDiameter,
      placements: placements,
    );
  }
}

/// Overlay dual-ring subject selector with concentric shadow plates and
/// staggered fly-out spring animation from the stationary FAB center.
class DualRingSubjectMenu extends StatefulWidget {
  const DualRingSubjectMenu({
    super.key,
    required this.visible,
    required this.fabCenter,
    required this.activeCounts,
    required this.onSelectSubject,
    required this.onDismiss,
  });

  final bool visible;
  final Offset fabCenter;
  final Map<String, int> activeCounts;
  final ValueChanged<String> onSelectSubject;
  final VoidCallback onDismiss;

  @override
  State<DualRingSubjectMenu> createState() => _DualRingSubjectMenuState();
}

class _DualRingSubjectMenuState extends State<DualRingSubjectMenu>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
      reverseDuration: const Duration(milliseconds: 220),
    );
    if (widget.visible) _anim.forward();
  }

  @override
  void didUpdateWidget(covariant DualRingSubjectMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible) {
      _anim.forward();
    } else if (!widget.visible && oldWidget.visible) {
      _anim.reverse();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) {
        if (_anim.value == 0.0 && !widget.visible) {
          return const SizedBox.shrink();
        }
        final t = ZuoyetieTokens.of(context);
        final size = MediaQuery.sizeOf(context);
        final center = widget.fabCenter == Offset.zero
            ? Offset(size.width - 92, size.height - 48)
            : widget.fabCenter;
        final btnDiam = size.width >= 1600 ? 84.0 : 72.0;

        final layout = DualRingGeometry.solve(
          fabCenter: center,
          viewport: size,
          subjects: kSubjects,
          buttonDiameter: btnDiam,
        );

        return Positioned.fill(
          child: Stack(
            children: <Widget>[
              // Backdrop scrim + concentric radial shadow plates
              GestureDetector(
                onTap: widget.onDismiss,
                child: Container(
                  color: t.scrim.withValues(alpha: 0.48 * _anim.value),
                ),
              ),
              IgnorePointer(
                child: CustomPaint(
                  size: size,
                  painter: _RingPlatesPainter(
                    center: center,
                    innerRadius: layout.innerRadius,
                    outerRadius: layout.outerRadius,
                    progress: _anim.value,
                    isDark: t.isDark,
                  ),
                ),
              ),

              // 10 Subject circular buttons flying out from FAB center
              for (final p in layout.placements)
                _buildRingButton(p, center, layout.buttonDiameter, t),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRingButton(
    RingButtonPlacement placement,
    Offset center,
    double diameter,
    ZuoyetieTokens t,
  ) {
    // Outer ring starts slightly first, inner follows with stagger
    final delayFraction =
        ((placement.ringIndex == 1 ? 0.0 : 0.14) + placement.orderInRing * 0.04)
            .clamp(0.0, 0.55);
    final localT =
        ((_anim.value - delayFraction) / (1.0 - delayFraction)).clamp(0.0, 1.0);
    final curved = Curves.easeOutBack.transform(localT);

    final pos = Offset.lerp(center, placement.position, curved)!;
    final scale = 0.4 + 0.6 * curved;
    final accent = placement.subject.accentForTheme(t.themeId);
    final count = widget.activeCounts[placement.subject.id] ?? 0;

    return Positioned(
      left: pos.dx - diameter / 2,
      top: pos.dy - diameter / 2,
      width: diameter,
      height: diameter,
      child: Opacity(
        opacity: localT.clamp(0.0, 1.0),
        child: Transform.scale(
          scale: scale,
          child: Material(
            color: t.surfaceContainerLow,
            shape: CircleBorder(
              side: BorderSide(color: accent, width: 2.2),
            ),
            elevation: 8,
            shadowColor: accent.withValues(alpha: 0.35),
            child: InkWell(
              onTap: () => widget.onSelectSubject(placement.subject.id),
              customBorder: const CircleBorder(),
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(placement.subject.icon, color: accent, size: 22),
                      const SizedBox(height: 2),
                      Text(
                        placement.subject.name,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: t.onSurface,
                        ),
                      ),
                    ],
                  ),
                  if (count > 0)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$count',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPlatesPainter extends CustomPainter {
  const _RingPlatesPainter({
    required this.center,
    required this.innerRadius,
    required this.outerRadius,
    required this.progress,
    required this.isDark,
  });

  final Offset center;
  final double innerRadius;
  final double outerRadius;
  final double progress;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final outerPaint = Paint()
      ..color = Colors.black.withValues(alpha: (isDark ? 0.34 : 0.16) * progress)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);
    final innerPaint = Paint()
      ..color = Colors.black.withValues(alpha: (isDark ? 0.28 : 0.12) * progress)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);

    canvas.drawCircle(center, (outerRadius + 46) * progress, outerPaint);
    canvas.drawCircle(center, (innerRadius + 38) * progress, innerPaint);
  }

  @override
  bool shouldRepaint(covariant _RingPlatesPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.center != center;
}
