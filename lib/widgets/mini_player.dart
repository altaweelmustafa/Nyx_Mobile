import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/artwork_color_service.dart';
import '../theme/app_theme.dart';
import '../services/audio_player_service.dart';
import 'pressable.dart';
import 'swipe_up.dart';
import 'track_thumbnail.dart';
import 'waveform_scrubber.dart';

/// Compact player docked above the nav: what's playing, and the controls
/// you reach for without looking. Shuffle, repeat, seeking and the rest are
/// one tap (or an upward swipe) away in the full player.
class MiniPlayer extends StatefulWidget {
  final VoidCallback onTap;

  const MiniPlayer({super.key, required this.onTap});

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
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

    // Hide if nothing has been played yet
    if (track == null) return const SizedBox(width: double.infinity);

    _maybeReloadColor(track.thumbnailPath);
    final roomy = MediaQuery.sizeOf(context).width >= 360;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: SwipeUp(
        onSwipe: widget.onTap,
        child: Pressable(
          onTap: widget.onTap,
          semanticLabel: 'Open player',
          borderRadius: 14,
          pressedScale: 0.985,
          child: AnimatedContainer(
            duration: AppMotion.enter,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: _bgColor ?? AppColors.surfaceHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 4, 2),
                  child: Row(
                    children: [
                      Hero(
                        tag: 'track-art-${track.id}',
                        child: TrackThumbnail(
                          size: 44,
                          assetPath: track.thumbnailPath,
                          borderRadius: 6, // 14 outer - 8 padding
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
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
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              track.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: AppFonts.sans,
                                fontFamilyFallback: AppFonts.fallback,
                                fontSize: 12,
                                color: Color(0xCCFFFFFF),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (roomy)
                        NyxIconButton(
                          icon: Icons.skip_previous_rounded,
                          tooltip: 'Previous',
                          size: 26,
                          targetSize: 44,
                          color: Colors.white,
                          onPressed: svc.playPrevious,
                        ),
                      NyxIconButton(
                        icon: svc.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        tooltip: svc.isPlaying ? 'Pause' : 'Play',
                        size: 32,
                        color: Colors.white,
                        loading: svc.isLoading,
                        onPressed: svc.togglePlayPause,
                      ),
                      NyxIconButton(
                        icon: Icons.skip_next_rounded,
                        tooltip: 'Next',
                        size: 26,
                        targetSize: 44,
                        color: Colors.white,
                        onPressed: svc.playNext,
                      ),
                    ],
                  ),
                ),
                // Progress only -- too thin to scrub, so it has no thumb.
                WaveformScrubber(
                  progress: svc.progress,
                  height: 12,
                  passiveColor: const Color(0x4DFFFFFF),
                  showThumb: false,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
