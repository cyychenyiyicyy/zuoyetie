import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'application/providers/homework_controller.dart';
import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'presentation/screens/main_board_screen.dart';
import 'presentation/widgets/splash/zuoyetie_splash_overlay.dart';

/// Root MaterialApp configured for Flutter 3.50+ (`material_ui`) with Chinese
/// localization, live theme switching, and the
/// Zuoyetie 2.0 startup splash animation bound to real DB loading.
class ZuoyetieApp extends ConsumerStatefulWidget {
  const ZuoyetieApp({
    super.key,
    this.enableSplash = true,
    this.overlayBuilder,
  });

  final bool enableSplash;
  final WidgetBuilder? overlayBuilder;

  @override
  ConsumerState<ZuoyetieApp> createState() => _ZuoyetieAppState();
}

class _ZuoyetieAppState extends ConsumerState<ZuoyetieApp> {
  bool _splashDone = false;

  @override
  Widget build(BuildContext context) {
    final themeId = ref.watch(
      homeworkControllerProvider.select((s) => s.db.prefs.theme),
    );
    final loaded = ref.watch(
      homeworkControllerProvider.select((s) => s.loaded),
    );

    final server = ref.watch(
      homeworkControllerProvider.select((s) {
        final db = s.db;
        if (db.control.isActive) return db.control.normalizedServerUrl;
        if (db.sync.enabled && db.sync.mode == 'server') {
          return db.sync.serverUrl;
        }
        return '';
      }),
    );

    final packs = ref.watch(themeLibraryProvider);
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const <Locale>[Locale('zh', 'CN'), Locale('en', 'US')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.forPack(
        packs.firstWhere((p) => p.id == themeId, orElse: () => packs.first),
      ),
      home: Builder(
        builder: (homeCtx) => Stack(
          fit: StackFit.expand,
          children: <Widget>[
            const MainBoardScreen(),
            if (widget.overlayBuilder != null) widget.overlayBuilder!(homeCtx),
            if (widget.enableSplash && !_splashDone)
              ZuoyetieSplashOverlay(
                isReady: loaded,
                imageUrl: server.isEmpty
                    ? ''
                    : '${server.replaceFirst(RegExp(r'/+$'), '')}/api/v1/public/splash',
                onFinished: () {
                  if (mounted) setState(() => _splashDone = true);
                },
              ),
          ],
        ),
      ),
    );
  }
}
