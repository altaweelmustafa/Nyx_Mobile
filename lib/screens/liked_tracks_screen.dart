import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/track.dart';
import '../repositories/track_repository.dart';
import '../repositories/playlist_repository.dart';
import '../services/library_service.dart';
import '../widgets/collection_row.dart';
import '../widgets/empty_state.dart';
import '../widgets/song_actions.dart';
import '../widgets/track_collection_view.dart';

/// Liked tracks, most recently liked first -- tapping a row plays that
/// track (with the rest of the liked list as its queue); tapping the heart
/// unlikes it and drops it out of this list immediately.
class LikedTracksScreen extends StatefulWidget {
  const LikedTracksScreen({super.key});

  @override
  State<LikedTracksScreen> createState() => _LikedTracksScreenState();
}

class _LikedTracksScreenState extends State<LikedTracksScreen> {
  final _trackRepo = TrackRepository();
  final _playlistRepo = PlaylistRepository();

  List<Track> _tracks = [];
  bool _loading = true;
  LibraryService? _libSvc;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _libSvc?.removeListener(_load);
    _libSvc = context.read<LibraryService>();
    _libSvc!.addListener(_load);
  }

  @override
  void dispose() {
    _libSvc?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final tracks = await _trackRepo.getLiked();
    if (!mounted) return;
    setState(() {
      _tracks = tracks;
      _loading = false;
    });
  }

  Future<void> _unlike(int index) async {
    final track = _tracks[index];
    await _trackRepo.setLiked(track.id, false);
    if (!mounted) return;
    setState(() => _tracks.removeAt(index));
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
        if (!liked) {
          setState(() => _tracks.removeAt(index));
        } else {
          setState(() => _tracks[index] = track.copyWith(liked: liked));
        }
      },
      removeLabel: 'Remove from Liked Songs',
      onRemove: () => _unlike(index),
    );
  }

  @override
  Widget build(BuildContext context) {
    return TrackCollectionView(
      title: 'Liked Songs',
      subtitle: trackCountLabel(_tracks.length),
      thumbnailPath: _tracks.isNotEmpty ? _tracks.first.thumbnailPath : null,
      tracks: _tracks,
      loading: _loading,
      onOptions: _showSongOptions,
      empty: const EmptyState(
        icon: Icons.favorite_border_rounded,
        title: 'No liked songs yet',
        message: 'Tap the heart while a song is playing to keep it here.',
      ),
    );
  }
}
