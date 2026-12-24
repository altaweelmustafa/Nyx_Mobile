import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/audio_player_service.dart';
import '../theme/app_theme.dart';
import 'pressable.dart';

/// Desktop volume slider with a mute-toggle icon. Used by DesktopPlayerBar
/// and TrackViewScreen (desktop only) -- mobile relies on the OS volume
/// buttons instead.
class VolumeControl extends StatefulWidget {
  final double sliderWidth;
  final Color iconColor;
  final Color activeTrackColor;
  final Color inactiveTrackColor;

  const VolumeControl({
    super.key,
    this.sliderWidth = 90,
    this.iconColor = AppColors.textPrimary,
    this.activeTrackColor = AppColors.accent,
    this.inactiveTrackColor = AppColors.divider,
  });

  @override
  State<VolumeControl> createState() => _VolumeControlState();
}

class _VolumeControlState extends State<VolumeControl> {
  IconData _iconFor(double volume) {
    if (volume <= 0) return Icons.volume_off;
    if (volume < 0.5) return Icons.volume_down;
    return Icons.volume_up;
  }

  @override
  Widget build(BuildContext context) {
    final svc = context.watch<AudioPlayerService>();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        NyxIconButton(
          icon: _iconFor(svc.volume),
          tooltip: svc.volume <= 0 ? 'Unmute' : 'Mute',
          size: 18,
          targetSize: 36,
          color: widget.iconColor,
          onPressed: svc.toggleMute,
        ),
        SizedBox(
          width: widget.sliderWidth,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              activeTrackColor: widget.activeTrackColor,
              inactiveTrackColor: widget.inactiveTrackColor,
              thumbColor: widget.iconColor,
              overlayColor: widget.activeTrackColor.withValues(alpha: 0.15),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            ),
            child: Slider(
              value: svc.volume,
              onChanged: (v) => svc.setVolume(v),
            ),
          ),
        ),
      ],
    );
  }
}
