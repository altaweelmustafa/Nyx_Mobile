import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../config.dart';
import '../db/app_database.dart';
import '../repositories/profile_repository.dart';
import '../services/catalog_sync_service.dart';
import '../services/library_service.dart';
import '../services/playlist_sync_service.dart';
import '../widgets/form_page.dart';
import '../widgets/nyx_toast.dart';

class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  final _profileRepo = ProfileRepository();
  final _syncService = CatalogSyncService();
  final _playlistSyncService = PlaylistSyncService.instance;
  final _urlController = TextEditingController();

  bool _loading = true;
  bool _syncing = false;
  String? _resultMessage;
  bool _resultIsError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final url = await _profileRepo.getServerUrl();
    if (!mounted) return;
    setState(() {
      _urlController.text = url;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _sync() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) return;

    setState(() {
      _syncing = true;
      _resultMessage = null;
    });

    try {
      await _profileRepo.setServerUrl(url);
      // Catalog first -- playlist membership is resolved by track slug, so
      // tracks need to exist locally before playlists can be reconciled.
      final result = await _syncService.syncFromServer(url);
      final playlistResult = await _playlistSyncService.syncFromServer(url);
      if (!mounted) return;
      final playlistSuffix = playlistResult.uploaded + playlistResult.pulled > 0
          ? ' Playlists: ${playlistResult.pulled} synced'
                '${playlistResult.uploaded > 0 ? ', ${playlistResult.uploaded} shared for the first time' : ''}'
                '${playlistResult.removed > 0 ? ', ${playlistResult.removed} removed' : ''}.'
          : '';
      setState(() {
        _resultIsError = false;
        _resultMessage =
            (result.total == 0
                ? 'Server has no tracks in its catalog yet.'
                : 'Synced ${result.total} track${result.total == 1 ? '' : 's'}: '
                      '${result.added} new, ${result.updated} updated'
                      '${result.removed > 0 ? ', ${result.removed} removed' : ''}.') +
            playlistSuffix;
      });
      if (result.added > 0 ||
          result.updated > 0 ||
          result.removed > 0 ||
          playlistResult.uploaded > 0 ||
          playlistResult.pulled > 0 ||
          playlistResult.removed > 0) {
        NyxToast.show(context, 'Library synced', icon: Icons.sync);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _resultIsError = true;
        _resultMessage = 'Couldn\'t reach $url. Check that Tailscale is connected and the server is running, then sync again.';
      });
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  /// Web only: swaps this browser's library for the desktop snapshot.
  Future<void> _restoreDesktopLibrary() async {
    setState(() {
      _syncing = true;
      _resultMessage = null;
    });
    final restored = await AppDatabase.instance.restoreWebSnapshot();
    if (restored) LibraryService.instance.notifyChanged();
    if (!mounted) return;
    setState(() {
      _syncing = false;
      _resultIsError = !restored;
      _resultMessage = restored
          ? 'Restored your desktop library: liked songs, playlists and profile.'
          : 'No desktop library on the server yet (run scripts/publish_library.sh).';
    });
    if (restored) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return FormPage(
      title: 'Sync Library',
      children: _loading
          ? const []
          : [
              const FormIntro(
                'Gets every song and shared playlist from your server, and shares '
                'the playlists you made here.\n\n'
                'Anything removed from the server is removed here too. Your '
                'liked songs stay as they are.',
              ),
              LabelledField(
                label: 'Server address',
                controller: _urlController,
                hint: kHomelabServerUrl,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _sync(),
              ),
              ElevatedButton(
                onPressed: _syncing ? null : _sync,
                child: BusyLabel('Sync Library', busy: _syncing),
              ),
              if (kIsWeb) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _syncing ? null : _restoreDesktopLibrary,
                  child: const Text('Restore Desktop Library'),
                ),
              ],
              if (_resultMessage != null)
                FormMessage(_resultMessage!, isError: _resultIsError),
            ],
    );
  }
}
