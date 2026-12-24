import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/app_theme.dart';
import '../models/track.dart';
import '../repositories/track_repository.dart';
import '../repositories/playlist_repository.dart';
import '../services/library_service.dart';
import '../widgets/collection_row.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/nyx_toast.dart';
import '../widgets/song_actions.dart';
import '../widgets/track_collection_view.dart';

/// Recently played tracks, most recent first -- tapping a row plays it (with
/// the rest of the history list as its queue). Removing a track here just
/// clears when it was last played; it stays in the library.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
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
    final tracks = await _trackRepo.getRecentlyPlayed();
    if (!mounted) return;
    setState(() {
      _tracks = tracks;
      _loading = false;
    });
  }

  Future<void> _clearOne(int index) async {
    final track = _tracks[index];
    await _trackRepo.clearHistoryEntry(track.id);
    if (!mounted) return;
    setState(() => _tracks.removeAt(index));
  }

  Future<void> _clearAll() async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Clear History?',
      message:
          'This forgets when you last played each song. The songs stay in your library.',
      action: 'Clear History',
    );
    if (!confirmed) return;
    await _trackRepo.clearAllHistory();
    if (!mounted) return;
    setState(() => _tracks = []);
    NyxToast.show(context, 'History cleared', icon: Icons.delete_outline);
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
      removeLabel: 'Remove from History',
      onRemove: () => _clearOne(index),
    );
  }

  @override
  Widget build(BuildContext context) {
    return TrackCollectionView(
      title: 'History',
      subtitle: trackCountLabel(_tracks.length),
      thumbnailPath: _tracks.isNotEmpty ? _tracks.first.thumbnailPath : null,
      tracks: _tracks,
      loading: _loading,
      onOptions: _showSongOptions,
      actions: [
        if (_tracks.isNotEmpty)
          TextButton(
            onPressed: _clearAll,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textSecondary,
            ),
            child: const Text('Clear History'),
          ),
      ],
      empty: const EmptyState(
        icon: Icons.history_rounded,
        title: 'No listening history yet',
        message: 'Songs you play show up here, most recent first.',
      ),
    );
  }
}
