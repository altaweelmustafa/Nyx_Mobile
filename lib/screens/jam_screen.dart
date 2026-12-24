import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/app_theme.dart';
import '../services/jam_service.dart';
import '../widgets/form_page.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/pressable.dart';

class JamScreen extends StatefulWidget {
  const JamScreen({super.key});

  @override
  State<JamScreen> createState() => _JamScreenState();
}

class _JamScreenState extends State<JamScreen> {
  final _addressController = TextEditingController();
  final _usernameController = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _addressController.dispose();
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _startHosting(JamService jam) async {
    setState(() => _busy = true);
    await jam.startHosting();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _join(JamService jam) async {
    final address = _addressController.text.trim();
    if (address.isEmpty) return;
    setState(() => _busy = true);
    await jam.join(address, username: _usernameController.text.trim());
    if (mounted) setState(() => _busy = false);
  }

  void _selectRecent(JamService jam, RecentRoll recent) {
    _addressController.text = recent.address;
    _usernameController.text = recent.username;
    _join(jam);
  }

  @override
  Widget build(BuildContext context) {
    final jam = context.watch<JamService>();

    return FormPage(title: 'Roll', children: [_buildBody(jam)]);
  }

  Widget _buildBody(JamService jam) {
    switch (jam.role) {
      case JamRole.none:
        return _IdleBody(
          addressController: _addressController,
          usernameController: _usernameController,
          recents: jam.recents,
          busy: _busy,
          error: jam.error,
          onStartHosting: () => _startHosting(jam),
          onJoin: () => _join(jam),
          onSelectRecent: (recent) => _selectRecent(jam, recent),
        );
      case JamRole.host:
        return _StatusBody(
          statusTitle: 'Hosting a Roll',
          statusSubtitle: jam.listenerCount == 0
              ? 'Share your Tailscale IP with your friend so they can join.'
              : '${jam.listenerCount} listener${jam.listenerCount == 1 ? '' : 's'} following along.',
          actionLabel: 'Stop Roll',
          onAction: jam.disconnect,
        );
      case JamRole.client:
        return _StatusBody(
          statusTitle: 'In a Roll',
          statusSubtitle: "Mirroring ${jam.hostAddress}'s playback.",
          actionLabel: 'Leave Roll',
          onAction: jam.disconnect,
        );
    }
  }
}

class _RollBadge extends StatelessWidget {
  final Color color;

  const _RollBadge({required this.color});

  @override
  Widget build(BuildContext context) => Container(
    width: 88,
    height: 88,
    decoration: BoxDecoration(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Icon(Icons.podcasts_rounded, color: color, size: 40),
  );
}

class _IdleBody extends StatelessWidget {
  final TextEditingController addressController;
  final TextEditingController usernameController;
  final List<RecentRoll> recents;
  final bool busy;
  final String? error;
  final VoidCallback onStartHosting;
  final VoidCallback onJoin;
  final ValueChanged<RecentRoll> onSelectRecent;

  const _IdleBody({
    required this.addressController,
    required this.usernameController,
    required this.recents,
    required this.busy,
    required this.error,
    required this.onStartHosting,
    required this.onJoin,
    required this.onSelectRecent,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        const Center(child: _RollBadge(color: AppColors.textSecondary)),
        const SizedBox(height: 20),
        Text(
          'Listen together',
          textAlign: TextAlign.center,
          style: text.headlineMedium,
        ),
        const SizedBox(height: 6),
        Text(
          'One device hosts a Roll and the others join it over Tailscale.',
          textAlign: TextAlign.center,
          style: text.bodyLarge?.copyWith(height: 1.5),
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: busy ? null : onStartHosting,
          child: const Text('Host a Roll'),
        ),

        const SizedBox(height: 36),
        Text('Join a friend', style: text.titleLarge),
        const SizedBox(height: 16),
        LabelledField(
          label: 'Your name',
          controller: usernameController,
          textInputAction: TextInputAction.next,
        ),
        LabelledField(
          label: 'Host\'s Tailscale IP',
          controller: addressController,
          hint: '100.x.x.x',
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => onJoin(),
        ),
        OutlinedButton(
          onPressed: busy ? null : onJoin,
          child: BusyLabel('Join Roll', busy: busy),
        ),
        if (error != null) FormMessage(error!, isError: true),

        if (recents.isNotEmpty) ...[
          const SizedBox(height: 32),
          const FieldLabel('Recent'),
          for (final recent in recents)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Pressable(
                onTap: busy ? null : () => onSelectRecent(recent),
                borderRadius: 14,
                pressedScale: 0.985,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.history_rounded,
                        color: AppColors.textSecondary,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          recent.username,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleMedium,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(recent.address, style: text.bodyMedium),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _StatusBody extends StatelessWidget {
  final String statusTitle;
  final String statusSubtitle;
  final String actionLabel;
  final VoidCallback onAction;

  const _StatusBody({
    required this.statusTitle,
    required this.statusSubtitle,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 64),
      child: Column(
        children: [
          const _RollBadge(color: AppColors.accent),
          const SizedBox(height: 20),
          Text(statusTitle, style: text.headlineMedium),
          const SizedBox(height: 6),
          Text(
            statusSubtitle,
            textAlign: TextAlign.center,
            style: text.bodyLarge?.copyWith(height: 1.5),
          ),
          const SizedBox(height: 28),
          OutlinedButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }
}
