import 'package:material_ui/material_ui.dart';

import '../../core/theme/zuoyetie_tokens.dart';

/// Opens a modal dialog over the live homework board with a crisp translucent
/// scrim backdrop (never full-screen opaque and zero full-screen blur so
/// software-rendered Linux/UOS and Windows stay smooth at 60fps+).
Future<T?> showZuoyetieDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final t = ZuoyetieTokens.of(context);
  final barrierColor = t.isDark
      ? t.scrim
      : const Color.fromRGBO(14, 40, 30, 0.34);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: '关闭弹窗',
    barrierColor: barrierColor,
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return RepaintBoundary(child: Builder(builder: builder));
    },
    transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
      if (animation.status == AnimationStatus.completed) {
        return child;
      }
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

Future<bool> confirmAction(
  BuildContext context,
  String title,
  String message,
  String action,
) async {
  return await showZuoyetieDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;
}
