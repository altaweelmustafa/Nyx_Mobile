import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../config.dart';
import '../theme/app_theme.dart';
import '../models/track.dart';
import '../repositories/playlist_repository.dart';
import '../repositories/track_repository.dart';
import '../services/artwork_color_service.dart';
import '../services/audio_player_service.dart';
import '../services/jam_service.dart';
import '../widgets/artist_label.dart';
import '../widgets/bluetooth_indicator.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/loop_mode_button.dart';
import '../services/waveform_service.dart';
import '../widgets/nyx_toast.dart';
import '../widgets/options_sheet.dart';
import '../widgets/pressable.dart';
import '../widgets/song_actions.dart';
import '../widgets/track_thumbnail.dart';
import '../widgets/volume_control.dart';
import '../widgets/waveform_scrubber.dart';
import 'lyrics_screen.dart';

/// Album art fills the available width via AspectRatio, so the generic
/// [kDesktopContentMaxWidth] (1040, meant for list-shaped screens) would
/// blow the art up to ~960px square. Cap this screen at a narrower,
/// player-card-shaped width instead, the way a desktop "now playing" view
/// (Spotify, Apple Music) stays narrow even in a wide window.
const _kPlayerMaxWidth = 420.0;

class TrackViewScreen extends StatefulWidget {
  final Track track;

  const TrackViewScreen({super.key, required this.track});

  @override
  State<TrackViewScreen> createState() => _TrackViewScreenState();
}

class _TrackViewScreenState extends State<TrackViewScreen> {
  final _trackRepo = TrackRepository();
  final _playlistRepo = PlaylistRepository();
  late bool _liked;
  double? _dragProgress;
  double _dragY = 0;
  List<double>? _waveformBars;
  String? _loadedTrackId;
  AudioPlayerService? _svc;
  Color? _bgColor;

  @override
  void initState() {
    super.initState();
    _liked = widget.track.liked;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AudioPlayerService>().play(widget.track);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _svc?.removeListener(_onTrackChanged);
    _svc = context.read<AudioPlayerService>();
    _svc!.addListener(_onTrackChanged);
    _maybeReloadWaveform(_svc!.currentTrack ?? widget.track);
  }

  void _onTrackChanged() {
    final track = _svc?.currentTrack;
    if (track != null && track.id != _loadedTrackId) {
      setState(() {
        _liked = track.liked;
        _waveformBars = null;
      });
      _maybeReloadWaveform(track);
    }
  }

  void _maybeReloadWaveform(Track track) {
    if (track.id == _loadedTrackId) return;
    _loadedTrackId = track.id;
    _loadWaveform(track);
    _loadBackgroundColor(track);
  }

  Future<void> _loadWaveform(Track track) async {
    final bars = await WaveformService.extract(track.audioUrl);
    if (mounted) setState(() => _waveformBars = bars);
  }

  Future<void> _loadBackgroundColor(Track track) async {
    final color = await ArtworkColorService.extract(track.thumbnailPath);
    if (!mounted || track.id != _loadedTrackId) return;
    setState(
      () => _bgColor = color == null
          ? null
          : ArtworkColorService.tuneForBackground(color),
    );
  }

  @override
  void dispose() {
    _svc?.removeListener(_onTrackChanged);
    super.dispose();
  }

  void _share(Track track) {
    final caption = '${track.title} — ${track.artist}';
    // Locally-added tracks (never synced from orc) have no slug, so there's
    // no stable id to build a link from -- share the caption alone rather
    // than a link that would 404 for the recipient.
    final slug = track.slug;
    SharePlus.instance.share(
      ShareParams(
        text: slug == null ? caption : '$caption\n$kDefaultServerUrl/t/$slug',
      ),
    );
  }

  Future<void> _addToPlaylist(Track track) =>
      addTrackToPlaylist(context, track, _playlistRepo);

  void _showTrackOptions(Track track) {
    showOptionsSheet(
      context,
      title: track.title,
      subtitle: track.artist,
      leading: TrackThumbnail(size: 48, assetPath: track.thumbnailPath),
      options: [
        SheetOption(
          icon: Icons.playlist_add,
          label: 'Add to Playlist',
          onTap: () => _addToPlaylist(track),
        ),
        SheetOption(
          icon: Icons.share_outlined,
          label: 'Share',
          onTap: () => _share(track),
        ),
        SheetOption(
          icon: Icons.delete_outline,
          label: 'Remove from Library',
          destructive: true,
          onTap: () => _removeFromLibrary(track),
        ),
      ],
    );
  }

  Future<void> _removeFromLibrary(Track track) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Remove from Library?',
      message: '"${track.title}" will be permanently deleted.',
      action: 'Delete Song',
    );

    if (!confirmed || !mounted) return;
    await _trackRepo.deleteTrack(track.id);
    if (!mounted) return;
    NyxToast.show(context, 'Removed from Library', icon: Icons.delete_outline);
    Navigator.of(context).pop();
  }

  void _toggleLiked(Track track) {
    final liked = !_liked;
    setState(() => _liked = liked);
    _trackRepo.setLiked(track.id, liked);
    NyxToast.show(
      context,
      liked ? 'Added to Liked Songs' : 'Removed from Liked Songs',
      icon: liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
    );
  }

  // ── Swipe down to close ────────────────────────────────────────────────────

  void _onDragUpdate(DragUpdateDetails d) => setState(
    () => _dragY = (_dragY + d.primaryDelta!).clamp(0.0, double.infinity),
  );

  void _onDragEnd(DragEndDetails d) {
    if (_dragY > 120 || (_dragY > 0 && (d.primaryVelocity ?? 0) > 600)) {
      Navigator.of(context).pop();
    } else {
      setState(() => _dragY = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final svc = context.watch<AudioPlayerService>();
    final track = svc.currentTrack ?? widget.track;
    final isDesktop = context.isDesktop;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: _bgColor ?? AppColors.background),
        duration: AppMotion.enter,
        builder: (context, color, child) => DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [color ?? AppColors.background, AppColors.background],
            ),
          ),
          child: child,
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: isDesktop ? null : _onDragUpdate,
          onVerticalDragEnd: isDesktop ? null : _onDragEnd,
          onVerticalDragCancel: () {
            if (_dragY != 0) setState(() => _dragY = 0);
          },
          child: AnimatedContainer(
            // Follows the finger exactly; animates only when let go.
            duration: _dragY > 0 ? Duration.zero : AppMotion.exit,
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(0, _dragY, 0),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: isDesktop ? _kPlayerMaxWidth : 520,
                ),
                child: SafeArea(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      // The art takes whatever height the controls leave, so
                      // nothing scrolls unless the screen is really short.
                      final minHeight = isDesktop ? 600.0 : 520.0;
                      final fits = constraints.maxHeight >= minHeight;
                      return SingleChildScrollView(
                        physics: fits
                            ? const NeverScrollableScrollPhysics()
                            : null,
                        child: SizedBox(
                          height: fits ? constraints.maxHeight : minHeight,
                          child: _content(context, svc, track),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, AudioPlayerService svc, Track track) {
    final following = context.watch<JamService>().role == JamRole.client;
    final progress = _dragProgress ?? svc.progress;
    // While scrubbing, the clock shows where you'd land.
    final dragging = _dragProgress;
    final position = dragging == null
        ? svc.positionLabel
        : _clock(svc.duration * dragging);
    const inset = EdgeInsets.symmetric(horizontal: 28);

    return Column(
      children: [
        // ── Top bar ──────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: SizedBox(
            height: 56,
            child: Row(
              children: [
                NyxIconButton(
                  icon: Icons.keyboard_arrow_down_rounded,
                  size: 32,
                  tooltip: 'Close player',
                  onPressed: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: Text(
                    'Now Playing',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                NyxIconButton(
                  icon: Icons.more_vert,
                  tooltip: 'Song options',
                  onPressed: () => _showTrackOptions(track),
                ),
              ],
            ),
          ),
        ),

        // ── Album art ────────────────────────────────────────────────────
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 8, 28, 20),
            child: Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: Hero(
                  tag: 'track-art-${track.id}',
                  child: TrackThumbnail(
                    size: double.infinity,
                    assetPath: track.thumbnailPath,
                    borderRadius: 16,
                  ),
                ),
              ),
            ),
          ),
        ),

        // ── Track info + like ────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 0, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(
                        context,
                      ).textTheme.headlineMedium?.copyWith(height: 1.2),
                    ),
                    const SizedBox(height: 4),
                    ArtistLabel(
                      artist: track.artist,
                      thumbnailPath: track.thumbnailPath,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyLarge!.copyWith(fontSize: 16),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              NyxIconButton(
                icon: _liked
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                size: 28,
                color: _liked ? AppColors.accent : AppColors.textPrimary,
                toggled: _liked,
                tooltip: _liked
                    ? 'Remove from Liked Songs'
                    : 'Add to Liked Songs',
                onPressed: () => _toggleLiked(track),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // ── Waveform scrubber ────────────────────────────────────────────
        // Stays put while a song loads; the play button shows the spinner.
        Padding(
          padding: inset,
          child: WaveformScrubber(
            progress: progress,
            height: 44,
            hitPadding: 4,
            bars: _waveformBars,
            passiveColor: const Color(0x59FFFFFF),
            onChanged: following || svc.isLoading
                ? null
                : (v) => setState(() => _dragProgress = v),
            onChangeEnd: following || svc.isLoading
                ? null
                : (v) {
                    setState(() => _dragProgress = null);
                    svc.seekToFraction(v);
                  },
          ),
        ),
        Padding(
          padding: inset,
          child: Row(
            children: [
              Text(position, style: _clockStyle),
              Expanded(
                child: following
                    ? const Text(
                        'Host is in control',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AppFonts.sans,
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      )
                    : const Center(
                        child: BluetoothIndicator(
                          iconSize: 14,
                          fontSize: 12,
                          nameWidth: 140,
                        ),
                      ),
              ),
              Text(svc.durationLabel, style: _clockStyle),
            ],
          ),
        ),

        const SizedBox(height: 8),

        // ── Transport controls ───────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Opacity(
            opacity: following ? 0.4 : 1.0,
            child: IgnorePointer(
              ignoring: following,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ShuffleButton(
                    enabled: svc.isShuffle,
                    onTap: svc.toggleShuffle,
                  ),
                  NyxIconButton(
                    icon: Icons.skip_previous_rounded,
                    tooltip: 'Previous',
                    size: 40,
                    targetSize: 56,
                    onPressed: svc.playPrevious,
                  ),
                  NyxIconButton(
                    icon: svc.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    tooltip: svc.isPlaying ? 'Pause' : 'Play',
                    size: 40,
                    targetSize: 72,
                    color: AppColors.background,
                    background: AppColors.textPrimary,
                    loading: svc.isLoading,
                    onPressed: svc.togglePlayPause,
                  ),
                  NyxIconButton(
                    icon: Icons.skip_next_rounded,
                    tooltip: 'Next',
                    size: 40,
                    targetSize: 56,
                    onPressed: svc.playNext,
                  ),
                  LoopModeButton(
                    loopMode: svc.loopMode,
                    onTap: svc.toggleRepeat,
                  ),
                ],
              ),
            ),
          ),
        ),

        // ── Volume (desktop only -- mobile uses OS volume) ──────────────
        if (context.isDesktop) ...[
          const SizedBox(height: 8),
          const VolumeControl(sliderWidth: 140),
        ],

        const SizedBox(height: 8),

        // ── Bottom actions ───────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              _ActionButton(
                icon: Icons.playlist_add_rounded,
                label: 'Playlist',
                onTap: () => _addToPlaylist(track),
              ),
              _ActionButton(
                icon: Icons.lyrics_outlined,
                label: 'Lyrics',
                // `track` (svc.currentTrack ?? widget.track), not
                // widget.track -- this screen stays open across playback
                // advancing to the next track, so widget.track can be stale.
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => LyricsScreen(track: track)),
                ),
              ),
              _ActionButton(
                icon: Icons.ios_share_rounded,
                label: 'Share',
                onTap: () => _share(track),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  static const _clockStyle = TextStyle(
    fontFamily: AppFonts.mono,
    fontSize: 12,
    color: AppColors.textSecondary,
  );

  static String _clock(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Pressable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              Icon(icon, color: AppColors.textPrimary, size: 24),
              const SizedBox(height: 4),
              Text(label, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
