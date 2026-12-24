import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/app_theme.dart';
import '../models/playlist.dart';
import '../repositories/playlist_repository.dart';
import '../repositories/profile_repository.dart';
import '../services/library_service.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/collection_row.dart';
import '../widgets/empty_state.dart';
import '../widgets/nyx_toast.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/pressable.dart';
import '../widgets/thumbnail.dart';
import '../widgets/track_thumbnail.dart';
import 'edit_profile_screen.dart';
import 'jam_screen.dart';
import 'playlist_screen.dart';
import 'settings_screen.dart';
import 'sync_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _playlistRepo = PlaylistRepository();
  final _profileRepo = ProfileRepository();
  List<Playlist> _playlists = [];
  final Map<String, String?> _playlistThumbnails = {};
  String _displayName = '';
  String? _avatarPath;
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
    final playlists = await _playlistRepo.getAll();
    final name = await _profileRepo.getDisplayName();
    final avatarPath = await _profileRepo.getAvatarPath();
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
      _playlists = playlists;
      _displayName = name;
      _avatarPath = avatarPath;
      _playlistThumbnails
        ..clear()
        ..addEntries(thumbnails);
    });
  }

  Future<void> _toggleLiked(Playlist playlist) async {
    final liked = !playlist.liked;
    await _playlistRepo.setLiked(playlist.id, liked);
    if (!mounted) return;
    setState(() {
      final i = _playlists.indexWhere((p) => p.id == playlist.id);
      if (i != -1) _playlists[i] = playlist.copyWith(liked: liked);
    });
    NyxToast.show(
      context,
      liked ? 'Added to Your Library' : 'Removed from Your Library',
      icon: liked ? Icons.favorite : Icons.favorite_border,
    );
  }

  Future<void> _openEditProfile() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const EditProfileScreen()));
    _load();
  }

  void _open(Widget screen) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => screen)).then((_) => _load());

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return AppScaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTopBar(
              actions: [
                NyxIconButton(
                  icon: Icons.sync_rounded,
                  tooltip: 'Sync Library',
                  onPressed: () => _open(const SyncScreen()),
                ),
                NyxIconButton(
                  icon: Icons.podcasts_rounded,
                  tooltip: 'Roll',
                  onPressed: () => _open(const JamScreen()),
                ),
                NyxIconButton(
                  icon: Icons.settings_outlined,
                  tooltip: 'Settings',
                  onPressed: () => _open(const SettingsScreen()),
                ),
              ],
            ),
            Expanded(
              child: Builder(
                builder: (context) => ListView(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.paddingOf(context).bottom + 24,
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.gutter,
                        8,
                        AppSpacing.gutter,
                        0,
                      ),
                      child: Row(
                        children: [
                          CircleThumbnail(size: 80, imagePath: _avatarPath),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.headlineLarge,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${_playlists.length} '
                                  'playlist${_playlists.length == 1 ? '' : 's'}',
                                  style: text.bodyLarge,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.gutter,
                        20,
                        AppSpacing.gutter,
                        28,
                      ),
                      child: OutlinedButton(
                        onPressed: _openEditProfile,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                        ),
                        child: const Text('Edit Profile'),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.gutter,
                        0,
                        AppSpacing.gutter,
                        8,
                      ),
                      child: Text('Playlists', style: text.headlineMedium),
                    ),
                    if (_playlists.isEmpty)
                      const EmptyState(
                        icon: Icons.queue_music_rounded,
                        title: 'No playlists yet',
                        message: 'Playlists you make or sync show up here.',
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
                        subtitle: [
                          trackCountLabel(playlist.trackCount),
                          if (playlist.likes > 0)
                            '${playlist.likes} like${playlist.likes == 1 ? '' : 's'}',
                        ].join(' · '),
                        onTap: () => _open(PlaylistScreen(playlist: playlist)),
                        trailing: NyxIconButton(
                          icon: playlist.liked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 20,
                          color: playlist.liked
                              ? AppColors.accent
                              : AppColors.textSecondary,
                          toggled: playlist.liked,
                          tooltip: playlist.liked
                              ? 'Remove ${playlist.name} from Your Library'
                              : 'Add ${playlist.name} to Your Library',
                          onPressed: () => _toggleLiked(playlist),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
