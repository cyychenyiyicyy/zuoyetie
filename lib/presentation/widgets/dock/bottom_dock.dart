import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/ai_lab_models.dart';

/// Fixed-px 68px Seewo-style 3-segment bottom dock.
///
/// Key invariants preserved from yitie:
/// 1. All dimensions are fixed logical px (never rem-scaled).
/// 2. When dual-ring menu opens (`ringOpen`), left/meta/mid segments fade out
///    while the right-side FAB stays locked at the EXACT same pixel coordinates.
/// 3. Zoom slider previews smoothly via callback and only commits to disk on release.
class BottomDock extends StatelessWidget {
  const BottomDock({
    super.key,
    required this.fabKey,
    required this.activeDate,
    required this.themeId,
    required this.zoomPreviewScale,
    required this.syncStatus,
    required this.syncStatusText,
    required this.dockNotice,
    required this.aiLabPhase,
    required this.ringOpen,
    required this.zoomPopoverOpen,
    required this.isFullScreen,
    required this.onPrevDay,
    required this.onTodayOrCal,
    required this.onNextDay,
    required this.onOpenCalendar,
    required this.onOpenSyncSettings,
    required this.onOpenAiLab,
    required this.onCopyYesterday,
    required this.onClearDay,
    required this.onToggleZoomPopover,
    required this.onZoomPreviewChanged,
    required this.onZoomCommitted,
    required this.onCycleTheme,
    required this.onOpenSettings,
    required this.onToggleFullScreen,
    required this.onOpenOverview,
    required this.onToggleMiniMode,
    required this.onOpenAiAdd,
    required this.onToggleRing,
    required this.onSnowmanTap,
  });

  final GlobalKey fabKey;
  final String activeDate;
  final String themeId;
  final double zoomPreviewScale;
  final SyncIndicatorStatus syncStatus;
  final String syncStatusText;
  final String dockNotice;
  final AiLabPhase aiLabPhase;
  final bool ringOpen;
  final bool zoomPopoverOpen;
  final bool isFullScreen;

  final VoidCallback onPrevDay;
  final VoidCallback onTodayOrCal;
  final VoidCallback onNextDay;
  final VoidCallback onOpenCalendar;
  final VoidCallback onOpenSyncSettings;
  final VoidCallback onOpenAiLab;
  final VoidCallback onCopyYesterday;
  final VoidCallback onClearDay;
  final VoidCallback onToggleZoomPopover;
  final ValueChanged<double> onZoomPreviewChanged;
  final ValueChanged<double> onZoomCommitted;
  final VoidCallback onCycleTheme;
  final VoidCallback onOpenSettings;
  final VoidCallback onToggleFullScreen;
  final VoidCallback onOpenOverview;
  final VoidCallback onToggleMiniMode;
  final VoidCallback onOpenAiAdd;
  final VoidCallback onToggleRing;
  final ValueChanged<Offset> onSnowmanTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final isToday = activeDate == ZuoyetieDateUtils.todayKey();
    final rel = ZuoyetieDateUtils.relativeBadge(activeDate);
    final verText = ZuoyetieDateUtils.isBirthdayEasterEgg()
        ? 'v10.27HBD'
        : 'v${AppConstants.appVersion}';

    final aiLabActive = aiLabPhase != AiLabPhase.off &&
        aiLabPhase != AiLabPhase.stopped;
    final aiLabError = aiLabPhase == AiLabPhase.error;

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: SizedBox(
          height: AppConstants.dockHeight,
          child: Row(
            children: <Widget>[
              // Left + Meta + Mid segments fade out smoothly when dual-ring opens
              Expanded(
                child: IgnorePointer(
                  ignoring: ringOpen,
                  child: AnimatedOpacity(
                    opacity: ringOpen ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 200),
                    child: Row(
                      children: <Widget>[
                        // Segment 1: Date controls
                        _DockPill(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              _DockIconOnlyBtn(
                                icon: Icons.chevron_left_rounded,
                                tooltip: '前一天 (←)',
                                onTap: onPrevDay,
                              ),
                              InkWell(
                                onTap: onTodayOrCal,
                                borderRadius: BorderRadius.circular(14),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: <Widget>[
                                      Text(
                                        isToday ? '今天' : '$rel · 回今天',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: isToday
                                              ? t.onSurface
                                              : t.primary,
                                        ),
                                      ),
                                      Text(
                                        ZuoyetieDateUtils.formatDisplay(
                                            activeDate),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: t.onSurfaceVariant,
                                          fontFeatures: const <FontFeature>[
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              _DockIconOnlyBtn(
                                icon: Icons.chevron_right_rounded,
                                tooltip: '后一天 (→)',
                                onTap: onNextDay,
                              ),
                              _DockIconOnlyBtn(
                                icon: Icons.calendar_month_rounded,
                                tooltip: '日历',
                                onTap: onOpenCalendar,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),

                        // Dynamic Island Meta capsule + AI Lab entry
                        _DockPill(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              InkWell(
                                onTap: onOpenSyncSettings,
                                borderRadius: BorderRadius.circular(12),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 10,
                                  ),
                                  child: dockNotice.isNotEmpty
                                      ? Text(
                                          dockNotice,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: t.primary,
                                          ),
                                        )
                                      : Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: <Widget>[
                                            Text(
                                              verText,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: t.onSurfaceVariant,
                                              ),
                                            ),
                                            Container(
                                              width: 1,
                                              height: 14,
                                              margin:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 8),
                                              color: t.outlineVariant,
                                            ),
                                            Container(
                                              width: 8,
                                              height: 8,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: _syncDotColor(
                                                    t, syncStatus),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              syncStatusText,
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: t.onSurface,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 22,
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                color: t.outlineVariant.withValues(alpha: 0.7),
                              ),
                              InkWell(
                                onTap: onOpenAiLab,
                                borderRadius: BorderRadius.circular(14),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Icon(
                                        Icons.mic_rounded,
                                        size: 18,
                                        color: aiLabError
                                            ? t.error
                                            : (aiLabActive
                                                ? t.primary
                                                : t.onSurfaceVariant),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        'AI 实验室',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: t.onSurface,
                                        ),
                                      ),
                                      if (aiLabActive || aiLabError) ...<Widget>[
                                        const SizedBox(width: 6),
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: aiLabError
                                                ? t.error
                                                : const Color(0xFF2E9E5B),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),

                        // Segment 2: Scrollable flat tools (icon top, label bottom)
                        Flexible(
                          child: _DockPill(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  _DockToolButton(
                                    icon: Icons.content_copy_rounded,
                                    label: '沿用昨天',
                                    onTap: onCopyYesterday,
                                  ),
                                  _DockToolButton(
                                    icon: Icons.delete_sweep_rounded,
                                    label: '清空',
                                    onTap: onClearDay,
                                  ),
                                  const _DockSeparator(),
                                  _DockToolButton(
                                    icon: Icons.format_size_rounded,
                                    label:
                                        '${(zoomPreviewScale * 100).round()}%',
                                    active: zoomPopoverOpen,
                                    onTap: onToggleZoomPopover,
                                  ),
                                  _DockToolButton(
                                    icon: themeId == 'dark'
                                        ? Icons.dark_mode_rounded
                                        : (themeId == 'winter'
                                            ? Icons.ac_unit_rounded
                                            : Icons.light_mode_rounded),
                                    label: '主题',
                                    onTap: onCycleTheme,
                                  ),
                                  _DockToolButton(
                                    icon: Icons.settings_rounded,
                                    label: '设置',
                                    onTap: onOpenSettings,
                                  ),
                                  _DockToolButton(
                                    icon: isFullScreen
                                        ? Icons.fullscreen_exit_rounded
                                        : Icons.fullscreen_rounded,
                                    label: isFullScreen ? '退出全屏' : '全屏',
                                    onTap: onToggleFullScreen,
                                  ),
                                  _DockToolButton(
                                    icon: Icons.bar_chart_rounded,
                                    label: '本周总览',
                                    onTap: onOpenOverview,
                                  ),
                                  _DockToolButton(
                                    icon: Icons.picture_in_picture_alt_rounded,
                                    label: '小窗',
                                    onTap: onToggleMiniMode,
                                  ),
                                  const _DockSeparator(),
                                  _DockToolButton(
                                    icon: Icons.auto_awesome_rounded,
                                    label: 'AI 添加',
                                    onTap: onOpenAiAdd,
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

              const SizedBox(width: 14),

              // Interactive Winter mini snowman (winter theme only)
              if (themeId == 'winter' && !ringOpen) ...<Widget>[
                _WinterDockSnowman(onTap: onSnowmanTap),
                const SizedBox(width: 10),
              ],

              // Segment 3: Stationary FAB (locked width 152px so position NEVER moves!)
              SizedBox(
                key: fabKey,
                width: 152,
                height: AppConstants.dockHeight,
                child: Material(
                  color: ringOpen ? t.errorContainer : t.primary,
                  elevation: ringOpen ? 10 : 4,
                  shadowColor: (ringOpen ? t.error : t.primary)
                      .withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    onTap: onToggleRing,
                    borderRadius: BorderRadius.circular(999),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      child: Row(
                        key: ValueKey<bool>(ringOpen),
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Icon(
                            ringOpen ? Icons.close_rounded : Icons.add_rounded,
                            size: 24,
                            color: ringOpen ? t.onErrorContainer : t.onPrimary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            ringOpen ? '取消' : '添加作业',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color:
                                  ringOpen ? t.onErrorContainer : t.onPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _syncDotColor(ZuoyetieTokens t, SyncIndicatorStatus status) {
    return switch (status) {
      SyncIndicatorStatus.ok => const Color(0xFF2E9E5B),
      SyncIndicatorStatus.pending || SyncIndicatorStatus.syncing =>
        const Color(0xFFE09F1F),
      SyncIndicatorStatus.error => t.error,
      SyncIndicatorStatus.off => t.outline,
    };
  }
}

/// Floating zoom slider popover above the dock.
/// Updates preview smoothly while dragging, commits to disk only on `onChangeEnd`.
class ZoomSliderPopover extends StatelessWidget {
  const ZoomSliderPopover({
    super.key,
    required this.scale,
    required this.onChanged,
    required this.onChangeEnd,
    required this.onReset,
    required this.onClose,
  });

  final double scale;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;
  final VoidCallback onReset;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Material(
      color: t.surfaceContainerLow,
      elevation: 10,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 280,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: t.outlineVariant),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.format_size_rounded, size: 18, color: t.primary),
                const SizedBox(width: 6),
                Text(
                  '看板字号 ${(scale * 100).round()}%',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: t.onSurface,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: onReset,
                  child: const Text('恢复 100%'),
                ),
              ],
            ),
            Slider(
              value: scale.clamp(AppConstants.minScale, AppConstants.maxScale),
              min: AppConstants.minScale,
              max: AppConstants.maxScale,
              divisions: 50, // 2% steps
              onChanged: onChanged,
              onChangeEnd: onChangeEnd,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text('80%',
                    style: TextStyle(fontSize: 11, color: t.onSurfaceVariant)),
                Text('拖动实时预览 · 松手自动保存',
                    style: TextStyle(fontSize: 11, color: t.onSurfaceVariant)),
                Text('180%',
                    style: TextStyle(fontSize: 11, color: t.onSurfaceVariant)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DockPill extends StatelessWidget {
  const _DockPill({
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 6),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Container(
      height: AppConstants.dockHeight,
      padding: padding,
      decoration: BoxDecoration(
        color: t.surfaceContainerLow.withValues(alpha: t.isDark ? 0.94 : 0.96),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: t.outlineVariant.withValues(alpha: 0.78),
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: t.isDark ? 0.36 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _DockIconOnlyBtn extends StatelessWidget {
  const _DockIconOnlyBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: SizedBox(
          width: 40,
          height: 44,
          child: Icon(icon, size: 22, color: t.onSurface),
        ),
      ),
    );
  }
}

class _DockToolButton extends StatelessWidget {
  const _DockToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: AppConstants.dockToolHeight,
          constraints: const BoxConstraints(minWidth: 58),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: active
              ? BoxDecoration(
                  color: t.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                )
              : null,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(
                icon,
                size: AppConstants.dockIconSize,
                color: active ? t.onPrimaryContainer : t.onSurface,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: active ? t.onPrimaryContainer : t.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DockSeparator extends StatelessWidget {
  const _DockSeparator();

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: t.outlineVariant.withValues(alpha: 0.7),
    );
  }
}

class _WinterDockSnowman extends StatefulWidget {
  const _WinterDockSnowman({required this.onTap});
  final ValueChanged<Offset> onTap;

  @override
  State<_WinterDockSnowman> createState() => _WinterDockSnowmanState();
}

class _WinterDockSnowmanState extends State<_WinterDockSnowman> {
  double _hopY = 0;

  Future<void> _handleTap() async {
    final box = context.findRenderObject() as RenderBox?;
    if (box != null) {
      final origin = box.localToGlobal(box.size.center(Offset.zero));
      widget.onTap(origin);
    }
    setState(() => _hopY = -10);
    await Future<void>.delayed(const Duration(milliseconds: 160));
    if (mounted) setState(() => _hopY = 0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _handleTap,
      child: Tooltip(
        message: '点我撒点雪花',
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          transform: Matrix4.translationValues(0, _hopY, 0),
          width: 44,
          height: 54,
          child: CustomPaint(painter: _SnowmanPainter()),
        ),
      ),
    );
  }
}

class _SnowmanPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final body = Paint()..color = Colors.white;
    final outline = Paint()
      ..color = const Color(0xFF8AB8DB)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final scarf = Paint()..color = const Color(0xFFD94A4A);
    final eye = Paint()..color = const Color(0xFF1F3852);
    final nose = Paint()..color = const Color(0xFFEC7A2B);

    final cx = size.width / 2;
    // Lower body
    canvas.drawCircle(Offset(cx, size.height - 14), 13, body);
    canvas.drawCircle(Offset(cx, size.height - 14), 13, outline);
    // Head
    canvas.drawCircle(Offset(cx, size.height - 32), 9.5, body);
    canvas.drawCircle(Offset(cx, size.height - 32), 9.5, outline);
    // Scarf
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, size.height - 23), width: 17, height: 4),
        const Radius.circular(2),
      ),
      scarf,
    );
    // Eyes & carrot nose
    canvas.drawCircle(Offset(cx - 3.2, size.height - 34), 1.3, eye);
    canvas.drawCircle(Offset(cx + 3.2, size.height - 34), 1.3, eye);
    canvas.drawCircle(Offset(cx, size.height - 31), 1.8, nose);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
