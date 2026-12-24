import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/app_theme.dart';
import '../models/playlist.dart';
import '../repositories/playlist_repository.dart';
import '../repositories/track_repository.dart';
import '../services/library_service.dart';
import '../services/playlist_sync_service.dart';
import '../widgets/collection_row.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/nyx_toast.dart';
import '../widgets/pressable.dart';
import '../widgets/track_thumbnail.dart';
import 'history_screen.dart';
import 'liked_tracks_screen.dart';
import 'playlist_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _trackRepo = TrackRepository();
  final _playlistRepo = PlaylistRepository();

  bool _loading = true;
  int _likedCount = 0;
  List<Playlist> _playlists = [];
  final Map<String, String?> _playlistThumbnails = {};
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
    final liked = await _trackRepo.getLiked();
    final playlists = await _playlistRepo.getLiked();
    final thumbnails = await Future.wait(
      playlists.map((p) async {
        final tracks = await _playlistRepo.getTracks(p.id);
        return MapEntry(
          p.id,
          p.coverUrl ?? (tracks.isNotEmpty ? tracks.first.thumbnailPath : null),
        );
      }),
    );
    if (!mounted) return;
    setState(() {
      _likedCount = liked.length;
      _playlists = playlists;
      _playlistThumbnails
        ..clear()
        ..addEntries(thumbnails);
      _loading = false;
    });
  }

  Future<void> _unlikePlaylist(Playlist playlist) async {
    await _playlistRepo.setLiked(playlist.id, false);
    if (!mounted) return;
    setState(() => _playlists.removeWhere((p) => p.id == playlist.id));
    NyxToast.show(
      context,
      'Removed from Your Library',
      icon: Icons.favorite_border_rounded,
      actionLabel: 'Undo',
      // Reloads through LibraryService, which puts the row back.
      onAction: () => _playlistRepo.setLiked(playlist.id, true),
    );
  }

  Future<void> _openPlaylist(Playlist playlist) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PlaylistScreen(playlist: playlist)),
    );
    _load();
  }

  Future<void> _createPlaylist() async {
    final name = await askForName(
      context,
      title: 'New Playlist',
      action: 'Create Playlist',
    );

    if (name == null || !mounted) return;
    final id = await _playlistRepo.create(name);
    await _load();
    if (!mounted) return;
    NyxToast.show(context, 'Playlist created', icon: Icons.playlist_add);
    final created = _playlists.firstWhere((p) => p.id == id);
    PlaylistSyncService.instance.pushCreate(created, const []);
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PlaylistScreen(playlist: created)),
    );
    _load();
  }

  Future<void> _openLikedTracks() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const LikedTracksScreen()));
    _load();
  }

  Future<void> _openHistory() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const HistoryScreen()));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: boundToDesktopWidth(
        context,
        SafeArea(
          bottom: false,
          child: _loading
              ? const PageLoading()
              : ListView(
                  padding: EdgeInsets.only(
                    top: 12,
                    bottom: MediaQuery.paddingOf(context).bottom + 24,
                  ),
                  children: [
                    // ── Header ────────────────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.only(
                        left: AppSpacing.gutter,
                        right: 8,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Your Library',
                              style: Theme.of(context).textTheme.headlineLarge,
                            ),
                          ),
                          NyxIconButton(
                            icon: Icons.history_rounded,
                            tooltip: 'History',
                            onPressed: _openHistory,
                          ),
                          NyxIconButton(
                            icon: Icons.add_rounded,
                            size: 28,
                            tooltip: 'Create Playlist',
                            onPressed: _createPlaylist,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),

                    CollectionRow(
                      leading: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.favorite_rounded,
                          color: AppColors.background,
                          size: 26,
                        ),
                      ),
                      title: 'Liked Songs',
                      subtitle: trackCountLabel(_likedCount),
                      onTap: _openLikedTracks,
                    ),

                    for (final playlist in _playlists)
                      CollectionRow(
                        key: ValueKey(playlist.id),
                        leading: TrackThumbnail(
                          size: 56,
                          borderRadius: 8,
                          assetPath: _playlistThumbnails[playlist.id],
                        ),
                        title: playlist.name,
                        subtitle: trackCountLabel(playlist.trackCount),
                        onTap: () => _openPlaylist(playlist),
                        trailing: NyxIconButton(
                          icon: Icons.favorite_rounded,
                          size: 20,
                          color: AppColors.accent,
                          tooltip: 'Remove ${playlist.name} from Your Library',
                          onPressed: () => _unlikePlaylist(playlist),
                        ),
                      ),

                    if (_playlists.isEmpty)
                      EmptyState(
                        icon: Icons.queue_music_rounded,
                        title: 'No playlists yet',
                        message: 'Make one and fill it with songs you love.',
                        actionLabel: 'Create Playlist',
                        onAction: _createPlaylist,
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
