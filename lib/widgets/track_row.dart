import 'package:flutter/material.dart';
import '../models/track.dart';
import '../theme/app_theme.dart';
import 'artist_label.dart';
import 'pressable.dart';
import 'track_thumbnail.dart';

/// One song in a list -- the same row on every screen that lists songs.
/// Long press opens the same menu as the "..." button.
class TrackRow extends StatelessWidget {
  final Track track;
  final bool isNowPlaying;
  final VoidCallback onTap;
  final VoidCallback? onOptions;

  /// Off on an artist's own page, where it would repeat the page title.
  final bool showArtist;

  const TrackRow({
    super.key,
    required this.track,
    required this.isNowPlaying,
    required this.onTap,
    this.onOptions,
    this.showArtist = true,
  });

  static const _artistStyle = TextStyle(
    fontFamily: AppFonts.sans,
    fontFamilyFallback: AppFonts.fallback,
    fontSize: 13,
    color: AppColors.textSecondary,
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      // The row's content sits on the page gutter; the press tint bleeds
      // 8px past it on both sides.
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter - 8),
      child: Pressable(
        onTap: onTap,
        onLongPress: onOptions,
        pressedScale: 0.985,
        child: Padding(
          padding: EdgeInsets.fromLTRB(8, 8, onOptions == null ? 8 : 0, 8),
          child: Row(
            children: [
              TrackThumbnail(
                size: 48,
                assetPath: track.thumbnailPath,
                borderRadius: 6,
                nowPlaying: isNowPlaying,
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
                      style: TextStyle(
                        fontFamily: AppFonts.sans,
                        fontFamilyFallback: AppFonts.fallback,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: isNowPlaying
                            ? AppColors.accent
                            : AppColors.textPrimary,
                      ),
                    ),
                    if (showArtist) ...[
                      const SizedBox(height: 2),
                      TrackArtistLine(track: track, style: _artistStyle),
                    ],
                  ],
                ),
              ),
              if (onOptions != null)
                NyxIconButton(
                  icon: Icons.more_vert,
                  size: 20,
                  color: AppColors.textSecondary,
                  tooltip: 'Options for ${track.title}',
                  onPressed: onOptions,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Artist credit inside something that is itself tappable. With a mouse each
/// name links to its artist; under a thumb those links are too small to miss
/// on purpose, so taps belong to the row and artists live in its menu.
class TrackArtistLine extends StatelessWidget {
  final Track track;
  final TextStyle style;

  const TrackArtistLine({super.key, required this.track, required this.style});

  @override
  Widget build(BuildContext context) {
    if (context.isDesktop) {
      return ArtistLabel(
        artist: track.artist,
        thumbnailPath: track.thumbnailPath,
        style: style,
      );
    }
    return Text(
      track.artist,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}
