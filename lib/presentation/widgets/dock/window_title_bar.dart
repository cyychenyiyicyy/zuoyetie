import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../christmas/christmas_comic_ui.dart';

/// Custom frameless desktop window bar replacing the native OS title bar.
///
/// Provides a clean draggable top strip with subtle branding on the left and
/// custom minimize, maximize/restore, and close buttons in the top-right corner.
class WindowTitleBar extends StatelessWidget {
  const WindowTitleBar({
    super.key,
    required this.isMaximized,
    required this.isFullScreen,
    required this.onStartDrag,
    required this.onMinimize,
    required this.onToggleMaximize,
    required this.onClose,
    this.centralBadge = '',
    this.customBadge = '',
  });

  final bool isMaximized;
  final bool isFullScreen;
  final VoidCallback onStartDrag;
  final VoidCallback onMinimize;
  final VoidCallback onToggleMaximize;
  final VoidCallback onClose;
  final String centralBadge;
  final String customBadge;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return SizedBox(
      height: AppConstants.titleBarHeight,
      child: Row(
        children: <Widget>[
          Expanded(
            child: GestureDetector(
              key: const ValueKey('window-drag-region'),
              behavior: HitTestBehavior.translucent,
              onPanStart: (_) => onStartDrag(),
              onDoubleTap: onToggleMaximize,
                child: Padding(
                  padding: const EdgeInsets.only(left: 20),
                  child: t.isChristmas
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: ChristmasComicPalette.snowCream
                                    .withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: ChristmasComicPalette.warmBorder,
                                  width: 1.2,
                                ),
                                boxShadow: <BoxShadow>[
                                  BoxShadow(
                                    color: ChristmasComicPalette.warmShadow
                                        .withValues(alpha: 0.10),
                                    offset: const Offset(0, 2),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  ChristmasMiniTreeEmblem(size: 16),
                                  SizedBox(width: 6),
                                  Text(
                                    '${AppConstants.appName} · 暖冬圣诞',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: ChristmasComicPalette.hollyGreen,
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      : Row(
                          children: <Widget>[
                            Image.asset(
                              'assets/icons/icon64.png',
                              width: 17,
                              height: 17,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              AppConstants.appName,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: t.onSurfaceVariant.withValues(
                                  alpha: 0.85,
                                ),
                                letterSpacing: 0.3,
                              ),
                            ),
                            if (centralBadge.isNotEmpty) ...<Widget>[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: t.primaryContainer.withValues(alpha: 0.8),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  centralBadge,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: t.onPrimaryContainer,
                                  ),
                                ),
                              ),
                            ],
                            if (customBadge.isNotEmpty) ...<Widget>[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: t.secondaryContainer,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  customBadge,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: t.onSecondaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _WindowCaptionButton(
                  key: const ValueKey('window-minimize-btn'),
                  icon: Icons.remove_rounded,
                  tooltip: '最小化',
                  onTap: onMinimize,
                ),
                const SizedBox(width: 4),
                _WindowCaptionButton(
                  key: const ValueKey('window-maximize-btn'),
                  icon: isFullScreen
                      ? Icons.fullscreen_exit_rounded
                      : (isMaximized
                            ? Icons.filter_none_rounded
                            : Icons.crop_square_rounded),
                  iconSize: isFullScreen ? 17 : 15,
                  tooltip: isFullScreen
                      ? '退出全屏'
                      : (isMaximized ? '还原窗口' : '最大化'),
                  onTap: onToggleMaximize,
                ),
                const SizedBox(width: 4),
                _WindowCaptionButton(
                  key: const ValueKey('window-close-btn'),
                  icon: Icons.close_rounded,
                  tooltip: '关闭',
                  isClose: true,
                  onTap: onClose,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WindowCaptionButton extends StatefulWidget {
  const _WindowCaptionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.isClose = false,
    this.iconSize = 17,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool isClose;
  final double iconSize;

  @override
  State<_WindowCaptionButton> createState() => _WindowCaptionButtonState();
}

class _WindowCaptionButtonState extends State<_WindowCaptionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    if (t.isChristmas) {
      final bg = widget.isClose
          ? (_hovered
                ? ChristmasComicPalette.crimson
                : ChristmasComicPalette.crimsonSoft)
          : (_hovered
                ? ChristmasComicPalette.goldSoft
                : ChristmasComicPalette.snowCream.withValues(alpha: 0.92));
      final fg = widget.isClose && _hovered
          ? Colors.white
          : (widget.isClose
                ? ChristmasComicPalette.crimsonDark
                : ChristmasComicPalette.inkSoft);
      return Tooltip(
        message: widget.tooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            transform: Matrix4.translationValues(0, _hovered ? -0.8 : 0, 0),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: widget.isClose
                    ? ChristmasComicPalette.keyCoralBorder
                    : ChristmasComicPalette.warmBorder,
                width: 1.1,
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: ChristmasComicPalette.warmShadow.withValues(
                    alpha: _hovered ? 0.16 : 0.08,
                  ),
                  offset: const Offset(0, 2),
                  blurRadius: 5,
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                onTap: widget.onTap,
                borderRadius: BorderRadius.circular(8),
                hoverColor: Colors.transparent,
                child: SizedBox(
                  width: 30,
                  height: 24,
                  child: Icon(widget.icon, size: widget.iconSize - 1, color: fg),
                ),
              ),
            ),
          ),
        ),
      );
    }
    final bg = _hovered
        ? (widget.isClose
              ? const Color(0xFFD9383A)
              : t.onSurface.withValues(alpha: t.isDark ? 0.12 : 0.08))
        : Colors.transparent;
    final fg = _hovered && widget.isClose
        ? Colors.white
        : t.onSurfaceVariant.withValues(alpha: _hovered ? 1.0 : 0.82);

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(9),
            hoverColor: Colors.transparent,
            child: SizedBox(
              width: 34,
              height: 28,
              child: Icon(widget.icon, size: widget.iconSize, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}
