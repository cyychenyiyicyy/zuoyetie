import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'application/providers/homework_controller.dart';
import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'presentation/screens/main_board_screen.dart';

/// Root MaterialApp configured for Flutter 3.50+ (`material_ui`) with Chinese
/// localization and live theme switching (Winter / Light / Dark).
class ZuoyetieApp extends ConsumerWidget {
  const ZuoyetieApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeId = ref.watch(
      homeworkControllerProvider.select((s) => s.db.prefs.theme),
    );

    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const <Locale>[
        Locale('zh', 'CN'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.build(themeId),
      home: const MainBoardScreen(),
    );
  }
}
