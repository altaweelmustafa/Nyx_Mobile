import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import '../repositories/artist_repository.dart';
import '../repositories/playlist_repository.dart';
import '../repositories/track_repository.dart';
import '../widgets/collection_row.dart';
import '../widgets/empty_state.dart';
import '../widgets/nyx_toast.dart';
import '../widgets/pressable.dart';
import '../widgets/song_actions.dart';
import '../widgets/track_collection_view.dart';

/// All of an artist's tracks, shown as rows -- effectively an
/// auto-generated playlist for that artist. Tapping any row plays the
/// whole list as the queue, starting from that track.
class ArtistScreen extends StatefulWidget {
  final String artist;
  final String? thumbnailPath;

  const ArtistScreen({super.key, required this.artist, this.thumbnailPath});

  @override
  State<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends State<ArtistScreen> {
  final _trackRepo = TrackRepository();
  final _artistRepo = ArtistRepository();
  final _playlistRepo = PlaylistRepository();
  List<Track> _tracks = [];
  ArtistProfile? _profile;
  Playlist? _savedPlaylist;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final tracks = await _trackRepo.getByArtist(widget.artist);
    final profile = await _artistRepo.getByName(widget.artist);
    final saved = await _playlistRepo.getBySourceArtist(widget.artist);
    if (!mounted) return;
    setState(() {
      _tracks = tracks;
      _profile = profile;
      _savedPlaylist = saved;
      _loading = false;
    });
  }

  /// Saves this artist's current tracks as a locked playlist named after
  /// them. One-way from here -- once saved, this button just reflects that;
  /// removing it again is a deliberate action from the playlist itself
  /// ("Delete Playlist"), not a second tap here.
  Future<void> _saveAsPlaylist() async {
    if (_savedPlaylist != null || _tracks.isEmpty) return;
    final playlist = await _playlistRepo.createFromArtist(
      widget.artist,
      _tracks.map((t) => t.id).toList(),
    );
    if (!mounted) return;
    setState(() => _savedPlaylist = playlist);
    NyxToast.show(
      context,
      "Saved '${widget.artist}' as a playlist",
      icon: Icons.playlist_add_check,
    );
  }

  void _showSongOptions(int index) {
    final track = _tracks[index];
    showSongOptionsSheet(
      context,
      track: track,
      trackRepo: _trackRepo,
      playlistRepo: _playlistRepo,
      liked: track.liked,
      onLikeChanged: (liked) {
        if (!mounted) return;
        setState(() => _tracks[index] = track.copyWith(liked: liked));
      },
      currentArtist: widget.artist,
      confirmRemove: true,
      removeLabel: 'Remove from Library',
      onRemove: () async {
        await _trackRepo.deleteTrack(track.id);
        if (!mounted) return;
        setState(() => _tracks.removeAt(index));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Real synced photo first, then whatever the caller had on hand (e.g. a
    // track thumbnail from Home), then this artist's own first track --
    // covers artists orc hasn't backfilled a photo for yet.
    final thumbnail = _profile?.photoPath ??
        widget.thumbnailPath ??
        (_tracks.isNotEmpty ? _tracks.first.thumbnailPath : null);
    final saved = _savedPlaylist != null;

    return TrackCollectionView(
      title: widget.artist,
      subtitle: trackCountLabel(_tracks.length),
      thumbnailPath: thumbnail,
      circularThumbnail: true,
      description: _profile?.bio,
      tracks: _tracks,
      loading: _loading,
      showArtist: false,
      isPersonalPlaylist: false,
      onOptions: _showSongOptions,
      actions: [
        NyxIconButton(
          icon: saved ? Icons.playlist_add_check : Icons.playlist_add,
          tooltip: saved ? 'Saved as Playlist' : 'Save as Playlist',
          color: saved ? AppColors.accent : AppColors.textPrimary,
          onPressed: _tracks.isEmpty
              ? null
              : saved
              ? () => NyxToast.show(
                  context,
                  'Already saved to Your Library',
                  icon: Icons.playlist_add_check,
                )
              : _saveAsPlaylist,
        ),
      ],
      empty: const EmptyState(
        icon: Icons.music_note_rounded,
        title: 'No songs from this artist',
        message: 'New ones show up here after the next library sync.',
      ),
    );
  }
}
