import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Lays out already-built card widgets as a horizontal-scrolling strip
/// below the desktop breakpoint -- preserving the app's existing phone
/// behavior exactly -- or a wrapping grid above it, so the extra width of
/// a desktop window gets used instead of staying a narrow scrolling lane.
/// The cards themselves ([children]) don't change between the two modes,
/// only the container that lays them out.
class ResponsiveCardRow extends StatelessWidget {
  final List<Widget> children;

  /// Strip height at normal text size; [mobileTextHeight] is the part of it
  /// that is text, and grows with the user's font size.
  final double mobileHeight;
  final double mobileTextHeight;
  final double spacing;

  const ResponsiveCardRow({
    super.key,
    required this.children,
    required this.mobileHeight,
    this.mobileTextHeight = 0,
    this.spacing = 12,
  });

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();

    if (!context.isDesktop) {
      return SizedBox(
        height:
            mobileHeight -
            mobileTextHeight +
            MediaQuery.textScalerOf(context).scale(mobileTextHeight),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
          itemCount: children.length,
          separatorBuilder: (_, __) => SizedBox(width: spacing),
          itemBuilder: (_, i) => children[i],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
      child: Wrap(spacing: spacing, runSpacing: 16, children: children),
    );
  }
}
