/// إعدادات تُمرَّر وقت البناء (--dart-define). لا أسرار هنا.
class Config {
  static const apiUrl = String.fromEnvironment('VOICEUP_API_URL');
  static const fbApiKey = String.fromEnvironment('FB_API_KEY');
  static const fbAppId = String.fromEnvironment('FB_APP_ID');
  static const fbSenderId = String.fromEnvironment('FB_SENDER_ID');
  static const fbProjectId = String.fromEnvironment('FB_PROJECT_ID');
  static const fbStorageBucket = String.fromEnvironment('FB_STORAGE_BUCKET');
  static const googleServerClientId = String.fromEnvironment(
    'GOOGLE_OAUTH_WEB_CLIENT_ID',
    defaultValue: fbProjectId == 'voice-up-84ee1' ? '764523988239-52tdnapcgo0obnu38e01h0k8vrgbgn2c.apps.googleusercontent.com' : '',
  );
  static const phoneSignInEnabled = bool.fromEnvironment('VOICEUP_PHONE_SIGN_IN');

  static bool get apiConfigured => apiUrl.isNotEmpty;
  static bool get firebaseConfigured => fbApiKey.isNotEmpty && fbAppId.isNotEmpty && fbProjectId.isNotEmpty;
}
