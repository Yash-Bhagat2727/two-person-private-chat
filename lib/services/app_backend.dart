import '../app/constants.dart';
import '../models/app_user.dart';
import '../models/chat_message.dart';
import '../models/private_room.dart';

/// Shared contract implemented by both:
/// - [FirebaseBackendService] for live Cloud Firestore + Firebase Auth
/// - [DemoBackendService] for Phase 2 local UI preview with sample data
abstract class AppBackend {
  bool get isDemoMode;

  Stream<AppUser?> authStateChanges();
  AppUser? get currentUser;

  Future<AppUser> signUp({
    required String email,
    required String password,
    required String displayName,
  });

  Future<AppUser> signIn({
    required String email,
    required String password,
  });

  Future<void> signOut();
  Future<void> updateDisplayName(String displayName);
  Future<void> deleteAccountAndData({String? passwordForReauth});

  Stream<PrivateRoom?> watchActiveRoom(String roomId);
  Future<PrivateRoom> createPrivateRoom();
  Future<String> requestToJoinRoom(String inviteCode);
  Future<void> approvePendingMember(String roomId);
  Future<void> declinePendingMember(String roomId);
  Future<void> updateExpiryDuration(String roomId, ExpiryDuration expiry);
  Future<void> disconnectOrBlockRoom(String roomId, {required bool block});

  Stream<List<ChatMessage>> watchMessages(String roomId);
  Future<void> sendMessage({
    required String roomId,
    required String content,
    required ExpiryDuration expiryDuration,
    ChatMessage? replyTo,
  });
  Future<void> markMessagesRead(String roomId, List<String> messageIds);
  Future<void> deleteMessageForMe(String roomId, String messageId);
  Future<void> deleteMessageForBoth(String roomId, String messageId);
}
