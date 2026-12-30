import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../app/constants.dart';
import '../models/app_user.dart';
import '../models/chat_message.dart';
import '../models/private_room.dart';
import 'app_backend.dart';

/// Live Firebase implementation backed by Firebase Authentication and Cloud
/// Firestore. Never logs message content, passwords, tokens, or invite secrets.
class FirebaseBackendService implements AppBackend {
  FirebaseBackendService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  AppUser? _cachedUser;

  @override
  bool get isDemoMode => false;

  @override
  AppUser? get currentUser => _cachedUser;

  CollectionReference<Map<String, dynamic>> get _users => _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _rooms => _db.collection('rooms');
  CollectionReference<Map<String, dynamic>> get _invites => _db.collection('invites');

  @override
  Stream<AppUser?> authStateChanges() {
    return _auth.authStateChanges().switchMap((firebaseUser) {
      if (firebaseUser == null) {
        _cachedUser = null;
        return Stream.value(null);
      }
      return _users.doc(firebaseUser.uid).snapshots().map((snap) {
        if (!snap.exists) {
          final fallback = AppUser(
            uid: firebaseUser.uid,
            displayName: firebaseUser.displayName ?? 'User',
            accountStatus: 'active',
          );
          _cachedUser = fallback;
          return fallback;
        }
        final user = AppUser.fromMap(firebaseUser.uid, snap.data()!);
        _cachedUser = user;
        return user;
      });
    });
  }

  @override
  Future<AppUser> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final trimmedName = displayName.trim();
    if (trimmedName.isEmpty || trimmedName.length > AppConstants.maxDisplayNameLength) {
      throw ArgumentError('Display name must be 1 to ${AppConstants.maxDisplayNameLength} characters.');
    }

    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user!;
    await user.updateDisplayName(trimmedName);

    await _users.doc(user.uid).set({
      'displayName': trimmedName,
      'accountStatus': 'active',
      'activeRoomId': null,
      'createdAt': FieldValue.serverTimestamp(),
    });

    final appUser = AppUser(
      uid: user.uid,
      displayName: trimmedName,
      accountStatus: 'active',
      createdAt: DateTime.now(),
    );
    _cachedUser = appUser;
    return appUser;
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final uid = credential.user!.uid;
    final snap = await _users.doc(uid).get();
    final appUser = snap.exists
        ? AppUser.fromMap(uid, snap.data()!)
        : AppUser(
            uid: uid,
            displayName: credential.user!.displayName ?? 'User',
            accountStatus: 'active',
          );
    _cachedUser = appUser;
    return appUser;
  }

  @override
  Future<void> signOut() async {
    _cachedUser = null;
    await _auth.signOut();
  }

  @override
  Future<void> updateDisplayName(String displayName) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Not signed in.');

    final trimmed = displayName.trim();
    if (trimmed.isEmpty || trimmed.length > AppConstants.maxDisplayNameLength) {
      throw ArgumentError('Display name must be 1 to ${AppConstants.maxDisplayNameLength} characters.');
    }

    await user.updateDisplayName(trimmed);
    await _users.doc(user.uid).update({'displayName': trimmed});
  }

  @override
  Future<void> deleteAccountAndData({String? passwordForReauth}) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Not signed in.');

    if (passwordForReauth != null && user.email != null) {
      final cred = EmailAuthProvider.credential(
        email: user.email!,
        password: passwordForReauth,
      );
      await user.reauthenticateWithCredential(cred);
    }

    final activeRoomId = _cachedUser?.activeRoomId;
    if (activeRoomId != null) {
      try {
        await disconnectOrBlockRoom(activeRoomId, block: false);
      } catch (_) {
        // Best effort if room is already disconnected or removed.
      }
    }

    await _users.doc(user.uid).delete();
    await user.delete();
    _cachedUser = null;
  }

  @override
  Stream<PrivateRoom?> watchActiveRoom(String roomId) {
    return _rooms.doc(roomId).snapshots().map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return PrivateRoom.fromMap(snap.id, snap.data()!);
    });
  }

  @override
  Future<PrivateRoom> createPrivateRoom() async {
    final user = _requireUser();
    final roomRef = _rooms.doc();
    final inviteCode = _generateInviteCode();

    final batch = _db.batch();
    batch.set(roomRef, {
      'creatorId': user.uid,
      'memberIds': [user.uid],
      'memberNames': {user.uid: user.displayName},
      'expiryDuration': ExpiryDuration.twentyFourHours.code,
      'roomStatus': RoomStatus.waiting.code,
      'inviteCode': inviteCode,
      'pendingUserId': null,
      'pendingUserName': null,
      'blockedBy': null,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_invites.doc(inviteCode), {
      'roomId': roomRef.id,
      'creatorId': user.uid,
      'active': true,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(_users.doc(user.uid), {'activeRoomId': roomRef.id});
    await batch.commit();

    return PrivateRoom(
      roomId: roomRef.id,
      creatorId: user.uid,
      memberIds: [user.uid],
      memberNames: {user.uid: user.displayName},
      expiryDuration: ExpiryDuration.twentyFourHours,
      roomStatus: RoomStatus.waiting,
      inviteCode: inviteCode,
      createdAt: DateTime.now(),
    );
  }

  @override
  Future<String> requestToJoinRoom(String inviteCode) async {
    final user = _requireUser();
    final code = inviteCode.trim().toUpperCase();
    if (code.length < 6) {
      throw ArgumentError('Please enter a valid invite code.');
    }

    final inviteSnap = await _invites.doc(code).get();
    if (!inviteSnap.exists || inviteSnap.data()?['active'] != true) {
      throw StateError('Invite code is invalid or no longer active.');
    }

    final roomId = inviteSnap.data()!['roomId'] as String;
    final creatorId = inviteSnap.data()!['creatorId'] as String;
    if (creatorId == user.uid) {
      throw StateError('You created this room. Share the code with the second user.');
    }

    // Direct update without reading the room first so unapproved users never
    // gain read access to room details or existing member information.
    await _rooms.doc(roomId).update({
      'pendingUserId': user.uid,
      'pendingUserName': user.displayName,
      'roomStatus': RoomStatus.pendingApproval.code,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await _users.doc(user.uid).update({'activeRoomId': roomId});

    return roomId;
  }

  @override
  Future<void> approvePendingMember(String roomId) async {
    final user = _requireUser();
    final roomSnap = await _rooms.doc(roomId).get();
    final data = roomSnap.data();
    if (data == null) throw StateError('Room not found.');

    final room = PrivateRoom.fromMap(roomId, data);
    if (room.creatorId != user.uid) {
      throw StateError('Only the room creator can approve the second user.');
    }
    if (room.pendingUserId == null) {
      throw StateError('There is no pending join request.');
    }

    final pendingId = room.pendingUserId!;
    final pendingName = room.pendingUserName ?? 'Partner';
    final updatedNames = Map<String, String>.from(room.memberNames)
      ..[pendingId] = pendingName;

    final batch = _db.batch();
    batch.update(_rooms.doc(roomId), {
      'memberIds': [room.creatorId, pendingId],
      'memberNames': updatedNames,
      'pendingUserId': null,
      'pendingUserName': null,
      'roomStatus': RoomStatus.active.code,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (room.inviteCode != null) {
      batch.update(_invites.doc(room.inviteCode!), {'active': false});
    }
    await batch.commit();
  }

  @override
  Future<void> declinePendingMember(String roomId) async {
    await _rooms.doc(roomId).update({
      'pendingUserId': null,
      'pendingUserName': null,
      'roomStatus': RoomStatus.waiting.code,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> updateExpiryDuration(String roomId, ExpiryDuration expiry) async {
    await _rooms.doc(roomId).update({
      'expiryDuration': expiry.code,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> disconnectOrBlockRoom(String roomId, {required bool block}) async {
    final user = _requireUser();
    await _rooms.doc(roomId).update({
      'roomStatus': block ? RoomStatus.blocked.code : RoomStatus.disconnected.code,
      'blockedBy': user.uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String roomId) {
    return _rooms
        .doc(roomId)
        .collection('messages')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snap) {
      final now = DateTime.now();
      final myUid = _auth.currentUser?.uid ?? '';
      return snap.docs
          .map((doc) => ChatMessage.fromMap(doc.id, doc.data()))
          .where((msg) => !msg.isExpiredAt(now) && !msg.isHiddenFor(myUid))
          .toList();
    });
  }

  @override
  Future<void> sendMessage({
    required String roomId,
    required String content,
    required ExpiryDuration expiryDuration,
    ChatMessage? replyTo,
  }) async {
    final user = _requireUser();
    final trimmed = content.trim();
    if (trimmed.isEmpty) return;
    if (trimmed.length > AppConstants.maxMessageLength) {
      throw ArgumentError('Message exceeds ${AppConstants.maxMessageLength} characters.');
    }

    final Timestamp? expiresAt = expiryDuration.duration == null
        ? null
        : Timestamp.fromDate(DateTime.now().add(expiryDuration.duration!));

    final preview = replyTo == null
        ? null
        : (replyTo.content.length > 80
            ? '${replyTo.content.substring(0, 80)}...'
            : replyTo.content);

    await _rooms.doc(roomId).collection('messages').add({
      'senderId': user.uid,
      'messageType': 'text',
      'content': trimmed,
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt': expiresAt,
      'deletedAt': null,
      'deletedFor': <String>[],
      'readBy': <String>[user.uid],
      'replyToMessageId': replyTo?.messageId,
      'replyToPreview': preview,
      'replyToSenderId': replyTo?.senderId,
    });
  }

  @override
  Future<void> markMessagesRead(String roomId, List<String> messageIds) async {
    final user = _auth.currentUser;
    if (user == null || messageIds.isEmpty) return;

    final batch = _db.batch();
    final col = _rooms.doc(roomId).collection('messages');
    for (final id in messageIds.take(50)) {
      batch.update(col.doc(id), {
        'readBy': FieldValue.arrayUnion([user.uid]),
      });
    }
    await batch.commit();
  }

  @override
  Future<void> deleteMessageForMe(String roomId, String messageId) async {
    final user = _requireUser();
    await _rooms.doc(roomId).collection('messages').doc(messageId).update({
      'deletedFor': FieldValue.arrayUnion([user.uid]),
    });
  }

  @override
  Future<void> deleteMessageForBoth(String roomId, String messageId) async {
    await _rooms.doc(roomId).collection('messages').doc(messageId).update({
      'content': '',
      'deletedAt': FieldValue.serverTimestamp(),
      'replyToPreview': null,
    });
  }

  AppUser _requireUser() {
    final user = _cachedUser;
    if (user == null) {
      throw StateError('Please sign in first.');
    }
    return user;
  }

  String _generateInviteCode() {
    // Cryptographically secure code omitting easily confused chars (0/O, 1/I).
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rand = Random.secure();
    return List.generate(8, (_) => alphabet[rand.nextInt(alphabet.length)]).join();
  }
}

extension _StreamSwitchMap<T> on Stream<T> {
  Stream<R> switchMap<R>(Stream<R> Function(T value) mapper) {
    StreamSubscription<T>? outerSub;
    StreamSubscription<R>? innerSub;
    late StreamController<R> controller;

    controller = StreamController<R>(
      onListen: () {
        outerSub = listen(
          (event) {
            innerSub?.cancel();
            innerSub = mapper(event).listen(
              controller.add,
              onError: controller.addError,
            );
          },
          onError: controller.addError,
          onDone: () async {
            await innerSub?.cancel();
            await controller.close();
          },
        );
      },
      onCancel: () async {
        await innerSub?.cancel();
        await outerSub?.cancel();
      },
    );

    return controller.stream;
  }
}
