import 'package:cloud_firestore/cloud_firestore.dart';

class AppUser {
  const AppUser({
    required this.uid,
    required this.displayName,
    required this.accountStatus,
    this.activeRoomId,
    this.createdAt,
  });

  final String uid;
  final String displayName;
  final String accountStatus;
  final String? activeRoomId;
  final DateTime? createdAt;

  factory AppUser.fromMap(String uid, Map<String, dynamic> map) {
    final rawCreated = map['createdAt'];
    return AppUser(
      uid: uid,
      displayName: (map['displayName'] as String?) ?? 'User',
      accountStatus: (map['accountStatus'] as String?) ?? 'active',
      activeRoomId: map['activeRoomId'] as String?,
      createdAt: rawCreated is Timestamp ? rawCreated.toDate() : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'displayName': displayName,
      'accountStatus': accountStatus,
      'activeRoomId': activeRoomId,
    };
  }

  AppUser copyWith({
    String? displayName,
    String? accountStatus,
    String? activeRoomId,
    bool clearActiveRoom = false,
  }) {
    return AppUser(
      uid: uid,
      displayName: displayName ?? this.displayName,
      accountStatus: accountStatus ?? this.accountStatus,
      activeRoomId: clearActiveRoom ? null : (activeRoomId ?? this.activeRoomId),
      createdAt: createdAt,
    );
  }
}
