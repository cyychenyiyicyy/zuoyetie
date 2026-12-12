import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'application/providers/homework_controller.dart';
import 'application/providers/device_usage.dart';
import 'data/repositories/local_homework_repository.dart';
import 'application/providers/desktop_shell_controller.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final startInBackground = args.contains('--background');

  final repo = LocalHomeworkRepository();
  final device = await DeviceUsage.open(await repo.getDataDirectoryPath());
  device.record(UsageEvent.launch);
  final container = ProviderContainer(
    overrides: [
      homeworkRepositoryProvider.overrideWithValue(repo),
      deviceUsageProvider.overrideWithValue(device),
    ],
  );
  await container
      .read(desktopShellControllerProvider.notifier)
      .initialize(startInBackground: startInBackground);

  runApp(
    UncontrolledProviderScope(container: container, child: const ZuoyetieApp()),
  );
}
