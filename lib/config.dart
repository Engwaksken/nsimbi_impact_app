/// Build-time settings. Override with --dart-define, for example:
///   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8098/
class AppConfig {
  /// Same server as the existing Android app (BuildConfig.API_BASE_URL).
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://www.nsimbiimpact.com/',
  );

  /// Where startups, ESOs and back-office staff are sent instead.
  static const String webPortalUrl = String.fromEnvironment(
    'WEB_PORTAL_URL',
    defaultValue: 'https://www.nsimbiimpact.com/login',
  );

  static Uri get apiUri => Uri.parse(apiBaseUrl).resolve('api.php');

  /// The voice guide's recordings (see OnlineRecordings).
  static Uri get voiceUri => Uri.parse(apiBaseUrl).resolve('voice_guide.php');
}
