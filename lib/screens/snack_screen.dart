import 'package:flutter/material.dart';

import '../services/snack_presence_service.dart';
import '../widgets/form_page.dart';
import '../widgets/nyx_toast.dart';

/// Link Nyx to Snack so your Snack profile shows "Listening to Nyx".
class SnackScreen extends StatefulWidget {
  const SnackScreen({super.key});

  @override
  State<SnackScreen> createState() => _SnackScreenState();
}

class _SnackScreenState extends State<SnackScreen> {
  final _snack = SnackPresenceService.instance;
  late final _keyController = TextEditingController(text: _snack.linkKey ?? '');
  late final _urlController = TextEditingController(text: _snack.url);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _keyController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _link() async {
    if (_keyController.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await _snack.link(_keyController.text, _urlController.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
    if (err == null) NyxToast.show(context, 'Linked to Snack', icon: Icons.link);
  }

  Future<void> _unlink() async {
    setState(() => _busy = true);
    await _snack.unlink();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _keyController.clear();
    });
    NyxToast.show(context, 'Unlinked from Snack', icon: Icons.link_off);
  }

  @override
  Widget build(BuildContext context) {
    return FormPage(
      title: 'Snack',
      children: [
        const FormIntro(
          'Shows "Listening to Nyx" with the song you\'re playing on your Snack '
          'profile. It clears when you pause.\n\n'
          'In Snack, open Settings → Connections and copy your link key.',
        ),
        LabelledField(
          label: 'Link key',
          controller: _keyController,
          hint: 'snk_…',
          mono: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _link(),
        ),
        LabelledField(
          label: 'Snack address',
          controller: _urlController,
          hint: SnackPresenceService.defaultUrl,
          keyboardType: TextInputType.url,
        ),
        ElevatedButton(
          onPressed: _busy ? null : _link,
          child: BusyLabel(
            _snack.isLinked ? 'Save Changes' : 'Link Snack',
            busy: _busy,
          ),
        ),
        if (_snack.isLinked) ...[
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _busy ? null : _unlink,
            child: const Text('Unlink Snack'),
          ),
        ],
        if (_error != null) FormMessage(_error!, isError: true),
      ],
    );
  }
}
