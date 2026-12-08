/// Build-time configuration, passed with `--dart-define`.
///
///   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:4100   # Android emulator
///   flutter run --dart-define=API_BASE_URL=http://localhost:4100  # iOS simulator / web
abstract final class AppConfig {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:4100',
  );

  static String get apiRoot => '$apiBaseUrl/api/v1';

  /// Image paths from the API are relative ("/static/food/x.jpg"); this makes them absolute.
  static String resolveUrl(String pathOrUrl) {
    if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) return pathOrUrl;
    return '$apiBaseUrl$pathOrUrl';
  }
}
