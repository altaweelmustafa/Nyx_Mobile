import 'package:flutter/material.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import '../repositories/playlist_repository.dart';
import '../repositories/track_repository.dart';
import '../services/playlist_sync_service.dart';
import '../utils/artist_names.dart';
import '../screens/artist_screen.dart';
import 'confirm_dialog.dart';
import 'empty_state.dart';
import 'nyx_toast.dart';
import 'options_sheet.dart';
import 'track_thumbnail.dart';

/// Lets the user pick one of their playlists to add [track] to, then shows
/// a confirmation toast. Shared by every "..." song menu in the app.
Future<void> addTrackToPlaylist(
  BuildContext context,
  Track track,
  PlaylistRepository playlistRepo,
) async {
  // A locked (artist-sourced) playlist's track list can't be edited, so it
  // isn't a valid destination here.
  final playlists = (await playlistRepo.getAll())
      .where((p) => !p.isLocked)
      .toList();
  if (!context.mounted) return;

  final selected = await showNyxSheet<Playlist>(
    context,
    title: 'Add to Playlist',
    subtitle: track.title,
    children: (sheetContext) => [
      if (playlists.isEmpty)
        const EmptyState(
          icon: Icons.queue_music_rounded,
          title: 'No playlists yet',
          message: 'Create one from Your Library, then add songs to it.',
        )
      else
        for (final p in playlists)
          SheetTile(
            icon: Icons.queue_music_rounded,
            label: p.name,
            onTap: () => Navigator.of(sheetContext).pop(p),
          ),
    ],
  );

  if (selected == null || !context.mounted) return;
  await playlistRepo.addTrack(selected.id, track.id);
  PlaylistSyncService.instance.pushAddTrack(selected, track);
  if (!context.mounted) return;
  NyxToast.show(
    context,
    "Added to '${selected.name}'",
    icon: Icons.playlist_add_check,
  );
}

/// The standard "..." song actions sheet: like/unlike, add to playlist, and
/// a caller-supplied remove action -- label and behavior vary by context
/// (e.g. "Remove from Playlist" vs "Remove from Liked" vs "Remove from
/// Library"), which is why it's a required param rather than baked in here.
/// Fires a NyxToast for both the like toggle and the remove action; the
/// remove toast message is derived from [removeLabel] ("Remove from X" ->
/// "Removed from X") so callers don't have to pass the same wording twice.
Future<void> showSongOptionsSheet(
  BuildContext context, {
  required Track track,
  required TrackRepository trackRepo,
  required PlaylistRepository playlistRepo,
  required bool liked,
  required ValueChanged<bool> onLikeChanged,
  // Both null together omits the remove option entirely -- used for a
  // locked (artist-sourced) playlist, whose track list can't be edited.
  String? removeLabel,
  VoidCallback? onRemove,
  // Set when removing deletes the song itself, so it asks first. Taking a
  // song off a list is easy to redo and doesn't.
  bool confirmRemove = false,
  // The artist whose page this sheet was opened from, left out of the
  // "Go to" options.
  String? currentArtist,
}) {
  return showOptionsSheet(
    context,
    title: track.title,
    subtitle: track.artist,
    leading: TrackThumbnail(size: 48, assetPath: track.thumbnailPath),
    options: [
      SheetOption(
        icon: liked ? Icons.favorite : Icons.favorite_border,
        label: liked ? 'Unlike' : 'Like',
        onTap: () async {
          final newLiked = !liked;
          await trackRepo.setLiked(track.id, newLiked);
          onLikeChanged(newLiked);
          if (!context.mounted) return;
          NyxToast.show(
            context,
            newLiked ? 'Added to Liked Songs' : 'Removed from Liked Songs',
            icon: newLiked ? Icons.favorite : Icons.favorite_border,
          );
        },
      ),
      SheetOption(
        icon: Icons.playlist_add,
        label: 'Add to Playlist',
        onTap: () => addTrackToPlaylist(context, track, playlistRepo),
      ),
      for (final artist in splitArtists(track.artist))
        if (artist != currentArtist)
          SheetOption(
            icon: Icons.person_outline_rounded,
            label: 'Go to $artist',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => ArtistScreen(
                  artist: artist,
                  thumbnailPath: track.thumbnailPath,
                ),
              ),
            ),
          ),
      if (removeLabel != null && onRemove != null)
        SheetOption(
          icon: Icons.remove_circle_outline,
          label: removeLabel,
          destructive: true,
          onTap: () async {
            if (confirmRemove &&
                !await confirmDestructive(
                  context,
                  title: '$removeLabel?',
                  message: '"${track.title}" will be permanently deleted.',
                  action: 'Delete Song',
                )) {
              return;
            }
            onRemove();
            if (!context.mounted) return;
            NyxToast.show(
              context,
              removeLabel.replaceFirst('Remove', 'Removed'),
              icon: Icons.delete_outline,
            );
          },
        ),
    ],
  );
}
