import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/zuoyetie_tokens.dart';

OverlayEntry? _activeToastEntry;

void _dismissActiveToast() {
  final entry = _activeToastEntry;
  _activeToastEntry = null;
  if (entry != null && entry.mounted) {
    entry.remove();
  }
}

/// Displays a width-adaptive floating toast pill centered above the bottom dock.
///
/// U11: Renders into `Overlay.maybeOf(context, rootOverlay: true)` so every
/// success/error toast ALWAYS floats ABOVE AlertDialogs and modal barriers!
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
  final t = ZuoyetieTokens.of(context);
  final bg = isError ? t.errorContainer : t.inverseSurface;
  final fg = isError ? t.onErrorContainer : t.inverseOnSurface;
  final actionFg = isError
      ? t.error
      : (t.isDark ? t.primary : const Color(0xFF7AD9A3));

  final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
  if (rootOverlay != null) {
    if (clearExisting) {
      _dismissActiveToast();
    }
    late final OverlayEntry entry;
    void removeThisEntry() {
      if (identical(_activeToastEntry, entry)) {
        _activeToastEntry = null;
      }
      if (entry.mounted) {
        entry.remove();
      }
    }

    entry = OverlayEntry(
      builder: (_) => Positioned(
        left: 20,
        right: 20,
        bottom: AppConstants.dockHeight + 24,
        child: IgnorePointer(
          ignoring: actionLabel == null,
          child: Center(
            heightFactor: 1,
            child: _OverlayToastHost(
              duration: duration,
              onAutoDismiss: removeThisEntry,
              onDisposeEntry: () {
                if (identical(_activeToastEntry, entry)) {
                  _activeToastEntry = null;
                }
              },
              child: _ToastPill(
                message: message,
                bg: bg,
                fg: fg,
                actionFg: actionFg,
                isDark: t.isDark,
                isError: isError,
                errorColor: t.error,
                outlineVariant: t.outlineVariant,
                icon: icon,
                actionLabel: actionLabel,
                onAction: onAction == null
                    ? null
                    : () {
                        removeThisEntry();
                        onAction();
                      },
              ),
            ),
          ),
        ),
      ),
    );
    _activeToastEntry = entry;
    rootOverlay.insert(entry);
    return;
  }

  // Fallback for minimal widget trees without a root Overlay
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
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
        child: _ToastPill(
          message: message,
          bg: bg,
          fg: fg,
          actionFg: actionFg,
          isDark: t.isDark,
          isError: isError,
          errorColor: t.error,
          outlineVariant: t.outlineVariant,
          icon: icon,
          actionLabel: actionLabel,
          onAction: onAction == null
              ? null
              : () {
                  messenger.hideCurrentSnackBar();
                  onAction();
                },
        ),
      ),
    ),
  );
}

class _OverlayToastHost extends StatefulWidget {
  const _OverlayToastHost({
    required this.duration,
    required this.onAutoDismiss,
    required this.onDisposeEntry,
    required this.child,
  });

  final Duration duration;
  final VoidCallback onAutoDismiss;
  final VoidCallback onDisposeEntry;
  final Widget child;

  @override
  State<_OverlayToastHost> createState() => _OverlayToastHostState();
}

class _OverlayToastHostState extends State<_OverlayToastHost> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duration, () {
      if (mounted) {
        widget.onAutoDismiss();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    widget.onDisposeEntry();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _ToastPill extends StatelessWidget {
  const _ToastPill({
    required this.message,
    required this.bg,
    required this.fg,
    required this.actionFg,
    required this.isDark,
    required this.isError,
    required this.errorColor,
    required this.outlineVariant,
    this.icon,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final Color bg;
  final Color fg;
  final Color actionFg;
  final bool isDark;
  final bool isError;
  final Color errorColor;
  final Color outlineVariant;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 540),
      child: Material(
        key: const ValueKey('adaptive-snackbar-pill'),
        color: bg,
        elevation: 8,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.52 : 0.24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isError
                ? errorColor.withValues(alpha: 0.38)
                : outlineVariant.withValues(alpha: isDark ? 0.25 : 0.14),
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
                  onPressed: onAction,
                  child: Text(
                    actionLabel!,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
