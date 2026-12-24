import 'package:flutter/material.dart';
import '../models/track.dart';
import '../screens/track_view_screen.dart';
import '../theme/app_theme.dart';

/// Opens the full player. It rises from the mini player at the bottom and
/// drops back into it, the same way from every screen.
Route<void> playerRoute(Track track) => PageRouteBuilder(
  transitionDuration: AppMotion.enter,
  reverseTransitionDuration: AppMotion.exit,
  pageBuilder: (_, __, ___) => TrackViewScreen(track: track),
  transitionsBuilder: (context, animation, __, child) {
    if (context.reduceMotion) {
      return FadeTransition(opacity: animation, child: child);
    }
    return SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(
        CurvedAnimation(
          parent: animation,
          curve: AppMotion.easeOut,
          reverseCurve: Curves.easeInCubic,
        ),
      ),
      child: child,
    );
  },
);

void openPlayer(BuildContext context, Track track) =>
    Navigator.of(context).push(playerRoute(track));
