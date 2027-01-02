import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/zuoyetie_tokens.dart';
import '../plugins/mortise_brand_mark.dart';

/// The optional server image is layered over the offline startup animation.
class ZuoyetieSplashOverlay extends StatefulWidget {
  const ZuoyetieSplashOverlay({
    super.key,
    required this.isReady,
    required this.onFinished,
    this.imageUrl = '',
  });

  final bool isReady;
  final VoidCallback onFinished;
  final String imageUrl;

  @override
  State<ZuoyetieSplashOverlay> createState() => _ZuoyetieSplashOverlayState();
}

class _ZuoyetieSplashOverlayState extends State<ZuoyetieSplashOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _exitCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 112),
  );

  bool _logoVisible = false;
  bool _logoShifted = false;
  bool _showTitle = false;
  bool _showSpinner = false;
  bool _animationDone = false;
  bool _exiting = false;
  bool _reducedMotion = false;

  final List<Timer> _timers = <Timer>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _reducedMotion = MediaQuery.of(context).disableAnimations;
      if (_reducedMotion) {
        setState(() {
          _logoVisible = true;
          _logoShifted = true;
          _showTitle = true;
          _showSpinner = true;

          _animationDone = true;
        });
        _tryFinish();
        return;
      }
      _runTimeline();
    });
  }

  void _schedule(Duration delay, VoidCallback action) {
    _timers.add(
      Timer(delay, () {
        if (mounted) action();
      }),
    );
  }

  void _runTimeline() {
    // Stage 1 (0ms -> 520ms): Logo appears large at center (fade + gentle scale)
    setState(() => _logoVisible = true);

    // Stage 2: Logo smoothly shrinks & slides left to yield seat
    _schedule(const Duration(milliseconds: 280), () {
      setState(() => _logoShifted = true);
    });

    _schedule(const Duration(milliseconds: 460), () {
      setState(() {
        _showTitle = true;
        _showSpinner = true;
      });
    });
    _schedule(const Duration(milliseconds: 1620), () {
      _animationDone = true;
      _tryFinish();
    });
  }

  @override
  void didUpdateWidget(covariant ZuoyetieSplashOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isReady && !oldWidget.isReady) {
      _tryFinish();
    }
  }

  void _tryFinish() {
    if (_exiting || !widget.isReady || !_animationDone) return;
    _finishNow();
  }

  void _finishNow() {
    if (_exiting) return;
    _exiting = true;
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    if (_reducedMotion) {
      widget.onFinished();
      return;
    }
    unawaited(
      _exitCtrl.forward().whenComplete(() {
        if (mounted) widget.onFinished();
      }),
    );
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _exitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final bg = t.surface;
    final ink = t.onSurface;
    final muted = t.onSurfaceVariant;
    final spinnerGreen = t.isDark
        ? const Color(0xFF66BB6A)
        : const Color(0xFF1F7A4C);

    final double logoSize = _logoShifted ? 60.0 : 104.0;
    final double logoScale = _logoVisible ? 1.0 : 0.86;

    return FadeTransition(
      opacity: Tween<double>(
        begin: 1.0,
        end: 0.0,
      ).animate(CurvedAnimation(parent: _exitCtrl, curve: Curves.easeOutCubic)),
      child: GestureDetector(
        key: const ValueKey('zuoyetie-splash-overlay'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.isReady ? _finishNow : null,
        child: Material(
          color: bg,
          child: SafeArea(
            child: Stack(
              children: <Widget>[
                // Center hero: Logo + Name + Green Spinner
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          AnimatedOpacity(
                            opacity: _logoVisible ? 1.0 : 0.0,
                            duration: const Duration(milliseconds: 152),
                            curve: Curves.easeOutCubic,
                            child: AnimatedScale(
                              scale: logoScale,
                              duration: const Duration(milliseconds: 168),
                              curve: Curves.easeOutCubic,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 168),
                                curve: Curves.easeInOutCubic,
                                width: logoSize,
                                height: logoSize,
                                child: Image.asset(
                                  'assets/icons/icon256.png',
                                  fit: BoxFit.contain,
                                  filterQuality: FilterQuality.medium,
                                ),
                              ),
                            ),
                          ),
                          AnimatedSize(
                            duration: const Duration(milliseconds: 152),
                            curve: Curves.easeInOutCubic,
                            child: _showTitle
                                ? Padding(
                                    padding: const EdgeInsets.only(left: 16),
                                    child: ClipRect(
                                      child: SizedBox(
                                        height: 56,
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            '作业帖',
                                            style: TextStyle(
                                              fontSize: 40,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 1.5,
                                              color: ink,
                                              height: 1.1,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      AnimatedOpacity(
                        opacity: _showSpinner ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 104),
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.6,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              spinnerGreen,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Bottom signature: HidaTerm + powered by Mortise + Flutter
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 22,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Opacity(
                        opacity: 0.84,
                        child: Row(
                          key: const ValueKey('splash-default-footer'),
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: <Widget>[
                            ClipOval(
                              child: Image.asset(
                                'assets/icons/author_avatar.png',
                                width: 20,
                                height: 20,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Icon(
                                  Icons.account_circle_outlined,
                                  size: 20,
                                  color: muted,
                                ),
                              ),
                            ),
                            const SizedBox(width: 7),
                            Text(
                              'HidaTerm',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.25,
                                color: muted,
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 13,
                              margin: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              color: muted.withValues(alpha: 0.34),
                            ),
                            const MortiseBrandMark(size: 18),
                            const SizedBox(width: 6),
                            Text(
                              'powered by Mortise',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.2,
                                color: muted,
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 13,
                              margin: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              color: muted.withValues(alpha: 0.34),
                            ),
                            const FlutterBrandMark(size: 17),
                            const SizedBox(width: 6),
                            Text(
                              'Flutter',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.2,
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.imageUrl.isNotEmpty)
                  Positioned.fill(
                    child: Image.network(
                      widget.imageUrl,
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      frameBuilder: (context, picture, frame, _) {
                        if (frame == null) return const SizedBox.shrink();
                        return ColoredBox(
                          color: Colors.white,
                          child: Column(
                            children: [
                              Expanded(child: SizedBox.expand(child: picture)),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                  horizontal: 16,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: DefaultTextStyle(
                                    style: const TextStyle(
                                      color: Color(0xFF172820),
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    child: Row(
                                      key: const ValueKey(
                                        'splash-custom-footer',
                                      ),
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Image.asset(
                                          'assets/icons/icon256.png',
                                          width: 34,
                                          height: 34,
                                        ),
                                        const SizedBox(width: 8),
                                        const Text('作业帖'),
                                        Container(
                                          width: 1,
                                          height: 18,
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 18,
                                          ),
                                          color: const Color(0x33172820),
                                        ),
                                        ClipOval(
                                          child: Image.asset(
                                            'assets/icons/author_avatar.png',
                                            width: 32,
                                            height: 32,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Text('HidaTerm'),
                                        Container(
                                          width: 1,
                                          height: 18,
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 18,
                                          ),
                                          color: const Color(0x33172820),
                                        ),
                                        const MortiseBrandMark(
                                          size: 24,
                                          isDark: false,
                                        ),
                                        const SizedBox(width: 7),
                                        const Text(
                                          'powered by Mortise',
                                          style: TextStyle(
                                            color: Color(0xFF2D3E36),
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Container(
                                          width: 1,
                                          height: 18,
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 18,
                                          ),
                                          color: const Color(0x33172820),
                                        ),
                                        const FlutterBrandMark(size: 23),
                                        const SizedBox(width: 7),
                                        const Text(
                                          'Flutter',
                                          style: TextStyle(
                                            color: Color(0xFF2D3E36),
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
