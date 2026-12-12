import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'application/providers/desktop_shell_controller.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final startInBackground = args.contains('--background');

  final container = ProviderContainer();
  await container
      .read(desktopShellControllerProvider.notifier)
      .initialize(startInBackground: startInBackground);

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const ZuoyetieApp(),
    ),
  );
}
