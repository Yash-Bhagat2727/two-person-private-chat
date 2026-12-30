import 'package:cloud_firestore/cloud_firestore.dart';

enum CallType {
  voice('voice'),
  video('video');

  const CallType(this.code);
  final String code;

  static CallType fromCode(String? code) {
    return code == 'video' ? CallType.video : CallType.voice;
  }
}

enum CallStatus {
  ringing('ringing'),
  accepted('accepted'),
  declined('declined'),
  ended('ended'),
  missed('missed');

  const CallStatus(this.code);
  final String code;

  static CallStatus fromCode(String? code) {
    return CallStatus.values.firstWhere(
      (s) => s.code == code,
      orElse: () => CallStatus.ended,
    );
  }
}

class CallSession {
  const CallSession({
    required this.callId,
    required this.roomId,
    required this.callerId,
    required this.calleeId,
    required this.callerName,
    required this.callType,
    required this.status,
    this.offer,
    this.answer,
    this.createdAt,
    this.endedAt,
  });

  final String callId;
  final String roomId;
  final String callerId;
  final String calleeId;
  final String callerName;
  final CallType callType;
  final CallStatus status;
  final Map<String, dynamic>? offer;
  final Map<String, dynamic>? answer;
  final DateTime? createdAt;
  final DateTime? endedAt;

  bool get isVideo => callType == CallType.video;

  bool isStale(DateTime now) {
    if (createdAt == null) return false;
    return now.difference(createdAt!) > const Duration(seconds: 90);
  }

  factory CallSession.fromMap(String callId, Map<String, dynamic> map) {
    DateTime? toDate(dynamic value) {
      if (value is Timestamp) return value.toDate();
      if (value is DateTime) return value;
      return null;
    }

    Map<String, dynamic>? toSdpMap(dynamic value) {
      if (value is Map) {
        return value.map((k, v) => MapEntry(k.toString(), v));
      }
      return null;
    }

    return CallSession(
      callId: callId,
      roomId: (map['roomId'] as String?) ?? '',
      callerId: (map['callerId'] as String?) ?? '',
      calleeId: (map['calleeId'] as String?) ?? '',
      callerName: (map['callerName'] as String?) ?? 'Partner',
      callType: CallType.fromCode(map['callType'] as String?),
      status: CallStatus.fromCode(map['status'] as String?),
      offer: toSdpMap(map['offer']),
      answer: toSdpMap(map['answer']),
      createdAt: toDate(map['createdAt']),
      endedAt: toDate(map['endedAt']),
    );
  }
}
