import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Tap target used by every row, card and tile: shrinks slightly while held,
/// tints on hover, shows a focus ring for keyboard users and reports itself
/// as a button to screen readers. Prefer this over a bare GestureDetector.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double borderRadius;

  /// Set for full-width rows, where 0.97 would visibly move the edges.
  final double pressedScale;
  final String? semanticLabel;

  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.borderRadius = 12,
    this.pressedScale = 0.97,
    this.semanticLabel,
  });

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onTap?.call(),
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          // The same menu a long press opens, where a mouse expects it.
          onSecondaryTap: widget.onLongPress,
          onTapDown: enabled ? (_) => _setPressed(true) : null,
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          child: AnimatedScale(
            scale: _pressed && !context.reduceMotion ? widget.pressedScale : 1,
            duration: AppMotion.press,
            curve: Curves.easeOut,
            child: AnimatedContainer(
              duration: AppMotion.press,
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.borderRadius),
                color: _pressed
                    ? const Color(0x0FFFFFFF)
                    : _hovered
                    ? const Color(0x0AFFFFFF)
                    : const Color(0x00FFFFFF),
                border: _focused
                    ? Border.all(color: AppColors.accent, width: 2)
                    : null,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Icon-only button with a full-size touch target around a small glyph, press
/// feedback, a tooltip that doubles as the screen reader label, and a soft
/// swap whenever [icon] changes (play/pause, heart).
class NyxIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final double targetSize;
  final Color color;

  /// Filled circle behind the glyph, for the one primary control in a group.
  final Color? background;
  final bool loading;

  /// Non-null for on/off controls (like, shuffle), so state isn't color-only.
  final bool? toggled;

  const NyxIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 24,
    this.targetSize = 48,
    this.color = AppColors.textPrimary,
    this.background,
    this.loading = false,
    this.toggled,
  });

  @override
  Widget build(BuildContext context) {
    final glyph = loading
        ? SizedBox(
            width: size * 0.7,
            height: size * 0.7,
            child: CircularProgressIndicator(color: color, strokeWidth: 2.5),
          )
        : AnimatedSwitcher(
            duration: context.reduceMotion ? Duration.zero : AppMotion.swap,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: ScaleTransition(
                scale: Tween(begin: 0.8, end: 1.0).animate(anim),
                child: child,
              ),
            ),
            child: Icon(icon, key: ValueKey(icon), size: size, color: color),
          );

    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        toggled: toggled,
        child: Pressable(
          onTap: onPressed,
          semanticLabel: tooltip,
          borderRadius: targetSize / 2,
          pressedScale: 0.9,
          child: Container(
            width: targetSize,
            height: targetSize,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: background,
              shape: BoxShape.circle,
            ),
            child: Opacity(
              opacity: onPressed == null && !loading ? 0.4 : 1,
              child: glyph,
            ),
          ),
        ),
      ),
    );
  }
}
