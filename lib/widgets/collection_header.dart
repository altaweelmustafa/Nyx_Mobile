import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'pressable.dart';
import 'track_thumbnail.dart';

/// Header used by every single-collection screen (artist, playlist, liked
/// songs): a thumbnail, title + track count, and a circular play-all button.
/// Keeping this in one widget is what makes those screens look alike.
class CollectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? thumbnailPath;

  /// Circular -- artists always are.
  final bool circular;
  final VoidCallback? onPlayAll;

  const CollectionHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.thumbnailPath,
    this.circular = false,
    required this.onPlayAll,
  });

  @override
  Widget build(BuildContext context) {
    final artSize = MediaQuery.sizeOf(context).width < 360 ? 80.0 : 104.0;
    final text = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        4,
        AppSpacing.gutter,
        20,
      ),
      child: Row(
        children: [
          TrackThumbnail(
            size: artSize,
            assetPath: thumbnailPath,
            borderRadius: circular ? artSize / 2 : 12,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.headlineMedium?.copyWith(height: 1.2),
                ),
                const SizedBox(height: 4),
                Text(subtitle, style: text.bodyMedium),
              ],
            ),
          ),
          if (onPlayAll != null) ...[
            const SizedBox(width: 12),
            NyxIconButton(
              icon: Icons.play_arrow_rounded,
              tooltip: 'Play $title',
              size: 32,
              targetSize: 56,
              color: AppColors.background,
              background: AppColors.accent,
              onPressed: onPlayAll,
            ),
          ],
        ],
      ),
    );
  }
}
