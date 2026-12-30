enum ExpiryDuration {
  off('off', 'Off', 'Messages stay until manually deleted.', null),
  oneHour('1h', '1 hour', 'Messages expire 1 hour after sending.', Duration(hours: 1)),
  twentyFourHours('24h', '24 hours', 'Messages expire 24 hours after sending.', Duration(hours: 24)),
  sevenDays('7d', '7 days', 'Messages expire 7 days after sending.', Duration(days: 7));

  const ExpiryDuration(this.code, this.label, this.description, this.duration);

  final String code;
  final String label;
  final String description;
  final Duration? duration;

  static ExpiryDuration fromCode(String? code) {
    return ExpiryDuration.values.firstWhere(
      (e) => e.code == code,
      orElse: () => ExpiryDuration.twentyFourHours,
    );
  }
}

class AppConstants {
  static const int maxMessageLength = 4000;
  static const int maxDisplayNameLength = 40;

  static const String privacyLimitationNotice =
      'Important privacy limit: No app can guarantee a message leaves no trace. '
      'Screenshots, screen recordings, notification previews, device backups, '
      'copied text, and service metadata may remain. Expiring messages are a '
      'convenience feature, not a guarantee of secrecy.';

  static const String encryptionNotice =
      'Messages are protected in transit (HTTPS/TLS) and stored in Firebase '
      'Cloud Firestore with strict two-person access rules. Transport '
      'encryption is NOT the same as end-to-end encryption (E2EE).';

  static const String metadataNotice =
      'Stored metadata may include account IDs, display names, room membership, '
      'timestamps, read states, and expiry timestamps. Message content is never '
      'logged to analytics or debug logs.';

  static const String retentionNotice =
      'Expired messages are hidden immediately in the app and removed on the '
      'backend by a scheduled Cloud Function and Firestore TTL policy. '
      'Platform backups and provider logs may follow separate retention rules.';
}
