import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_user.dart';
import '../models/private_room.dart';
import '../services/app_backend.dart';
import 'settings_screen.dart';

class RoomGateScreen extends StatefulWidget {
  const RoomGateScreen({
    super.key,
    required this.backend,
    required this.user,
    this.room,
  });

  final AppBackend backend;
  final AppUser user;
  final PrivateRoom? room;

  @override
  State<RoomGateScreen> createState() => _RoomGateScreenState();
}

class _RoomGateScreenState extends State<RoomGateScreen> {
  final _codeController = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _runAction(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Bad state: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Private Room Setup'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SettingsScreen(
                    backend: widget.backend,
                    user: widget.user,
                    room: room,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (room == null) _buildCreateOrJoin(context, scheme),
              if (room != null && room.roomStatus == RoomStatus.waiting)
                _buildWaitingRoom(context, scheme, room),
              if (room != null && room.roomStatus == RoomStatus.pendingApproval)
                _buildPendingApproval(context, scheme, room),
              if (room != null &&
                  (room.roomStatus == RoomStatus.disconnected ||
                      room.roomStatus == RoomStatus.blocked))
                _buildClosedRoom(context, scheme, room),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCreateOrJoin(BuildContext context, ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Welcome, ${widget.user.displayName}',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'A room allows exactly two approved accounts. Either create a new room and share its invite code, or enter a code to request entry.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.4,
              ),
        ),
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Option 1: Create private room',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  'You will get a one-time invite code. After the second person enters it, you must explicitly approve them.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _runAction(() => widget.backend.createPrivateRoom()),
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  label: const Text('Create Private Room'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Option 2: Join with invite code',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _codeController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Invite code',
                    hintText: 'e.g. ABCD2345',
                    prefixIcon: Icon(Icons.key_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => _runAction(
                            () => widget.backend.requestToJoinRoom(_codeController.text),
                          ),
                  child: const Text('Request to Join'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWaitingRoom(BuildContext context, ColorScheme scheme, PrivateRoom room) {
    final code = room.inviteCode ?? '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Icons.hourglass_top_rounded, size: 40, color: scheme.primary),
            const SizedBox(height: 12),
            Text(
              'Waiting for second user',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Share this invite code directly with the person you want to chat with. They will need your approval after entering it.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(14),
              ),
              child: SelectableText(
                code,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      letterSpacing: 4,
                      fontWeight: FontWeight.w700,
                      color: scheme.onPrimaryContainer,
                    ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: code.isEmpty
                  ? null
                  : () async {
                      await Clipboard.setData(ClipboardData(text: code));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Invite code copied.')),
                        );
                      }
                    },
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Copy Invite Code'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPendingApproval(
    BuildContext context,
    ColorScheme scheme,
    PrivateRoom room,
  ) {
    final isCreator = room.creatorId == widget.user.uid;
    if (!isCreator) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                'Waiting for approval',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                'The room creator must approve your account before chat access is granted by the server.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      );
    }

    final requesterName = room.pendingUserName ?? 'Unknown user';
    final requesterId = room.pendingUserId ?? '';
    final shortId = requesterId.length > 8 ? requesterId.substring(0, 8) : requesterId;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Icons.person_add_alt_1_rounded, size: 40, color: scheme.primary),
            const SizedBox(height: 12),
            Text(
              'Approve second user?',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              '$requesterName (ID: $shortId...) requested to join your private room. '
              'Only approve if you recognize and trust this person.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () => _runAction(() => widget.backend.approvePendingMember(room.roomId)),
              child: const Text('Approve & Open Chat'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _runAction(() => widget.backend.declinePendingMember(room.roomId)),
              child: const Text('Decline'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildClosedRoom(BuildContext context, ColorScheme scheme, PrivateRoom room) {
    final isBlocked = room.roomStatus == RoomStatus.blocked;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              isBlocked ? Icons.block_rounded : Icons.link_off_rounded,
              size: 40,
              color: scheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              isBlocked ? 'Conversation blocked' : 'Conversation disconnected',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'New messages are disabled by server rules. You can review privacy options or delete your account in Settings.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
