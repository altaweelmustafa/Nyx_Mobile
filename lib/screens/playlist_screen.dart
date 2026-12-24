import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../config.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import '../repositories/playlist_repository.dart';
import '../repositories/track_repository.dart';
import '../services/library_service.dart';
import '../services/playlist_sync_service.dart';
import '../widgets/collection_row.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/nyx_toast.dart';
import '../widgets/options_sheet.dart';
import '../widgets/pressable.dart';
import '../widgets/song_actions.dart';
import '../widgets/track_collection_view.dart';

class PlaylistScreen extends StatefulWidget {
  final Playlist playlist;

  const PlaylistScreen({super.key, required this.playlist});

  @override
  State<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends State<PlaylistScreen> {
  final _playlistRepo = PlaylistRepository();
  final _trackRepo = TrackRepository();

  List<Track> _tracks = [];
  bool _loading = true;
  late String _name;
  late bool _liked;
  LibraryService? _libSvc;

  @override
  void initState() {
    super.initState();
    _name = widget.playlist.name;
    _liked = widget.playlist.liked;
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
    final tracks = await _playlistRepo.getTracks(widget.playlist.id);
    if (!mounted) return;
    setState(() {
      _tracks = tracks;
      _loading = false;
    });
  }

  Future<void> _removeFromPlaylist(int index) async {
    final track = _tracks[index];
    await _playlistRepo.removeTrack(widget.playlist.id, track.id);
    PlaylistSyncService.instance.pushRemoveTrack(widget.playlist, track);
    if (!mounted) return;
    setState(() => _tracks.removeAt(index));
  }

  bool get _locked => widget.playlist.isLocked;

  /// "Add as playlist for me": makes an already-shared playlist show up in
  /// Your Library too. It's the same underlying playlist -- edits either
  /// device makes still apply to everyone, this just marks it as saved
  /// locally, mirroring how a foreign playlist starts out un-liked when
  /// PlaylistSyncService first pulls it in.
  Future<void> _toggleLiked() async {
    final next = !_liked;
    await _playlistRepo.setLiked(widget.playlist.id, next);
    if (!mounted) return;
    setState(() => _liked = next);
    NyxToast.show(
      context,
      next ? 'Added to Your Library' : 'Removed from Your Library',
      icon: next ? Icons.playlist_add_check : Icons.playlist_remove,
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
      // A locked (artist-sourced) playlist's track list can't be edited.
      removeLabel: _locked ? null : 'Remove from Playlist',
      onRemove: _locked ? null : () => _removeFromPlaylist(index),
    );
  }

  void _showOptions() {
    showOptionsSheet(
      context,
      title: _name,
      subtitle: trackCountLabel(_tracks.length),
      options: [
        SheetOption(
          icon: Icons.share_outlined,
          label: 'Share Playlist',
          onTap: () => SharePlus.instance.share(
            ShareParams(text: 'Check out my playlist "$_name" on Nyx'),
          ),
        ),
        // Only server-synced playlists have an id the embed page can load.
        if (widget.playlist.isShared)
          SheetOption(
            icon: Icons.code,
            label: 'Copy Embed Code',
            onTap: _copyEmbedCode,
          ),
        if (!_locked)
          SheetOption(
            icon: _liked ? Icons.playlist_remove : Icons.playlist_add_check,
            label: _liked ? 'Remove from Your Library' : 'Add to Your Library',
            onTap: _toggleLiked,
          ),
        if (!_locked)
          SheetOption(
            icon: Icons.edit_outlined,
            label: 'Rename Playlist',
            onTap: _renamePlaylist,
          ),
        SheetOption(
          icon: Icons.delete_outline,
          label: 'Delete Playlist',
          destructive: true,
          onTap: _deletePlaylist,
        ),
      ],
    );
  }

  /// Copies an <iframe> snippet for web/embed -- a Spotify-style player of
  /// this playlist that any page on the tailnet can drop in.
  Future<void> _copyEmbedCode() async {
    final src = '$kNyxWebUrl/embed/playlist/${widget.playlist.serverId}';
    final title = _name.replaceAll('"', '&quot;');
    final code = '<iframe src="$src" width="100%" height="560" frameborder="0" '
        'allow="autoplay; encrypted-media" loading="lazy" '
        'style="border-radius:12px" title="$title on Nyx"></iframe>';
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    NyxToast.show(context, 'Embed code copied', icon: Icons.code);
  }

  Future<void> _renamePlaylist() async {
    final newName = await askForName(
      context,
      title: 'Rename Playlist',
      action: 'Save Name',
      initial: _name,
    );

    if (newName == null || !mounted) return;
    await _playlistRepo.rename(widget.playlist.id, newName);
    PlaylistSyncService.instance.pushRename(widget.playlist, newName);
    if (!mounted) return;
    setState(() => _name = newName);
    NyxToast.show(context, 'Playlist renamed', icon: Icons.edit_outlined);
  }

  Future<void> _deletePlaylist() async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete Playlist?',
      message: widget.playlist.isShared
          ? '"$_name" will be permanently deleted on every device it\'s '
                'shared with. Its songs stay in Nyx.'
          : '"$_name" will be permanently deleted. Its songs stay in Nyx.',
      action: 'Delete Playlist',
    );

    if (!confirmed || !mounted) return;
    await _playlistRepo.delete(widget.playlist.id);
    PlaylistSyncService.instance.pushDelete(widget.playlist);
    if (!mounted) return;
    NyxToast.show(context, 'Playlist deleted', icon: Icons.delete_outline);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final count = trackCountLabel(_tracks.length);
    return TrackCollectionView(
      title: _name,
      subtitle: _locked ? '$count · Saved from artist' : count,
      thumbnailPath:
          widget.playlist.coverUrl ??
          (_tracks.isNotEmpty ? _tracks.first.thumbnailPath : null),
      tracks: _tracks,
      loading: _loading,
      onOptions: _showSongOptions,
      actions: [
        NyxIconButton(
          icon: Icons.more_horiz,
          tooltip: 'Playlist options',
          onPressed: _showOptions,
        ),
      ],
      empty: const EmptyState(
        icon: Icons.queue_music_rounded,
        title: 'This playlist is empty',
        message: 'Open the menu next to any song and choose Add to Playlist.',
      ),
    );
  }
}
