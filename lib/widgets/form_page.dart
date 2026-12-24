import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'app_scaffold.dart';
import 'page_top_bar.dart';

/// Frame for settings- and form-shaped screens: title bar plus a scrolling
/// column, capped to a readable width on desktop.
class FormPage extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const FormPage({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                PageTopBar(title: title),
                Expanded(
                  child: Builder(
                    builder: (context) => ListView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.gutter,
                        8,
                        AppSpacing.gutter,
                        MediaQuery.paddingOf(context).bottom + 24,
                      ),
                      children: children,
                    ),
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

/// Body copy at the top of a form.
class FormIntro extends StatelessWidget {
  final String text;

  const FormIntro(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.5),
    ),
  );
}

/// Labelled text field. 16px text -- anything smaller makes iOS Safari zoom
/// the page when the field is focused.
class LabelledField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool autofocus;
  final bool mono;
  final bool autocorrect;
  final ValueChanged<String>? onSubmitted;

  const LabelledField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.textInputAction,
    this.autofocus = false,
    this.mono = false,
    this.autocorrect = false,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: FieldLabel(label)),
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            autofocus: autofocus,
            autocorrect: autocorrect,
            enableSuggestions: autocorrect,
            onSubmitted: onSubmitted,
            style: TextStyle(
              fontFamily: mono ? AppFonts.mono : AppFonts.sans,
              fontFamilyFallback: AppFonts.fallback,
              fontSize: 16,
              color: AppColors.textPrimary,
            ),
            decoration: InputDecoration(hintText: hint),
          ),
        ),
      ],
    ),
  );
}

/// Outcome of a form action, next to the button that caused it.
class FormMessage extends StatelessWidget {
  final String text;
  final bool isError;

  const FormMessage(this.text, {super.key, required this.isError});

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppColors.danger : AppColors.success;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline_rounded,
              size: 20,
              color: color,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(color: color, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Button label that turns into a spinner without resizing the button.
class BusyLabel extends StatelessWidget {
  final String text;
  final bool busy;

  const BusyLabel(this.text, {super.key, required this.busy});

  @override
  Widget build(BuildContext context) => busy
      ? SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2.5,
            color: AppColors.textSecondary,
            semanticsLabel: text,
          ),
        )
      : Text(text);
}
