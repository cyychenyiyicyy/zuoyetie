import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/zuoyetie_tokens.dart';

/// Exact 4-stage Desktop Splash Overlay per Zuoyetie 2.0 specification (Section 9):
/// - Clean light/theme background; centered hero + bottom author signature (no slogan/subtitle)
/// - Stage 1: Pure graphic Logo fades in & scales gently at center
/// - Stage 2: Logo smoothly shrinks & slides left to yield seat for app name
/// - Stage 3: Bold dark carousel (`通知帖 → 课表帖 → 公告帖 → 作业帖`, ~0.5s each), settling on `作业帖`
/// - Stage 4: Green MD3 CircularProgressIndicator below Logo+Name bound to REAL [isReady]
/// - Bottom signature: offline GitHub avatar (`assets/icons/author_avatar.png`) + `HidaTerm`
/// - Tap anywhere to skip once [isReady]; honors `disableAnimations` reduced-motion accessibility.
class ZuoyetieSplashOverlay extends StatefulWidget {
  const ZuoyetieSplashOverlay({
    super.key,
    required this.isReady,
    required this.onFinished,
  });

  final bool isReady;
  final VoidCallback onFinished;

  @override
  State<ZuoyetieSplashOverlay> createState() => _ZuoyetieSplashOverlayState();
}

class _ZuoyetieSplashOverlayState extends State<ZuoyetieSplashOverlay>
    with SingleTickerProviderStateMixin {
  static const List<String> _words = <String>['通知帖', '课表帖', '公告帖', '作业帖'];

  late final AnimationController _exitCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 112),
  );

  bool _logoVisible = false;
  bool _logoShifted = false;
  bool _showTitle = false;
  bool _showSpinner = false;
  bool _carouselSettled = false;
  bool _exiting = false;
  bool _reducedMotion = false;
  int _wordIndex = 0;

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
          _wordIndex = _words.length - 1;
          _carouselSettled = true;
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

    // Stage 3: Word carousel ~300ms each -> lands on 作业帖 (readable yet snappy ~1.65s total)
    _schedule(const Duration(milliseconds: 460), () {
      setState(() {
        _showTitle = true;
        _wordIndex = 0; // 通知帖
      });
    });
    _schedule(const Duration(milliseconds: 760), () {
      setState(() => _wordIndex = 1); // 课表帖
    });
    _schedule(const Duration(milliseconds: 1060), () {
      setState(() => _wordIndex = 2); // 公告帖
    });
    _schedule(const Duration(milliseconds: 1360), () {
      setState(() {
        _wordIndex = 3; // 作业帖 (final!)
        _showSpinner = true;
      });
    });

    // Stage 4: Wait briefly after landing on 作业帖 so eyes register it, then finish once real data is ready
    _schedule(const Duration(milliseconds: 1620), () {
      _carouselSettled = true;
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
    if (_exiting || !widget.isReady || !_carouselSettled) return;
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
                // Center hero: Logo + Name carousel + Green Spinner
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
                                        child: AnimatedSwitcher(
                                          duration: const Duration(
                                            milliseconds: 104,
                                          ),
                                          switchInCurve: Curves.easeOutCubic,
                                          switchOutCurve: Curves.easeInCubic,
                                          transitionBuilder:
                                              (
                                                Widget child,
                                                Animation<double> anim,
                                              ) {
                                                final slide = Tween<Offset>(
                                                  begin: const Offset(0, 0.35),
                                                  end: Offset.zero,
                                                ).animate(anim);
                                                return FadeTransition(
                                                  opacity: anim,
                                                  child: SlideTransition(
                                                    position: slide,
                                                    child: child,
                                                  ),
                                                );
                                              },
                                          child: Align(
                                            key: ValueKey<int>(_wordIndex),
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              _words[_wordIndex],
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

                // Bottom signature: bundled offline GitHub avatar + HidaTerm
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 24,
                  child: Center(
                    child: Opacity(
                      opacity: 0.72,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          ClipOval(
                            child: Image.asset(
                              'assets/icons/author_avatar.png',
                              width: 22,
                              height: 22,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Icon(
                                Icons.account_circle_outlined,
                                size: 22,
                                color: muted,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'HidaTerm',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.3,
                              color: muted,
                            ),
                          ),
                        ],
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
  }
}
