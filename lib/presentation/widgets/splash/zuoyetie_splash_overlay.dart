import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/zuoyetie_tokens.dart';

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
                                  vertical: 16,
                                  horizontal: 12,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: DefaultTextStyle(
                                    style: const TextStyle(
                                      color: Color(0xFF172820),
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Image.asset(
                                          'assets/icons/icon256.png',
                                          width: 36,
                                          height: 36,
                                        ),
                                        const SizedBox(width: 8),
                                        const Text('作业帖'),
                                        const SizedBox(width: 28),
                                        ClipOval(
                                          child: Image.asset(
                                            'assets/icons/author_avatar.png',
                                            width: 36,
                                            height: 36,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Text('HidaTerm'),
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
