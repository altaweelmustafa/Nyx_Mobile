import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import '../config.dart';
import '../theme/app_theme.dart';
import '../widgets/form_page.dart';
import '../widgets/nyx_toast.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/pressable.dart';
import 'snack_screen.dart';
import 'sync_screen.dart';

/// Minimal settings -- just the handful of things that actually need a
/// setting: where the library syncs from, clearing cached art, and the
/// app version. No account section -- entry is gated by tailnet presence
/// (see start_screen.dart / TailnetService), not a signed-in session, so
/// there's nothing to log out of.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _clearingCache = false;

  Future<void> _clearImageCache() async {
    setState(() => _clearingCache = true);
    await DefaultCacheManager().emptyCache();
    if (!mounted) return;
    setState(() => _clearingCache = false);
    NyxToast.show(
      context,
      'Image cache cleared',
      icon: Icons.delete_sweep_outlined,
    );
  }

  void _open(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    return FormPage(
      title: 'Settings',
      children: [
        const FieldLabel('Library'),
        _SettingsRow(
          icon: Icons.sync_rounded,
          title: 'Sync Library',
          subtitle: 'Server address and catalog sync',
          onTap: () => _open(const SyncScreen()),
        ),
        const SizedBox(height: 24),
        const FieldLabel('Connections'),
        _SettingsRow(
          icon: Icons.link_rounded,
          title: 'Snack',
          subtitle: 'Show what you\'re listening to on your profile',
          onTap: () => _open(const SnackScreen()),
        ),
        const SizedBox(height: 24),
        const FieldLabel('Storage'),
        _SettingsRow(
          icon: Icons.delete_sweep_outlined,
          title: 'Clear Image Cache',
          subtitle: 'Frees space used by cached album art',
          onTap: _clearingCache ? null : _clearImageCache,
          trailing: _clearingCache
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.accent,
                  ),
                )
              : const SizedBox.shrink(),
        ),
        const SizedBox(height: 24),
        const FieldLabel('About'),
        const _SettingsRow(
          icon: Icons.info_outline_rounded,
          title: 'Nyx',
          subtitle: 'Version $kAppVersion',
          trailing: SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  /// Defaults to a chevron, for rows that open another screen.
  final Widget? trailing;

  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final row = Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.textSecondary, size: 22),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleMedium),
                const SizedBox(height: 2),
                Text(subtitle, style: text.bodyMedium),
              ],
            ),
          ),
          const SizedBox(width: 8),
          trailing ??
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondary,
                size: 22,
              ),
        ],
      ),
    );
    if (onTap == null) return row;
    return Pressable(
      onTap: onTap,
      borderRadius: 14,
      pressedScale: 0.985,
      child: row,
    );
  }
}
