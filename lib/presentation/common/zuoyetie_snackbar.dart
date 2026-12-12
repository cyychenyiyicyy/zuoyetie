import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/zuoyetie_tokens.dart';

/// Displays a width-adaptive floating toast pill centered above the bottom dock.
///
/// Instead of stretching across the entire desktop viewport width, the toast
/// wraps tightly around its message and optional action button (capped at a
/// comfortable max width so long paths still wrap cleanly).
void showZuoyetieSnackBar(
  BuildContext context,
  String message, {
  Duration duration = const Duration(seconds: 3),
  String? actionLabel,
  VoidCallback? onAction,
  IconData? icon,
  bool isError = false,
  bool clearExisting = true,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final t = ZuoyetieTokens.of(context);
  final bg = isError ? t.errorContainer : t.inverseSurface;
  final fg = isError ? t.onErrorContainer : t.inverseOnSurface;
  final actionFg = isError
      ? t.error
      : (t.isDark ? t.primary : const Color(0xFF7AD9A3));

  if (clearExisting) {
    messenger.hideCurrentSnackBar();
  }

  messenger.showSnackBar(
    SnackBar(
      duration: duration,
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.transparent,
      elevation: 0,
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.fromLTRB(
        20,
        0,
        20,
        AppConstants.dockHeight + 24,
      ),
      content: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Material(
            key: const ValueKey('adaptive-snackbar-pill'),
            color: bg,
            elevation: 6,
            shadowColor: Colors.black.withValues(alpha: t.isDark ? 0.48 : 0.20),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: isError
                    ? t.error.withValues(alpha: 0.32)
                    : t.outlineVariant.withValues(alpha: t.isDark ? 0.25 : 0.14),
              ),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                11,
                actionLabel != null ? 8 : 16,
                11,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (icon != null) ...<Widget>[
                    Icon(icon, size: 18, color: fg),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      message,
                      style: TextStyle(
                        color: fg,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        height: 1.3,
                      ),
                    ),
                  ),
                  if (actionLabel != null && onAction != null) ...<Widget>[
                    const SizedBox(width: 10),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: actionFg,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        messenger.hideCurrentSnackBar();
                        onAction();
                      },
                      child: Text(
                        actionLabel,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
