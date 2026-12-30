import 'package:shared_preferences/shared_preferences.dart';

/// Stores local-only safety and display preferences on this device.
/// Never stores message contents, passwords, or auth tokens.
class LocalPrefsService {
  static const _kHideNotificationPreviews = 'hide_notification_previews';
  static const _kPrivacyConsentAccepted = 'privacy_consent_accepted';
  static const _kTurnUrl = 'turn_server_url';
  static const _kTurnUsername = 'turn_server_username';
  static const _kTurnCredential = 'turn_server_credential';

  Future<bool> getHideNotificationPreviews() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kHideNotificationPreviews) ?? true;
  }

  Future<void> setHideNotificationPreviews(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHideNotificationPreviews, value);
  }

  Future<bool> getPrivacyConsentAccepted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kPrivacyConsentAccepted) ?? false;
  }

  Future<void> setPrivacyConsentAccepted(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kPrivacyConsentAccepted, value);
  }

  Future<TurnConfig> getTurnConfig() async {
    final prefs = await SharedPreferences.getInstance();
    return TurnConfig(
      url: prefs.getString(_kTurnUrl) ?? '',
      username: prefs.getString(_kTurnUsername) ?? '',
      credential: prefs.getString(_kTurnCredential) ?? '',
    );
  }

  Future<void> setTurnConfig(TurnConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTurnUrl, config.url.trim());
    await prefs.setString(_kTurnUsername, config.username.trim());
    await prefs.setString(_kTurnCredential, config.credential.trim());
  }
}

class TurnConfig {
  const TurnConfig({
    required this.url,
    required this.username,
    required this.credential,
  });

  final String url;
  final String username;
  final String credential;

  bool get isConfigured => url.trim().isNotEmpty;
}
