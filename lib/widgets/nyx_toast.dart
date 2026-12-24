import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// A pink-accented toast that dismisses itself once its bottom line finishes
/// draining -- the line IS the countdown, not just decoration. A real
/// widget (not a one-off function) so its look can be tweaked in one place;
/// [NyxToast.show] is what call sites actually use to fire one.
class NyxToast extends StatefulWidget {
  final String message;
  final IconData icon;
  final Duration duration;
  final VoidCallback onDismissed;

  /// Optional way back ("Undo") for actions that take effect immediately.
  final String? actionLabel;
  final VoidCallback? onAction;

  const NyxToast({
    super.key,
    required this.message,
    required this.onDismissed,
    this.icon = Icons.check_circle_outline,
    this.duration = const Duration(seconds: 2),
    this.actionLabel,
    this.onAction,
  });

  static OverlayEntry? _active;

  /// Shows a toast anchored near the top of the screen, for [duration]
  /// (default 2s). Replaces any toast already showing rather than stacking.
  static void show(
    BuildContext context,
    String message, {
    IconData icon = Icons.check_circle_outline,
    Duration duration = const Duration(seconds: 2),
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    _active?.remove();
    _active = null;

    final overlay = Overlay.of(context, rootOverlay: true);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _NyxToastOverlay(
        message: message,
        icon: icon,
        // Long enough to notice, read and reach the action.
        duration: actionLabel == null ? duration : const Duration(seconds: 5),
        actionLabel: actionLabel,
        onAction: onAction,
        onDismissed: () {
          if (_active == entry) _active = null;
          entry.remove();
        },
      ),
    );
    _active = entry;
    overlay.insert(entry);
  }

  @override
  State<NyxToast> createState() => _NyxToastState();
}

class _NyxToastState extends State<NyxToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _timer;

  @override
  void initState() {
    super.initState();
    _timer = AnimationController(vsync: this, duration: widget.duration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) widget.onDismissed();
      })
      ..forward();
  }

  @override
  void dispose() {
    _timer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Material(
        color: AppColors.surfaceHighest,
        elevation: 8,
        shadowColor: Colors.black,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.divider),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                4,
                widget.actionLabel == null ? 16 : 4,
                4,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  children: [
                    Icon(widget.icon, color: AppColors.accent, size: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.message,
                        style: const TextStyle(
                          fontFamily: AppFonts.sans,
                          fontFamilyFallback: AppFonts.fallback,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (widget.actionLabel != null)
                      TextButton(
                        onPressed: () {
                          widget.onAction?.call();
                          widget.onDismissed();
                        },
                        child: Text(widget.actionLabel!),
                      ),
                  ],
                ),
              ),
            ),
            // The countdown -- shrinks from full width to nothing over
            // [duration], then the toast dismisses itself.
            AnimatedBuilder(
              animation: _timer,
              builder: (context, _) => Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: 1 - _timer.value,
                  child: Container(height: 2, color: AppColors.accent),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Positions a [NyxToast] card near the top of the screen with a fade +
/// slide-in entrance. Kept separate from NyxToast itself so the card stays
/// a plain, reusable widget not tied to overlay placement.
class _NyxToastOverlay extends StatelessWidget {
  final String message;
  final IconData icon;
  final Duration duration;
  final VoidCallback onDismissed;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _NyxToastOverlay({
    required this.message,
    required this.icon,
    required this.duration,
    required this.onDismissed,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 12,
      left: 16,
      right: 16,
      // Align+ConstrainedBox caps the card at 420px and centers it -- a
      // no-op on phone widths (the cap never binds below ~450px available),
      // but keeps it from stretching into a very wide bar on a desktop
      // window, where left/right: 16 alone would otherwise span the whole
      // width.
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            builder: (context, t, child) => Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, context.reduceMotion ? 0 : (1 - t) * -16),
                child: child,
              ),
            ),
            child: NyxToast(
              message: message,
              icon: icon,
              duration: duration,
              onDismissed: onDismissed,
              actionLabel: actionLabel,
              onAction: onAction,
            ),
          ),
        ),
      ),
    );
  }
}
