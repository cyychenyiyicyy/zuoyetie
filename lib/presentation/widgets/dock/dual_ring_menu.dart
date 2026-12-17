import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/constants/subjects.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../christmas/christmas_card_themes.dart';
import '../christmas/christmas_comic_ui.dart';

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
    double buttonDiameter = 86.0,
  }) {
    final btnR = buttonDiameter / 2.0;
    final margin = btnR + 18.0;
    final minStepPx = btnR * spacingMultiplier;
    final total = subjects.length;
    if (total <= 1) {
      return DualRingLayoutResult(
        innerRadius: buttonDiameter * 1.7,
        outerRadius: buttonDiameter * 2.6,
        buttonDiameter: buttonDiameter,
        placements: [
          if (total == 1)
            RingButtonPlacement(
              subject: subjects.first,
              ringIndex: 0,
              orderInRing: 0,
              position:
                  fabCenter -
                  Offset(buttonDiameter * 1.15, buttonDiameter * 1.15),
            ),
        ],
      );
    }

    double chosenOuter = btnR * 5.0;
    double chosenInner = chosenOuter * innerRatio;
    var innerCount = math.min(4, total);
    (double, double) innerArc = (188.0, 276.0);
    (double, double) outerArc = (184.0, 280.0);

    final step = math.max(4.0, btnR * 0.12);
    for (var rOut = btnR * 3.4; rOut <= 920.0; rOut += step) {
      final rIn = rOut * innerRatio;
      if (rOut - rIn < buttonDiameter + 14.0) continue;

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
      if (capIn + capOut >= total &&
          capIn >= 2 &&
          aIn != null &&
          aOut != null) {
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
        placements.add(
          RingButtonPlacement(
            subject: list[i],
            ringIndex: ringIndex,
            orderInRing: i,
            position: pos,
          ),
        );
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

/// Original yitie-aligned concentric dual-ring subject wheel:
/// - NO full-screen blackout overlay (keeps the live board bright & readable!)
/// - Two soft radial-gradient ambient shadow plates (zero hard edges)
/// - Large plush circular buttons (`surfaceContainerHighest` + subtle 1px `outlineVariant`
///   border + 3-layer floating drop shadow + rounded subject icon tile)
class DualRingSubjectMenu extends StatefulWidget {
  const DualRingSubjectMenu({
    super.key,
    required this.visible,
    this.subjects = kSubjects,
    required this.fabCenter,
    required this.activeCounts,
    required this.onSelectSubject,
    required this.onDismiss,
    this.onHideVoiceTip,
  });

  final bool visible;
  final List<SubjectConfig> subjects;
  final Offset fabCenter;
  final Map<String, int> activeCounts;
  final ValueChanged<String> onSelectSubject;
  final VoidCallback onDismiss;
  final VoidCallback? onHideVoiceTip;

  @override
  State<DualRingSubjectMenu> createState() => _DualRingSubjectMenuState();
}

class _DualRingSubjectMenuState extends State<DualRingSubjectMenu>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  int page = 0;

  DualRingLayoutResult? _cachedLayout;
  Offset? _cachedCenter;
  Size? _cachedViewport;
  double? _cachedBtnDiam;
  int _cachedPage = -1;
  String _cachedSubjectsSig = '';

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      reverseDuration: const Duration(milliseconds: 180),
    );
    if (widget.visible) _anim.forward();
  }

  @override
  void didUpdateWidget(covariant DualRingSubjectMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible) {
      page = 0;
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

  DualRingLayoutResult _resolveLayout(
    Offset center,
    Size viewport,
    double btnDiam,
  ) {
    final start = page * 10;
    final pageSubjects = widget.subjects.skip(start).take(10).toList();
    final sig = pageSubjects.map((s) => s.id).join(',');
    if (_cachedLayout != null &&
        _cachedCenter == center &&
        _cachedViewport == viewport &&
        _cachedBtnDiam == btnDiam &&
        _cachedPage == page &&
        _cachedSubjectsSig == sig) {
      return _cachedLayout!;
    }
    final solved = DualRingGeometry.solve(
      fabCenter: center,
      viewport: viewport,
      subjects: pageSubjects,
      buttonDiameter: btnDiam,
    );
    _cachedLayout = solved;
    _cachedCenter = center;
    _cachedViewport = viewport;
    _cachedBtnDiam = btnDiam;
    _cachedPage = page;
    _cachedSubjectsSig = sig;
    return solved;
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
            ? Offset(size.width - 96, size.height - 48)
            : widget.fabCenter;
        final btnDiam = size.height < 700
            ? 74.0
            : size.width >= 1600
            ? 92.0
            : 84.0;
        final pages = (widget.subjects.length / 10).ceil();
        final layout = _resolveLayout(center, size, btnDiam);

        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // Transparent click-outside catcher (NO full-screen dark scrim!)
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: widget.onDismiss,
              child: const SizedBox.expand(),
            ),

            // Two soft diffused radial-gradient shadow plates centered on FAB
            IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  size: size,
                  painter: _AmbientRingPlatesPainter(
                    center: center,
                    innerRadius: layout.innerRadius,
                    outerRadius: layout.outerRadius,
                    progress: _anim.value,
                    isDark: t.isDark,
                  ),
                ),
              ),
            ),

            if (pages > 1)
              Positioned(
                right: 20,
                top: widget.onHideVoiceTip != null ? 48 : null,
                bottom: widget.onHideVoiceTip == null ? 103 : null,
                child: Material(
                  elevation: t.isChristmas ? 0 : 3,
                  color: t.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                    side: t.isChristmas
                        ? const BorderSide(
                            color: ChristmasComicPalette.warmBorder,
                            width: 1.4,
                          )
                        : BorderSide.none,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: '上一组科目',
                        onPressed: () =>
                            setState(() => page = (page + pages - 1) % pages),
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Text('${page + 1} / $pages'),
                      IconButton(
                        tooltip: '下一组科目',
                        onPressed: () =>
                            setState(() => page = (page + 1) % pages),
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            if (widget.visible && widget.onHideVoiceTip != null)
              Positioned(
                right: 20,
                bottom: 92,
                width: 152,
                height: 52,
                child: Material(
                  elevation: 0,
                  color: t.isChristmas
                      ? ChristmasComicPalette.goldSoft
                      : t.surfaceContainerLow,
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: t.isChristmas
                          ? ChristmasComicPalette.keyGoldBorder
                          : t.outlineVariant,
                      width: t.isChristmas ? 1.4 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 12),
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '试试 AI 语音识别\n长按添加作业按钮',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.35,
                              color: t.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 36,
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          tooltip: '不再提示',
                          onPressed: widget.onHideVoiceTip,
                          icon: const Icon(Icons.close_rounded, size: 17),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ),
                ),
              ),
            // Up to ten subjects on each page.
            for (final p in layout.placements)
              _buildRingButton(p, center, layout.buttonDiameter, t),
          ],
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
    final delayFraction =
        ((placement.ringIndex == 1 ? 0.0 : 0.14) + placement.orderInRing * 0.04)
            .clamp(0.0, 0.55);
    final localT = ((_anim.value - delayFraction) / (1.0 - delayFraction))
        .clamp(0.0, 1.0);
    final curved = Curves.easeOutBack.transform(localT);

    final pos = Offset.lerp(center, placement.position, curved)!;
    final scale = 0.4 + 0.6 * curved;
    final accent = placement.subject.accentForTheme(t.themeId);
    final count = widget.activeCounts[placement.subject.id] ?? 0;

    final isChristmas = t.isChristmas;
    final xmasSpec = isChristmas
        ? christmasThemeForSubject(placement.subject.id)
        : null;
    Widget button = RepaintBoundary(
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isChristmas
                ? [xmasSpec!.bgTop, xmasSpec.bgBottom]
                : [
                    t.surfaceContainerHighest,
                    Color.alphaBlend(
                      accent.withValues(alpha: t.isDark ? .12 : .08),
                      t.surfaceContainerHighest,
                    ),
                  ],
          ),
          border: Border.all(
            color: isChristmas
                ? ChristmasComicPalette.goldBorder
                : accent.withValues(alpha: count > 0 ? .46 : .18),
            width: isChristmas ? 1.6 : 1.0,
          ),
          boxShadow: [
            if (isChristmas)
              BoxShadow(
                color: ChristmasComicPalette.warmShadow.withValues(alpha: 0.18),
                blurRadius: 12,
                offset: const Offset(0, 4),
              )
            else
              BoxShadow(
                color: Colors.black.withValues(alpha: t.isDark ? .26 : .10),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => widget.onSelectSubject(placement.subject.id),
            hoverColor: accent.withValues(alpha: 0.18),
            splashColor: accent.withValues(alpha: 0.24),
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                if (isChristmas)
                  const Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: ChristmasBaubleOverlayPainter(),
                      ),
                    ),
                  ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    if (isChristmas)
                      ChristmasMascotBadge(
                        mascot: xmasSpec!.mascot,
                        size: 36,
                      )
                    else
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: t.subjectIconBackground(accent),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          placement.subject.icon,
                          color: t.subjectIconForeground(accent),
                          size: 20,
                        ),
                      ),
                    const SizedBox(height: 3),
                    SizedBox(
                      width: diameter * .77,
                      child: Text(
                        placement.subject.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isChristmas
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: isChristmas
                              ? xmasSpec!.accentColor
                              : t.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                // Subtle accent indicator dot when subject already has items today
                if (count > 0)
                  Positioned(
                    right: 10,
                    top: 10,
                    child: Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accent,
                        border: Border.all(
                          color: t.surfaceContainerHighest,
                          width: 1.5,
                        ),
                      ),
                      child: Text(
                        count > 99 ? '99+' : '$count',
                        style: TextStyle(
                          color: t.surface,
                          fontWeight: FontWeight.bold,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    if (localT < 0.999) {
      button = Opacity(
        opacity: localT.clamp(0.0, 1.0),
        child: Transform.scale(scale: scale, child: button),
      );
    }

    return Positioned(
      left: pos.dx - diameter / 2,
      top: pos.dy - diameter / 2,
      width: diameter,
      height: diameter,
      child: button,
    );
  }
}

class _AmbientRingPlatesPainter extends CustomPainter {
  const _AmbientRingPlatesPainter({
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
    final outerR = (outerRadius + 96) * progress;
    final innerR = (innerRadius + 72) * progress;
    if (outerR <= 1) return;

    // Soft radial gradient falloff — zero hard circular boundary!
    final outerMax = (isDark ? 0.38 : 0.13) * progress;
    final innerMax = (isDark ? 0.26 : 0.08) * progress;

    final outerRect = Rect.fromCircle(center: center, radius: outerR);
    final outerPaint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          Colors.black.withValues(alpha: outerMax),
          Colors.black.withValues(alpha: outerMax * 0.72),
          Colors.black.withValues(alpha: outerMax * 0.35),
          Colors.black.withValues(alpha: outerMax * 0.10),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.42, 0.66, 0.84, 1.0],
      ).createShader(outerRect);
    canvas.drawCircle(center, outerR, outerPaint);

    final innerRect = Rect.fromCircle(center: center, radius: innerR);
    final innerPaint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          Colors.black.withValues(alpha: innerMax),
          Colors.black.withValues(alpha: innerMax * 0.65),
          Colors.black.withValues(alpha: innerMax * 0.25),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.45, 0.75, 1.0],
      ).createShader(innerRect);
    canvas.drawCircle(center, innerR, innerPaint);
    final arc = Paint()
      ..color = (isDark ? Colors.white : const Color(0xff006d40)).withValues(
        alpha: .18 * progress,
      )
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (final radius in [innerRadius, outerRadius]) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius * progress),
        math.pi,
        math.pi * .56,
        false,
        arc,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AmbientRingPlatesPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.center != center ||
      oldDelegate.isDark != isDark;
}
