import 'package:cloud_firestore/cloud_firestore.dart';

class ChatMessage {
  const ChatMessage({
    required this.messageId,
    required this.senderId,
    required this.messageType,
    required this.content,
    required this.createdAt,
    this.expiresAt,
    this.deletedAt,
    this.deletedFor = const [],
    this.readBy = const [],
    this.replyToMessageId,
    this.replyToPreview,
    this.replyToSenderId,
  });

  final String messageId;
  final String senderId;
  final String messageType;
  final String content;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final DateTime? deletedAt;
  final List<String> deletedFor;
  final List<String> readBy;
  final String? replyToMessageId;
  final String? replyToPreview;
  final String? replyToSenderId;

  bool get isDeletedForBoth => deletedAt != null;

  bool isHiddenFor(String uid) => deletedFor.contains(uid);

  bool isExpiredAt(DateTime now) {
    return expiresAt != null && !expiresAt!.isAfter(now);
  }

  bool isReadByOther(String myUid) {
    return readBy.any((uid) => uid != myUid);
  }

  factory ChatMessage.fromMap(String id, Map<String, dynamic> map) {
    DateTime? toDate(dynamic value) {
      if (value is Timestamp) return value.toDate();
      if (value is DateTime) return value;
      return null;
    }

    return ChatMessage(
      messageId: id,
      senderId: (map['senderId'] as String?) ?? '',
      messageType: (map['messageType'] as String?) ?? 'text',
      content: (map['content'] as String?) ?? '',
      createdAt: toDate(map['createdAt']) ?? DateTime.now(),
      expiresAt: toDate(map['expiresAt']),
      deletedAt: toDate(map['deletedAt']),
      deletedFor: map['deletedFor'] is List
          ? (map['deletedFor'] as List).whereType<String>().toList()
          : const [],
      readBy: map['readBy'] is List
          ? (map['readBy'] as List).whereType<String>().toList()
          : const [],
      replyToMessageId: map['replyToMessageId'] as String?,
      replyToPreview: map['replyToPreview'] as String?,
      replyToSenderId: map['replyToSenderId'] as String?,
    );
  }

  ChatMessage copyWith({
    String? content,
    DateTime? expiresAt,
    DateTime? deletedAt,
    List<String>? deletedFor,
    List<String>? readBy,
    String? replyToPreview,
    bool clearReplyPreview = false,
  }) {
    return ChatMessage(
      messageId: messageId,
      senderId: senderId,
      messageType: messageType,
      content: content ?? this.content,
      createdAt: createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
      deletedAt: deletedAt ?? this.deletedAt,
      deletedFor: deletedFor ?? this.deletedFor,
      readBy: readBy ?? this.readBy,
      replyToMessageId: replyToMessageId,
      replyToPreview: clearReplyPreview ? null : (replyToPreview ?? this.replyToPreview),
      replyToSenderId: replyToSenderId,
    );
  }
}
