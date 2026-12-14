// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:tray_manager/legacy.dart';
import 'package:window_manager/legacy.dart';

import '../../core/constants/app_constants.dart';
import 'ai_lab_controller.dart';
import 'homework_controller.dart';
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
/// - Single-window seamless morphing between Full Board Mode & Always-on-Top Mini Mode
///   (zero multi-window crash risk on Linux / GTK3!)
/// - System Tray with right-click menu & hide-to-tray close behavior
/// - Fullscreen toggle & OS autostart (Linux XDG `.desktop` / Windows HKCU Run)
class DesktopShellController extends Notifier<DesktopShellState>
    with WindowListener, TrayListener {
  Rect? _savedNormalBounds;
  Rect? _savedMiniBounds;
  bool _initialized = false;
  bool _shown = false;
  bool _applied = false;

  Future<void> _applyWindow(HomeworkState hw) async {
    if (_applied || !hw.loaded || !_shown || state.isMiniMode) return;
    _applied = true;
    try {
      switch (hw.db.prefs.startupWindow) {
        case StartupWindow.normal:
          return;
        case StartupWindow.maximized:
          await windowManager.maximize();
        case StartupWindow.fullscreen:
          await windowManager.setFullScreen(true);
      }
      state = state.copyWith(
        isMaximized: await windowManager.isMaximized(),
        isFullScreen: await windowManager.isFullScreen(),
      );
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
      !_safeMode && (Platform.isLinux || Platform.isWindows || Platform.isMacOS);

  @override
  DesktopShellState build() {
    ref.onDispose(() {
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

  /// Smoothly morphs the single native window between Full Board and Compact Mini Mode.
  Future<void> toggleMiniMode() async {
    final enterMini = !state.isMiniMode;
    if (_isDesktop) {
      try {
        if (enterMini) {
          if (state.isFullScreen) {
            await windowManager.setFullScreen(false);
          }
          _savedNormalBounds = await windowManager.getBounds();
          await windowManager.setMinimumSize(
            const Size(AppConstants.miniMinWidth, AppConstants.miniMinHeight),
          );
          await windowManager.setTitleBarStyle(
            TitleBarStyle.hidden,
            windowButtonVisibility: false,
          );
          await windowManager.setAlwaysOnTop(state.isMiniPinned);
          final target =
              _savedMiniBounds ??
              const Rect.fromLTWH(
                1040,
                120,
                AppConstants.miniDefaultWidth,
                AppConstants.miniDefaultHeight,
              );
          await windowManager.setBounds(target);
        } else {
          _savedMiniBounds = await windowManager.getBounds();
          await windowManager.setAlwaysOnTop(false);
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
        }
      } catch (_) {
        // Allow pure UI fallback in test or restricted desktop environments
      }
    }

    state = state.copyWith(
      isMiniMode: enterMini,
      isFullScreen: enterMini ? false : state.isFullScreen,
    );
    await _refreshTrayMenu();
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
          await windowManager.maximize();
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

  /// Configures OS login autostart with `--background` flag.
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
            'Exec="$exe" --background\n'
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
            '"$exe" --background',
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
    } catch (_) {
      // ignore on sandbox/non-desktop
    }
  }

  Future<bool> _readOsAutoStart() async {
    try {
      if (Platform.isLinux) {
        final xdg =
            Platform.environment['XDG_CONFIG_HOME'] ??
            p.join(Platform.environment['HOME'] ?? '', '.config');
        return await File(p.join(xdg, 'autostart', 'zuoyetie.desktop'))
            .exists();
      }
      if (Platform.isWindows) {
        final r = await Process.run('reg', <String>[
          'query',
          r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
          '/v',
          'Zuoyetie',
        ]);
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
        unawaited(windowManager.setPreventClose(false));
        unawaited(windowManager.destroy());
    }
  }
}
