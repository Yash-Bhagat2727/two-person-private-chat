import 'package:cloud_firestore/cloud_firestore.dart';
import '../app/constants.dart';

enum RoomStatus {
  waiting('waiting'),
  pendingApproval('pending_approval'),
  active('active'),
  disconnected('disconnected'),
  blocked('blocked');

  const RoomStatus(this.code);
  final String code;

  static RoomStatus fromCode(String? code) {
    return RoomStatus.values.firstWhere(
      (s) => s.code == code,
      orElse: () => RoomStatus.waiting,
    );
  }
}

class PrivateRoom {
  const PrivateRoom({
    required this.roomId,
    required this.creatorId,
    required this.memberIds,
    required this.memberNames,
    required this.expiryDuration,
    required this.roomStatus,
    this.inviteCode,
    this.pendingUserId,
    this.pendingUserName,
    this.blockedBy,
    this.createdAt,
  });

  final String roomId;
  final String creatorId;
  final List<String> memberIds;
  final Map<String, String> memberNames;
  final ExpiryDuration expiryDuration;
  final RoomStatus roomStatus;
  final String? inviteCode;
  final String? pendingUserId;
  final String? pendingUserName;
  final String? blockedBy;
  final DateTime? createdAt;

  bool get isPairComplete => memberIds.length == 2;
  bool get isActive => roomStatus == RoomStatus.active && isPairComplete;

  String partnerName(String myUid) {
    for (final id in memberIds) {
      if (id != myUid) {
        return memberNames[id] ?? 'Partner';
      }
    }
    return 'Waiting for partner';
  }

  factory PrivateRoom.fromMap(String roomId, Map<String, dynamic> map) {
    final rawMembers = map['memberIds'];
    final rawNames = map['memberNames'];
    final rawCreated = map['createdAt'];

    return PrivateRoom(
      roomId: roomId,
      creatorId: (map['creatorId'] as String?) ?? '',
      memberIds: rawMembers is List ? rawMembers.whereType<String>().toList() : const [],
      memberNames: rawNames is Map
          ? rawNames.map((k, v) => MapEntry(k.toString(), v.toString()))
          : const {},
      expiryDuration: ExpiryDuration.fromCode(map['expiryDuration'] as String?),
      roomStatus: RoomStatus.fromCode(map['roomStatus'] as String?),
      inviteCode: map['inviteCode'] as String?,
      pendingUserId: map['pendingUserId'] as String?,
      pendingUserName: map['pendingUserName'] as String?,
      blockedBy: map['blockedBy'] as String?,
      createdAt: rawCreated is Timestamp ? rawCreated.toDate() : null,
    );
  }

  PrivateRoom copyWith({
    List<String>? memberIds,
    Map<String, String>? memberNames,
    ExpiryDuration? expiryDuration,
    RoomStatus? roomStatus,
    String? inviteCode,
    String? pendingUserId,
    bool clearPending = false,
    String? pendingUserName,
    String? blockedBy,
  }) {
    return PrivateRoom(
      roomId: roomId,
      creatorId: creatorId,
      memberIds: memberIds ?? this.memberIds,
      memberNames: memberNames ?? this.memberNames,
      expiryDuration: expiryDuration ?? this.expiryDuration,
      roomStatus: roomStatus ?? this.roomStatus,
      inviteCode: inviteCode ?? this.inviteCode,
      pendingUserId: clearPending ? null : (pendingUserId ?? this.pendingUserId),
      pendingUserName: clearPending ? null : (pendingUserName ?? this.pendingUserName),
      blockedBy: blockedBy ?? this.blockedBy,
      createdAt: createdAt,
    );
  }
}
