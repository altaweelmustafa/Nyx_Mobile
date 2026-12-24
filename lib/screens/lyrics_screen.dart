import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/app_theme.dart';
import '../models/track.dart';
import '../services/artwork_color_service.dart';
import '../services/lyrics_service.dart';
import '../services/audio_player_service.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/artist_label.dart';
import '../widgets/empty_state.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/track_thumbnail.dart';

class LyricsScreen extends StatefulWidget {
  final Track track;

  const LyricsScreen({super.key, required this.track});

  @override
  State<LyricsScreen> createState() => _LyricsScreenState();
}

class _LyricsScreenState extends State<LyricsScreen> {
  List<LrcLine> _lines = [];
  int _activeIndex = -1;
  bool _isLoading = true;
  final _scrollController = ScrollController();
  // Key list for scrolling to the active line
  final List<GlobalKey> _keys = [];
  bool _userScrolling = false;
  Color? _bgColor;

  @override
  void initState() {
    super.initState();
    _loadLyrics();
    _loadBackgroundColor();
  }

  Future<void> _loadBackgroundColor() async {
    final color = await ArtworkColorService.extract(widget.track.thumbnailPath);
    if (!mounted || color == null) return;
    setState(() => _bgColor = ArtworkColorService.tuneForBackground(color));
  }

  Future<void> _loadLyrics() async {
    final lines = await LyricsService.load(widget.track.lyricsPath);
    if (!mounted) return;
    setState(() {
      _lines = lines;
      _isLoading = false;
      _keys.clear();
      _keys.addAll(List.generate(lines.length, (_) => GlobalKey()));
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToActive(int index) {
    if (_userScrolling) return;
    if (index < 0 || index >= _keys.length) return;
    final ctx = _keys[index].currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.3, // keep active line at ~30% from top
      duration: context.reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 350),
      curve: AppMotion.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final svc = context.watch<AudioPlayerService>();
    final newActive = LyricsService.activeIndex(_lines, svc.position);

    if (newActive != _activeIndex) {
      _activeIndex = newActive;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scrollToActive(_activeIndex),
      );
    }

    return AppScaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_bgColor ?? AppColors.background, AppColors.background],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              const PageTopBar(title: 'Lyrics'),

              // ── Track ────────────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.gutter,
                  4,
                  AppSpacing.gutter,
                  12,
                ),
                child: Row(
                  children: [
                    TrackThumbnail(
                      size: 48,
                      assetPath: widget.track.thumbnailPath,
                      borderRadius: 6,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          ArtistLabel(
                            artist: widget.track.artist,
                            thumbnailPath: widget.track.thumbnailPath,
                            style: Theme.of(context).textTheme.bodyMedium!,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ── Lyrics ───────────────────────────────────────────────────────
              Expanded(
                child: _lines.isEmpty
                    ? _emptyState(widget.track.lyricsPath, _isLoading)
                    : NotificationListener<ScrollNotification>(
                        onNotification: (n) {
                          // Detect user scrolling to suppress auto-scroll temporarily
                          if (n is ScrollStartNotification &&
                              n.dragDetails != null) {
                            _userScrolling = true;
                          } else if (n is ScrollEndNotification) {
                            Future.delayed(const Duration(seconds: 3), () {
                              if (mounted) _userScrolling = false;
                            });
                          }
                          return false;
                        },
                        child: _fadeEdges(
                          // Not a lazy list: auto-scroll needs every line laid
                          // out to find one that's off screen.
                          Builder(
                            builder: (context) => SingleChildScrollView(
                              controller: _scrollController,
                              padding: EdgeInsets.fromLTRB(
                                AppSpacing.gutter,
                                24,
                                AppSpacing.gutter,
                                MediaQuery.paddingOf(context).bottom + 120,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (var i = 0; i < _lines.length; i++)
                                    _line(context, svc, i),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fadeEdges(Widget child) => ShaderMask(
    shaderCallback: (rect) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: const [Color(0x00000000), Color(0xFF000000)],
      stops: [0, 24 / rect.height],
    ).createShader(rect),
    blendMode: BlendMode.dstIn,
    child: child,
  );

  /// One size and weight for every line, so becoming active only changes
  /// color -- growing the text re-wrapped lines and shoved the rest around.
  Widget _line(BuildContext context, AudioPlayerService svc, int i) {
    final isActive = i == _activeIndex;
    return GestureDetector(
      key: _keys[i],
      behavior: HitTestBehavior.opaque,
      onTap: () {
        // Tap a line to seek there
        final ms = _lines[i].timestamp.inMilliseconds;
        final total = svc.duration.inMilliseconds;
        if (total > 0) svc.seekToFraction(ms / total);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: AnimatedDefaultTextStyle(
          duration: AppMotion.exit,
          style: TextStyle(
            fontFamily: AppFonts.sans,
            fontFamilyFallback: AppFonts.fallback,
            fontSize: 22,
            fontWeight: FontWeight.w700,
            height: 1.35,
            color: isActive ? Colors.white : const Color(0x8CFFFFFF),
          ),
          child: Text(_lines[i].text),
        ),
      ),
    );
  }

  Widget _emptyState(String? path, bool isLoading) {
    if (path != null && isLoading) return const PageLoading();

    return EmptyState(
      icon: Icons.lyrics_outlined,
      title: path == null ? 'No lyrics for this song' : 'Couldn\'t load lyrics',
      message: path == null
          ? null
          : 'Check that Tailscale is connected, then open lyrics again.',
    );
  }
}
