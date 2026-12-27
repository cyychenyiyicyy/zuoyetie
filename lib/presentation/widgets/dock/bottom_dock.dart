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
import '../plugins/plugin_extension_host.dart';

/// Fixed-px 68px Seewo-style 3-segment bottom dock aligned with original yitie.
class BottomDock extends StatelessWidget {
  const BottomDock({
    super.key,
    required this.fabKey,
    this.readOnly = false,
    this.showWindowTools = true,
    this.projectDesktop = false,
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
    this.showMobileAccess = false,
    this.onOpenMobileAccess,
  });

  final bool readOnly;
  final bool showWindowTools;
  final bool projectDesktop;
  final bool showMobileAccess;
  final VoidCallback? onOpenMobileAccess;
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
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final isCompact = viewportW < 760;
    if (isCompact) {
      final actions = <String, VoidCallback>{
        '选择日期': onOpenCalendar,
        '回到今天': onTodayOrCal,
        '字号': onToggleZoomPopover,
        '切换主题': onCycleTheme,
        '本周总览': onOpenOverview,
        if (!readOnly) '设置': onOpenSettings,
        if (isCheckin && onCopyCheckinSummary != null)
          '复制登记': onCopyCheckinSummary!,
        if (isCheckin && !readOnly && onOpenSeatSettings != null)
          '座位设置': onOpenSeatSettings!,
        if (!isCheckin && !readOnly) ...{
          '沿用昨天': onCopyYesterday,
          '语音录入': onOpenAiLab,
          '清空当天': onClearDay,
        },
        if (showWindowTools) '全屏': onToggleFullScreen,
        if (showMobileAccess && onOpenMobileAccess != null)
          '手机访问': onOpenMobileAccess!,
        for (final page in pluginPages)
          page.page.label: () => onSelectPluginPage?.call(page.pageKey),
      };
      Widget action(
        IconData icon,
        String name,
        VoidCallback tap, {
        Key? key,
        bool selected = false,
      }) => Expanded(
        child: IconButton(
          key: key,
          tooltip: name,
          onPressed: tap,
          color: selected ? t.primary : t.onSurfaceVariant,
          icon: Icon(icon, size: 23),
        ),
      );
      return DecoratedBox(
        decoration: BoxDecoration(
          color: t.surfaceContainerLow,
          border: Border(
            top: BorderSide(color: t.outlineVariant.withValues(alpha: 0.5)),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 66,
            child: Row(
              children: [
                const SizedBox(width: 6),
                action(Icons.chevron_left_rounded, '前一天', onPrevDay),
                SizedBox(
                  width: viewportW < 365 ? 70 : 88,
                  child: InkWell(
                    onTap: onTodayOrCal,
                    onLongPress: onOpenCalendar,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          isToday ? '今天' : rel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: t.onSurface,
                          ),
                        ),
                        Text(
                          viewportW < 365
                              ? ZuoyetieDateUtils.formatDisplay(activeDate)
                                    .split(' ')
                                    .first
                              : ZuoyetieDateUtils.formatDisplay(activeDate),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: t.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                action(Icons.chevron_right_rounded, '后一天', onNextDay),
                SizedBox(
                  height: 22,
                  child: VerticalDivider(width: 10, color: t.outlineVariant),
                ),
                action(
                  isCheckin
                      ? Icons.dashboard_outlined
                      : Icons.dashboard_rounded,
                  '看板',
                  () {
                    onSelectPluginPage?.call(null);
                    onChangeMode(BoardMode.board);
                  },
                  key: const ValueKey('dock-mode-board'),
                  selected: !isCheckin && !isPluginPage,
                ),
                action(
                  isCheckin
                      ? Icons.fact_check_rounded
                      : Icons.fact_check_outlined,
                  '登记',
                  () {
                    onSelectPluginPage?.call(null);
                    onChangeMode(BoardMode.checkin);
                  },
                  key: const ValueKey('dock-mode-checkin'),
                  selected: isCheckin,
                ),
                PopupMenuButton<String>(
                  tooltip: '更多操作',
                  onSelected: (name) => actions[name]?.call(),
                  itemBuilder: (_) => [
                    for (final name in actions.keys)
                      PopupMenuItem(value: name, child: Text(name)),
                  ],
                ),
                if (!readOnly)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: SizedBox.square(
                      key: fabKey,
                      dimension: 46,
                      child: IconButton.filled(
                        key: isCheckin
                            ? const ValueKey('dock-checkin-action')
                            : null,
                        tooltip: isCheckin
                            ? (checkinEditing ? '完成登记' : '开始登记')
                            : '添加作业',
                        onPressed: isCheckin
                            ? onToggleCheckinEdit
                            : onToggleRing,
                        icon: Icon(
                          isCheckin
                              ? (checkinEditing
                                    ? Icons.check_rounded
                                    : Icons.edit_note_rounded)
                              : (ringOpen
                                    ? Icons.close_rounded
                                    : Icons.add_rounded),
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
    final showMetaPill =
        !isCompact && (dockNotice.isNotEmpty || viewportW >= 1120);
    final showPluginCapsules = pluginCapsules.isNotEmpty && viewportW >= 1260;
    final compactMetaPill =
        dockNotice.isEmpty && showPluginCapsules && viewportW < 1580;
    final maxModePillWidth = isCompact
        ? 180.0
        : viewportW >= 1200
        ? 420.0
        : 240.0;

    final toolsPill = _DockPill(
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 6 : 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (!isCheckin && !readOnly)
              _DockToolButton(
                icon: Icons.content_copy_rounded,
                label: '沿用昨天',
                onTap: onCopyYesterday,
              ),
            if (!isCheckin && !readOnly)
              _DockToolButton(
                icon: Icons.delete_sweep_rounded,
                label: '清空',
                onTap: onClearDay,
              ),
            if (!isCheckin && !readOnly) const _DockSeparator(),
            if (!isPluginPage)
              _DockToolButton(
                icon: Icons.format_size_rounded,
                label: '${(zoomPreviewScale * 100).round()}%',
                active: zoomPopoverOpen,
                onTap: onToggleZoomPopover,
              ),
            _DockToolButton(
              icon: switch (themeId) {
                'dark' => Icons.dark_mode_rounded,
                'light' => Icons.light_mode_rounded,
                _ => Icons.palette_outlined,
              },
              label: switch (themeId) {
                'dark' => '黑板',
                'light' => '白板',
                _ => t.pack.name.characters.take(3).toString(),
              },
              onTap: onCycleTheme,
            ),
            if (isCheckin && !readOnly && onOpenSeatSettings != null)
              _DockToolButton(
                icon: Icons.groups_rounded,
                label: '座位设置',
                onTap: onOpenSeatSettings!,
              ),
            if (isCheckin && onCopyCheckinSummary != null)
              _DockToolButton(
                icon: Icons.copy_rounded,
                label: '复制汇总',
                onTap: onCopyCheckinSummary!,
              ),
            if (!readOnly)
              _DockToolButton(
                icon: Icons.settings_rounded,
                label: '设置',
                onTap: onOpenSettings,
              ),
            if (showWindowTools && !isCompact)
              _DockToolButton(
                icon: isFullScreen
                    ? Icons.fullscreen_exit_rounded
                    : Icons.fullscreen_rounded,
                label: isFullScreen ? '退出全屏' : '全屏',
                onTap: onToggleFullScreen,
              ),
            if (!isCheckin)
              _DockToolButton(
                icon: Icons.bar_chart_rounded,
                label: '本周总览',
                onTap: onOpenOverview,
              ),
            if (!isCheckin &&
                (!kIsWeb || projectDesktop) &&
                showWindowTools &&
                !isCompact)
              _DockToolButton(
                icon: Icons.picture_in_picture_alt_rounded,
                label: '小窗',
                onTap: onToggleMiniMode,
              ),
            if (showMobileAccess && onOpenMobileAccess != null)
              _DockToolButton(
                key: const ValueKey('dock-mobile-access'),
                icon: Icons.qr_code_2_rounded,
                label: '手机访问',
                onTap: onOpenMobileAccess!,
              ),
            if (!isCheckin && !readOnly) const _DockSeparator(),
            if (!isCheckin && !readOnly)
              _DockToolButton(
                icon: aiLabError
                    ? Icons.mic_off_rounded
                    : Icons.graphic_eq_rounded,
                label: 'AI 识别',
                active: aiLabActive,
                onTap: onOpenAiLab,
              ),
            if (pluginButtons.isNotEmpty) ...<Widget>[
              const _DockSeparator(),
              for (final bEntry in pluginButtons)
                _DockToolButton(
                  icon: resolvePluginIcon(bEntry.button.icon),
                  label: bEntry.button.label,
                  onTap: () => onTapPluginButton?.call(bEntry),
                ),
            ],
          ],
        ),
      ),
    );

    final leftSegments = <Widget>[
      const PluginSlotHost(
        slot: 'dock.leading',
        axis: Axis.horizontal,
        spacing: 6,
        padding: EdgeInsets.only(right: 8),
      ),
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
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 6 : 10,
                  vertical: 8,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      dateHeadline,
                      style: TextStyle(
                        fontSize: isCompact ? 13 : 14,
                        fontWeight: FontWeight.w700,
                        color: dateHighlighted ? t.primary : t.onSurface,
                      ),
                    ),
                    Text(
                      ZuoyetieDateUtils.formatDisplay(activeDate),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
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
      SizedBox(width: isCompact ? 6 : 10),

      // Mode Switcher Capsule (看板模式 / 登记模式 / 插件注册页面)
      _DockPill(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxModePillWidth),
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
                  onTap: () {
                    onSelectPluginPage?.call(null);
                    onChangeMode(BoardMode.checkin);
                  },
                ),
                for (final pEntry in pluginPages) ...<Widget>[
                  const SizedBox(width: 4),
                  _ModeChipButton(
                    key: ValueKey('dock-plugin-page-${pEntry.pageKey}'),
                    icon: resolvePluginIcon(pEntry.page.icon),
                    label: pEntry.page.label,
                    active: activePluginPageKey == pEntry.pageKey,
                    onTap: () => onSelectPluginPage?.call(pEntry.pageKey),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      SizedBox(width: isCompact ? 6 : 10),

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
                                margin: const EdgeInsets.symmetric(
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
                                color: _syncDotColor(t, syncStatus),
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
      if (isCompact) toolsPill else Flexible(child: toolsPill),
      const PluginSlotHost(
        slot: 'dock.trailing',
        axis: Axis.horizontal,
        spacing: 6,
        padding: EdgeInsets.only(left: 8),
      ),
    ];

    return RepaintBoundary(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          isCompact ? 10 : 20,
          0,
          isCompact ? 10 : 20,
          12 + bottomInset,
        ),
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
                    child: isCompact
                        ? SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: leftSegments,
                            ),
                          )
                        : Row(children: leftSegments),
                  ),
                ),
              ),

              SizedBox(width: isCompact ? 8 : 12),

              // Segment 3: Stationary Bottom-Right Action FAB (easiest reach on classroom screen!)
              SizedBox(
                key: fabKey,
                width: isCompact ? 114 : 152,
                height: AppConstants.dockHeight,
                child: readOnly
                    ? FilledButton.icon(
                        style: FilledButton.styleFrom(
                          padding: EdgeInsets.symmetric(
                            horizontal: isCompact ? 10 : 16,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        onPressed: onOpenSyncSettings,
                        icon: Icon(
                          Icons.lock_open_rounded,
                          size: isCompact ? 18 : 20,
                        ),
                        label: Text(
                          isCompact ? '解锁' : '授权编辑',
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.fade,
                          style: TextStyle(
                            fontSize: isCompact ? 14 : 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    : isCheckin
                    ? FilledButton.icon(
                        key: const ValueKey('dock-checkin-action'),
                        style: FilledButton.styleFrom(
                          padding: EdgeInsets.symmetric(
                            horizontal: isCompact ? 10 : 16,
                          ),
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
                          size: isCompact ? 19 : 22,
                        ),
                        label: Text(
                          checkinEditing
                              ? (isCompact ? '完成' : '完成登记')
                              : (isCompact ? '登记' : '开始登记'),
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: isCompact ? 14 : 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      )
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

    return Material(
      color: t.surfaceContainerHigh,
      elevation: 12,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: 280,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: null,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: t.outlineVariant, width: 1.0),
          boxShadow: null,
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

    return Container(
      height: AppConstants.dockHeight,
      decoration: BoxDecoration(
        color: t.pack.color('chrome', 'dock') ?? (t.surfaceContainer),
        borderRadius: BorderRadius.circular(
          t.pack.number('chrome', 'dockRadius', 999),
        ),
        border: Border.all(color: t.outlineVariant, width: 1.0),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: t.isDark ? 0.32 : 0.10),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(
          t.pack.number('chrome', 'dockRadius', 999),
        ),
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
    super.key,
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
      width: 1,
      height: 26,
      margin: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: t.outlineVariant.withValues(alpha: 0.7),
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
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);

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
                      border: null,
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
