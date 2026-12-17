import 'package:flutter/foundation.dart' show kIsWeb;

import 'voice_add_button.dart';

import 'package:material_ui/material_ui.dart';

import '../../../application/providers/homework_controller.dart';
import '../../../application/providers/plugin_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/zuoyetie_tokens.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/ai_lab_models.dart';
import '../../../domain/entities/plugin_models.dart';
import '../christmas/christmas_comic_ui.dart';

/// Fixed-px 68px Seewo-style 3-segment bottom dock aligned with original yitie.
class BottomDock extends StatelessWidget {
  const BottomDock({
    super.key,
    required this.fabKey,
    this.readOnly = false,
    this.showWindowTools = true,
    this.mode = BoardMode.board,
    required this.onChangeMode,
    this.checkinEditing = false,
    this.onToggleCheckinEdit,
    this.onCopyCheckinSummary,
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
    this.onOpenSeatSettings,
    required this.onToggleFullScreen,
    required this.onOpenOverview,
    required this.onToggleMiniMode,
    required this.onOpenAiSettings,
    required this.onToggleRing,
    this.pluginPages = const <RegisteredDockPage>[],
    this.activePluginPageKey,
    this.onSelectPluginPage,
    this.pluginButtons = const <RegisteredDockButton>[],
    this.onTapPluginButton,
    this.pluginCapsules = const <ResolvedDockCapsule>[],
    this.onTapPluginCapsule,
  });

  final bool readOnly;
  final bool showWindowTools;
  final BoardMode mode;
  final ValueChanged<BoardMode> onChangeMode;
  final List<RegisteredDockPage> pluginPages;
  final String? activePluginPageKey;
  final ValueChanged<String?>? onSelectPluginPage;
  final List<RegisteredDockButton> pluginButtons;
  final ValueChanged<RegisteredDockButton>? onTapPluginButton;
  final List<ResolvedDockCapsule> pluginCapsules;
  final ValueChanged<ResolvedDockCapsule>? onTapPluginCapsule;
  final bool checkinEditing;
  final VoidCallback? onToggleCheckinEdit;
  final VoidCallback? onCopyCheckinSummary;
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
  final VoidCallback? onOpenSeatSettings;
  final VoidCallback onToggleFullScreen;
  final VoidCallback onOpenOverview;
  final VoidCallback onToggleMiniMode;
  final VoidCallback onOpenAiSettings;
  final VoidCallback onToggleRing;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final isPluginPage = activePluginPageKey != null;
    final isCheckin = !isPluginPage && mode == BoardMode.checkin;
    final isToday = activeDate == ZuoyetieDateUtils.todayKey();
    final defaultCheckinKey = ZuoyetieDateUtils.defaultCheckinDateKey();
    final defaultCheckinLabel = ZuoyetieDateUtils.defaultCheckinDateLabel();
    final isDefaultCheckin = activeDate == defaultCheckinKey;
    final rel = ZuoyetieDateUtils.relativeBadge(activeDate);
    final dateHeadline = isCheckin
        ? (isDefaultCheckin
              ? defaultCheckinLabel
              : '$rel · 回$defaultCheckinLabel')
        : (isToday ? '今天' : '$rel · 回今天');
    final dateHighlighted = isCheckin ? !isDefaultCheckin : !isToday;
    final verText = ZuoyetieDateUtils.isBirthdayEasterEgg()
        ? 'v10.27HBD'
        : 'v${AppConstants.appVersion}';

    final aiLabActive =
        aiLabPhase != AiLabPhase.off && aiLabPhase != AiLabPhase.stopped;
    final aiLabError = aiLabPhase == AiLabPhase.error;

    final viewportW = MediaQuery.sizeOf(context).width;
    final showMetaPill = dockNotice.isNotEmpty || viewportW >= 1120;
    final showPluginCapsules = pluginCapsules.isNotEmpty && viewportW >= 1260;
    final compactMetaPill =
        dockNotice.isEmpty && showPluginCapsules && viewportW < 1580;
    final maxModePillWidth = viewportW >= 1200 ? 420.0 : 240.0;

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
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
                    duration: const Duration(milliseconds: 180),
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
                                comicBg: ChristmasComicPalette.keySkyBg,
                                comicFg: ChristmasComicPalette.keySkyFg,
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
                                        dateHeadline,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: t.isChristmas
                                              ? FontWeight.w900
                                              : FontWeight.w700,
                                          color: dateHighlighted
                                              ? t.primary
                                              : t.onSurface,
                                        ),
                                      ),
                                      Text(
                                        ZuoyetieDateUtils.formatDisplay(
                                          activeDate,
                                        ),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: t.isChristmas
                                              ? FontWeight.w700
                                              : FontWeight.w400,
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
                                comicBg: ChristmasComicPalette.keySkyBg,
                                comicFg: ChristmasComicPalette.keySkyFg,
                                onTap: onNextDay,
                              ),
                              _DockIconOnlyBtn(
                                icon: Icons.calendar_month_rounded,
                                tooltip: '日历',
                                comicBg: ChristmasComicPalette.keyGoldBg,
                                comicFg: ChristmasComicPalette.keyGoldFg,
                                onTap: onOpenCalendar,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),

                        // Mode Switcher Capsule (看板模式 / 登记模式 / 插件注册页面)
                        _DockPill(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 6,
                          ),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: maxModePillWidth,
                            ),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  _ModeChipButton(
                                    key: const ValueKey('dock-mode-board'),
                                    icon: Icons.dashboard_rounded,
                                    label: '看板',
                                    active: !isCheckin && !isPluginPage,
                                    comicActiveBg:
                                        ChristmasComicPalette.hollyGreen,
                                    comicActiveFg: Colors.white,
                                    onTap: () {
                                      onSelectPluginPage?.call(null);
                                      onChangeMode(BoardMode.board);
                                    },
                                  ),
                                  const SizedBox(width: 4),
                                  _ModeChipButton(
                                    key: const ValueKey('dock-mode-checkin'),
                                    icon: Icons.fact_check_rounded,
                                    label: '登记',
                                    active: isCheckin,
                                    comicActiveBg:
                                        ChristmasComicPalette.crimson,
                                    comicActiveFg: Colors.white,
                                    onTap: () {
                                      onSelectPluginPage?.call(null);
                                      onChangeMode(BoardMode.checkin);
                                    },
                                  ),
                                  for (final pEntry in pluginPages) ...<Widget>[
                                    const SizedBox(width: 4),
                                    _ModeChipButton(
                                      key: ValueKey(
                                        'dock-plugin-page-${pEntry.pageKey}',
                                      ),
                                      icon: resolvePluginIcon(pEntry.page.icon),
                                      label: pEntry.page.label,
                                      active:
                                          activePluginPageKey == pEntry.pageKey,
                                      comicActiveBg:
                                          ChristmasComicPalette.starGold,
                                      comicActiveFg: ChristmasComicPalette.ink,
                                      onTap: () => onSelectPluginPage?.call(
                                        pEntry.pageKey,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),

                        // Dynamic Island Meta capsule (auto-collapses on <1120px to keep tools roomy)
                        if (showMetaPill) ...<Widget>[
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
                                            Image.asset(
                                              'assets/icons/icon64.png',
                                              width: 25,
                                              height: 25,
                                            ),
                                            if (!compactMetaPill) ...<Widget>[
                                              const SizedBox(width: 7),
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
                                                      horizontal: 8,
                                                    ),
                                                color: t.outlineVariant,
                                              ),
                                            ] else
                                              const SizedBox(width: 7),
                                            Container(
                                              width: 8,
                                              height: 8,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: _syncDotColor(
                                                  t,
                                                  syncStatus,
                                                ),
                                              ),
                                            ),
                                            if (!compactMetaPill) ...<Widget>[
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
                                          ],
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        ],

                        // Plugin Live Info Capsules (e.g. weather, countdown)
                        if (showPluginCapsules)
                          for (final cap in pluginCapsules) ...<Widget>[
                            _PluginInfoCapsulePill(
                              capsule: cap,
                              onTap: () => onTapPluginCapsule?.call(cap),
                            ),
                            const SizedBox(width: 10),
                          ],

                        // Segment 2: Scrollable flat tools (icon top, label bottom)
                        Flexible(
                          child: _DockPill(
                            padding: EdgeInsets.symmetric(
                              horizontal: t.isChristmas ? 14 : 10,
                            ),
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  if (!isCheckin && !readOnly)
                                    _DockToolButton(
                                      icon: Icons.content_copy_rounded,
                                      label: '沿用昨天',
                                      comicBg: ChristmasComicPalette.keySkyBg,
                                      comicFg: ChristmasComicPalette.keySkyFg,
                                      onTap: onCopyYesterday,
                                    ),
                                  if (!isCheckin && !readOnly)
                                    _DockToolButton(
                                      icon: Icons.delete_sweep_rounded,
                                      label: '清空',
                                      comicBg: ChristmasComicPalette.keyCoralBg,
                                      comicFg: ChristmasComicPalette.keyCoralFg,
                                      onTap: onClearDay,
                                    ),
                                  if (!isCheckin && !readOnly)
                                    const _DockSeparator(),
                                  if (!isPluginPage)
                                    _DockToolButton(
                                      icon: Icons.format_size_rounded,
                                      label:
                                          '${(zoomPreviewScale * 100).round()}%',
                                      active: zoomPopoverOpen,
                                      comicBg: ChristmasComicPalette.keyGoldBg,
                                      comicFg: ChristmasComicPalette.keyGoldFg,
                                      comicActiveBg:
                                          ChristmasComicPalette.starGold,
                                      comicActiveFg: ChristmasComicPalette.ink,
                                      onTap: onToggleZoomPopover,
                                    ),
                                  _DockToolButton(
                                    icon: switch (themeId) {
                                      'dark' => Icons.dark_mode_rounded,
                                      'christmas' => Icons.park_rounded,
                                      _ => Icons.light_mode_rounded,
                                    },
                                    label: switch (themeId) {
                                      'dark' => '黑板',
                                      'christmas' => '圣诞',
                                      _ => '白板',
                                    },
                                    comicBg: ChristmasComicPalette.keyMintBg,
                                    comicFg: ChristmasComicPalette.keyMintFg,
                                    comicGoldStar: true,
                                    onTap: onCycleTheme,
                                  ),
                                  if (isCheckin &&
                                      !readOnly &&
                                      onOpenSeatSettings != null)
                                    _DockToolButton(
                                      icon: Icons.groups_rounded,
                                      label: '座位设置',
                                      comicBg: ChristmasComicPalette.keyMintBg,
                                      comicFg: ChristmasComicPalette.keyMintFg,
                                      onTap: onOpenSeatSettings!,
                                    ),
                                  if (isCheckin && onCopyCheckinSummary != null)
                                    _DockToolButton(
                                      icon: Icons.copy_rounded,
                                      label: '复制汇总',
                                      comicBg: ChristmasComicPalette.keySkyBg,
                                      comicFg: ChristmasComicPalette.keySkyFg,
                                      onTap: onCopyCheckinSummary!,
                                    ),
                                  if (!readOnly)
                                    _DockToolButton(
                                      icon: Icons.settings_rounded,
                                      label: '设置',
                                      comicBg:
                                          ChristmasComicPalette.keyLavenderBg,
                                      comicFg:
                                          ChristmasComicPalette.keyLavenderFg,
                                      onTap: onOpenSettings,
                                    ),
                                  if (showWindowTools)
                                    _DockToolButton(
                                      icon: isFullScreen
                                          ? Icons.fullscreen_exit_rounded
                                          : Icons.fullscreen_rounded,
                                      label: isFullScreen ? '退出全屏' : '全屏',
                                      comicBg: ChristmasComicPalette.keyAquaBg,
                                      comicFg: ChristmasComicPalette.keyAquaFg,
                                      onTap: onToggleFullScreen,
                                    ),
                                  if (!isCheckin)
                                    _DockToolButton(
                                      icon: Icons.bar_chart_rounded,
                                      label: '本周总览',
                                      comicBg:
                                          ChristmasComicPalette.keyApricotBg,
                                      comicFg:
                                          ChristmasComicPalette.keyApricotFg,
                                      onTap: onOpenOverview,
                                    ),
                                  if (!isCheckin && !kIsWeb && showWindowTools)
                                    _DockToolButton(
                                      icon:
                                          Icons.picture_in_picture_alt_rounded,
                                      label: '小窗',
                                      comicBg:
                                          ChristmasComicPalette.keyPeriwinkleBg,
                                      comicFg:
                                          ChristmasComicPalette.keyPeriwinkleFg,
                                      onTap: onToggleMiniMode,
                                    ),
                                  if (!isCheckin && !readOnly)
                                    const _DockSeparator(),
                                  if (!isCheckin && !readOnly)
                                    _DockToolButton(
                                      icon: aiLabError
                                          ? Icons.mic_off_rounded
                                          : Icons.graphic_eq_rounded,
                                      label: 'AI 识别',
                                      active: aiLabActive,
                                      comicBg: ChristmasComicPalette.keyRoseBg,
                                      comicFg: ChristmasComicPalette.keyRoseFg,
                                      comicActiveBg:
                                          ChristmasComicPalette.crimson,
                                      comicActiveFg: Colors.white,
                                      onTap: onOpenAiLab,
                                    ),
                                  if (pluginButtons.isNotEmpty) ...<Widget>[
                                    const _DockSeparator(),
                                    for (final bEntry in pluginButtons)
                                      _DockToolButton(
                                        icon: resolvePluginIcon(
                                          bEntry.button.icon,
                                        ),
                                        label: bEntry.button.label,
                                        comicBg:
                                            ChristmasComicPalette.keyMintBg,
                                        comicFg:
                                            ChristmasComicPalette.keyMintFg,
                                        onTap: () =>
                                            onTapPluginButton?.call(bEntry),
                                      ),
                                  ],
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

              const SizedBox(width: 12),

              // Segment 3: Stationary Bottom-Right Action FAB (easiest reach on classroom screen!)
              SizedBox(
                key: fabKey,
                width: 152,
                height: AppConstants.dockHeight,
                child: readOnly
                    ? (t.isChristmas
                          ? ComicChristmasSurface(
                              backgroundColor: ChristmasComicPalette.crimson,
                              borderRadius: 999,
                              borderWidth: 2.3,
                              shadowOffset: const Offset(0, 4),
                              shadowColor: ChristmasComicPalette.crimsonDark,
                              showSnowCap: true,
                              showCandyRibbon: true,
                              onTap: onOpenSyncSettings,
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Icon(
                                    Icons.lock_open_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    '授权编辑',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : FilledButton.icon(
                              onPressed: onOpenSyncSettings,
                              icon: const Icon(Icons.lock_open_rounded),
                              label: const Text('授权编辑'),
                            ))
                    : isCheckin
                    ? (t.isChristmas
                          ? ComicChristmasSurface(
                              key: const ValueKey('dock-checkin-action'),
                              backgroundColor: checkinEditing
                                  ? ChristmasComicPalette.hollyGreen
                                  : ChristmasComicPalette.crimson,
                              borderRadius: 999,
                              borderWidth: 2.3,
                              shadowOffset: const Offset(0, 4),
                              shadowColor: ChristmasComicPalette.ink,
                              showSnowCap: true,
                              showCandyRibbon: true,
                              showHolly: !checkinEditing,
                              onTap: onToggleCheckinEdit,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  Icon(
                                    checkinEditing
                                        ? Icons.check_rounded
                                        : Icons.edit_note_rounded,
                                    size: 22,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    checkinEditing ? '完成登记' : '开始登记',
                                    style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : FilledButton.icon(
                              key: const ValueKey('dock-checkin-action'),
                              style: FilledButton.styleFrom(
                                backgroundColor: checkinEditing
                                    ? t.primaryContainer
                                    : t.primary,
                                foregroundColor: checkinEditing
                                    ? t.onPrimaryContainer
                                    : t.onPrimary,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                              onPressed: onToggleCheckinEdit,
                              icon: Icon(
                                checkinEditing
                                    ? Icons.check_rounded
                                    : Icons.edit_note_rounded,
                                size: 22,
                              ),
                              label: Text(
                                checkinEditing ? '完成登记' : '开始登记',
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ))
                    : VoiceAddButton(
                        ringOpen: ringOpen,
                        onTap: onToggleRing,
                        openSettings: onOpenAiSettings,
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
      SyncIndicatorStatus.pending ||
      SyncIndicatorStatus.syncing => const Color(0xFFE09F1F),
      SyncIndicatorStatus.error => t.error,
      SyncIndicatorStatus.off => t.outline,
    };
  }
}

/// Floating zoom slider popover above the dock.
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
    final isChristmas = t.isChristmas;
    return Material(
      color: isChristmas
          ? ChristmasComicPalette.snowCream
          : t.surfaceContainerHigh,
      elevation: isChristmas ? 0 : 12,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 280,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: isChristmas ? ChristmasComicPalette.snowCream : null,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isChristmas ? ChristmasComicPalette.ink : t.outlineVariant,
            width: isChristmas ? 2.2 : 1.0,
          ),
          boxShadow: isChristmas
              ? const <BoxShadow>[
                  BoxShadow(
                    color: ChristmasComicPalette.ink,
                    offset: Offset(3, 4),
                    blurRadius: 0,
                  ),
                ]
              : null,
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
                TextButton(onPressed: onReset, child: const Text('恢复 100%')),
              ],
            ),
            Slider(
              value: scale.clamp(AppConstants.minScale, AppConstants.maxScale),
              min: AppConstants.minScale,
              max: AppConstants.maxScale,
              divisions: 50,
              onChanged: onChanged,
              onChangeEnd: onChangeEnd,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  '80%',
                  style: TextStyle(fontSize: 11, color: t.onSurfaceVariant),
                ),
                Text(
                  '拖动实时预览 · 松手自动保存',
                  style: TextStyle(fontSize: 11, color: t.onSurfaceVariant),
                ),
                Text(
                  '180%',
                  style: TextStyle(fontSize: 11, color: t.onSurfaceVariant),
                ),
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
    this.padding = const EdgeInsets.symmetric(horizontal: 8),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final isChristmas = t.isChristmas;
    return Container(
      height: AppConstants.dockHeight,
      decoration: BoxDecoration(
        color: isChristmas
            ? ChristmasComicPalette.snowCream
            : t.surfaceContainer,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isChristmas ? ChristmasComicPalette.ink : t.outlineVariant,
          width: isChristmas ? 2.2 : 1.0,
        ),
        boxShadow: isChristmas
            ? <BoxShadow>[
                const BoxShadow(
                  color: ChristmasComicPalette.ink,
                  blurRadius: 0,
                  offset: Offset(0, 3.8),
                ),
                BoxShadow(
                  color: ChristmasComicPalette.snowShade.withValues(
                    alpha: 0.65,
                  ),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ]
            : <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: t.isDark ? 0.32 : 0.10),
                  blurRadius: 12,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class _DockIconOnlyBtn extends StatelessWidget {
  const _DockIconOnlyBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.comicBg = ChristmasComicPalette.keySkyBg,
    this.comicFg = ChristmasComicPalette.keySkyFg,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color comicBg;
  final Color comicFg;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    if (t.isChristmas) {
      return Tooltip(
        message: tooltip,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2.5),
          child: ComicChristmasSurface(
            width: 36,
            height: 40,
            borderRadius: 12,
            borderWidth: 1.7,
            shadowOffset: const Offset(0, 2.2),
            backgroundColor: comicBg,
            onTap: onTap,
            child: Center(child: Icon(icon, size: 20, color: comicFg)),
          ),
        ),
      );
    }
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
    this.comicBg = ChristmasComicPalette.keySkyBg,
    this.comicFg = ChristmasComicPalette.keySkyFg,
    this.comicActiveBg = ChristmasComicPalette.starGold,
    this.comicActiveFg = ChristmasComicPalette.ink,
    this.comicGoldStar = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final Color comicBg;
  final Color comicFg;
  final Color comicActiveBg;
  final Color comicActiveFg;
  final bool comicGoldStar;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    if (t.isChristmas) {
      final bg = active ? comicActiveBg : comicBg;
      final fg = active ? comicActiveFg : comicFg;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: ComicChristmasSurface(
          height: 54,
          constraints: const BoxConstraints(minWidth: 56),
          borderRadius: 13,
          borderWidth: 1.8,
          shadowOffset: const Offset(0, 2.5),
          backgroundColor: bg,
          showGloss: true,
          showGoldStar: comicGoldStar,
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(icon, size: 18, color: fg),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  color: active ? comicActiveFg : ChristmasComicPalette.ink,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: AppConstants.dockToolHeight,
          constraints: const BoxConstraints(minWidth: 58),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: active
              ? BoxDecoration(
                  color: t.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                )
              : null,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(
                icon,
                size: AppConstants.dockIconSize,
                color: active ? t.onPrimaryContainer : t.onSurfaceVariant,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: active ? t.onPrimaryContainer : t.onSurfaceVariant,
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
      width: t.isChristmas ? 2.0 : 1,
      height: 26,
      margin: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: t.isChristmas
            ? ChristmasComicPalette.ink.withValues(alpha: 0.22)
            : t.outlineVariant.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(99),
      ),
    );
  }
}

class _ModeChipButton extends StatelessWidget {
  const _ModeChipButton({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.comicActiveBg = ChristmasComicPalette.hollyGreen,
    this.comicActiveFg = Colors.white,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final Color comicActiveBg;
  final Color comicActiveFg;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    if (t.isChristmas) {
      return ComicChristmasSurface(
        height: 46,
        borderRadius: 999,
        borderWidth: 1.8,
        shadowOffset: active ? const Offset(0, 2.5) : const Offset(0, 1.5),
        shadowColor: active
            ? ChristmasComicPalette.ink
            : ChristmasComicPalette.ink.withValues(alpha: 0.25),
        backgroundColor: active
            ? comicActiveBg
            : ChristmasComicPalette.snowWhite,
        showGloss: active,
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              icon,
              size: 17,
              color: active ? comicActiveFg : ChristmasComicPalette.ink,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w900,
                color: active ? comicActiveFg : ChristmasComicPalette.ink,
              ),
            ),
          ],
        ),
      );
    }
    return Material(
      color: active ? t.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 18,
                color: active ? t.onPrimary : t.onSurfaceVariant,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: active ? t.onPrimary : t.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Resolved live info capsule rendered in the bottom dock (e.g. weather).
class ResolvedDockCapsule {
  const ResolvedDockCapsule({
    required this.entry,
    required this.title,
    required this.subtitle,
  });

  final RegisteredDockCapsule entry;
  final String title;
  final String subtitle;
}

class _PluginInfoCapsulePill extends StatelessWidget {
  const _PluginInfoCapsulePill({required this.capsule, required this.onTap});

  final ResolvedDockCapsule capsule;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final spec = capsule.entry.capsule;
    final (Color badgeBg, Color badgeFg) = switch (spec.tone) {
      'primary' => (t.primaryContainer, t.onPrimaryContainer),
      'secondary' => (t.secondaryContainer, t.onSecondaryContainer),
      'tertiary' => (t.tertiaryContainer, t.onTertiaryContainer),
      _ => (t.surfaceContainerHigh, t.onSurfaceVariant),
    };

    return Tooltip(
      message: spec.tooltip.isNotEmpty ? spec.tooltip : capsule.title,
      child: _DockPill(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('dock-plugin-capsule-${capsule.entry.capsuleKey}'),
            onTap: onTap,
            borderRadius: BorderRadius.circular(999),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: badgeBg,
                      shape: BoxShape.circle,
                      border: t.isChristmas
                          ? Border.all(
                              color: ChristmasComicPalette.ink,
                              width: 1.6,
                            )
                          : null,
                    ),
                    child: Icon(
                      resolvePluginIcon(spec.icon),
                      size: 18,
                      color: badgeFg,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        capsule.title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: t.onSurface,
                          height: 1.15,
                        ),
                      ),
                      if (capsule.subtitle.isNotEmpty)
                        Text(
                          capsule.subtitle,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: t.onSurfaceVariant,
                            height: 1.15,
                          ),
                        ),
                    ],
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
