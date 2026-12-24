import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/audio_player_service.dart';
import '../theme/app_theme.dart';
import 'desktop_player_bar.dart';
import 'mini_player.dart';
import 'player_route.dart';

/// A Scaffold that docks a playback bar to the bottom of the screen
/// whenever a track is loaded, so playback controls stay reachable
/// everywhere in the app (not just the three shell tabs) -- the compact
/// [MiniPlayer] on phone, the full-width [DesktopPlayerBar] on desktop.
/// Renders nothing extra when there's no current track -- both collapse to
/// zero height themselves. On desktop, [body] is also capped at
/// [kDesktopContentMaxWidth] and centered instead of stretching full width.
///
/// On phone the body runs underneath the floating mini player, and its
/// height is reported to the body as MediaQuery bottom padding -- scrolling
/// screens should add that to their own bottom padding.
class AppScaffold extends StatelessWidget {
  final Widget body;

  const AppScaffold({super.key, required this.body});

  void _openPlayer(BuildContext context) {
    final track = context.read<AudioPlayerService>().currentTrack;
    if (track != null) openPlayer(context, track);
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = context.isDesktop;

    return Scaffold(
      backgroundColor: AppColors.background,
      extendBody: !isDesktop,
      body: boundToDesktopWidth(context, body),
      bottomNavigationBar: isDesktop
          ? DesktopPlayerBar(onTap: () => _openPlayer(context))
          : DockFade(
              child: Padding(
                padding: EdgeInsets.only(bottom: context.dockedBottomInset),
                child: MiniPlayer(onTap: () => _openPlayer(context)),
              ),
            ),
    );
  }
}

/// Fades the list out behind whatever is docked at the bottom, instead of
/// cutting it off with a hard edge. The lowest [solidHeight] is fully opaque,
/// so nothing shows through behind nav labels.
class DockFade extends StatelessWidget {
  final double solidHeight;
  final Widget child;

  const DockFade({super.key, this.solidHeight = 0, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: Column(
              children: [
                const Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00111111), AppColors.background],
                      ),
                    ),
                    child: SizedBox.expand(),
                  ),
                ),
                ColoredBox(
                  color: AppColors.background,
                  child: SizedBox(height: solidHeight, width: double.infinity),
                ),
              ],
            ),
          ),
        ),
        Padding(padding: const EdgeInsets.only(top: 16), child: child),
      ],
    );
  }
}
