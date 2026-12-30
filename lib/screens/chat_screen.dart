import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/constants.dart';
import '../models/app_user.dart';
import '../models/call_session.dart';
import '../models/chat_message.dart';
import '../models/private_room.dart';
import '../services/app_backend.dart';
import '../services/call_signaling_service.dart';
import '../widgets/call_permission_helper.dart';
import '../widgets/expiry_picker_sheet.dart';
import '../widgets/message_bubble.dart';
import 'call_screen.dart';
import 'incoming_call_screen.dart';
import 'settings_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.backend,
    required this.user,
    required this.room,
  });

  final AppBackend backend;
  final AppUser user;
  final PrivateRoom room;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  ChatMessage? _replyTo;
  bool _sending = false;
  final Set<String> _markedReadIds = {};

  CallSignalingService? _callSignaling;
  StreamSubscription<CallSession?>? _incomingCallSub;
  final Set<String> _handledCallIds = {};
  bool _callScreenOpen = false;

  String get _partnerUid {
    for (final id in widget.room.memberIds) {
      if (id != widget.user.uid) return id;
    }
    return '';
  }

  @override
  void initState() {
    super.initState();
    if (!widget.backend.isDemoMode) {
      _callSignaling = CallSignalingService();
      _incomingCallSub = _callSignaling!
          .watchIncomingCall(myUid: widget.user.uid, roomId: widget.room.roomId)
          .listen(_onIncomingCall);
    }
  }

  @override
  void dispose() {
    _incomingCallSub?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _onIncomingCall(CallSession? session) async {
    if (!mounted || session == null) return;
    if (_callScreenOpen || _handledCallIds.contains(session.callId)) return;

    _handledCallIds.add(session.callId);
    _callScreenOpen = true;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (incomingCtx) => IncomingCallScreen(
          session: session,
          onDecline: () async {
            Navigator.of(incomingCtx).pop();
            await _callSignaling?.declineCall(session.callId);
          },
          onAccept: () async {
            Navigator.of(incomingCtx).pop();
            final granted = await requestCallPermissions(
              context,
              callType: session.callType,
            );
            if (!granted) {
              await _callSignaling?.declineCall(session.callId);
              return;
            }
            if (!mounted) return;
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                fullscreenDialog: true,
                builder: (_) => CallScreen(
                  isDemoMode: false,
                  isCaller: false,
                  callType: session.callType,
                  roomId: widget.room.roomId,
                  myUid: widget.user.uid,
                  partnerUid: session.callerId,
                  myDisplayName: widget.user.displayName,
                  partnerName: session.callerName,
                  incomingSession: session,
                ),
              ),
            );
          },
        ),
      ),
    );

    _callScreenOpen = false;
  }

  Future<void> _startOutgoingCall(CallType callType) async {
    if (_callScreenOpen) return;
    if (!widget.backend.isDemoMode) {
      final granted = await requestCallPermissions(context, callType: callType);
      if (!granted || !mounted) return;
    }

    _callScreenOpen = true;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => CallScreen(
          isDemoMode: widget.backend.isDemoMode,
          isCaller: true,
          callType: callType,
          roomId: widget.room.roomId,
          myUid: widget.user.uid,
          partnerUid: _partnerUid,
          myDisplayName: widget.user.displayName,
          partnerName: widget.room.partnerName(widget.user.uid),
        ),
      ),
    );
    _callScreenOpen = false;
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);
    final reply = _replyTo;
    _messageController.clear();
    setState(() => _replyTo = null);

    try {
      await widget.backend.sendMessage(
        roomId: widget.room.roomId,
        content: text,
        expiryDuration: widget.room.expiryDuration,
        replyTo: reply,
      );
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not send message: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _pickExpiry() async {
    final selected = await showExpiryPickerSheet(
      context,
      current: widget.room.expiryDuration,
    );
    if (selected == null || selected == widget.room.expiryDuration) return;
    await widget.backend.updateExpiryDuration(widget.room.roomId, selected);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Expiry updated to: ${selected.label}')),
      );
    }
  }

  Future<void> _showMessageActions(ChatMessage message) async {
    final isMine = message.senderId == widget.user.uid;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!message.isDeletedForBoth) ...[
                ListTile(
                  leading: const Icon(Icons.reply_rounded),
                  title: const Text('Reply'),
                  onTap: () {
                    Navigator.pop(context);
                    setState(() => _replyTo = message);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.copy_rounded),
                  title: const Text('Copy text'),
                  onTap: () async {
                    Navigator.pop(context);
                    await Clipboard.setData(ClipboardData(text: message.content));
                    if (mounted) {
                      ScaffoldMessenger.of(this.context).showSnackBar(
                        const SnackBar(content: Text('Message copied.')),
                      );
                    }
                  },
                ),
              ],
              ListTile(
                leading: const Icon(Icons.visibility_off_outlined),
                title: const Text('Delete for me'),
                subtitle: const Text('Hides this message only on your account.'),
                onTap: () async {
                  Navigator.pop(context);
                  await widget.backend.deleteMessageForMe(
                    widget.room.roomId,
                    message.messageId,
                  );
                },
              ),
              if (isMine && !message.isDeletedForBoth)
                ListTile(
                  leading: Icon(
                    Icons.delete_forever_outlined,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  title: Text(
                    'Delete for both',
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                  subtitle: const Text(
                    'Clears this message for both users. Copies/screenshots may remain.',
                  ),
                  onTap: () async {
                    Navigator.pop(context);
                    final confirmed = await _confirmDeleteForBoth();
                    if (confirmed) {
                      await widget.backend.deleteMessageForBoth(
                        widget.room.roomId,
                        message.messageId,
                      );
                    }
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<bool> _confirmDeleteForBoth() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete for both users?'),
        content: const Text(
          'This removes the message content from the conversation for both accounts. '
          'It cannot remove screenshots, notification previews, or text already copied.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete for both'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final partnerName = widget.room.partnerName(widget.user.uid);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              partnerName,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            Text(
              widget.backend.isDemoMode
                  ? 'UI Preview Mode (sample data)'
                  : 'Connected • 2 approved accounts',
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.call_outlined),
            tooltip: 'Voice call',
            onPressed: () => _startOutgoingCall(CallType.voice),
          ),
          IconButton(
            icon: const Icon(Icons.videocam_outlined),
            tooltip: 'Video call',
            onPressed: () => _startOutgoingCall(CallType.video),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Settings',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SettingsScreen(
                    backend: widget.backend,
                    user: widget.user,
                    room: widget.room,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Visible active expiry banner (required by blueprint Section 2C)
          Material(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
            child: InkWell(
              onTap: _pickExpiry,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    Icon(Icons.timer_outlined, size: 16, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.room.expiryDuration == ExpiryDuration.off
                            ? 'Expiring messages: Off (tap to change)'
                            : 'Expiring messages: ${widget.room.expiryDuration.label} (visible to both)',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, size: 18),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: widget.backend.watchMessages(widget.room.roomId),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Unable to load messages. Check your connection and account permissions.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.error),
                      ),
                    ),
                  );
                }

                final messages = snapshot.data ?? const [];
                final unreadIds = messages
                    .where((m) =>
                        m.senderId != widget.user.uid &&
                        !m.readBy.contains(widget.user.uid) &&
                        !_markedReadIds.contains(m.messageId))
                    .map((m) => m.messageId)
                    .toList();
                if (unreadIds.isNotEmpty) {
                  _markedReadIds.addAll(unreadIds);
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    widget.backend.markMessagesRead(widget.room.roomId, unreadIds);
                  });
                }

                if (messages.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Text(
                        'No active messages yet.\n\nReminder: Message expiry cannot prevent screenshots, recordings, or notification previews.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.4,
                            ),
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    return MessageBubble(
                      message: message,
                      isMine: message.senderId == widget.user.uid,
                      myUid: widget.user.uid,
                      partnerName: partnerName,
                      onLongPress: () => _showMessageActions(message),
                    );
                  },
                );
              },
            ),
          ),
          if (_replyTo != null)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                border: Border(
                  top: BorderSide(color: scheme.outlineVariant),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.reply_rounded, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _replyTo!.content,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() => _replyTo = null),
                  ),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border(
                  top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: AppConstants.maxMessageLength,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: const InputDecoration(
                        hintText: 'Write a message...',
                        counterText: '',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _sendMessage,
                    icon: _sending
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                    tooltip: 'Send',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
