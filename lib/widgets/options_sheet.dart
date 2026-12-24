import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class SheetOption {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  const SheetOption({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });
}

/// A bottom sheet listing tappable options -- the shared look for every
/// "..." menu in the app (playlist actions, track actions, etc). [leading]
/// and [subtitle] show what the menu is about, e.g. the song's cover.
Future<void> showOptionsSheet(
  BuildContext context, {
  String? title,
  String? subtitle,
  Widget? leading,
  required List<SheetOption> options,
}) async {
  final selected = await showNyxSheet<SheetOption>(
    context,
    title: title,
    subtitle: subtitle,
    leading: leading,
    children: (sheetContext) => [
      for (final o in options)
        SheetTile(
          icon: o.icon,
          label: o.label,
          destructive: o.destructive,
          onTap: () => Navigator.of(sheetContext).pop(o),
        ),
    ],
  );

  selected?.onTap();
}

/// Sheet frame behind [showOptionsSheet] and the playlist picker. Scrolls
/// when its contents don't fit.
Future<T?> showNyxSheet<T>(
  BuildContext context, {
  String? title,
  String? subtitle,
  Widget? leading,
  required List<Widget> Function(BuildContext sheetContext) children,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) {
      final text = Theme.of(sheetContext).textTheme;
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.gutter,
                  0,
                  AppSpacing.gutter,
                  12,
                ),
                child: Row(
                  children: [
                    if (leading != null) ...[
                      leading,
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleLarge,
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodyMedium,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.only(
                  bottom: sheetContext.dockedBottomInset + 12,
                ),
                children: children(sheetContext),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class SheetTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool destructive;
  final VoidCallback onTap;

  const SheetTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = destructive ? AppColors.danger : AppColors.textPrimary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.gutter,
          vertical: 14,
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 24,
              color: destructive ? color : AppColors.textSecondary,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppFonts.sans,
                  fontFamilyFallback: AppFonts.fallback,
                  fontSize: 16,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
