import 'package:flutter/material.dart';

import '../app/constants.dart';
import '../models/app_user.dart';
import '../models/private_room.dart';
import '../services/app_backend.dart';
import '../services/local_prefs_service.dart';
import '../widgets/expiry_picker_sheet.dart';
import '../widgets/privacy_notice_card.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.backend,
    required this.user,
    this.room,
  });

  final AppBackend backend;
  final AppUser user;
  final PrivateRoom? room;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _prefs = LocalPrefsService();
  bool _hideNotificationPreviews = true;
  bool _loadingPrefs = true;
  TurnConfig _turnConfig = const TurnConfig(url: '', username: '', credential: '');

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final hide = await _prefs.getHideNotificationPreviews();
    final turn = await _prefs.getTurnConfig();
    if (mounted) {
      setState(() {
        _hideNotificationPreviews = hide;
        _turnConfig = turn;
        _loadingPrefs = false;
      });
    }
  }

  Future<void> _editTurnConfig() async {
    final urlCtrl = TextEditingController(text: _turnConfig.url);
    final userCtrl = TextEditingController(text: _turnConfig.username);
    final credCtrl = TextEditingController(text: _turnConfig.credential);

    final saved = await showDialog<TurnConfig>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('TURN Server (Optional)'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Default Google STUN servers work on most Wi-Fi networks. '
                'Add a TURN relay here if voice/video calls fail on mobile data or strict firewalls.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(
                  labelText: 'TURN URL',
                  hintText: 'turn:your-server.com:3478',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: userCtrl,
                decoration: const InputDecoration(labelText: 'Username'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: credCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Credential / Password'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(
              context,
              const TurnConfig(url: '', username: '', credential: ''),
            ),
            child: const Text('Clear'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              TurnConfig(
                url: urlCtrl.text,
                username: userCtrl.text,
                credential: credCtrl.text,
              ),
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    urlCtrl.dispose();
    userCtrl.dispose();
    credCtrl.dispose();

    if (saved == null) return;
    await _prefs.setTurnConfig(saved);
    if (mounted) {
      setState(() => _turnConfig = saved);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            saved.isConfigured
                ? 'TURN server saved for future calls.'
                : 'TURN server cleared. Using default STUN servers.',
          ),
        ),
      );
    }
  }

  Future<void> _editDisplayName() async {
    final controller = TextEditingController(text: widget.user.displayName);
    final updated = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Update display name'),
        content: TextField(
          controller: controller,
          maxLength: AppConstants.maxDisplayNameLength,
          decoration: const InputDecoration(labelText: 'Display name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (updated == null || updated.isEmpty) return;
    await widget.backend.updateDisplayName(updated);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Display name updated.')),
      );
    }
  }

  Future<void> _changeExpiry() async {
    final room = widget.room;
    if (room == null) return;
    final selected = await showExpiryPickerSheet(
      context,
      current: room.expiryDuration,
    );
    if (selected == null || selected == room.expiryDuration) return;
    await widget.backend.updateExpiryDuration(room.roomId, selected);
  }

  Future<void> _disconnectOrBlock({required bool block}) async {
    final room = widget.room;
    if (room == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(block ? 'Block this conversation?' : 'Disconnect conversation?'),
        content: Text(
          block
              ? 'This disables messaging for both accounts on the server immediately.'
              : 'This ends the conversation so neither account can send new messages.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(block ? 'Block' : 'Disconnect'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.backend.disconnectOrBlockRoom(room.roomId, block: block);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _deleteAccount() async {
    String? password;
    if (!widget.backend.isDemoMode) {
      final controller = TextEditingController();
      password = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete account and data'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Enter your password to confirm deleting your account, disconnecting the room, and removing your profile document.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (password == null || password.isEmpty) return;
    }

    try {
      await widget.backend.deleteAccountAndData(passwordForReauth: password);
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete account: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final room = widget.room;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings & Safety')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Profile',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 6),
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline_rounded),
              title: Text(widget.user.displayName),
              subtitle: Text('Account ID: ${widget.user.uid}'),
              trailing: const Icon(Icons.edit_outlined),
              onTap: _editDisplayName,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Conversation & Notifications',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 6),
          Card(
            child: Column(
              children: [
                if (room != null && room.isActive) ...[
                  ListTile(
                    leading: const Icon(Icons.timer_outlined),
                    title: const Text('Expiring messages'),
                    subtitle: Text(
                      '${room.expiryDuration.label} (visible to both users)',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _changeExpiry,
                  ),
                  const Divider(height: 1),
                ],
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_outlined),
                  title: const Text('Hide message text in previews'),
                  subtitle: const Text(
                    'Show a generic notification label instead of message text.',
                  ),
                  value: _hideNotificationPreviews,
                  onChanged: _loadingPrefs
                      ? null
                      : (value) async {
                          setState(() => _hideNotificationPreviews = value);
                          await _prefs.setHideNotificationPreviews(value);
                        },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.router_outlined),
                  title: const Text('Call TURN server (optional)'),
                  subtitle: Text(
                    _turnConfig.isConfigured
                        ? 'Custom TURN relay configured'
                        : 'Using default STUN servers (tap to add TURN)',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _editTurnConfig,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Privacy & Data Notice',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          const PrivacyNoticeCard(),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppConstants.encryptionNotice,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.4),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    AppConstants.metadataNotice,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.4),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    AppConstants.retentionNotice,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.4),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Safety & Account Actions',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: scheme.error,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 6),
          Card(
            child: Column(
              children: [
                if (room != null && room.isActive) ...[
                  ListTile(
                    leading: const Icon(Icons.link_off_rounded),
                    title: const Text('Disconnect room'),
                    onTap: () => _disconnectOrBlock(block: false),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(Icons.block_rounded, color: scheme.error),
                    title: Text(
                      'Block conversation',
                      style: TextStyle(color: scheme.error),
                    ),
                    onTap: () => _disconnectOrBlock(block: true),
                  ),
                  const Divider(height: 1),
                ],
                ListTile(
                  leading: const Icon(Icons.logout_rounded),
                  title: const Text('Sign out'),
                  onTap: () async {
                    final navigator = Navigator.of(context);
                    await widget.backend.signOut();
                    if (mounted) {
                      navigator.popUntil((route) => route.isFirst);
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.delete_forever_outlined, color: scheme.error),
                  title: Text(
                    'Delete account and data',
                    style: TextStyle(color: scheme.error),
                  ),
                  onTap: _deleteAccount,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'WebRTC voice & video calling uses short-lived signaling only — call audio and video are never stored or recorded.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}
