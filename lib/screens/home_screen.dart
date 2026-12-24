import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/app_theme.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import '../repositories/artist_repository.dart';
import '../repositories/playlist_repository.dart';
import '../repositories/track_repository.dart';
import '../services/audio_player_service.dart';
import '../services/library_service.dart';
import '../utils/artist_names.dart';
import '../widgets/collection_row.dart';
import '../widgets/empty_state.dart';
import '../widgets/playlist_deck_card.dart';
import '../widgets/pressable.dart';
import '../widgets/responsive_card_row.dart';
import '../widgets/song_actions.dart';
import '../widgets/track_row.dart';
import '../widgets/track_row_tap.dart';
import '../widgets/track_thumbnail.dart';
import 'artist_screen.dart';
import 'liked_tracks_screen.dart';
import 'playlist_screen.dart';
import 'sync_screen.dart';

/// One card slot in the Home "Recommended" row -- either a track or an
/// artist profile (identified by name only, so it always resolves against
/// the live [_HomeScreenState._recommended] list rather than going stale).
sealed class _RecItem {}

class _RecTrackItem extends _RecItem {
  final String trackId;
  _RecTrackItem(this.trackId);
}

class _RecArtistItem extends _RecItem {
  final String artist;
  final String? thumbnailPath;
  _RecArtistItem(this.artist, this.thumbnailPath);
}

class _RecPlaylistItem extends _RecItem {
  final Playlist playlist;
  final List<String?> thumbnails;
  _RecPlaylistItem(this.playlist, this.thumbnails);
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _trackRepo = TrackRepository();
  final _playlistRepo = PlaylistRepository();
  final _artistRepo = ArtistRepository();
  List<Playlist> _playlists = [];
  final Map<String, String?> _playlistThumbnails = {};
  int _likedCount = 0;
  String? _likedThumbnail;
  List<Track> _mostPlayed = [];
  List<Track> _recommended = [];
  List<_RecItem> _recommendedDisplay = [];
  bool _loading = true;
  LibraryService? _libSvc;

  /// Fixed until the next refresh: this screen reloads on every like, play
  /// or sync, and the cards shouldn't jump around under your thumb.
  int _shuffleSeed = Random().nextInt(1 << 30);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Re-fetch whenever anything in the library changes (like, play, sync,
    // playlist edits, ...) so this screen stays live without needing to
    // leave and come back to the tab.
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
    final playlistsFuture = _playlistRepo.getLiked();
    final likedFuture = _trackRepo.getLiked();
    final mostPlayedFuture = _trackRepo.getMostPlayed(10);
    final recommendedFuture = _trackRepo.getRecentlyAddedMix(12);
    // All playlists, not just ones saved into Your Library -- every
    // playlist is public/discoverable via suggestions and search.
    final allPlaylistsFuture = _playlistRepo.getAll();

    final playlists = await playlistsFuture;
    final liked = await likedFuture;
    final mostPlayed = await mostPlayedFuture;
    final recommended = await recommendedFuture;
    final allPlaylists = await allPlaylistsFuture;
    final artistProfiles = await _artistRepo.getAll();
    final photoByArtist = {for (final a in artistProfiles) a.name: a.photoPath};
    final artists = _newArtistsFrom(recommended, photoByArtist);
    final suggestedPlaylists = _pickRandomPlaylists(allPlaylists, cap: 2);
    final thumbnails = await Future.wait(
      playlists.map((p) async {
        final tracks = await _playlistRepo.getTracks(p.id);
        return MapEntry(
          p.id,
          p.coverUrl ?? (tracks.isNotEmpty ? tracks.first.thumbnailPath : null),
        );
      }),
    );
    final suggestedPlaylistItems = await Future.wait(
      suggestedPlaylists.map(
        (p) async => _RecPlaylistItem(p, await _playlistRepo.getTrackThumbnails(p.id)),
      ),
    );
    if (!mounted) return;
    setState(() {
      _playlists = playlists;
      _playlistThumbnails
        ..clear()
        ..addEntries(thumbnails);
      _likedCount = liked.length;
      _likedThumbnail = liked.isNotEmpty ? liked.first.thumbnailPath : null;
      _mostPlayed = mostPlayed;
      _recommended = recommended;
      _recommendedDisplay = _mixInExtras(recommended, artists, suggestedPlaylistItems);
      _loading = false;
    });
  }

  /// Random sample of up to [cap] playlists -- reshuffled per launch
  /// and on pull to refresh, so suggestions rotate instead of pinning the
  /// same handful forever.
  List<Playlist> _pickRandomPlaylists(List<Playlist> playlists, {int cap = 2}) {
    final shuffled = [...playlists]..shuffle(Random(_shuffleSeed));
    return shuffled.take(cap).toList();
  }

  /// Distinct (split) artists among [tracks] -- since [tracks] already
  /// comes from getRecentlyAddedMix (one representative track per new
  /// artist), this just reads back the artist behind each representative.
  /// Prefers each artist's real synced cover ([photoByArtist]) over a
  /// track thumbnail stand-in. Capped so a big batch upload doesn't turn
  /// the row into all artist cards and no track cards.
  List<({String name, String? thumbnailPath})> _newArtistsFrom(
    List<Track> tracks,
    Map<String, String?> photoByArtist, {
    int cap = 4,
  }) {
    final seen = <String>{};
    final result = <({String name, String? thumbnailPath})>[];
    for (final track in tracks) {
      for (final name in splitArtists(track.artist)) {
        if (seen.add(name)) {
          result.add((
            name: name,
            thumbnailPath: photoByArtist[name] ?? track.thumbnailPath,
          ));
        }
      }
      if (result.length >= cap) break;
    }
    return result.take(cap).toList();
  }

  /// Splices artist and playlist cards into random positions among the
  /// recommended tracks, arranged by [_shuffleSeed].
  List<_RecItem> _mixInExtras(
    List<Track> tracks,
    List<({String name, String? thumbnailPath})> artists,
    List<_RecPlaylistItem> playlists,
  ) {
    final items = <_RecItem>[for (final t in tracks) _RecTrackItem(t.id)];
    final random = Random(_shuffleSeed);
    for (final artist in artists) {
      final position = random.nextInt(items.length + 1);
      items.insert(position, _RecArtistItem(artist.name, artist.thumbnailPath));
    }
    for (final playlist in playlists) {
      final position = random.nextInt(items.length + 1);
      items.insert(position, playlist);
    }
    return items;
  }

  void _openArtist(String artist, String? thumbnailPath) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            ArtistScreen(artist: artist, thumbnailPath: thumbnailPath),
      ),
    );
  }

  Future<void> _openPlaylist(Playlist playlist) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PlaylistScreen(playlist: playlist)),
    );
  }

  Future<void> _openLikedTracks() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const LikedTracksScreen()));
  }

  void _showSongOptions(
    List<Track> list,
    int index, {
    bool isRecommended = false,
  }) {
    final track = list[index];
    showSongOptionsSheet(
      context,
      track: track,
      trackRepo: _trackRepo,
      playlistRepo: _playlistRepo,
      liked: track.liked,
      onLikeChanged: (liked) {
        if (!mounted) return;
        setState(() => list[index] = track.copyWith(liked: liked));
      },
      confirmRemove: true,
      removeLabel: 'Remove from Library',
      onRemove: () async {
        await _trackRepo.deleteTrack(track.id);
        if (!mounted) return;
        setState(() {
          list.removeAt(index);
          if (isRecommended) {
            _recommendedDisplay.removeWhere(
              (item) => item is _RecTrackItem && item.trackId == track.id,
            );
          }
        });
      },
    );
  }

  /// Pull to refresh: deals a new arrangement of suggestions.
  Future<void> _refresh() {
    _shuffleSeed = Random().nextInt(1 << 30);
    return _load();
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
              : RefreshIndicator(
                  onRefresh: _refresh,
                  color: AppColors.accent,
                  backgroundColor: AppColors.surfaceHighest,
                  child: ListView(
                    padding: EdgeInsets.only(
                      top: 20,
                      bottom: MediaQuery.paddingOf(context).bottom + 24,
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.gutter,
                        ),
                        child: Text(
                          'For You',
                          style: Theme.of(context).textTheme.headlineLarge,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // ── Playlists ──────────────────────────────────────────
                      _PlaylistGrid(
                        playlists: _playlists,
                        playlistThumbnails: _playlistThumbnails,
                        likedCount: _likedCount,
                        likedThumbnail: _likedThumbnail,
                        onTap: _openPlaylist,
                        onTapLikedSongs: _openLikedTracks,
                      ),
                      const SizedBox(height: 32),

                      // ── Most Played ────────────────────────────────────────
                      if (_mostPlayed.isNotEmpty) ...[
                        const _SectionHeader(title: 'Most Played'),
                        const SizedBox(height: 12),
                        _TrackCardRow(
                          tracks: _mostPlayed,
                          onTap: (i) => handleTrackTap(context, _mostPlayed, i),
                          onOptionsTap: (i) => _showSongOptions(_mostPlayed, i),
                        ),
                        const SizedBox(height: 28),
                      ],

                      // ── Recommended ────────────────────────────────────────
                      if (_recommendedDisplay.isNotEmpty) ...[
                        const _SectionHeader(title: 'Recommended'),
                        const SizedBox(height: 12),
                        _RecommendedRow(
                          items: _recommendedDisplay,
                          recommended: _recommended,
                          onTapTrack: (index) =>
                              handleTrackTap(context, _recommended, index),
                          onOptionsTap: (index) => _showSongOptions(
                            _recommended,
                            index,
                            isRecommended: true,
                          ),
                          onTapArtist: _openArtist,
                          onTapPlaylist: _openPlaylist,
                        ),
                      ],

                      if (_mostPlayed.isEmpty && _recommendedDisplay.isEmpty)
                        EmptyState(
                          icon: Icons.library_music_outlined,
                          title: 'No music here yet',
                          message: 'Sync with your server to fill your library.',
                          actionLabel: 'Sync Library',
                          onAction: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const SyncScreen(),
                            ),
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

// ── Section header ─────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
      child: Text(title, style: Theme.of(context).textTheme.headlineMedium),
    );
  }
}

// ── Playlists: two-column shortcuts, all visible without scrolling ─────────

class _PlaylistGrid extends StatelessWidget {
  final List<Playlist> playlists;
  final Map<String, String?> playlistThumbnails;
  final int likedCount;
  final String? likedThumbnail;
  final void Function(Playlist playlist) onTap;
  final VoidCallback onTapLikedSongs;

  const _PlaylistGrid({
    required this.playlists,
    required this.playlistThumbnails,
    required this.likedCount,
    required this.likedThumbnail,
    required this.onTap,
    required this.onTapLikedSongs,
  });

  @override
  Widget build(BuildContext context) {
    final columns = context.isDesktop ? 4 : 2;
    // Phones show three rows at most; the rest are in Your Library.
    final shown = context.isDesktop ? playlists : playlists.take(5);
    final tiles = [
      _PlaylistTile(
        name: 'Liked Songs',
        subtitle: trackCountLabel(likedCount),
        thumbnailPath: likedThumbnail,
        onTap: onTapLikedSongs,
      ),
      for (final p in shown)
        _PlaylistTile(
          name: p.name,
          subtitle: trackCountLabel(p.trackCount),
          thumbnailPath: playlistThumbnails[p.id],
          onTap: () => onTap(p),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
      child: Column(
        children: [
          for (var row = 0; row < tiles.length; row += columns)
            Padding(
              padding: EdgeInsets.only(top: row == 0 ? 0 : 8),
              child: Row(
                children: [
                  for (var col = 0; col < columns; col++) ...[
                    if (col > 0) const SizedBox(width: 8),
                    Expanded(
                      child: row + col < tiles.length
                          ? tiles[row + col]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PlaylistTile extends StatelessWidget {
  final String name;
  final String subtitle;
  final String? thumbnailPath;
  final VoidCallback onTap;

  const _PlaylistTile({
    required this.name,
    required this.subtitle,
    required this.thumbnailPath,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 360;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            TrackThumbnail(
              size: narrow ? 40 : 48,
              assetPath: thumbnailPath,
              borderRadius: 6, // 12 outer - 6 padding
            ),
            SizedBox(width: narrow ? 8 : 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppFonts.sans,
                      fontFamilyFallback: AppFonts.fallback,
                      fontSize: narrow ? 13 : 14,
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Most Played: plain track cards ───────────────────────────────────────────

class _TrackCardRow extends StatelessWidget {
  final List<Track> tracks;
  final void Function(int index) onTap;
  final void Function(int index) onOptionsTap;

  const _TrackCardRow({
    required this.tracks,
    required this.onTap,
    required this.onOptionsTap,
  });

  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) return const SizedBox.shrink();
    final currentTrackId = context.select<AudioPlayerService, String?>(
      (svc) => svc.currentTrack?.id,
    );

    return ResponsiveCardRow(
      mobileHeight: 192,
      mobileTextHeight: 44,
      children: [
        for (int i = 0; i < tracks.length; i++)
          _TrackCard(
            track: tracks[i],
            isNowPlaying: tracks[i].id == currentTrackId,
            onTap: () => onTap(i),
            onOptionsTap: () => onOptionsTap(i),
          ),
      ],
    );
  }
}

class _TrackCard extends StatelessWidget {
  final Track track;
  final bool isNowPlaying;
  final VoidCallback onTap;
  final VoidCallback onOptionsTap;

  const _TrackCard({
    required this.track,
    required this.isNowPlaying,
    required this.onTap,
    required this.onOptionsTap,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      onLongPress: onOptionsTap,
      child: SizedBox(
        width: 140,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                TrackThumbnail(
                  size: 140,
                  assetPath: track.thumbnailPath,
                  borderRadius: 12,
                ),
                // 28px disc inside a 44px target, tucked into the corner.
                Positioned(
                  top: 0,
                  right: 0,
                  child: Pressable(
                    onTap: onOptionsTap,
                    semanticLabel: 'Options for ${track.title}',
                    borderRadius: 22,
                    pressedScale: 0.9,
                    child: Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(
                          color: Color(0x99000000),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.more_vert,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ),
                if (isNowPlaying)
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(
                        color: AppColors.accent,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.graphic_eq_rounded,
                        color: AppColors.background,
                        size: 18,
                        semanticLabel: 'Now playing',
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              track.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppFonts.sans,
                fontFamilyFallback: AppFonts.fallback,
                fontSize: 13,
                color: isNowPlaying ? AppColors.accent : AppColors.textPrimary,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 2),
            TrackArtistLine(
              track: track,
              style: const TextStyle(
                fontFamily: AppFonts.sans,
                fontFamilyFallback: AppFonts.fallback,
                fontSize: 12,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Recommended: track cards mixed with circular artist profile cards ──────

class _RecommendedRow extends StatelessWidget {
  final List<_RecItem> items;
  final List<Track> recommended;
  final void Function(int index) onTapTrack;
  final void Function(int index) onOptionsTap;
  final void Function(String artist, String? thumbnailPath) onTapArtist;
  final void Function(Playlist playlist) onTapPlaylist;

  const _RecommendedRow({
    required this.items,
    required this.recommended,
    required this.onTapTrack,
    required this.onOptionsTap,
    required this.onTapArtist,
    required this.onTapPlaylist,
  });

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final currentTrackId = context.select<AudioPlayerService, String?>(
      (svc) => svc.currentTrack?.id,
    );

    final cards = <Widget>[];
    for (final item in items) {
      if (item is _RecArtistItem) {
        cards.add(
          _ArtistCard(
            name: item.artist,
            thumbnailPath: item.thumbnailPath,
            onTap: () => onTapArtist(item.artist, item.thumbnailPath),
          ),
        );
        continue;
      }

      if (item is _RecPlaylistItem) {
        cards.add(
          PlaylistDeckCard(
            playlist: item.playlist,
            thumbnails: item.thumbnails,
            onTap: () => onTapPlaylist(item.playlist),
          ),
        );
        continue;
      }

      final trackId = (item as _RecTrackItem).trackId;
      final index = recommended.indexWhere((t) => t.id == trackId);
      if (index == -1) continue;
      final track = recommended[index];
      cards.add(
        _TrackCard(
          track: track,
          isNowPlaying: track.id == currentTrackId,
          onTap: () => onTapTrack(index),
          onOptionsTap: () => onOptionsTap(index),
        ),
      );
    }

    return ResponsiveCardRow(
      mobileHeight: 192,
      mobileTextHeight: 44,
      children: cards,
    );
  }
}

class _ArtistCard extends StatelessWidget {
  final String name;
  final String? thumbnailPath;
  final VoidCallback onTap;

  const _ArtistCard({
    required this.name,
    required this.thumbnailPath,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: SizedBox(
        width: 140,
        child: Column(
          children: [
            TrackThumbnail(
              size: 140,
              assetPath: thumbnailPath,
              borderRadius: 70, // circular
            ),
            const SizedBox(height: 8),
            Text(
              name,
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
            const SizedBox(height: 2),
            const Text(
              'Artist',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppFonts.sans,
                fontFamilyFallback: AppFonts.fallback,
                fontSize: 12,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
