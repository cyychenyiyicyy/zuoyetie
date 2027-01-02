import 'package:flutter/foundation.dart' show kIsWeb;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/update_handoff.dart';
import '../../application/providers/ai_lab_controller.dart';
import '../../application/providers/central_control_controller.dart';
import '../../application/providers/desktop_shell_controller.dart';
import '../../application/providers/homework_controller.dart';
import '../../application/providers/mortise_extension_host.dart';
import '../../application/providers/plugin_controller.dart';
import '../../application/providers/plugin_services.dart';
import '../../core/constants/app_constants.dart';
import '../../core/constants/bubble_themes.dart';
import '../../core/constants/subjects.dart';
import '../../core/theme/zuoyetie_tokens.dart';
import '../../core/utils/card_readability.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/entities/card_style.dart';
import '../../domain/entities/central_control_models.dart';
import '../../domain/entities/homework_db.dart';
import '../../domain/entities/plugin_models.dart';
import '../common/modal_dialog_helper.dart';
import '../common/zuoyetie_snackbar.dart';
import '../widgets/board/central_overlays.dart';
import '../widgets/board/checkin_board.dart';
import '../widgets/board/theme_backdrop.dart';
import '../widgets/board/homework_board.dart';
import '../widgets/plugins/plugin_extension_host.dart';
import '../widgets/plugins/plugin_page_view.dart';
import '../widgets/plugins/plugin_ui_renderer.dart';

import '../widgets/dialogs/ai_lab_dialog.dart';
import '../widgets/dialogs/calendar_dialog.dart';
import '../widgets/dialogs/card_studio.dart';
import '../widgets/dialogs/homework_editor_dialog.dart';
import '../widgets/dialogs/mobile_access_qr_dialog.dart';
import '../widgets/dialogs/settings_dialog.dart';
import '../widgets/dialogs/weekly_overview_dialog.dart';
import '../widgets/dock/bottom_dock.dart';
import '../widgets/dock/dual_ring_menu.dart';
import '../widgets/dock/window_title_bar.dart';
import 'mini_window_view.dart';
import '../../application/providers/device_usage.dart';
import '../widgets/dialogs/setup_wizard.dart';

/// Optional top-bar override used by unified Web & Android builds to embed
/// the class switcher, live sync status, and access controls directly inside
/// the exact same desktop title bar slot.
final desktopProjectionProvider = Provider<bool>((ref) => false);

final unifiedTopBarOverrideProvider = Provider<WidgetBuilder?>((ref) => null);

/// Root screen switching seamlessly between Full Board Mode & Compact Mini Mode.
class MainBoardScreen extends ConsumerStatefulWidget {
  const MainBoardScreen({super.key});

  @override
  ConsumerState<MainBoardScreen> createState() => _MainBoardScreenState();
}

class _MainBoardScreenState extends ConsumerState<MainBoardScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() {
    if (mounted &&
        ref.read(homeworkControllerProvider).db.control.isManagedDevice) {
      ref.read(centralControlControllerProvider.notifier).displayChanged();
    }
  }

  final GlobalKey _fabKey = GlobalKey();
  final FocusNode _shortcutFocus = FocusNode();

  bool _setupChecked = false;
  bool _readabilityChecked = false;
  bool _ringOpen = false;
  bool _zoomPopoverOpen = false;
  bool _checkinEditing = false;
  bool _popupDialogShowing = false;
  bool _forcedUpdateDialogShowing = false;
  Offset _fabCenter = Offset.zero;

  /// Smooth local preview scale during slider drag (ZERO disk writes or full-tree rebuilds!)
  final ValueNotifier<double?> _draggingScale = ValueNotifier<double?>(null);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _draggingScale.dispose();
    _shortcutFocus.dispose();
    super.dispose();
  }

  void _measureFabCenter() {
    final box = _fabKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      _fabCenter = box.localToGlobal(box.size.center(Offset.zero));
    }
  }

  bool get _locked => ref.read(homeworkControllerProvider.notifier).readOnly;
  Future<void> _access() async {
    final ext = ref.read(externalSyncHookProvider);
    if (ext?.onRequestAccess != null) {
      await ext!.onRequestAccess!(context);
      return;
    }
    final ctrl = ref.read(homeworkControllerProvider.notifier);
    if (!_locked) {
      if (ref.read(aiLabControllerProvider).isRunning) {
        await ref.read(aiLabControllerProvider.notifier).stop();
      }
      if (!await ctrl.lockBrowser() && mounted) {
        showZuoyetieSnackBar(context, '尚有更改未同步，请稍后重试', isError: true);
      }
      return;
    }
    await showZuoyetieDialog<void>(
      context: context,
      builder: (_) => const _BrowserAccess(),
    );
  }

  void _toggleRing() {
    if (_locked) {
      unawaited(_access());
      return;
    }
    _measureFabCenter();
    setState(() {
      _zoomPopoverOpen = false;
      _ringOpen = !_ringOpen;
    });
  }

  void _openSubjectEditor(String subjectId) {
    if (_locked) {
      unawaited(_access());
      return;
    }
    setState(() {
      _ringOpen = false;
      _zoomPopoverOpen = false;
    });
    unawaited(
      showZuoyetieDialog<void>(
        barrierDismissible: false,
        context: context,
        builder: (_) => HomeworkEditorDialog(
          subjectId: subjectId,
          onBackToRing: () {
            if (mounted) _toggleRing();
          },
        ),
      ),
    );
  }

  void _openSettings({int initialTab = 0}) {
    setState(() {
      _ringOpen = false;
      _zoomPopoverOpen = false;
    });
    unawaited(
      showZuoyetieDialog<void>(
        context: context,
        builder: (_) => SettingsDialog(initialTab: initialTab),
      ),
    );
  }

  void _openCalendar() {
    final hw = ref.read(homeworkControllerProvider);
    setState(() => _zoomPopoverOpen = false);
    unawaited(
      showZuoyetieDialog<void>(
        context: context,
        builder: (_) => CalendarDialog(
          db: hw.db,
          activeDate: hw.activeDate,
          onSelectDate: (dk) =>
              ref.read(homeworkControllerProvider.notifier).setDate(dk),
        ),
      ),
    );
  }

  void _openOverview() {
    ref.read(deviceUsageProvider).record(UsageEvent.overview);
    final hw = ref.read(homeworkControllerProvider);
    setState(() => _zoomPopoverOpen = false);
    unawaited(
      showZuoyetieDialog<void>(
        context: context,
        builder: (_) => WeeklyOverviewDialog(
          db: hw.db,
          activeDate: hw.activeDate,
          onJumpDate: (dk) =>
              ref.read(homeworkControllerProvider.notifier).setDate(dk),
        ),
      ),
    );
  }

  void _openAiLab() {
    setState(() => _zoomPopoverOpen = false);
    unawaited(
      showZuoyetieDialog<void>(
        context: context,
        builder: (_) => const AiLabDialog(),
      ),
    );
  }

  void _openMobileAccessQr() {
    setState(() {
      _ringOpen = false;
      _zoomPopoverOpen = false;
    });
    unawaited(
      showZuoyetieDialog<void>(
        context: context,
        builder: (_) => const MobileAccessQrDialog(),
      ),
    );
  }

  Future<void> _copyYesterday() async {
    if (_locked) {
      await _access();
      return;
    }
    final count = await ref
        .read(homeworkControllerProvider.notifier)
        .copyFromYesterday();
    if (!mounted) return;
    if (count == 0) {
      showZuoyetieSnackBar(context, '昨天没有可沿用的新作业');
    }
  }

  Future<void> _dispatchPluginAction(
    ZuoyetiePluginManifest plugin,
    String actionId,
    Map<String, dynamic> params, {
    String? modalTitle,
    PluginUiNode? modalBody,
  }) async {
    if (actionId == 'openModal' && modalBody != null) {
      if (!plugin.hasPermission('ui:modal')) return;
      await _showPluginModal(
        plugin: plugin,
        title: modalTitle ?? plugin.name,
        body: modalBody,
      );
      return;
    }
    final hwState = ref.read(homeworkControllerProvider);
    final pluginCtrl = ref.read(pluginControllerProvider.notifier);
    final res = await pluginCtrl.runAction(
      plugin: plugin,
      actionId: actionId,
      params: params,
      db: hwState.db,
      activeDate: hwState.activeDate,
    );
    if (!mounted) return;
    if (res.copyText != null && res.copyText!.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: res.copyText!));
    }
    if (res.openPageKey != null) {
      setState(() {
        _ringOpen = false;
        _zoomPopoverOpen = false;
        _checkinEditing = false;
      });
      pluginCtrl.openPage(res.openPageKey);
    }
    if (res.modalBody != null) {
      await _showPluginModal(
        plugin: plugin,
        title: res.modalTitle ?? plugin.name,
        body: res.modalBody!,
      );
    }
    if ((res.isError || plugin.hasPermission('ui:notify')) &&
        res.notice != null &&
        res.notice!.isNotEmpty &&
        mounted) {
      showZuoyetieSnackBar(context, res.notice!, isError: res.isError);
    }
  }

  Future<void> _showPluginModal({
    required ZuoyetiePluginManifest plugin,
    required String title,
    required PluginUiNode body,
  }) async {
    await showZuoyetieDialog<void>(
      context: context,
      builder: (dialogCtx) => Consumer(
        builder: (ctx, modalRef, _) {
          final t = ZuoyetieTokens.of(ctx);
          final hwState = modalRef.watch(homeworkControllerProvider);
          final pluginCtrl = modalRef.read(pluginControllerProvider.notifier);
          modalRef.watch(pluginControllerProvider);
          return Dialog(
            insetPadding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680, maxHeight: 620),
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(
                          resolvePluginIcon(plugin.icon),
                          color: t.primary,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            pluginCtrl.resolveTemplate(
                              title,
                              plugin: plugin,
                              db: hwState.db,
                              activeDate: hwState.activeDate,
                            ),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: t.onSurface,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(dialogCtx).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Flexible(
                      child: SingleChildScrollView(
                        child: PluginUiRenderer(
                          node: body,
                          plugin: plugin,
                          controller: pluginCtrl,
                          db: hwState.db,
                          activeDate: hwState.activeDate,
                          onAction: (actionId, params) {
                            const stayOpen = <String>{
                              'setStorage',
                              'incrementStorage',
                              'toggleChecklistItem',
                              'resetStorage',
                            };
                            if (!stayOpen.contains(actionId)) {
                              Navigator.of(dialogCtx).pop();
                            }
                            unawaited(
                              _dispatchPluginAction(plugin, actionId, params),
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (ref.read(desktopProjectionProvider)) return KeyEventResult.ignored;
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (ModalRoute.of(context)?.isCurrent != true) {
      return KeyEventResult.ignored;
    }

    final ctrl = ref.read(homeworkControllerProvider.notifier);
    final shellCtrl = ref.read(desktopShellControllerProvider.notifier);
    final isCheckin = ref.read(homeworkControllerProvider).isCheckinMode;
    final isPluginPage = ref.read(pluginControllerProvider).activePage != null;
    final key = event.logicalKey;

    // Recovery path even when a plugin replaces the dock and title bar.
    if (key == LogicalKeyboardKey.comma &&
        HardwareKeyboard.instance.isControlPressed) {
      _openSettings(initialTab: 9);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_ringOpen || _zoomPopoverOpen || _checkinEditing) {
        setState(() {
          _ringOpen = false;
          _zoomPopoverOpen = false;
          _checkinEditing = false;
        });
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (!ref
        .read(homeworkControllerProvider)
        .db
        .prefs
        .enableKeyboardShortcuts) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      ctrl.shiftDate(-1);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.arrowRight) {
      ctrl.shiftDate(1);
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyT) {
      if (isCheckin) {
        ctrl.goDefaultCheckinDate();
      } else {
        ctrl.goToday();
      }
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyD) {
      unawaited(selectThemeWithHooks(context, ref));
      return KeyEventResult.handled;
    } else if (key == LogicalKeyboardKey.keyF ||
        key == LogicalKeyboardKey.f11) {
      unawaited(shellCtrl.toggleFullScreen());
      return KeyEventResult.handled;
    } else if (!isCheckin && !isPluginPage && key == LogicalKeyboardKey.keyN) {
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

  Future<void> _showPendingPopupIfNeeded(CentralCommand? cmd) async {
    if (cmd == null || _popupDialogShowing || !mounted) return;
    _popupDialogShowing = true;
    final orgName = ref.read(homeworkControllerProvider).db.control.orgName;
    try {
      await showZuoyetieDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => CentralRemotePopupDialog(
          command: cmd,
          orgName: orgName,
          onAcknowledge: () => ref
              .read(centralControlControllerProvider.notifier)
              .acknowledgePopup(cmd.id),
        ),
      );
    } finally {
      _popupDialogShowing = false;
      if (mounted) {
        final next = ref.read(centralControlControllerProvider).activePopup;
        if (next != null && next.id != cmd.id) {
          unawaited(_showPendingPopupIfNeeded(next));
        }
      }
    }
  }

  Future<void> _showForcedUpdateIfNeeded() async {
    if (_forcedUpdateDialogShowing || !mounted) return;
    _forcedUpdateDialogShowing = true;
    try {
      await showZuoyetieDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const CentralForcedUpdateDialog(),
      );
    } finally {
      _forcedUpdateDialogShowing = false;
    }
  }

  Future<void> _checkLegacyCardReadability(HomeworkDb db) async {
    if (!mounted ||
        !db.prefs.cardReadabilityCheck ||
        _locked ||
        db.styles.isEmpty) {
      return;
    }
    if (db.control.isActive &&
        (db.control.effectivePolicy.lockCardStyles ||
            !db.control.effectivePolicy.allowCardStudio)) {
      return;
    }
    final tokens = ZuoyetieTokens.of(context);
    final findings =
        <
          ({
            SubjectConfig subject,
            CardStyle style,
            BubbleThemeSpec? theme,
            CardReadabilityReport report,
          })
        >[];

    for (final entry in db.styles.entries) {
      final sub = db.subject(entry.key);
      if (sub == null || db.archived.contains(sub.id)) continue;
      final bgCfg = db.cardBg[sub.id];
      final bubble = (bgCfg?.enabled ?? false)
          ? kBubbleThemeMap[bgCfg!.theme]
          : null;
      final report = await CardReadabilityAnalyzer.evaluateAsync(
        style: entry.value,
        subject: sub,
        tokens: tokens,
        bubbleTheme: bubble,
      );
      if (!mounted) return;
      if (!report.passed) {
        findings.add((
          subject: sub,
          style: entry.value,
          theme: bubble,
          report: report,
        ));
      }
    }

    if (!mounted ||
        findings.isEmpty ||
        !ref.read(homeworkControllerProvider).db.prefs.cardReadabilityCheck) {
      return;
    }
    if (ModalRoute.of(context)?.isCurrent != true) return;

    await showZuoyetieDialog<void>(
      context: context,
      builder: (dialogCtx) => _LegacyCardReadabilityDialog(
        findings: findings,
        onOpenStudio: (sub) {
          Navigator.of(dialogCtx).pop();
          unawaited(
            showZuoyetieDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (_) => CardStudio(subject: sub),
            ),
          );
        },
        onAutoFixAll: () async {
          Navigator.of(dialogCtx).pop();
          final ctrl = ref.read(homeworkControllerProvider.notifier);
          var changed = 0;
          for (final f in findings) {
            final stats = f.style.image != null && f.style.texture > 0.01
                ? await CardReadabilityAnalyzer.sampleImageStats(f.style.image)
                : null;
            final fixed = CardReadabilityAnalyzer.autoFix(
              style: f.style,
              subject: f.subject,
              tokens: tokens,
              bubbleTheme: f.theme,
              imageStats: stats,
            );
            if (!mounted ||
                !identical(
                  ref.read(homeworkControllerProvider).db.styles[f.subject.id],
                  f.style,
                )) {
              continue;
            }
            await ctrl.saveStyle(f.subject.id, fixed, f.theme?.id);
            changed++;
          }
          if (mounted) {
            showZuoyetieSnackBar(
              context,
              '已调整 $changed 张卡片的配色',
              icon: Icons.verified_rounded,
            );
          }
        },
        onDisableCheck: () async {
          Navigator.of(dialogCtx).pop();
          await ref
              .read(homeworkControllerProvider.notifier)
              .updatePrefs((p) => p.copyWith(cardReadabilityCheck: false));
          if (mounted) {
            showZuoyetieSnackBar(context, '已关闭卡片可读性检查，可随时在「设置 → 外观与显示」重新开启');
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hwState = ref.watch(homeworkControllerProvider);
    final ccState = ref.watch(centralControlControllerProvider);
    final shellState = ref.watch(desktopShellControllerProvider);
    final pluginState = ref.watch(pluginControllerProvider);
    final pluginCtrl = ref.read(pluginControllerProvider.notifier);
    ref.listen(pluginNoticesProvider, (_, next) {
      next.whenData((notice) {
        if (mounted) showZuoyetieSnackBar(context, notice);
      });
    });
    ref.listen(mortiseNoticesProvider, (_, next) {
      next.whenData((notice) {
        if (mounted) showZuoyetieSnackBar(context, notice);
      });
    });
    final activePluginPage = pluginState.activePage;
    final aiLabPhase = ref.watch(
      aiLabControllerProvider.select((s) => s.phase),
    );
    final hwCtrl = ref.read(homeworkControllerProvider.notifier);
    final shellCtrl = ref.read(desktopShellControllerProvider.notifier);

    ref.listen<CentralCommand?>(
      centralControlControllerProvider.select((s) => s.activePopup),
      (prev, next) {
        if (next != null && next.id != prev?.id && mounted) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(_showPendingPopupIfNeeded(next));
          });
        }
      },
    );

    ref.listen<bool>(
      centralControlControllerProvider.select((s) => s.forcedUpdateRequired),
      (prev, requiredNow) {
        if (requiredNow && mounted && !_forcedUpdateDialogShowing) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(_showForcedUpdateIfNeeded());
          });
        }
      },
    );

    ref.listen<String>(
      centralControlControllerProvider.select((s) => s.revokedNotice),
      (prev, msg) {
        if (msg.isNotEmpty && msg != prev && mounted) {
          showZuoyetieSnackBar(context, msg, isError: true);
          ref
              .read(centralControlControllerProvider.notifier)
              .clearRevokedNotice();
        }
      },
    );

    ref.listen<UndoSnapshot?>(
      homeworkControllerProvider.select((s) => s.pendingUndo),
      (prev, next) {
        if (next != null &&
            next != prev &&
            mounted &&
            ref
                .read(homeworkControllerProvider)
                .db
                .prefs
                .showUndoNotifications) {
          showZuoyetieSnackBar(
            context,
            next.label,
            duration: AppConstants.undoDuration,
            icon: Icons.check_circle_outline_rounded,
            actionLabel: '撤销',
            onAction: () => unawaited(hwCtrl.undoLast()),
          );
        }
      },
    );

    if (hwState.loaded && startedByUpdater) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(markBoardHealthy());
      });
    }
    if (hwState.loaded &&
        !_setupChecked &&
        !shellState.isMiniMode &&
        !ref.read(desktopProjectionProvider)) {
      _setupChecked = true;
      if (!ref.read(deviceUsageProvider).finished) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(openSetup(context, first: true));
        });
      } else if (!_readabilityChecked) {
        _readabilityChecked = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_checkLegacyCardReadability(hwState.db));
        });
      }
    }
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
    final committedScale = hwState.db.prefs.scale;
    final activeCounts = <String, int>{
      for (final e in hwState.activeDayMap.entries) e.key: e.value.length,
    };
    final centralCfg = hwState.db.control;
    final activeAnnouncements =
        (centralCfg.isActive && hwState.db.prefs.showAnnouncementBar)
        ? centralCfg.announcements
              .where(
                (a) =>
                    !ccState.dismissedAnnouncementIds.contains(a.dismissalKey),
              )
              .toList()
        : const <CentralAnnouncement>[];
    final topInset = MediaQuery.paddingOf(context).top;
    final projecting = ref.watch(desktopProjectionProvider);
    final displayLocked = projecting
        ? centralCfg.effectivePolicy.readOnlyMode
        : _locked;
    final topBarOverride = ref.watch(unifiedTopBarOverrideProvider);
    final titleHeight = topBarOverride == null
        ? AppConstants.titleBarHeight
        : 56.0;
    final boardTopOffset =
        topInset + titleHeight + (activeAnnouncements.isNotEmpty ? 44.0 : 0.0);

    return Focus(
      focusNode: _shortcutFocus,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        backgroundColor: t.surface,
        body: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // Main Full-Height Board, Check-In Workspace, or Active Plugin Page
            Positioned.fill(
              top: boardTopOffset,
              child: activePluginPage != null
                  ? ThemeBackdrop(
                      child: PluginPageView(
                        entry: activePluginPage,
                        onBackToBoard: () => pluginCtrl.openPage(null),
                        onOpenPluginSettings: () =>
                            _openSettings(initialTab: 9),
                        onDispatchAction: (plugin, actionId, params) =>
                            unawaited(
                              _dispatchPluginAction(plugin, actionId, params),
                            ),
                      ),
                    )
                  : hwState.isCheckinMode
                  ? ThemeBackdrop(
                      child: PluginOverrideHost(
                        target: 'checkinBoard',
                        fallback: ValueListenableBuilder<double?>(
                          valueListenable: _draggingScale,
                          builder: (context, dragScale, _) => CheckinBoard(
                            editing: _checkinEditing,
                            previewScale: dragScale ?? committedScale,
                            onEditingChanged: (v) =>
                                setState(() => _checkinEditing = v),
                            readOnly: displayLocked,
                            onOpenSeatSettings: () =>
                                _openSettings(initialTab: 8),
                            onSwitchToBoard: () {
                              setState(() => _checkinEditing = false);
                              hwCtrl.setMode(BoardMode.board);
                            },
                          ),
                        ),
                      ),
                    )
                  : GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () {
                        if (_zoomPopoverOpen) {
                          setState(() => _zoomPopoverOpen = false);
                        }
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          const PluginSlotHost(
                            slot: 'board.top',
                            padding: EdgeInsets.fromLTRB(20, 4, 20, 0),
                          ),
                          Expanded(
                            child: RepaintBoundary(
                              child: ValueListenableBuilder<double?>(
                                valueListenable: _draggingScale,
                                builder: (context, dragScale, _) =>
                                    HomeworkBoard(
                                      db: hwState.db,
                                      activeDate: hwState.activeDate,
                                      previewScale: dragScale ?? committedScale,
                                      hotSubjectId: hwState.hotSubjectId,
                                      readOnly: displayLocked,
                                      onOpenSubject: _openSubjectEditor,
                                      onOpenRingPicker: _toggleRing,
                                      onCopyYesterday: _copyYesterday,
                                      onOpenOverview: _openOverview,
                                      registry: pluginState,
                                      switchView: () => hwCtrl.setMode(BoardMode.checkin),
                                      pluginBoardCards: pluginState.boardCards,
                                      pluginCenterSlots: pluginState
                                          .uiSlotsFor('board.center'),
                                      pluginController: pluginCtrl,
                                      renderMortiseTopBottomSlots: false,
                                      onPluginAction:
                                          (
                                            plugin,
                                            actionId,
                                            params, {
                                            String? modalTitle,
                                            PluginUiNode? modalBody,
                                          }) => unawaited(
                                            _dispatchPluginAction(
                                              plugin,
                                              actionId,
                                              params,
                                              modalTitle: modalTitle,
                                              modalBody: modalBody,
                                            ),
                                          ),
                                    ),
                              ),
                            ),
                          ),
                          const PluginSlotHost(
                            slot: 'board.bottom',
                            padding: EdgeInsets.fromLTRB(
                              20,
                              0,
                              20,
                              AppConstants.dockHeight + 20,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),

            // Custom Frameless Top Window Bar (drag region + top-right minimize/maximize/close)
            Positioned(
              top: topInset,
              left: 0,
              right: 0,
              child: RepaintBoundary(
                child: PluginOverrideHost(
                  target: 'titleBar',
                  fallback: topBarOverride != null
                      ? SizedBox(
                          height: titleHeight,
                          child: topBarOverride(context),
                        )
                      : kIsWeb && !projecting
                      ? SizedBox(
                          height: AppConstants.titleBarHeight,
                          child: Row(
                            children: [
                              const SizedBox(width: 14),
                              Image.asset('assets/icons/icon64.png', width: 22),
                              const SizedBox(width: 8),
                              const Text(
                                '作业帖',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              const Spacer(),
                              Text(
                                _locked ? '只读模式' : '已授权编辑',
                                style: TextStyle(color: t.onSurfaceVariant),
                              ),
                              const SizedBox(width: 8),
                              TextButton.icon(
                                onPressed: _access,
                                icon: Icon(
                                  _locked
                                      ? Icons.lock_open_rounded
                                      : Icons.lock_outline_rounded,
                                  size: 16,
                                ),
                                label: Text(_locked ? '输入授权码' : '退出编辑'),
                              ),
                              const SizedBox(width: 12),
                            ],
                          ),
                        )
                      : !shellState.isDesktopSupported && !projecting
                      ? SizedBox(
                          height: AppConstants.titleBarHeight,
                          child: Row(
                            children: [
                              const SizedBox(width: 14),
                              Image.asset('assets/icons/icon64.png', width: 22),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  centralCfg.isActive
                                      ? centralCfg.displayServiceTitle
                                      : AppConstants.appName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (centralCfg.isActive &&
                                  centralCfg
                                      .effectivePolicy
                                      .customTitleBadge
                                      .isNotEmpty)
                                Container(
                                  margin: const EdgeInsets.only(right: 12),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: t.primaryContainer,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    centralCfg.effectivePolicy.customTitleBadge,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: t.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        )
                      : WindowTitleBar(
                          isMaximized: shellState.isMaximized,
                          isFullScreen: shellState.isFullScreen,
                          centralBadge: centralCfg.isActive
                              ? centralCfg.displayServiceTitle
                              : '',
                          customBadge: centralCfg.isActive
                              ? centralCfg.effectivePolicy.customTitleBadge
                              : '',
                          onStartDrag: shellCtrl.startWindowDrag,
                          onMinimize: shellCtrl.minimizeWindow,
                          onToggleMaximize: shellCtrl.toggleMaximize,
                          onClose: shellCtrl.closeWindow,
                        ),
                ),
              ),
            ),

            // Top Central Control Announcement Marquee Bar
            if (activeAnnouncements.isNotEmpty)
              Positioned(
                top: topInset + titleHeight,
                left: 0,
                right: 0,
                child: CentralAnnouncementMarqueeBar(
                  announcements: activeAnnouncements,
                  orgName: centralCfg.orgName,
                  onDismiss: (id) => ref
                      .read(centralControlControllerProvider.notifier)
                      .dismissAnnouncement(
                        activeAnnouncements
                            .firstWhere((a) => a.id == id)
                            .dismissalKey,
                      ),
                ),
              ),

            // Dual-Ring Subject Picker Overlay (no blackout, ambient radial shadow plates)
            Positioned.fill(
              child: DualRingSubjectMenu(
                visible: _ringOpen,
                onHideVoiceTip: hwState.db.prefs.hideVoiceTip
                    ? null
                    : hwCtrl.hideVoiceTip,
                subjects: hwState.db.subjects,
                fabCenter: _fabCenter,
                activeCounts: activeCounts,
                onSelectSubject: _openSubjectEditor,
                onDismiss: () => setState(() => _ringOpen = false),
              ),
            ),

            // Floating Zoom Slider Popover (available in both board & check-in modes)
            if (_zoomPopoverOpen && !_ringOpen && activePluginPage == null)
              Positioned(
                bottom: AppConstants.dockHeight + 26,
                left: 0,
                right: 0,
                child: Center(
                  child: ValueListenableBuilder<double?>(
                    valueListenable: _draggingScale,
                    builder: (context, dragScale, _) => ZoomSliderPopover(
                      scale: dragScale ?? committedScale,
                      onChanged: (v) => _draggingScale.value = v,
                      onChangeEnd: (v) {
                        _draggingScale.value = null;
                        unawaited(hwCtrl.setZoomScale(v));
                      },
                      onReset: () {
                        _draggingScale.value = null;
                        unawaited(
                          hwCtrl.setZoomScale(AppConstants.defaultScale),
                        );
                      },
                      onClose: () => setState(() => _zoomPopoverOpen = false),
                    ),
                  ),
                ),
              ),

            if (ccState.updateProgress != null ||
                (ccState.updateReadyToInstall &&
                    !ccState.updateBannerDismissed))
              Positioned(
                top: boardTopOffset + 8,
                right: 16,
                child: Material(
                  key: const ValueKey('floating-update-status-card'),
                  elevation: 3,
                  shadowColor: Colors.black.withValues(
                    alpha: t.isDark ? 0.36 : 0.12,
                  ),
                  surfaceTintColor: Colors.transparent,
                  color: t.surfaceContainerHigh,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(
                      color: t.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                  child: SizedBox(
                    width: 316,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Icon(
                                Icons.system_update_alt_rounded,
                                size: 18,
                                color: t.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  ccState.updateReadyToInstall
                                      ? 'v${ccState.readyUpdateVersion} 更新已就绪'
                                      : '集控版本更新',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: t.onSurface,
                                  ),
                                ),
                              ),
                              if (ccState.updateReadyToInstall &&
                                  !ccState.updateRestarting)
                                IconButton(
                                  tooltip: '暂时收起',
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints(
                                    minWidth: 28,
                                    minHeight: 28,
                                  ),
                                  padding: EdgeInsets.zero,
                                  onPressed: () => ref
                                      .read(
                                        centralControlControllerProvider
                                            .notifier,
                                      )
                                      .dismissUpdateBanner(),
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                    color: t.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                          if (ccState.updateStatus.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 5),
                            Text(
                              ccState.updateStatus,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: t.onSurfaceVariant,
                                height: 1.4,
                              ),
                            ),
                          ],
                          if (ccState.updateProgress != null) ...<Widget>[
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: ccState.updateProgress! < 0
                                    ? null
                                    : ccState.updateProgress,
                                minHeight: 5,
                              ),
                            ),
                          ],
                          if (ccState.updateReadyToInstall) ...<Widget>[
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: <Widget>[
                                FilledButton.icon(
                                  key: const ValueKey(
                                    'floating-restart-update-btn',
                                  ),
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                  ),
                                  onPressed: ccState.updateRestarting
                                      ? null
                                      : () async {
                                          final res = await ref
                                              .read(
                                                centralControlControllerProvider
                                                    .notifier,
                                              )
                                              .restartToApplyUpdateNow();
                                          if (!res.ok && context.mounted) {
                                            showZuoyetieSnackBar(
                                              context,
                                              res.message,
                                              isError: true,
                                            );
                                          }
                                        },
                                  icon: ccState.updateRestarting
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.restart_alt_rounded,
                                          size: 16,
                                        ),
                                  label: Text(
                                    ccState.updateRestarting
                                        ? '正在重启更新...'
                                        : '立即重启更新',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            // Fixed-px Bottom 3-Segment Dock
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: RepaintBoundary(
                child: PluginOverrideHost(
                  target: 'bottomDock',
                  fallback: ValueListenableBuilder<double?>(
                    valueListenable: _draggingScale,
                    builder: (context, dragScale, _) => BottomDock(
                      fabKey: _fabKey,
                      mode: hwState.mode,
                      checkinEditing: _checkinEditing,
                      onToggleCheckinEdit: () =>
                          setState(() => _checkinEditing = !_checkinEditing),
                      onCopyCheckinSummary: () {
                        final text = buildCheckinSummaryText(
                          hwState.db,
                          hwState.activeDate,
                        );
                        Clipboard.setData(ClipboardData(text: text));
                        showZuoyetieSnackBar(
                          context,
                          '已复制当日作业提交情况到剪贴板',
                          icon: Icons.check_circle_outline_rounded,
                        );
                      },
                      onChangeMode: (nextMode) {
                        setState(() {
                          _ringOpen = false;
                          _zoomPopoverOpen = false;
                          _checkinEditing = false;
                        });
                        hwCtrl.setMode(nextMode);
                      },
                      activeDate: hwState.activeDate,
                      themeId: hwState.db.prefs.theme,
                      zoomPreviewScale: dragScale ?? committedScale,
                      syncStatus: hwState.syncStatus,
                      syncStatusText: hwState.syncStatusText,
                      dockNotice: hwState.dockNotice,
                      aiLabPhase: aiLabPhase,
                      ringOpen: _ringOpen,
                      zoomPopoverOpen: _zoomPopoverOpen,
                      isFullScreen: shellState.isFullScreen,
                      onPrevDay: () => hwCtrl.shiftDate(-1),
                      onTodayOrCal: () {
                        if (hwState.isCheckinMode) {
                          final def = ZuoyetieDateUtils.defaultCheckinDateKey();
                          if (hwState.activeDate == def) {
                            _openCalendar();
                          } else {
                            hwCtrl.goDefaultCheckinDate();
                          }
                        } else if (hwState.isViewingToday) {
                          _openCalendar();
                        } else {
                          hwCtrl.goToday();
                        }
                      },
                      onNextDay: () => hwCtrl.shiftDate(1),
                      onOpenCalendar: _openCalendar,
                      readOnly: displayLocked,
                      onOpenSyncSettings:
                          (kIsWeb || ref.read(externalSyncHookProvider) != null)
                          ? _access
                          : () => _openSettings(
                              initialTab: centralCfg.isManagedDevice ? 10 : 2,
                            ),
                      onOpenAiLab: () {
                        if (centralCfg.isActive &&
                            !centralCfg.effectivePolicy.allowAiLab) {
                          showZuoyetieSnackBar(
                            context,
                            '学校集控策略已禁用全天课堂 AI 识别',
                            isError: true,
                          );
                          return;
                        }
                        _openAiLab();
                      },
                      onCopyYesterday: _copyYesterday,
                      onClearDay: () async {
                        if (centralCfg.isActive &&
                            !centralCfg.effectivePolicy.allowClearDay) {
                          showZuoyetieSnackBar(
                            context,
                            '学校集控策略已禁止一键清空当日作业',
                            isError: true,
                          );
                          return;
                        }
                        if (hwState.activeTotalCount <= 0) return;
                        final needConfirm =
                            hwState.db.prefs.confirmBeforeClearDay;
                        if (!needConfirm ||
                            await confirmAction(
                              context,
                              '清空当日作业？',
                              '将移除 ${hwState.activeDate} 的 ${hwState.activeTotalCount} 条作业。',
                              '清空',
                            )) {
                          await hwCtrl.clearCurrentDay();
                        }
                      },
                      onToggleZoomPopover: () {
                        if (centralCfg.isActive &&
                            centralCfg.effectivePolicy.lockScale) {
                          showZuoyetieSnackBar(context, '字号缩放已由集控锁定');
                          return;
                        }
                        setState(() => _zoomPopoverOpen = !_zoomPopoverOpen);
                      },
                      onZoomPreviewChanged: (v) => _draggingScale.value = v,
                      onZoomCommitted: (v) {
                        _draggingScale.value = null;
                        unawaited(hwCtrl.setZoomScale(v));
                      },
                      onCycleTheme: () {
                        if (centralCfg.isActive &&
                            centralCfg.effectivePolicy.lockTheme) {
                          showZuoyetieSnackBar(context, '界面主题已由集控锁定');
                          return;
                        }
                        unawaited(selectThemeWithHooks(context, ref));
                      },
                      onOpenSettings: () => _openSettings(initialTab: 0),
                      onOpenSeatSettings: () => _openSettings(initialTab: 8),
                      showWindowTools: kIsWeb || shellState.isDesktopSupported,
                      projectDesktop: projecting,
                      showMobileAccess:
                          (projecting ||
                              (!kIsWeb && centralCfg.isManagedDevice)) &&
                          centralCfg.classId.isNotEmpty,
                      onOpenMobileAccess: _openMobileAccessQr,
                      onToggleFullScreen: shellCtrl.toggleFullScreen,
                      onOpenOverview: _openOverview,
                      onToggleMiniMode: () {
                        if (centralCfg.isActive &&
                            !centralCfg.effectivePolicy.allowMiniMode) {
                          showZuoyetieSnackBar(context, '小窗模式已由集控禁用');
                          return;
                        }
                        unawaited(shellCtrl.toggleMiniMode());
                      },
                      onOpenAiSettings: kIsWeb
                          ? _access
                          : () => _openSettings(initialTab: 7),
                      onToggleRing: _toggleRing,
                      pluginPages: pluginState.dockPages,
                      activePluginPageKey: pluginState.activePageKey,
                      onSelectPluginPage: (pageKey) {
                        setState(() {
                          _ringOpen = false;
                          _zoomPopoverOpen = false;
                          _checkinEditing = false;
                        });
                        pluginCtrl.openPage(pageKey);
                      },
                      pluginButtons: pluginState.dockButtons,
                      onTapPluginButton: (entry) => unawaited(
                        _dispatchPluginAction(
                          entry.plugin,
                          entry.button.actionId,
                          entry.button.actionParams,
                          modalTitle: entry.button.modalTitle,
                          modalBody: entry.button.modalBody,
                        ),
                      ),
                      pluginCapsules: <ResolvedDockCapsule>[
                        for (final cap in pluginState.dockCapsules)
                          ResolvedDockCapsule(
                            entry: cap,
                            title: pluginCtrl.resolveTemplate(
                              cap.capsule.title,
                              plugin: cap.plugin,
                              db: hwState.db,
                              activeDate: hwState.activeDate,
                            ),
                            subtitle: pluginCtrl.resolveTemplate(
                              cap.capsule.subtitle,
                              plugin: cap.plugin,
                              db: hwState.db,
                              activeDate: hwState.activeDate,
                            ),
                          ),
                      ],
                      onTapPluginCapsule: (cap) {
                        final spec = cap.entry.capsule;
                        final action = spec.actionId;
                        if (action == null || action.isEmpty) return;
                        unawaited(
                          _dispatchPluginAction(
                            cap.entry.plugin,
                            action,
                            spec.actionParams,
                            modalTitle: spec.modalTitle,
                            modalBody: spec.modalBody,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrowserAccess extends ConsumerStatefulWidget {
  const _BrowserAccess();
  @override
  ConsumerState<_BrowserAccess> createState() => _AccessState();
}

class _AccessState extends ConsumerState<_BrowserAccess> {
  final code = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> authorize() async {
    if (busy) return;
    if (code.text.trim().isEmpty) {
      setState(() => error = '请输入班级授权码');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    final message = await ref
        .read(homeworkControllerProvider.notifier)
        .authorizeBrowser(code.text.trim());
    if (!mounted) return;
    if (message == null) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      busy = false;
      error = message;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      title: const Text('授权编辑作业'),
      content: SizedBox(
        width: 340,
        child: TextField(
          controller: code,
          autofocus: true,
          obscureText: true,
          enabled: !busy,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (_) => authorize(),
          decoration: InputDecoration(
            labelText: '班级授权码',
            errorText: error,
            helperText: '仅本次有效，刷新页面后恢复只读',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: busy ? null : authorize,
          child: Text(busy ? '正在验证…' : '确认授权'),
        ),
      ],
    ),
  );
}

class _LegacyCardReadabilityDialog extends StatelessWidget {
  const _LegacyCardReadabilityDialog({
    required this.findings,
    required this.onOpenStudio,
    required this.onAutoFixAll,
    required this.onDisableCheck,
  });

  final List<
    ({
      SubjectConfig subject,
      CardStyle style,
      BubbleThemeSpec? theme,
      CardReadabilityReport report,
    })
  >
  findings;
  final ValueChanged<SubjectConfig> onOpenStudio;
  final VoidCallback onAutoFixAll;
  final VoidCallback onDisableCheck;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final count = findings.length;
    return Dialog(
      key: const ValueKey('legacy-readability-dialog'),
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 472, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: t.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: t.outlineVariant.withValues(alpha: .45),
                      ),
                    ),
                    child: Icon(
                      Icons.contrast_rounded,
                      size: 22,
                      color: t.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          count == 1 ? '这张卡片在大屏上不够清晰' : '$count 张卡片在大屏上不够清晰',
                          style: TextStyle(
                            fontSize: 18,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                            color: t.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '文字和底色太接近，坐在后排可能看不清。点开某一张可以单独调整。',
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.45,
                            color: t.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: t.outlineVariant.withValues(alpha: .72),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: t.isDark ? .20 : .04,
                        ),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: count,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        thickness: 1,
                        indent: 72,
                        color: t.outlineVariant.withValues(alpha: .55),
                      ),
                      itemBuilder: (_, i) {
                        final item = findings[i];
                        return _ReadabilityFindingRow(
                          subject: item.subject,
                          report: item.report,
                          onTap: () => onOpenStudio(item.subject),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: t.outlineVariant.withValues(alpha: .48),
            ),
            ColoredBox(
              color: t.surfaceContainer.withValues(
                alpha: t.isDark ? .45 : .60,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 20, 16),
                child: Row(
                  children: [
                    TextButton(
                      key: const ValueKey('legacy-readability-disable-btn'),
                      onPressed: onDisableCheck,
                      style: TextButton.styleFrom(
                        foregroundColor: t.onSurfaceVariant,
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      child: const Text('不再提醒'),
                    ),
                    const Spacer(),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: t.onSurface,
                        side: BorderSide(
                          color: t.outlineVariant.withValues(alpha: .9),
                        ),
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                      ),
                      child: const Text('稍后'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      key: const ValueKey('legacy-readability-autofix-all-btn'),
                      onPressed: onAutoFixAll,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                      ),
                      child: Text(
                        count == 1 ? '自动修正' : '全部自动修正',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One finding: a swatch painted with the card's real background and text
/// colours, the subject, which part fails and the measured contrast.
class _ReadabilityFindingRow extends StatelessWidget {
  const _ReadabilityFindingRow({
    required this.subject,
    required this.report,
    required this.onTap,
  });

  final SubjectConfig subject;
  final CardReadabilityReport report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ZuoyetieTokens.of(context);
    final issue = report.issues.firstOrNull;
    final background = report.effectiveBackground.withValues(alpha: 1);
    final ink =
        issue?.foreground ??
        (background.computeLuminance() < .38
            ? Colors.white
            : const Color(0xff172620));
    final ratio = issue?.contrastRatio ?? report.minContrastRatio;
    final required = issue?.requiredRatio ?? 4.5;
    final severe = report.level == ReadabilityLevel.poor;
    final more = report.issues.length - 1;
    final detail = [
      issue?.label ?? '文字',
      '建议至少 ${required.toStringAsFixed(1)} : 1',
      if (more > 0) '另有 $more 处',
    ].join(' · ');

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: t.outlineVariant),
                ),
                child: Text(
                  'Aa',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
              ),
              const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: t.accent(subject),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                subject.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: t.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: t.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: severe
                      ? t.errorContainer
                      : t.tertiaryContainer.withValues(alpha: .85),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${ratio.toStringAsFixed(1)} : 1',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: severe ? t.onErrorContainer : t.onTertiaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: t.onSurfaceVariant.withValues(alpha: .8),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
