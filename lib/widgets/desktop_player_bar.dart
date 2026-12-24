import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/artwork_color_service.dart';
import '../services/audio_player_service.dart';
import '../theme/app_theme.dart';
import 'artist_label.dart';
import 'bluetooth_indicator.dart';
import 'loop_mode_button.dart';
import 'pressable.dart';
import 'track_thumbnail.dart';
import 'volume_control.dart';
import 'waveform_scrubber.dart';

/// Full-width playback bar pinned to the bottom of the window on desktop
/// (context.isDesktop) -- replaces the mobile MiniPlayer/HomeMiniPlayer
/// pair with one consistent bar. Used by both ShellScreen (the 3 main
/// tabs) and AppScaffold (every screen pushed on top of it), so playback
/// controls look and behave the same regardless of which screen is up.
class DesktopPlayerBar extends StatefulWidget {
  final VoidCallback onTap;

  const DesktopPlayerBar({super.key, required this.onTap});

  @override
  State<DesktopPlayerBar> createState() => _DesktopPlayerBarState();
}

class _DesktopPlayerBarState extends State<DesktopPlayerBar> {
  String? _loadedPath;
  Color? _bgColor;

  void _maybeReloadColor(String? path) {
    if (path == _loadedPath) return;
    _loadedPath = path;
    ArtworkColorService.extract(path).then((color) {
      if (!mounted || path != _loadedPath) return;
      setState(
        () => _bgColor = color == null
            ? null
            : ArtworkColorService.tuneForBackground(color),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final svc = context.watch<AudioPlayerService>();
    final track = svc.currentTrack;
    if (track == null) return const SizedBox.shrink();

    _maybeReloadColor(track.thumbnailPath);

    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 88,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: BoxDecoration(
          color: _bgColor ?? AppColors.surfaceHigh,
          border: const Border(top: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            TrackThumbnail(
              size: 56,
              assetPath: track.thumbnailPath,
              borderRadius: 8,
            ),
            const SizedBox(width: 14),
            SizedBox(
              width: 220,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppFonts.sans,
                      fontFamilyFallback: AppFonts.fallback,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  ArtistLabel(
                    artist: track.artist,
                    thumbnailPath: track.thumbnailPath,
                    style: const TextStyle(
                      fontFamily: AppFonts.sans,
                      fontFamilyFallback: AppFonts.fallback,
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 24),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ShuffleButton(
                        enabled: svc.isShuffle,
                        onTap: svc.toggleShuffle,
                        size: 18,
                        targetSize: 36,
                      ),
                      const SizedBox(width: 8),
                      NyxIconButton(
                        icon: Icons.skip_previous_rounded,
                        tooltip: 'Previous',
                        targetSize: 36,
                        onPressed: svc.playPrevious,
                      ),
                      const SizedBox(width: 8),
                      NyxIconButton(
                        icon: svc.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        tooltip: svc.isPlaying ? 'Pause' : 'Play',
                        size: 22,
                        targetSize: 36,
                        color: AppColors.background,
                        background: AppColors.textPrimary,
                        loading: svc.isLoading,
                        onPressed: svc.togglePlayPause,
                      ),
                      const SizedBox(width: 8),
                      NyxIconButton(
                        icon: Icons.skip_next_rounded,
                        tooltip: 'Next',
                        targetSize: 36,
                        onPressed: svc.playNext,
                      ),
                      const SizedBox(width: 8),
                      LoopModeButton(
                        loopMode: svc.loopMode,
                        onTap: svc.toggleRepeat,
                        size: 18,
                        targetSize: 36,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  WaveformScrubber(
                    progress: svc.progress,
                    height: 18,
                    thumbRadius: 5,
                    passiveColor: const Color(0x4DFFFFFF),
                    onChanged: (v) => svc.seekToFraction(v),
                    onChangeEnd: (v) => svc.seekToFraction(v),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 24),
            const BluetoothIndicator(
              iconSize: 13,
              fontSize: 11,
              nameWidth: 140,
            ),
            const SizedBox(width: 20),
            const VolumeControl(),
          ],
        ),
      ),
    );
  }
}
