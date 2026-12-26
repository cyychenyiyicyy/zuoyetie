import 'dart:js_interop';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web/web.dart' as web;

class DesktopShellState {
  const DesktopShellState(this.isFullScreen);
  final bool isFullScreen;
  bool get isMaximized => false;
  bool get isMiniMode => false;
  bool get isMiniPinned => false;
  bool get autoStartEnabled => false;
  bool get isDesktopSupported => false;
}

final desktopShellControllerProvider =
    NotifierProvider<DesktopShellController, DesktopShellState>(
      DesktopShellController.new,
    );

class DesktopShellController extends Notifier<DesktopShellState> {
  @override
  DesktopShellState build() {
    final doc = web.document;
    final onChange = ((web.Event _) {
      state = DesktopShellState(doc.fullscreenElement != null);
    }).toJS;
    doc.addEventListener('fullscreenchange', onChange);
    ref.onDispose(() => doc.removeEventListener('fullscreenchange', onChange));
    return DesktopShellState(doc.fullscreenElement != null);
  }

  Future<void> toggleFullScreen() async {
    try {
      if (web.document.fullscreenElement == null) {
        await web.document.documentElement!.requestFullscreen().toDart;
      } else {
        await web.document.exitFullscreen().toDart;
      }
    } catch (_) {
      // Browser fullscreen may be restricted by user gesture policy.
    }
  }

  Future<void> toggleMaximize() => toggleFullScreen();
  Future<void> toggleMiniPin() async {}
  Future<void> toggleMiniMode() async {}
  Future<void> minimizeWindow() async {}
  Future<void> startWindowDrag() async {}
  Future<void> closeWindow() async {}
  Future<void> openDataDirectory() async {}
  Future<void> setOsAutoStart(bool value) async {}
  Future<void> quitForInstall() async {}
  Future<void> initialize({bool startInBackground = false}) async {}
}
