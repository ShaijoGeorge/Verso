class AppConstants {
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');
  static const String googleWebClientId =
      String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static const String googleIosClientId =
      String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');

  /// Custom URL scheme used for deep linking (avoids collisions with io.supabase.flutter)
  static const String appScheme = 'verso';
  static const String resetCallbackUrl = '$appScheme://reset-callback';
  static const String emailCallbackUrl = '$appScheme://email-callback';

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  static bool get hasGoogleWebClientId => googleWebClientId.isNotEmpty;
}
