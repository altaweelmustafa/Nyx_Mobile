import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/artwork_color_service.dart';
import '../theme/app_theme.dart';
import '../services/audio_player_service.dart';
import 'bluetooth_indicator.dart';
import 'loop_mode_button.dart';
import 'pressable.dart';
import 'swipe_up.dart';
import 'track_thumbnail.dart';
import 'waveform_scrubber.dart';

/// Home's larger player card: the album art as a backdrop, with every
/// transport control and a real scrubber.
class HomeMiniPlayer extends StatefulWidget {
  final VoidCallback onTap;

  const HomeMiniPlayer({super.key, required this.onTap});

  /// Short phones use the compact MiniPlayer instead -- there this card
  /// would cover most of Home.
  static bool fits(BuildContext context) =>
      MediaQuery.sizeOf(context).height >= 700;

  @override
  State<HomeMiniPlayer> createState() => _HomeMiniPlayerState();
}

class _HomeMiniPlayerState extends State<HomeMiniPlayer> {
  String? _loadedPath;
  Color? _tint;

  void _maybeReloadColor(String? path) {
    if (path == _loadedPath) return;
    _loadedPath = path;
    ArtworkColorService.extract(path).then((color) {
      if (!mounted || path != _loadedPath) return;
      setState(() => _tint = color);
    });
  }

  @override
  Widget build(BuildContext context) {
    final svc = context.watch<AudioPlayerService>();
    final track = svc.currentTrack;

    if (track == null) return const SizedBox(width: double.infinity);

    _maybeReloadColor(track.thumbnailPath);
    final tint = _tint == null
        ? Colors.black
        : Color.lerp(_tint, Colors.black, 0.6)!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: SwipeUp(
        onSwipe: widget.onTap,
        child: Pressable(
          onTap: widget.onTap,
          semanticLabel: 'Open player',
          borderRadius: 18,
          pressedScale: 0.985,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Hero(
                    tag: 'track-art-${track.id}',
                    child: TrackThumbnail(
                      size: double.infinity,
                      assetPath: track.thumbnailPath,
                      borderRadius: 0,
                    ),
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          tint.withValues(alpha: 0.72),
                          Colors.black.withValues(alpha: 0.86),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: AppFonts.sans,
                                fontFamilyFallback: AppFonts.fallback,
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Image.asset(
                            'assets/icons/nyx_logo.png',
                            width: 20,
                            height: 20,
                            excludeFromSemantics: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              track.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: AppFonts.sans,
                                fontFamilyFallback: AppFonts.fallback,
                                fontSize: 13,
                                color: Color(0xCCFFFFFF),
                              ),
                            ),
                          ),
                          const BluetoothIndicator(nameWidth: 100),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          ShuffleButton(
                            enabled: svc.isShuffle,
                            onTap: svc.toggleShuffle,
                            size: 20,
                            inactiveColor: Colors.white,
                          ),
                          NyxIconButton(
                            icon: Icons.skip_previous_rounded,
                            tooltip: 'Previous',
                            size: 30,
                            color: Colors.white,
                            onPressed: svc.playPrevious,
                          ),
                          NyxIconButton(
                            icon: svc.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            tooltip: svc.isPlaying ? 'Pause' : 'Play',
                            size: 38,
                            color: Colors.white,
                            loading: svc.isLoading,
                            onPressed: svc.togglePlayPause,
                          ),
                          NyxIconButton(
                            icon: Icons.skip_next_rounded,
                            tooltip: 'Next',
                            size: 30,
                            color: Colors.white,
                            onPressed: svc.playNext,
                          ),
                          LoopModeButton(
                            loopMode: svc.loopMode,
                            onTap: svc.toggleRepeat,
                            size: 20,
                            inactiveColor: Colors.white,
                          ),
                        ],
                      ),
                      WaveformScrubber(
                        progress: svc.progress,
                        height: 20,
                        hitPadding: 8,
                        activeColor: Colors.white,
                        passiveColor: const Color(0x4DFFFFFF),
                        thumbColor: Colors.white,
                        thumbRadius: 6,
                        onChanged: svc.seekToFraction,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
