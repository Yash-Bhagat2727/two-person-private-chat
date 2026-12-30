import 'package:flutter/material.dart';
import '../app/constants.dart';
import '../widgets/privacy_notice_card.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    required this.firebaseReady,
    required this.onContinueToAuth,
    required this.onStartPreview,
  });

  final bool firebaseReady;
  final VoidCallback onContinueToAuth;
  final VoidCallback onStartPreview;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  bool _acknowledged = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 18),
              Container(
                width: 68,
                height: 68,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(
                  Icons.forum_outlined,
                  size: 34,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Two-Person Private Chat',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'A simple one-to-one messaging space designed for two consenting, approved accounts.',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.4,
                    ),
              ),
              const SizedBox(height: 24),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _BulletRow(
                        icon: Icons.verified_user_outlined,
                        title: 'Two approved accounts only',
                        subtitle:
                            'Backend security rules restrict the private room to exactly two user IDs.',
                      ),
                      SizedBox(height: 12),
                      _BulletRow(
                        icon: Icons.timer_outlined,
                        title: 'Optional expiring messages',
                        subtitle:
                            'Visible setting (1h, 24h, 7d, or Off) enforced by backend cleanup.',
                      ),
                      SizedBox(height: 12),
                      _BulletRow(
                        icon: Icons.lock_outline_rounded,
                        title: 'Honest security disclosure',
                        subtitle: AppConstants.encryptionNotice,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const PrivacyNoticeCard(),
              const SizedBox(height: 16),
              if (!widget.firebaseReady)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'Firebase is not configured yet (lib/firebase_options.dart missing). '
                    'You can explore all screens right now in UI Preview Mode using sample data, '
                    'or follow README.md to connect your Firebase project.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSecondaryContainer,
                          height: 1.4,
                        ),
                  ),
                ),
              const SizedBox(height: 14),
              CheckboxListTile(
                value: _acknowledged,
                onChanged: (v) => setState(() => _acknowledged = v ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'I understand this app is not invisible and cannot prevent screenshots, recordings, or notification previews.',
                  style: TextStyle(fontSize: 13),
                ),
              ),
              const SizedBox(height: 14),
              if (widget.firebaseReady)
                FilledButton(
                  onPressed: _acknowledged ? widget.onContinueToAuth : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  child: const Text('Continue to Sign In'),
                ),
              if (widget.firebaseReady) const SizedBox(height: 10),
              OutlinedButton(
                onPressed: _acknowledged ? widget.onStartPreview : null,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                child: const Text('Try UI Preview (Sample Data)'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BulletRow extends StatelessWidget {
  const _BulletRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: scheme.primary, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      height: 1.35,
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
