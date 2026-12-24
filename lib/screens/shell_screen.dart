import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../repositories/profile_repository.dart';
import '../theme/app_theme.dart';
import '../services/audio_player_service.dart';
import '../services/catalog_sync_service.dart';
import '../widgets/app_scaffold.dart';
import '../widgets/desktop_player_bar.dart';
import '../widgets/mini_player.dart';
import '../widgets/home_mini_player.dart';
import '../widgets/player_route.dart';
import '../widgets/pressable.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'search_screen.dart';
import 'profile_screen.dart';

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  int _currentIndex = 0;

  final _screens = const [HomeScreen(), LibraryScreen(), SearchScreen()];

  @override
  void initState() {
    super.initState();
    _autoSync();
  }

  /// Fires once whenever the app is opened (ShellScreen is the main app
  /// shell, mounted right after the login/start screen). Best-effort and
  /// silent -- if the server isn't reachable (e.g. off the tailnet), it
  /// just fails quietly exactly like it would if you never synced at all.
  /// Manual "Sync Now" in Settings still shows its own errors.
  Future<void> _autoSync() async {
    try {
      final url = await ProfileRepository().getServerUrl();
      await CatalogSyncService().syncFromServer(url);
    } catch (_) {
      // Silent -- LibraryService only fires on a successful sync with
      // actual changes, so nothing to reconcile here either.
    }
  }

  void _openPlayer() {
    final track = context.read<AudioPlayerService>().currentTrack;
    if (track != null) openPlayer(context, track);
  }

  void _selectTab(int index) {
    // Tabs stay alive in the background, so drop Search's keyboard.
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _currentIndex = index);
  }

  void _openProfile() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ProfileScreen()));
  }

  @override
  Widget build(BuildContext context) {
    // All tabs stay mounted, so each keeps its scroll position and search.
    final tabs = IndexedStack(index: _currentIndex, children: _screens);

    if (context.isDesktop) {
      // Sidebar nav + a full-width player bar pinned under the content,
      // instead of the phone's bottom tab bar + floating mini player.
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  _Sidebar(
                    currentIndex: _currentIndex,
                    onTap: _selectTab,
                    onProfileTap: _openProfile,
                  ),
                  Expanded(child: tabs),
                ],
              ),
            ),
            DesktopPlayerBar(onTap: _openPlayer),
          ],
        ),
      );
    }

    // On the phone/tablet shell, back should feel like navigating the app,
    // not exiting it: if you're on any tab other than Home, back takes you
    // to Home first. Only pressing back while already on Home actually
    // pops the shell (i.e. exits), matching normal Android expectations.
    return PopScope(
      canPop: _currentIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        setState(() => _currentIndex = 0);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        // Lists run under the dock and get its height as bottom padding.
        extendBody: true,
        body: tabs,
        bottomNavigationBar: DockFade(
          solidHeight: _BottomNav.height + context.dockedBottomInset,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Home gets the full card, other tabs the compact player.
              if (_currentIndex == 0 && HomeMiniPlayer.fits(context))
                HomeMiniPlayer(onTap: _openPlayer)
              else
                MiniPlayer(onTap: _openPlayer),
              _BottomNav(
                currentIndex: _currentIndex,
                onTap: _selectTab,
                onProfileTap: _openProfile,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Sidebar nav (desktop) ────────────────────────────────────────────────────

class _Sidebar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback onProfileTap;

  const _Sidebar({
    required this.currentIndex,
    required this.onTap,
    required this.onProfileTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(right: BorderSide(color: AppColors.divider)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'NYX',
              style: TextStyle(
                fontFamily: AppFonts.mono,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
                letterSpacing: 2,
              ),
            ),
          ),
          const SizedBox(height: 32),
          _SidebarItem(
            icon: Icons.home_rounded,
            label: 'Home',
            isSelected: currentIndex == 0,
            onTap: () => onTap(0),
          ),
          _SidebarItem(
            icon: Icons.library_music_outlined,
            label: 'Library',
            isSelected: currentIndex == 1,
            onTap: () => onTap(1),
          ),
          _SidebarItem(
            icon: Icons.search_rounded,
            label: 'Search',
            isSelected: currentIndex == 2,
            onTap: () => onTap(2),
          ),
          const Spacer(),
          _SidebarItem(
            icon: Icons.person_outline_rounded,
            label: 'Profile',
            isSelected: false,
            onTap: onProfileTap,
          ),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _SidebarItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? AppColors.textPrimary : AppColors.textSecondary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Semantics(
        selected: isSelected,
        child: Pressable(
          onTap: onTap,
          borderRadius: 10,
          pressedScale: 0.985,
          child: Container(
            decoration: BoxDecoration(
              color: isSelected ? AppColors.surfaceHigh : null,
              borderRadius: BorderRadius.circular(10),
            ),
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(icon, size: 22, color: color),
                const SizedBox(width: 14),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: AppFonts.sans,
                    fontFamilyFallback: AppFonts.fallback,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: color,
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

// ── Bottom navigation bar ──────────────────────────────────────────────────────

class _BottomNav extends StatelessWidget {
  static const height = 58.0;

  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback onProfileTap;

  const _BottomNav({
    required this.currentIndex,
    required this.onTap,
    required this.onProfileTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(8, 0, 8, context.dockedBottomInset),
      child: Row(
        children: [
          _NavItem(
            icon: Icons.home_outlined,
            selectedIcon: Icons.home_rounded,
            label: 'Home',
            isSelected: currentIndex == 0,
            onTap: () => onTap(0),
          ),
          _NavItem(
            icon: Icons.library_music_outlined,
            selectedIcon: Icons.library_music_rounded,
            label: 'Library',
            isSelected: currentIndex == 1,
            onTap: () => onTap(1),
          ),
          _NavItem(
            icon: Icons.search_rounded,
            selectedIcon: Icons.search_rounded,
            label: 'Search',
            isSelected: currentIndex == 2,
            onTap: () => onTap(2),
          ),
          _NavItem(
            icon: Icons.person_outline_rounded,
            selectedIcon: Icons.person_rounded,
            label: 'Profile',
            isSelected: false,
            onTap: onProfileTap,
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? AppColors.accent : AppColors.textSecondary;
    return Expanded(
      child: Semantics(
        selected: isSelected,
        child: Pressable(
          onTap: onTap,
          child: SizedBox(
            height: _BottomNav.height,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isSelected ? selectedIcon : icon,
                  size: 26,
                  color: color,
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  // The bar has a fixed height; huge text would overflow it.
                  textScaler: MediaQuery.textScalerOf(
                    context,
                  ).clamp(maxScaleFactor: 1.2),
                  style: TextStyle(
                    fontFamily: AppFonts.sans,
                    fontFamilyFallback: AppFonts.fallback,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: color,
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
