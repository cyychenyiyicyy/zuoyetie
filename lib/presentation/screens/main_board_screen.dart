import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../application/providers/ai_lab_controller.dart';
import '../../application/providers/desktop_shell_controller.dart';
import '../../application/providers/homework_controller.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/zuoyetie_tokens.dart';
import '../widgets/board/homework_board.dart';
import '../widgets/board/winter_snow_layer.dart';
import '../widgets/dialogs/ai_add_dialog.dart';
import '../widgets/dialogs/ai_lab_dialog.dart';
import '../widgets/dialogs/calendar_dialog.dart';
import '../widgets/dialogs/homework_editor_dialog.dart';
import '../widgets/dialogs/settings_dialog.dart';
import '../widgets/dialogs/weekly_overview_dialog.dart';
import '../widgets/dock/bottom_dock.dart';
import '../widgets/dock/dual_ring_menu.dart';
import 'mini_window_view.dart';

/// Root screen switching seamlessly between Full Board Mode & Compact Mini Mode.
class MainBoardScreen extends ConsumerStatefulWidget {
  const MainBoardScreen({super.key});

  @override
  ConsumerState<MainBoardScreen> createState() => _MainBoardScreenState();
}

class _MainBoardScreenState extends ConsumerState<MainBoardScreen> {
  final GlobalKey _fabKey = GlobalKey();
  final FocusNode _shortcutFocus = FocusNode();
  final WinterSnowController _snowCtrl = WinterSnowController();

  bool _ringOpen = false;
  bool _zoomPopoverOpen = false;
  Offset _fabCenter = Offset.zero;

  /// Smooth local preview scale during slider drag (ZERO disk writes while dragging!)
  double? _draggingScale;

  @override
  void dispose() {
    _shortcutFocus.dispose();
    _snowCtrl.dispose();
    super.dispose();
  }

  void _measureFabCenter() {
    final box = _fabKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      _fabCenter = box.localToGlobal(box.size.center(Offset.zero));
    }
  }

  void _toggleRing() {
    _measureFabCenter();
    setState(() {
      _zoomPopoverOpen = false;
      _ringOpen = !_ringOpen;
    });
  }

  void _openSubjectEditor(String subjectId) {
    setState(() {
      _ringOpen = false;
      _zoomPopoverOpen = false;
    });
    unawaited(showDialog<void>(
      context: context,
      builder: (_) => HomeworkEditorDialog(
        subjectId: subjectId,
        onBackToRing: () {
          if (mounted) _toggleRing();
        },
      ),
    ));
  }

  void _openSettings({int initialTab = 0}) {
    setState(() {
      _ringOpen = false;
      _zoomPopoverOpen = false;
    });
    unawaited(showDialog<void>(
      context: context,
      builder: (_) => SettingsDialog(initialTab: initialTab),
    ));
  }

  void _openCalendar() {
    final hw = ref.read(homeworkControllerProvider);
    setState(() => _zoomPopoverOpen = false);
    unawaited(showDialog<void>(
      context: context,
      builder: (_) => CalendarDialog(
        db: hw.db,
        activeDate: hw.activeDate,
        onSelectDate: (dk) =>
            ref.read(homeworkControllerProvider.notifier).setDate(dk),
      ),
    ));
  }

  void _openOverview() {
    final hw = ref.read(homeworkControllerProvider);
    setState(() => _zoomPopoverOpen = false);
    unawaited(showDialog<void>(
      context: context,
      builder: (_) => WeeklyOverviewDialog(
        db: hw.db,
        activeDate: hw.activeDate,
        onJumpDate: (dk) =>
            ref.read(homeworkControllerProvider.notifier).setDate(dk),
      ),
    ));
  }

  void _openAiAdd() {
    setState(() => _zoomPopoverOpen = false);
    unawaited(showDialog<void>(
      context: context,
      builder: (_) => const AiAddDialog(),
    ));
  }

  void _openAiLab() {
    setState(() => _zoomPopoverOpen = false);
    unawaited(showDialog<void>(
      context: context,
      builder: (_) => const AiLabDialog(),
    ));
  }

  Future<void> _copyYesterday() async {
    final count =
        await ref.read(homeworkControllerProvider.notifier).copyFromYesterday();
    if (!mounted) return;
    if (count == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('昨天没有可沿用的新作业')),
      );
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    // Ignore global shortcuts while a modal route/dialog is open
    if (ModalRoute.of(context)?.isCurrent != true) {
      return KeyEventResult.ignored;
    }

    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final shellCtrl = ref.read(desktopShellControllerProvider.notifier);
    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.escape) {
      if (_ringOpen || _zoomPopoverOpen) {
        setState(() {
          _ringOpen = false;
          _zoomPopoverOpen = false;
        });
        return KeyEventResult.handled;
      }
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      ctrl.shiftDate(-1);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowRight) {
      ctrl.shiftDate(1);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyT) {
      ctrl.goToday();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyD) {
      unawaited(ctrl.cycleTheme());
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyF ||
        key == LogicalKeyboardKey.f11) {
      unawaited(shellCtrl.toggleFullScreen());
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyN) {
      _toggleRing();
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.add) {
      unawaited(ctrl.stepZoom(AppConstants.scaleStep));
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.minus) {
      unawaited(ctrl.stepZoom(-AppConstants.scaleStep));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final hwState = ref.watch(homeworkControllerProvider);
    final shellState = ref.watch(desktopShellControllerProvider);
    final aiLabState = ref.watch(aiLabControllerProvider);
    final hwCtrl = ref.read(homeworkControllerProvider.notifier);
    final shellCtrl = ref.read(desktopShellControllerProvider.notifier);

    // Show 7-second Undo Snackbar whenever an undoable action is recorded
    ref.listen<UndoSnapshot?>(
      homeworkControllerProvider.select((s) => s.pendingUndo),
      (prev, next) {
        if (next != null && next != prev && mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                duration: AppConstants.undoDuration,
                content: Text(next.label),
                action: SnackBarAction(
                  label: '撤销',
                  onPressed: () => unawaited(hwCtrl.undoLast()),
                ),
              ),
            );
        }
      },
    );

    // Single-window Compact Mini Mode
    if (shellState.isMiniMode) {
      return MiniWindowView(
        db: hwState.db,
        activeDate: hwState.activeDate,
        isPinned: shellState.isMiniPinned,
        onTogglePin: shellCtrl.toggleMiniPin,
        onRestoreFull: shellCtrl.toggleMiniMode,
        onMinimize: shellCtrl.minimizeWindow,
        onStartDrag: shellCtrl.startWindowDrag,
      );
    }

    final t = ZuoyetieTokens.of(context);
    final previewScale = _draggingScale ?? hwState.db.prefs.scale;
    final activeCounts = <String, int>{
      for (final e in hwState.activeDayMap.entries) e.key: e.value.length,
    };

    return Focus(
      focusNode: _shortcutFocus,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        backgroundColor: t.surface,
        body: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // Background Winter aurora + throttled snow particle layer
            if (t.isWinter)
              WinterSnowLayer(
                enabled: hwState.db.prefs.snowEnabled,
                hasBoardContent: hwState.activeDayMap.isNotEmpty,
                controller: _snowCtrl,
              ),

            // Main LPT 3-column Board (or Empty Hero)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  if (_zoomPopoverOpen) {
                    setState(() => _zoomPopoverOpen = false);
                  }
                },
                child: HomeworkBoard(
                  db: hwState.db,
                  activeDate: hwState.activeDate,
                  previewScale: previewScale,
                  hotSubjectId: hwState.hotSubjectId,
                  onOpenSubject: _openSubjectEditor,
                  onOpenRingPicker: _toggleRing,
                  onCopyYesterday: _copyYesterday,
                  onOpenOverview: _openOverview,
                  onHideAiOrder: hwCtrl.hideAiOrderToday,
                ),
              ),
            ),

            // Dual-Ring Subject Picker Overlay (below FAB z-layer visually, FAB stays on top)
            Positioned.fill(
              child: DualRingSubjectMenu(
                visible: _ringOpen,
                fabCenter: _fabCenter,
                activeCounts: activeCounts,
                onSelectSubject: _openSubjectEditor,
                onDismiss: () => setState(() => _ringOpen = false),
              ),
            ),

            // Floating Zoom Slider Popover
            if (_zoomPopoverOpen && !_ringOpen)
              Positioned(
                bottom: AppConstants.dockHeight + 26,
                left: 0,
                right: 0,
                child: Center(
                  child: ZoomSliderPopover(
                    scale: previewScale,
                    onChanged: (v) => setState(() => _draggingScale = v),
                    onChangeEnd: (v) {
                      setState(() => _draggingScale = null);
                      unawaited(hwCtrl.setZoomScale(v));
                    },
                    onReset: () {
                      setState(() => _draggingScale = null);
                      unawaited(hwCtrl.setZoomScale(AppConstants.defaultScale));
                    },
                    onClose: () => setState(() => _zoomPopoverOpen = false),
                  ),
                ),
              ),

            // Fixed-px Bottom 3-Segment Dock (always top-most so stationary FAB stays interactive)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: BottomDock(
                fabKey: _fabKey,
                activeDate: hwState.activeDate,
                themeId: hwState.db.prefs.theme,
                zoomPreviewScale: previewScale,
                syncStatus: hwState.syncStatus,
                syncStatusText: hwState.syncStatusText,
                dockNotice: hwState.dockNotice,
                aiLabPhase: aiLabState.phase,
                ringOpen: _ringOpen,
                zoomPopoverOpen: _zoomPopoverOpen,
                isFullScreen: shellState.isFullScreen,
                onPrevDay: () => hwCtrl.shiftDate(-1),
                onTodayOrCal: () {
                  if (hwState.isViewingToday) {
                    _openCalendar();
                  } else {
                    hwCtrl.goToday();
                  }
                },
                onNextDay: () => hwCtrl.shiftDate(1),
                onOpenCalendar: _openCalendar,
                onOpenSyncSettings: () => _openSettings(initialTab: 2),
                onOpenAiLab: _openAiLab,
                onCopyYesterday: _copyYesterday,
                onClearDay: hwCtrl.clearCurrentDay,
                onToggleZoomPopover: () =>
                    setState(() => _zoomPopoverOpen = !_zoomPopoverOpen),
                onZoomPreviewChanged: (v) => setState(() => _draggingScale = v),
                onZoomCommitted: (v) {
                  setState(() => _draggingScale = null);
                  unawaited(hwCtrl.setZoomScale(v));
                },
                onCycleTheme: hwCtrl.cycleTheme,
                onOpenSettings: () => _openSettings(initialTab: 0),
                onToggleFullScreen: shellCtrl.toggleFullScreen,
                onOpenOverview: _openOverview,
                onToggleMiniMode: shellCtrl.toggleMiniMode,
                onOpenAiAdd: _openAiAdd,
                onToggleRing: _toggleRing,
                onSnowmanTap: _snowCtrl.emitBurstAt,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
