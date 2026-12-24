import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/track.dart';
import '../services/audio_player_service.dart';
import '../theme/app_theme.dart';
import 'app_scaffold.dart';
import 'collection_header.dart';
import 'empty_state.dart';
import 'page_top_bar.dart';
import 'track_row.dart';
import 'track_row_tap.dart';

/// The whole of a single-collection screen (playlist, artist, liked songs,
/// history). The header scrolls away with the list so a phone screen is
/// mostly songs, and its title moves up into the top bar once it's gone.
class TrackCollectionView extends StatefulWidget {
  final String title;
  final String subtitle;
  final String? thumbnailPath;
  final bool circularThumbnail;
  final String? description;
  final List<Widget> actions;
  final List<Track> tracks;
  final bool loading;
  final bool showArtist;

  /// See AudioPlayerService.playQueue.
  final bool isPersonalPlaylist;
  final void Function(int index) onOptions;
  final Widget empty;

  const TrackCollectionView({
    super.key,
    required this.title,
    required this.subtitle,
    required this.thumbnailPath,
    required this.tracks,
    required this.loading,
    required this.onOptions,
    required this.empty,
    this.circularThumbnail = false,
    this.description,
    this.actions = const [],
    this.showArtist = true,
    this.isPersonalPlaylist = true,
  });

  @override
  State<TrackCollectionView> createState() => _TrackCollectionViewState();
}

class _TrackCollectionViewState extends State<TrackCollectionView> {
  bool _titleInBar = false;

  bool _onScroll(ScrollNotification n) {
    final scrolled = n.metrics.pixels > 72;
    if (n.metrics.axis == Axis.vertical && scrolled != _titleInBar) {
      setState(() => _titleInBar = scrolled);
    }
    return false;
  }

  void _play(int index) => handleTrackTap(
    context,
    widget.tracks,
    index,
    isPersonalPlaylist: widget.isPersonalPlaylist,
  );

  @override
  Widget build(BuildContext context) {
    final currentTrackId = context.select<AudioPlayerService, String?>(
      (svc) => svc.currentTrack?.id,
    );
    final tracks = widget.tracks;
    final description = widget.description;

    return AppScaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            PageTopBar(
              title: widget.title,
              showTitle: _titleInBar,
              actions: widget.actions,
            ),
            Expanded(
              child: widget.loading
                  ? const PageLoading()
                  : NotificationListener<ScrollNotification>(
                      onNotification: _onScroll,
                      // Built with its own context: AppScaffold reports the
                      // docked player's height as bottom padding below it.
                      child: Builder(
                        builder: (context) => CustomScrollView(
                          slivers: [
                            SliverToBoxAdapter(
                              child: CollectionHeader(
                                title: widget.title,
                                subtitle: widget.subtitle,
                                thumbnailPath: widget.thumbnailPath,
                                circular: widget.circularThumbnail,
                                onPlayAll: tracks.isEmpty
                                    ? null
                                    : () => _play(0),
                              ),
                            ),
                            if (description != null && description.isNotEmpty)
                              SliverToBoxAdapter(
                                child: _Description(description),
                              ),
                            if (tracks.isEmpty)
                              SliverFillRemaining(
                                hasScrollBody: false,
                                child: widget.empty,
                              )
                            else
                              SliverList.builder(
                                itemCount: tracks.length,
                                itemBuilder: (_, i) => TrackRow(
                                  track: tracks[i],
                                  isNowPlaying: tracks[i].id == currentTrackId,
                                  showArtist: widget.showArtist,
                                  onTap: () => _play(i),
                                  onOptions: () => widget.onOptions(i),
                                ),
                              ),
                            SliverToBoxAdapter(
                              child: SizedBox(
                                height:
                                    MediaQuery.paddingOf(context).bottom + 16,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Artist bio: three lines, tap for the rest.
class _Description extends StatefulWidget {
  final String text;

  const _Description(this.text);

  @override
  State<_Description> createState() => _DescriptionState();
}

class _DescriptionState extends State<_Description> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _expanded = !_expanded),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter,
          0,
          AppSpacing.gutter,
          16,
        ),
        child: AnimatedSize(
          duration: context.reduceMotion ? Duration.zero : AppMotion.swap,
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: double.infinity,
            child: Text(
              widget.text,
              maxLines: _expanded ? null : 3,
              overflow: _expanded ? null : TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                height: 1.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
