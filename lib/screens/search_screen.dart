import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/app_theme.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import '../repositories/playlist_repository.dart';
import '../repositories/search_history_repository.dart';
import '../repositories/track_repository.dart';
import '../services/audio_player_service.dart';
import '../widgets/empty_state.dart';
import '../widgets/playlist_deck_card.dart';
import '../widgets/pressable.dart';
import '../widgets/responsive_card_row.dart';
import '../widgets/song_actions.dart';
import '../widgets/track_row.dart';
import '../widgets/track_row_tap.dart';
import '../widgets/track_thumbnail.dart';
import 'artist_screen.dart';
import 'playlist_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  bool _isSearching = false;
  String _query = '';
  String _resultsFor = '';

  final _trackRepo = TrackRepository();
  final _playlistRepo = PlaylistRepository();
  final _historyRepo = SearchHistoryRepository();

  List<String> _history = [];
  List<Track> _results = [];
  List<({String name, String? thumbnailPath})> _artistResults = [];
  List<Playlist> _playlistResults = [];
  final Map<String, List<String?>> _playlistThumbnails = {};

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _controller.addListener(() {
      final query = _controller.text;
      // Also fires when only the cursor moves.
      if (query == _query) return;
      setState(() => _query = query);
      _search(query);
    });
  }

  Future<void> _loadHistory() async {
    final history = await _historyRepo.getAll();
    if (!mounted) return;
    setState(() => _history = history);
  }

  /// Queries the DB directly (capped at 10 each -- see TrackRepository)
  /// instead of holding the whole library in memory and filtering in Dart.
  /// Guards against a slow, now-stale response landing after a faster one
  /// for a more recent keystroke.
  Future<void> _search(String query) async {
    if (query.trim().isEmpty) {
      setState(() {
        _resultsFor = query;
        _results = [];
        _artistResults = [];
        _playlistResults = [];
      });
      return;
    }
    final results = await _trackRepo.searchTracks(query.trim());
    final artistResults = await _trackRepo.searchArtists(query.trim());
    final playlistResults = await _playlistRepo.searchPlaylists(query.trim());
    final playlistThumbnails = await Future.wait(
      playlistResults.map(
        (p) async => MapEntry(p.id, await _playlistRepo.getTrackThumbnails(p.id)),
      ),
    );
    if (!mounted || query != _query) return;
    setState(() {
      _resultsFor = query;
      _results = results;
      _artistResults = artistResults;
      _playlistResults = playlistResults;
      _playlistThumbnails
        ..clear()
        ..addEntries(playlistThumbnails);
    });
  }

  void _recordSearch(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    _historyRepo.add(trimmed).then((_) => _loadHistory());
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _startSearch() {
    setState(() => _isSearching = true);
    _focusNode.requestFocus();
  }

  void _cancelSearch() {
    setState(() {
      _isSearching = false;
    });
    _controller.clear();
    _focusNode.unfocus();
  }

  void _removeHistory(String item) {
    setState(() => _history.remove(item));
    _historyRepo.remove(item);
  }

  void _openArtist(String artist, String? thumbnailPath) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            ArtistScreen(artist: artist, thumbnailPath: thumbnailPath),
      ),
    );
  }

  void _openPlaylist(Playlist playlist) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PlaylistScreen(playlist: playlist)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: boundToDesktopWidth(
        context,
        SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.gutter,
                  12,
                  8,
                  8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        onTap: _startSearch,
                        onSubmitted: _recordSearch,
                        textInputAction: TextInputAction.search,
                        autocorrect: false,
                        style: const TextStyle(
                          fontFamily: AppFonts.sans,
                          fontFamilyFallback: AppFonts.fallback,
                          color: AppColors.textPrimary,
                          fontSize: 16,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Songs, artists, playlists',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: AppColors.textSecondary,
                          ),
                          suffixIcon: _query.isEmpty
                              ? null
                              : NyxIconButton(
                                  icon: Icons.close_rounded,
                                  size: 20,
                                  color: AppColors.textSecondary,
                                  tooltip: 'Clear search',
                                  onPressed: () {
                                    _controller.clear();
                                    _focusNode.requestFocus();
                                  },
                                ),
                        ),
                      ),
                    ),
                    if (_isSearching)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: TextButton(
                          onPressed: _cancelSearch,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.textPrimary,
                          ),
                          child: const Text('Cancel'),
                        ),
                      )
                    else
                      const SizedBox(width: AppSpacing.gutter - 8),
                  ],
                ),
              ),
              Expanded(
                child: query.isEmpty
                    ? _HistoryList(
                        history: _history,
                        onRemove: _removeHistory,
                        onTap: (q) {
                          _controller.text = q;
                          setState(() => _isSearching = true);
                        },
                      )
                    : _ResultsList(
                        query: query,
                        settled: _resultsFor == _query,
                        results: _results,
                        artistResults: _artistResults,
                        playlistResults: _playlistResults,
                        playlistThumbnails: _playlistThumbnails,
                        onTap: (index) {
                          _recordSearch(_query);
                          _focusNode.unfocus();
                          handleTrackTap(context, _results, index);
                        },
                        onOptions: _showSongOptions,
                        onTapArtist: (artist, thumbnailPath) {
                          _recordSearch(_query);
                          _openArtist(artist, thumbnailPath);
                        },
                        onTapPlaylist: (playlist) {
                          _recordSearch(_query);
                          _openPlaylist(playlist);
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSongOptions(int index) {
    final track = _results[index];
    _focusNode.unfocus();
    showSongOptionsSheet(
      context,
      track: track,
      trackRepo: _trackRepo,
      playlistRepo: _playlistRepo,
      liked: track.liked,
      // Matched by id: the results may have changed while the sheet was open.
      onLikeChanged: (liked) {
        if (!mounted) return;
        setState(() {
          final i = _results.indexWhere((t) => t.id == track.id);
          if (i != -1) _results[i] = track.copyWith(liked: liked);
        });
      },
    );
  }
}

// ── History list ───────────────────────────────────────────────────────────────

class _HistoryList extends StatelessWidget {
  final List<String> history;
  final void Function(String) onRemove;
  final void Function(String) onTap;

  const _HistoryList({
    required this.history,
    required this.onRemove,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    if (history.isEmpty) {
      return Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: const EmptyState(
          icon: Icons.search_rounded,
          title: 'Find something to play',
          message: 'Search by song, artist or playlist name.',
        ),
      );
    }

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(bottom: bottom + 24),
      children: [
        const _SectionTitle('Recent searches'),
        for (final item in history)
          Padding(
            key: ValueKey(item),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.gutter - 8,
            ),
            child: Pressable(
              onTap: () => onTap(item),
              pressedScale: 0.985,
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.history_rounded,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        item,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    NyxIconButton(
                      icon: Icons.close_rounded,
                      size: 18,
                      color: AppColors.textSecondary,
                      tooltip: 'Remove "$item"',
                      onPressed: () => onRemove(item),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.gutter,
      12,
      AppSpacing.gutter,
      8,
    ),
    child: Text(text, style: Theme.of(context).textTheme.titleLarge),
  );
}

// ── Results list ───────────────────────────────────────────────────────────────

class _ResultsList extends StatelessWidget {
  final String query;

  /// False while the results on screen are still for an older query.
  final bool settled;
  final List<Track> results;
  final List<({String name, String? thumbnailPath})> artistResults;
  final List<Playlist> playlistResults;
  final Map<String, List<String?>> playlistThumbnails;
  final void Function(int index) onTap;
  final void Function(int index) onOptions;
  final void Function(String artist, String? thumbnailPath) onTapArtist;
  final void Function(Playlist playlist) onTapPlaylist;

  const _ResultsList({
    required this.query,
    required this.settled,
    required this.results,
    required this.artistResults,
    required this.playlistResults,
    required this.playlistThumbnails,
    required this.onTap,
    required this.onOptions,
    required this.onTapArtist,
    required this.onTapPlaylist,
  });

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    if (results.isEmpty && artistResults.isEmpty && playlistResults.isEmpty) {
      // Don't claim there's nothing before the search has come back.
      if (!settled) return const SizedBox.shrink();
      return Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: EmptyState(
          icon: Icons.search_off_rounded,
          title: 'No results for "$query"',
          message: 'Check the spelling, or try part of the name.',
        ),
      );
    }

    final currentTrackId = context.select<AudioPlayerService, String?>(
      (svc) => svc.currentTrack?.id,
    );
    final scaler = MediaQuery.textScalerOf(context);

    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(bottom: bottom + 24),
      children: [
        if (artistResults.isNotEmpty) ...[
          const _SectionTitle('Artists'),
          SizedBox(
            height: 92 + scaler.scale(20),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.gutter,
              ),
              itemCount: artistResults.length,
              separatorBuilder: (_, __) => const SizedBox(width: 16),
              itemBuilder: (context, i) {
                final artist = artistResults[i];
                return Pressable(
                  onTap: () => onTapArtist(artist.name, artist.thumbnailPath),
                  child: SizedBox(
                    width: 84,
                    child: Column(
                      children: [
                        TrackThumbnail(
                          size: 84,
                          assetPath: artist.thumbnailPath,
                          borderRadius: 42,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          artist.name,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AppFonts.sans,
                            fontFamilyFallback: AppFonts.fallback,
                            fontSize: 13,
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
        ],
        // Songs before playlists: they're what a search is usually for.
        if (results.isNotEmpty) ...[
          const _SectionTitle('Songs'),
          for (var i = 0; i < results.length; i++)
            TrackRow(
              track: results[i],
              isNowPlaying: results[i].id == currentTrackId,
              onTap: () => onTap(i),
              onOptions: () => onOptions(i),
            ),
          const SizedBox(height: 12),
        ],
        if (playlistResults.isNotEmpty) ...[
          const _SectionTitle('Playlists'),
          ResponsiveCardRow(
            mobileHeight: 192,
            mobileTextHeight: 44,
            children: [
              for (final playlist in playlistResults)
                PlaylistDeckCard(
                  playlist: playlist,
                  thumbnails: playlistThumbnails[playlist.id] ?? const [],
                  onTap: () => onTapPlaylist(playlist),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
