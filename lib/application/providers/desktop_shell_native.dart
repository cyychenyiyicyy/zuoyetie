// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:tray_manager/legacy.dart';
import 'package:window_manager/legacy.dart';

import '../../core/constants/app_constants.dart';
import 'ai_lab_controller.dart';
import 'homework_controller.dart';
import 'plugin_services.dart';
import 'plugin_controller.dart';
import '../../domain/entities/homework_db.dart';

class DesktopShellState {
  const DesktopShellState({
    this.isMiniMode = false,
    this.isMiniPinned = true,
    this.isFullScreen = false,
    this.isMaximized = false,
    this.autoStartEnabled = false,
    this.isDesktopSupported = false,
  });

  final bool isMiniMode;
  final bool isMiniPinned;
  final bool isFullScreen;
  final bool isMaximized;
  final bool autoStartEnabled;
  final bool isDesktopSupported;

  DesktopShellState copyWith({
    bool? isMiniMode,
    bool? isMiniPinned,
    bool? isFullScreen,
    bool? isMaximized,
    bool? autoStartEnabled,
    bool? isDesktopSupported,
  }) {
    return DesktopShellState(
      isMiniMode: isMiniMode ?? this.isMiniMode,
      isMiniPinned: isMiniPinned ?? this.isMiniPinned,
      isFullScreen: isFullScreen ?? this.isFullScreen,
      isMaximized: isMaximized ?? this.isMaximized,
      autoStartEnabled: autoStartEnabled ?? this.autoStartEnabled,
      isDesktopSupported: isDesktopSupported ?? this.isDesktopSupported,
    );
  }
}

final desktopShellControllerProvider =
    NotifierProvider<DesktopShellController, DesktopShellState>(
      DesktopShellController.new,
    );

/// Desktop shell controller managing:
/// - Single-window seamless morphing between Full Board Mode & Resizable Always-on-Top Mini Mode (U9)
/// - Cold-boot maximize workarea self-correction on Linux/X11/Wayland (U10)
/// - System Tray with right-click menu & hide-to-tray close behavior
/// - Foreground OS autostart (Linux XDG `.desktop` / Windows HKCU Run) (H21)
class DesktopShellController extends Notifier<DesktopShellState>
    with WindowListener, TrayListener {
  Rect? _savedNormalBounds;
  Rect? _savedMiniBounds;
  bool _savedWasMaximized = false;
  bool _savedFullscreen = false;
  Timer? _miniBoundsDebounce;
  bool _initialized = false;
  bool _shown = false;
  bool _applied = false;

  Size? _logicalDisplaySize() {
    try {
      final views = PlatformDispatcher.instance.views;
      if (views.isEmpty) return null;
      final display = views.first.display;
      final dpr = display.devicePixelRatio > 0 ? display.devicePixelRatio : 1.0;
      final w = display.size.width / dpr;
      final h = display.size.height / dpr;
      if (w >= 640 && h >= 480) return Size(w, h);
    } catch (_) {}
    return null;
  }

  Rect _clampRectToDisplay(Rect desired) {
    final screen = _logicalDisplaySize();
    if (screen == null) return desired;
    final w = desired.width.clamp(AppConstants.miniMinWidth, screen.width - 40);
    final h = desired.height.clamp(
      AppConstants.miniMinHeight,
      screen.height - 40,
    );
    final left = desired.left.clamp(
      8.0,
      (screen.width - w - 8.0).clamp(8.0, screen.width),
    );
    final top = desired.top.clamp(
      8.0,
      (screen.height - h - 8.0).clamp(8.0, screen.height),
    );
    return Rect.fromLTWH(left, top, w, h);
  }

  /// U10: Cold-boot maximize guard — waits for display workarea to settle and
  /// automatically self-corrects if a maximized window has corrupted dimensions
  /// exceeding ALL attached monitors, while NEVER interfering with dual-monitor
  /// maximization on secondary screens!
  Future<void> _safeMaximizeWithWorkareaGuard() async {
    await windowManager.maximize();
    // GTK watches the active monitor work area for the window lifetime.
    if (Platform.isLinux) return;
    for (final delayMs in const <int>[320, 850]) {
      unawaited(
        Future<void>.delayed(Duration(milliseconds: delayMs), () async {
          if (!ref.mounted || state.isMiniMode || state.isFullScreen) return;
          try {
            final displays =
                WidgetsBinding.instance.platformDispatcher.displays;
            double maxW = 0;
            double maxH = 0;
            for (final d in displays) {
              final dpr = d.devicePixelRatio > 0 ? d.devicePixelRatio : 1.0;
              final lw = d.size.width / dpr;
              final lh = d.size.height / dpr;
              if (lw > maxW) maxW = lw;
              if (lh > maxH) maxH = lh;
            }
            if (maxW < 640 || maxH < 480) {
              final fallback = _logicalDisplaySize();
              if (fallback == null) return;
              maxW = fallback.width;
              maxH = fallback.height;
            }
            final bounds = await windowManager.getBounds();
            final isMax = await windowManager.isMaximized();
            // Check width/height against largest attached display; never compare
            // left/right against primary screen so secondary-monitor maximize stays untouched!
            final oversized =
                bounds.width > maxW + 48 ||
                bounds.height > maxH + 48 ||
                bounds.left < -10000 ||
                bounds.top < -10000;
            if (oversized && isMax) {
              final primary = _logicalDisplaySize() ?? Size(maxW, maxH);
              await windowManager.unmaximize();
              await Future<void>.delayed(const Duration(milliseconds: 60));
              await windowManager.setBounds(
                Rect.fromLTWH(
                  0,
                  0,
                  primary.width.clamp(
                    AppConstants.minWindowWidth,
                    primary.width,
                  ),
                  primary.height.clamp(
                    AppConstants.minWindowHeight,
                    primary.height,
                  ),
                ),
              );
              await Future<void>.delayed(const Duration(milliseconds: 80));
              await windowManager.maximize();
            }
            if (ref.mounted) {
              state = state.copyWith(
                isMaximized: await windowManager.isMaximized(),
              );
            }
          } catch (_) {}
        }),
      );
    }
  }

  Future<void> _applyWindow(HomeworkState hw) async {
    if (_applied || !hw.loaded || !_shown || state.isMiniMode) return;
    _applied = true;
    try {
      // Wait briefly after show() so cold-boot X11/Wayland compositor finishes monitor setup (U10)
      await Future<void>.delayed(const Duration(milliseconds: 160));
      if (!ref.mounted || state.isMiniMode) return;
      final policy = hw.db.control.effectivePolicy;
      final startup = hw.db.control.isActive && policy.autoStart == true
          ? StartupWindow.values.firstWhere(
              (v) => v.name == policy.autoStartWindow,
              orElse: () => hw.db.prefs.startupWindow,
            )
          : hw.db.prefs.startupWindow;
      switch (startup) {
        case StartupWindow.normal:
          return;
        case StartupWindow.maximized:
          await _safeMaximizeWithWorkareaGuard();
        case StartupWindow.fullscreen:
          await windowManager.setFullScreen(true);
      }
      if (ref.mounted) {
        state = state.copyWith(
          isMaximized: await windowManager.isMaximized(),
          isFullScreen: await windowManager.isFullScreen(),
        );
      }
    } catch (_) {
      /* A desktop may deny window state changes. */
    }
  }

  Future<void> _showMain() async {
    await windowManager.show();
    _shown = true;
    await _applyWindow(ref.read(homeworkControllerProvider));
    await windowManager.focus();
  }

  bool get _safeMode =>
      Platform.isLinux && Platform.environment['ZUOYETIE_SAFE_MODE'] == '1';

  bool get _isDesktop =>
      !_safeMode &&
      (Platform.isLinux || Platform.isWindows || Platform.isMacOS);

  @override
  DesktopShellState build() {
    ref.onDispose(() {
      _miniBoundsDebounce?.cancel();
      if (_initialized && _isDesktop) {
        windowManager.removeListener(this);
        trayManager.removeListener(this);
      }
    });
    return DesktopShellState(isDesktopSupported: _isDesktop);
  }

  Future<void> initialize({bool startInBackground = false}) async {
    if (_safeMode) {
      state = state.copyWith(autoStartEnabled: await _readOsAutoStart());
      return;
    }
    if (_initialized || !_isDesktop) return;
    _initialized = true;

    try {
      await windowManager.ensureInitialized();
      windowManager.addListener(this);
      await windowManager.setPreventClose(true);
      await windowManager.setTitle(AppConstants.appName);
      await windowManager.setTitleBarStyle(
        TitleBarStyle.hidden,
        windowButtonVisibility: false,
      );
      await windowManager.setMinimumSize(
        const Size(AppConstants.minWindowWidth, AppConstants.minWindowHeight),
      );
      ref.listen(
        homeworkControllerProvider,
        (_, hw) => unawaited(_applyWindow(hw)),
      );
      if (!startInBackground) await _showMain();
      final maximized = await windowManager.isMaximized();
      state = state.copyWith(isMaximized: maximized);
    } catch (_) {
      // Headless / test environment fallback
    }

    await _initTray();
    final autoStart = await _readOsAutoStart();
    if (startInBackground && _migratedBackgroundEntry) await _showMain();
    state = state.copyWith(autoStartEnabled: autoStart);
  }

  Future<void> _initTray() async {
    try {
      trayManager.addListener(this);
      final iconPath = Platform.isWindows
          ? 'assets/icons/tray.ico'
          : 'assets/icons/tray24.png';
      await trayManager.setIcon(iconPath);
      await trayManager.setToolTip(AppConstants.appName);
      await _refreshTrayMenu();
    } catch (_) {
      // Tray optional if desktop panel lacks SNI support
    }
  }

  Future<void> _refreshTrayMenu() async {
    if (_safeMode) return;
    try {
      final aiRunning = ref.read(aiLabControllerProvider).isRunning;
      final menu = Menu(
        items: <MenuItem>[
          MenuItem(key: 'show', label: '打开 ${AppConstants.appName}'),
          MenuItem.separator(),
          MenuItem(key: 'mini', label: state.isMiniMode ? '还原大屏看板' : '切换小窗置顶'),
          MenuItem(
            key: 'ai_lab',
            label: aiRunning ? '停止 AI 后台监听' : '开启 AI 后台监听',
          ),
          MenuItem(key: 'open_data', label: '打开数据目录'),
          MenuItem.separator(),
          MenuItem(key: 'quit', label: '彻底退出'),
        ],
      );
      await trayManager.setContextMenu(menu);
    } catch (_) {
      // ignore
    }
  }

  /// U9: Smoothly morphs the single native window between Full Board and
  /// Resizable Always-on-Top Compact Mini Mode (unmaximizing FIRST on Linux/GTK3,
  /// remembering last mini size & position, and restoring maximized state on exit).
  Future<void> toggleMiniMode() async {
    final enterMini = !state.isMiniMode;
    final hwState = ref.read(homeworkControllerProvider);
    final prefs = hwState.db.prefs;

    if (_isDesktop) {
      try {
        if (enterMini) {
          _savedFullscreen = await windowManager.isFullScreen();
          if (_savedFullscreen) {
            await windowManager.setFullScreen(false);
            await Future<void>.delayed(const Duration(milliseconds: 60));
          }
          _savedWasMaximized = await windowManager.isMaximized();
          if (_savedWasMaximized) {
            // CRITICAL on Linux GTK3/X11: MUST unmaximize before setBounds/setSize!
            await windowManager.unmaximize();
            await Future<void>.delayed(const Duration(milliseconds: 70));
          } else {
            _savedNormalBounds = await windowManager.getBounds();
          }
          await windowManager.setResizable(true);
          await windowManager.setMinimumSize(
            const Size(AppConstants.miniMinWidth, AppConstants.miniMinHeight),
          );
          await windowManager.setTitleBarStyle(
            TitleBarStyle.hidden,
            windowButtonVisibility: false,
          );
          final screen = _logicalDisplaySize();
          final persistedMini =
              (prefs.miniX != null &&
                  prefs.miniY != null &&
                  prefs.miniWidth != null &&
                  prefs.miniHeight != null)
              ? Rect.fromLTWH(
                  prefs.miniX!,
                  prefs.miniY!,
                  prefs.miniWidth!,
                  prefs.miniHeight!,
                )
              : null;
          final defaultMini = Rect.fromLTWH(
            screen != null
                ? (screen.width - AppConstants.miniDefaultWidth - 28).clamp(
                    24.0,
                    screen.width,
                  )
                : 1040,
            88,
            AppConstants.miniDefaultWidth,
            AppConstants.miniDefaultHeight,
          );
          final target = _clampRectToDisplay(
            _savedMiniBounds ?? persistedMini ?? defaultMini,
          );
          await windowManager.setSize(target.size);
          await windowManager.setBounds(target);
          await windowManager.setAlwaysOnTop(prefs.miniAlwaysOnTop);
        } else {
          final latestMini = await windowManager.getBounds();
          _savedMiniBounds = latestMini;
          unawaited(
            ref
                .read(homeworkControllerProvider.notifier)
                .saveMiniBounds(
                  latestMini.left,
                  latestMini.top,
                  latestMini.width,
                  latestMini.height,
                ),
          );
          await windowManager.setAlwaysOnTop(false);
          await windowManager.setResizable(true);
          await windowManager.setTitleBarStyle(
            TitleBarStyle.hidden,
            windowButtonVisibility: false,
          );
          await windowManager.setMinimumSize(
            const Size(
              AppConstants.minWindowWidth,
              AppConstants.minWindowHeight,
            ),
          );
          if (_savedNormalBounds != null) {
            await windowManager.setBounds(_savedNormalBounds!);
          } else {
            await windowManager.setSize(
              const Size(
                AppConstants.defaultWindowWidth,
                AppConstants.defaultWindowHeight,
              ),
            );
            await windowManager.center();
          }
          if (_savedWasMaximized) {
            await Future<void>.delayed(const Duration(milliseconds: 60));
            await _safeMaximizeWithWorkareaGuard();
          }
          if (_savedFullscreen) await windowManager.setFullScreen(true);
        }
      } catch (_) {
        // Allow pure UI fallback in test or restricted desktop environments
      }
    }

    state = state.copyWith(
      isMiniMode: enterMini,
      isMiniPinned: enterMini ? prefs.miniAlwaysOnTop : state.isMiniPinned,
      isFullScreen: enterMini ? false : _savedFullscreen,
      isMaximized: enterMini ? false : _savedWasMaximized,
    );
    await _refreshTrayMenu();
  }

  void _scheduleMiniBoundsSave() {
    if (!_isDesktop || !state.isMiniMode) return;
    _miniBoundsDebounce?.cancel();
    _miniBoundsDebounce = Timer(const Duration(milliseconds: 380), () async {
      if (!ref.mounted || !state.isMiniMode) return;
      try {
        final b = await windowManager.getBounds();
        if (b.width >= AppConstants.miniMinWidth &&
            b.height >= AppConstants.miniMinHeight) {
          _savedMiniBounds = b;
          await ref
              .read(homeworkControllerProvider.notifier)
              .saveMiniBounds(b.left, b.top, b.width, b.height);
        }
      } catch (_) {}
    });
  }

  Future<void> toggleMiniPin() async {
    final nextPin = !state.isMiniPinned;
    state = state.copyWith(isMiniPinned: nextPin);
    if (_isDesktop && state.isMiniMode) {
      try {
        await windowManager.setAlwaysOnTop(nextPin);
      } catch (_) {}
    }
  }

  Future<void> toggleFullScreen() async {
    if (_safeMode || state.isMiniMode) return;
    final next = !state.isFullScreen;
    if (_isDesktop) {
      try {
        await windowManager.setFullScreen(next);
      } catch (_) {}
    }
    state = state.copyWith(isFullScreen: next);
  }

  Future<void> minimizeWindow() async {
    if (_isDesktop) {
      try {
        await windowManager.minimize();
      } catch (_) {}
    }
  }

  Future<void> toggleMaximize() async {
    if (state.isMiniMode) return;
    if (state.isFullScreen) {
      await toggleFullScreen();
      return;
    }
    if (_isDesktop) {
      try {
        final currentlyMax = await windowManager.isMaximized();
        if (currentlyMax) {
          await windowManager.unmaximize();
        } else {
          await _safeMaximizeWithWorkareaGuard();
        }
        state = state.copyWith(isMaximized: !currentlyMax);
        return;
      } catch (_) {}
    }
    state = state.copyWith(isMaximized: !state.isMaximized);
  }

  Future<void> quitForInstall() async {
    if (ref.read(aiLabControllerProvider).isRunning) {
      await ref.read(aiLabControllerProvider.notifier).stop();
    }
    await ref.read(homeworkControllerProvider.notifier).flushPendingWrites();
    await ref.read(pluginServicesProvider.notifier).shutdown();
    try {
      await ref.read(pluginControllerProvider.notifier).flushWrites();
    } catch (_) {}
    if (_safeMode) exit(0);
    try {
      await trayManager.destroy();
    } catch (_) {}
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }

  Future<void> closeWindow() async {
    if (_isDesktop) {
      try {
        await windowManager.close();
      } catch (_) {}
    }
  }

  Future<void> startWindowDrag() async {
    if (_isDesktop) {
      try {
        await windowManager.startDragging();
      } catch (_) {}
    }
  }

  Future<void> openDataDirectory() async {
    final dir = await ref
        .read(homeworkRepositoryProvider)
        .getDataDirectoryPath();
    try {
      if (Platform.isWindows) {
        await Process.start('explorer.exe', <String>[dir]);
      } else if (Platform.isLinux) {
        await Process.start('xdg-open', <String>[dir]);
      } else if (Platform.isMacOS) {
        await Process.start('open', <String>[dir]);
      }
    } catch (_) {}
  }

  /// H21: Configures FOREGROUND OS login autostart (NO `--background` flag so
  /// classroom boards appear maximized/fullscreen immediately after morning boot!).
  Future<void> setOsAutoStart(bool enabled) async {
    try {
      if (Platform.isLinux) {
        final xdg =
            Platform.environment['XDG_CONFIG_HOME'] ??
            p.join(Platform.environment['HOME'] ?? '', '.config');
        final autostartDir = Directory(p.join(xdg, 'autostart'));
        final desktopFile = File(p.join(autostartDir.path, 'zuoyetie.desktop'));
        if (enabled) {
          await autostartDir.create(recursive: true);
          final binary = Platform.resolvedExecutable;
          final exe = p.basename(binary) == 'zuoyetie.bin'
              ? p.join(p.dirname(binary), 'zuoyetie')
              : binary;
          await desktopFile.writeAsString(
            '[Desktop Entry]\n'
            'Type=Application\n'
            'Name=作业帖\n'
            'Comment=教室大屏每日作业看板\n'
            'Exec="$exe"\n'
            'Terminal=false\n'
            'X-GNOME-Autostart-enabled=true\n',
            flush: true,
          );
        } else if (await desktopFile.exists()) {
          await desktopFile.delete();
        }
      } else if (Platform.isWindows) {
        final exe = Platform.resolvedExecutable;
        if (enabled) {
          await Process.run('reg', <String>[
            'add',
            r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
            '/v',
            'Zuoyetie',
            '/t',
            'REG_SZ',
            '/d',
            '"$exe"',
            '/f',
          ]);
        } else {
          await Process.run('reg', <String>[
            'delete',
            r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
            '/v',
            'Zuoyetie',
            '/f',
          ]);
        }
      }
      state = state.copyWith(autoStartEnabled: enabled);
      await ref
          .read(homeworkControllerProvider.notifier)
          .setAutoStartPref(enabled);
    } catch (_) {
      // ignore on sandbox/non-desktop
    }
  }

  bool _migratedBackgroundEntry = false;
  Future<bool> _readOsAutoStart() async {
    try {
      if (Platform.isLinux) {
        final xdg =
            Platform.environment['XDG_CONFIG_HOME'] ??
            p.join(Platform.environment['HOME'] ?? '', '.config');
        final entry = File(p.join(xdg, 'autostart', 'zuoyetie.desktop'));
        if (!await entry.exists()) return false;
        final contents = await entry.readAsString();
        if (contents.contains('--background')) {
          _migratedBackgroundEntry = true;
          await entry.writeAsString(
            contents.replaceAll('--background', ''),
            flush: true,
          );
        }
        return true;
      }
      if (Platform.isWindows) {
        final r = await Process.run('reg', <String>[
          'query',
          r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
          '/v',
          'Zuoyetie',
        ]);
        if (r.exitCode == 0 && r.stdout.toString().contains('--background')) {
          _migratedBackgroundEntry = true;
          await setOsAutoStart(true);
        }
        return r.exitCode == 0;
      }
    } catch (_) {}
    return false;
  }

  // --- WindowListener & TrayListener callbacks ---

  @override
  void onWindowClose() {
    // Closing main window hides to system tray instead of killing background AI Lab
    unawaited(windowManager.hide());
  }

  @override
  void onWindowResized() {
    _scheduleMiniBoundsSave();
  }

  @override
  void onWindowMoved() {
    _scheduleMiniBoundsSave();
  }

  @override
  void onWindowMaximize() {
    state = state.copyWith(isMaximized: true);
  }

  @override
  void onWindowUnmaximize() {
    state = state.copyWith(isMaximized: false);
  }

  @override
  void onWindowEnterFullScreen() {
    state = state.copyWith(isFullScreen: true);
  }

  @override
  void onWindowLeaveFullScreen() {
    state = state.copyWith(isFullScreen: false);
  }

  @override
  void onTrayIconMouseDown() {
    unawaited(_showMain());
  }

  @override
  void onTrayIconRightMouseDown() {
    unawaited(_refreshTrayMenu().then((_) => trayManager.popUpContextMenu()));
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show':
        unawaited(_showMain());
      case 'mini':
        unawaited(toggleMiniMode());
        unawaited(windowManager.show());
      case 'ai_lab':
        final ctrl = ref.read(aiLabControllerProvider.notifier);
        final running = ref.read(aiLabControllerProvider).isRunning;
        unawaited(running ? ctrl.stop() : ctrl.start());
      case 'open_data':
        unawaited(openDataDirectory());
      case 'quit':
        unawaited(quitForInstall());
    }
  }
}
