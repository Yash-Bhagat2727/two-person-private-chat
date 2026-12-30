import 'dart:async';

import 'package:uuid/uuid.dart';

import '../app/constants.dart';
import '../models/app_user.dart';
import '../models/chat_message.dart';
import '../models/private_room.dart';
import 'app_backend.dart';

/// In-memory sample data backend for Phase 2 (UI prototype testing) before
/// connecting a real Firebase project.
class DemoBackendService implements AppBackend {
  DemoBackendService() {
    _seedInitialState();
  }

  static const _meId = 'demo-user-1';
  static const _partnerId = 'demo-user-2';
  static const _roomId = 'demo-room-1';
  final _uuid = const Uuid();

  final _authController = StreamController<AppUser?>.broadcast();
  final _roomController = StreamController<PrivateRoom?>.broadcast();
  final _messagesController = StreamController<List<ChatMessage>>.broadcast();

  AppUser? _user;
  PrivateRoom? _room;
  List<ChatMessage> _messages = [];

  @override
  bool get isDemoMode => true;

  @override
  AppUser? get currentUser => _user;

  void _seedInitialState() {
    final now = DateTime.now();
    _room = PrivateRoom(
      roomId: _roomId,
      creatorId: _meId,
      memberIds: const [_meId, _partnerId],
      memberNames: const {
        _meId: 'You',
        _partnerId: 'Alex (Sample)',
      },
      expiryDuration: ExpiryDuration.twentyFourHours,
      roomStatus: RoomStatus.active,
      inviteCode: 'DEMO4289',
      createdAt: now.subtract(const Duration(days: 1)),
    );
    _messages = [
      ChatMessage(
        messageId: 'm1',
        senderId: _partnerId,
        messageType: 'text',
        content: 'Welcome to UI Preview mode! Messages here stay only in memory.',
        createdAt: now.subtract(const Duration(minutes: 6)),
        expiresAt: now.add(const Duration(hours: 23, minutes: 54)),
        readBy: const [_partnerId, _meId],
      ),
      ChatMessage(
        messageId: 'm2',
        senderId: _meId,
        messageType: 'text',
        content: 'Long-press any message to try Reply, Copy, Delete for me, or Delete for both.',
        createdAt: now.subtract(const Duration(minutes: 3)),
        expiresAt: now.add(const Duration(hours: 23, minutes: 57)),
        readBy: const [_meId, _partnerId],
      ),
    ];
  }

  void startPreviewSession() {
    _user = AppUser(
      uid: _meId,
      displayName: 'You',
      accountStatus: 'active',
      activeRoomId: _roomId,
      createdAt: DateTime.now(),
    );
    _authController.add(_user);
    _roomController.add(_room);
    _emitVisibleMessages();
  }

  void _emitVisibleMessages() {
    final now = DateTime.now();
    final uid = _user?.uid ?? _meId;
    final visible = _messages
        .where((m) => !m.isExpiredAt(now) && !m.isHiddenFor(uid))
        .toList();
    _messagesController.add(visible);
  }

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _user;
    yield* _authController.stream;
  }

  @override
  Future<AppUser> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async {
    _user = AppUser(
      uid: _meId,
      displayName: displayName.trim().isEmpty ? 'You' : displayName.trim(),
      accountStatus: 'active',
      activeRoomId: _roomId,
      createdAt: DateTime.now(),
    );
    _authController.add(_user);
    return _user!;
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    startPreviewSession();
    return _user!;
  }

  @override
  Future<void> signOut() async {
    _user = null;
    _authController.add(null);
  }

  @override
  Future<void> updateDisplayName(String displayName) async {
    if (_user == null) return;
    _user = _user!.copyWith(displayName: displayName.trim());
    _authController.add(_user);
    if (_room != null) {
      final names = Map<String, String>.from(_room!.memberNames)
        ..[_user!.uid] = _user!.displayName;
      _room = _room!.copyWith(memberNames: names);
      _roomController.add(_room);
    }
  }

  @override
  Future<void> deleteAccountAndData({String? passwordForReauth}) async {
    _seedInitialState();
    _user = null;
    _authController.add(null);
  }

  @override
  Stream<PrivateRoom?> watchActiveRoom(String roomId) async* {
    yield _room;
    yield* _roomController.stream;
  }

  @override
  Future<PrivateRoom> createPrivateRoom() async {
    _seedInitialState();
    _user = _user?.copyWith(activeRoomId: _roomId);
    _authController.add(_user);
    _roomController.add(_room);
    _emitVisibleMessages();
    return _room!;
  }

  @override
  Future<String> requestToJoinRoom(String inviteCode) async {
    _seedInitialState();
    _user = _user?.copyWith(activeRoomId: _roomId);
    _authController.add(_user);
    _roomController.add(_room);
    _emitVisibleMessages();
    return _roomId;
  }

  @override
  Future<void> approvePendingMember(String roomId) async {
    if (_room == null) return;
    _room = _room!.copyWith(
      roomStatus: RoomStatus.active,
      clearPending: true,
    );
    _roomController.add(_room);
  }

  @override
  Future<void> declinePendingMember(String roomId) async {
    if (_room == null) return;
    _room = _room!.copyWith(
      roomStatus: RoomStatus.waiting,
      clearPending: true,
    );
    _roomController.add(_room);
  }

  @override
  Future<void> updateExpiryDuration(String roomId, ExpiryDuration expiry) async {
    if (_room == null) return;
    _room = _room!.copyWith(expiryDuration: expiry);
    _roomController.add(_room);
  }

  @override
  Future<void> disconnectOrBlockRoom(String roomId, {required bool block}) async {
    if (_room == null) return;
    _room = _room!.copyWith(
      roomStatus: block ? RoomStatus.blocked : RoomStatus.disconnected,
      blockedBy: _user?.uid,
    );
    _roomController.add(_room);
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String roomId) async* {
    final now = DateTime.now();
    final uid = _user?.uid ?? _meId;
    yield _messages.where((m) => !m.isExpiredAt(now) && !m.isHiddenFor(uid)).toList();
    yield* _messagesController.stream;
  }

  @override
  Future<void> sendMessage({
    required String roomId,
    required String content,
    required ExpiryDuration expiryDuration,
    ChatMessage? replyTo,
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return;

    final now = DateTime.now();
    final expiresAt = expiryDuration.duration == null ? null : now.add(expiryDuration.duration!);
    final preview = replyTo == null
        ? null
        : (replyTo.content.length > 80
            ? '${replyTo.content.substring(0, 80)}...'
            : replyTo.content);

    final msg = ChatMessage(
      messageId: _uuid.v4(),
      senderId: _user?.uid ?? _meId,
      messageType: 'text',
      content: trimmed,
      createdAt: now,
      expiresAt: expiresAt,
      readBy: const [_meId, _partnerId],
      replyToMessageId: replyTo?.messageId,
      replyToPreview: preview,
      replyToSenderId: replyTo?.senderId,
    );
    _messages = [..._messages, msg];
    _emitVisibleMessages();
  }

  @override
  Future<void> markMessagesRead(String roomId, List<String> messageIds) async {}

  @override
  Future<void> deleteMessageForMe(String roomId, String messageId) async {
    final uid = _user?.uid ?? _meId;
    _messages = _messages.map((m) {
      if (m.messageId != messageId) return m;
      return m.copyWith(deletedFor: [...m.deletedFor, uid]);
    }).toList();
    _emitVisibleMessages();
  }

  @override
  Future<void> deleteMessageForBoth(String roomId, String messageId) async {
    final now = DateTime.now();
    _messages = _messages.map((m) {
      if (m.messageId != messageId) return m;
      return m.copyWith(content: '', deletedAt: now, clearReplyPreview: true);
    }).toList();
    _emitVisibleMessages();
  }

  void dispose() {
    _authController.close();
    _roomController.close();
    _messagesController.close();
  }
}
