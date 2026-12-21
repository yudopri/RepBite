/// Compile-time configuration, supplied with `--dart-define-from-file`.
///
/// ```powershell
/// flutter run --dart-define-from-file=.env
/// ```
///
/// The VPS base URL must never be hardcoded in widgets/repositories —
/// read it from here (Stage 2 `DioClient` does).
library;

final class Env {
  Env._();

  /// e.g. `https://api.example.com` (no trailing slash).
  static String get baseUrl => cleanBaseUrl(_baseUrlRaw);

  static const String _baseUrlRaw = String.fromEnvironment(
    'BASE_URL',
    defaultValue: 'http://10.0.2.2:8080', // Android emulator → host machine
  );

  /// OAuth2 *Web* client ID. The Golang backend verifies the Google
  /// `idToken` against this audience (`POST /api/auth/google`).
  ///
  /// This is the *Web application* client from Google Cloud Console for
  /// both platforms: `clientId` on web, `serverClientId` on mobile. The
  /// Android ("mobile") client ID is never used here — Android sign-in
  /// is authorized by registering the app package + signing SHA-1.
  static String get googleWebClientId => cleanClientId(_googleWebClientIdRaw);

  static const String _googleWebClientIdRaw = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
  );

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 30);

  /// AI photo analysis can be slower than a plain JSON push.
  static const Duration photoUploadTimeout = Duration(seconds: 60);

  static bool get isConfigured =>
      baseUrl.isNotEmpty && isValidGoogleWebClientId(googleWebClientId);

  /// Drops any trailing comment/whitespace from a raw define value.
  static String cleanClientId(String raw) => _firstToken(raw);

  /// First token of [raw], without a trailing slash.
  static String cleanBaseUrl(String raw) {
    final token = _firstToken(raw);
    return token.endsWith('/') ? token.substring(0, token.length - 1) : token;
  }

  static bool isValidGoogleWebClientId(String value) =>
      value.endsWith(_googleClientIdSuffix) &&
      value.length > _googleClientIdSuffix.length &&
      !value.startsWith('YOUR_');

  static const String _googleClientIdSuffix = '.apps.googleusercontent.com';

  /// First whitespace/`#`-delimited token, surrounding quotes stripped.
  ///
  /// Guards against a hand-edited `.env` value that still carries a
  /// trailing comment (`// mobile`, `# note`): the Flutter env parser
  /// only strips `#` comments, so `//` text would otherwise leak into
  /// the define verbatim and break Google sign-in at runtime.
  static String _firstToken(String raw) {
    var value = raw.trim();
    if (value.length >= 2) {
      final first = value[0];
      if ((first == '"' || first == "'" || first == '`') &&
          value[value.length - 1] == first) {
        value = value.substring(1, value.length - 1).trim();
      }
    }
    final cut = value.indexOf(RegExp(r'[\s#]'));
    return cut >= 0 ? value.substring(0, cut) : value;
  }
}
