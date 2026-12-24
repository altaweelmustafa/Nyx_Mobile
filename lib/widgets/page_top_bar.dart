import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'pressable.dart';

/// Back button, title and actions for every screen pushed over the tabs.
class PageTopBar extends StatelessWidget {
  final String? title;

  /// Collection screens fade the title in once their header scrolls away.
  final bool showTitle;
  final List<Widget> actions;

  const PageTopBar({
    super.key,
    this.title,
    this.showTitle = true,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            NyxIconButton(
              icon: Icons.arrow_back_ios_new,
              size: 20,
              tooltip: 'Back',
              onPressed: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: title == null
                  ? const SizedBox.shrink()
                  : ExcludeSemantics(
                      excluding: !showTitle,
                      child: AnimatedOpacity(
                        opacity: showTitle ? 1 : 0,
                        duration: AppMotion.swap,
                        child: Text(
                          title!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }
}

/// Mono caps label above a form field or a group of settings.
class FieldLabel extends StatelessWidget {
  final String text;

  const FieldLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text.toUpperCase(),
        semanticsLabel: text,
        style: const TextStyle(
          fontFamily: AppFonts.mono,
          fontFamilyFallback: AppFonts.fallback,
          fontSize: 11,
          fontWeight: FontWeight.w500,
          letterSpacing: 1.2,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}
