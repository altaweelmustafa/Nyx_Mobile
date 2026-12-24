import 'package:flutter/material.dart';
import '../services/audio_player_service.dart';
import '../theme/app_theme.dart';
import 'pressable.dart';

/// Tappable repeat/loop button that cycles through none → one → all → none.
/// Shows a distinct icon and color for each state.
class LoopModeButton extends StatelessWidget {
  final LoopMode loopMode;
  final VoidCallback onTap;
  final double size;
  final double targetSize;
  final Color inactiveColor;

  const LoopModeButton({
    super.key,
    required this.loopMode,
    required this.onTap,
    this.size = 24,
    this.targetSize = 48,
    this.inactiveColor = AppColors.textPrimary,
  });

  @override
  Widget build(BuildContext context) {
    final (icon, tooltip) = switch (loopMode) {
      LoopMode.none => (Icons.repeat_rounded, 'Repeat off'),
      LoopMode.one => (Icons.repeat_one_rounded, 'Repeating this song'),
      LoopMode.all => (Icons.repeat_rounded, 'Repeating all'),
    };
    return _ModeButton(
      icon: icon,
      tooltip: tooltip,
      active: loopMode != LoopMode.none,
      onTap: onTap,
      size: size,
      targetSize: targetSize,
      inactiveColor: inactiveColor,
    );
  }
}

class ShuffleButton extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;
  final double size;
  final double targetSize;
  final Color inactiveColor;

  const ShuffleButton({
    super.key,
    required this.enabled,
    required this.onTap,
    this.size = 24,
    this.targetSize = 48,
    this.inactiveColor = AppColors.textPrimary,
  });

  @override
  Widget build(BuildContext context) => _ModeButton(
    icon: Icons.shuffle_rounded,
    tooltip: enabled ? 'Shuffle on' : 'Shuffle off',
    active: enabled,
    onTap: onTap,
    size: size,
    targetSize: targetSize,
    inactiveColor: inactiveColor,
  );
}

/// Accent plus a dot when on, so the state doesn't rest on color alone.
class _ModeButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;
  final double size;
  final double targetSize;
  final Color inactiveColor;

  const _ModeButton({
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
    required this.size,
    required this.targetSize,
    required this.inactiveColor,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        NyxIconButton(
          icon: icon,
          tooltip: tooltip,
          toggled: active,
          size: size,
          targetSize: targetSize,
          color: active ? AppColors.accent : inactiveColor,
          onPressed: onTap,
        ),
        Positioned(
          bottom: (targetSize - size) / 2 - 7,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: active ? 1 : 0,
              duration: AppMotion.press,
              child: Container(
                width: 4,
                height: 4,
                decoration: const BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
