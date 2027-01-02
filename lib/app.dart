import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mortise/mortise.dart';

import 'application/providers/homework_controller.dart';
import 'application/providers/mortise_extension_host.dart';
import 'application/providers/plugin_controller.dart';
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
    final reduceMotion = ref.watch(
      homeworkControllerProvider.select((s) => s.db.prefs.reduceMotion),
    );
    final showSplashPref = ref.watch(
      homeworkControllerProvider.select((s) => s.db.prefs.showSplashAnimation),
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
    final mortiseHost = ref.watch(mortiseHostProvider);
    final skin = ref.watch(
      pluginControllerProvider.select(
        (state) =>
            state.activeExtensions.map((p) => p.extension!.theme).nonNulls.firstOrNull,
      ),
    );
    final shouldShowSplash =
        widget.enableSplash && showSplashPref && !_splashDone;
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const <Locale>[Locale('zh', 'CN'), Locale('en', 'US')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.forPack(
        mortiseHost.themePack ??
            skin ??
            packs.firstWhere((p) => p.id == themeId, orElse: () => packs.first),
      ),
      builder: (ctx, child) {
        if (!reduceMotion || child == null) {
          return child ?? const SizedBox.shrink();
        }
        final mq = MediaQuery.of(ctx);
        return MediaQuery(
          data: mq.copyWith(disableAnimations: true),
          child: child,
        );
      },
      home: MortiseScope(
        kernel: mortiseHost.kernel,
        child: Builder(
          builder: (homeCtx) => Stack(
            fit: StackFit.expand,
            children: <Widget>[
              const MainBoardScreen(),
              if (widget.overlayBuilder != null) widget.overlayBuilder!(homeCtx),
              if (shouldShowSplash)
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
      ),
    );
  }
}
