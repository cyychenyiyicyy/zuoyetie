import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/repositories/theme_pack_store.dart';
import 'data/update_handoff.dart';

import 'package:flutter/services.dart' show HardwareKeyboard, rootBundle;

import 'core/theme/theme_pack.dart';

import 'application/providers/homework_controller.dart';
import 'application/providers/device_usage.dart';
import 'data/repositories/local_homework_repository.dart';
import 'application/providers/desktop_shell_controller.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  // Keep decoded card textures & built-in stickers warm across dialog opens.
  PaintingBinding.instance.imageCache
    ..maximumSize = 250
    ..maximumSizeBytes = 128 << 20;
  final startInBackground = args.contains('--background');

  await ThemePack.loadBundled(rootBundle);
  final repo = LocalHomeworkRepository();
  final dataDirectory = await repo.getDataDirectoryPath();
  final device = await DeviceUsage.open(dataDirectory);
  final themes = ThemePackStore(dataDirectory);
  final installed = await themes.load();
  device.record(UsageEvent.launch);
  final container = ProviderContainer(
    overrides: [
      homeworkRepositoryProvider.overrideWithValue(repo),
      themeStoreProvider.overrideWithValue(themes),
      initialThemesProvider.overrideWithValue(installed),
      deviceUsageProvider.overrideWithValue(device),
    ],
  );
  await container
      .read(desktopShellControllerProvider.notifier)
      .initialize(startInBackground: startInBackground);

  HardwareKeyboard.instance.addHandler((_) {
    recordBoardInput();
    return false;
  });
  runApp(
    Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => recordBoardInput(),
      onPointerSignal: (_) => recordBoardInput(),
      child: UncontrolledProviderScope(
        container: container,
        child: const ZuoyetieApp(),
      ),
    ),
  );
}
