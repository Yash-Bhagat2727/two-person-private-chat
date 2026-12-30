import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/chat_message.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    required this.myUid,
    required this.partnerName,
    required this.onLongPress,
  });

  final ChatMessage message;
  final bool isMine;
  final String myUid;
  final String partnerName;
  final VoidCallback onLongPress;

  String _formatExpiryRemaining(DateTime expiresAt) {
    final diff = expiresAt.difference(DateTime.now());
    if (diff.isNegative) return 'Expiring';
    if (diff.inDays >= 1) return '${diff.inDays}d left';
    if (diff.inHours >= 1) return '${diff.inHours}h left';
    final minutes = diff.inMinutes < 1 ? 1 : diff.inMinutes;
    return '${minutes}m left';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bubbleColor = message.isDeletedForBoth
        ? scheme.surfaceContainerHighest.withValues(alpha: 0.6)
        : (isMine ? scheme.primary : scheme.surfaceContainerHigh);
    final textColor = message.isDeletedForBoth
        ? scheme.onSurfaceVariant
        : (isMine ? scheme.onPrimary : scheme.onSurface);
    final metaColor = message.isDeletedForBoth
        ? scheme.onSurfaceVariant
        : (isMine ? scheme.onPrimary.withValues(alpha: 0.78) : scheme.onSurfaceVariant);
    final timeText = DateFormat('HH:mm').format(message.createdAt);

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        child: GestureDetector(
          onLongPress: onLongPress,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
            decoration: BoxDecoration(
              color: bubbleColor,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(isMine ? 16 : 4),
                bottomRight: Radius.circular(isMine ? 4 : 16),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!message.isDeletedForBoth && message.replyToPreview != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isMine
                          ? scheme.onPrimary.withValues(alpha: 0.14)
                          : scheme.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border(
                        left: BorderSide(
                          width: 3,
                          color: isMine ? scheme.onPrimary : scheme.primary,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          message.replyToSenderId == myUid ? 'You' : partnerName,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: textColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          message.replyToPreview!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: metaColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (message.isDeletedForBoth)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.block_rounded, size: 14, color: metaColor),
                      const SizedBox(width: 6),
                      Text(
                        isMine ? 'You deleted this message' : 'This message was deleted',
                        style: TextStyle(
                          fontStyle: FontStyle.italic,
                          color: textColor,
                        ),
                      ),
                    ],
                  )
                else
                  Text(
                    message.content,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.35,
                      color: textColor,
                    ),
                  ),
                const SizedBox(height: 5),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!message.isDeletedForBoth && message.expiresAt != null) ...[
                      Icon(Icons.timer_outlined, size: 12, color: metaColor),
                      const SizedBox(width: 3),
                      Text(
                        _formatExpiryRemaining(message.expiresAt!),
                        style: TextStyle(fontSize: 10, color: metaColor),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      timeText,
                      style: TextStyle(fontSize: 11, color: metaColor),
                    ),
                    if (isMine && !message.isDeletedForBoth) ...[
                      const SizedBox(width: 4),
                      Icon(
                        message.isReadByOther(myUid)
                            ? Icons.done_all_rounded
                            : Icons.done_rounded,
                        size: 14,
                        color: metaColor,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
