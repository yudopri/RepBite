/// Compile-time configuration, supplied with `--dart-define`.
///
/// ```powershell
/// flutter run `
///   --dart-define=BASE_URL=https://<vps-host> `
///   --dart-define=GOOGLE_WEB_CLIENT_ID=<web-client-id>.apps.googleusercontent.com
/// ```
///
/// The VPS base URL must never be hardcoded in widgets/repositories —
/// read it from here (Stage 2 `DioClient` does).
library;

final class Env {
  Env._();

  /// e.g. `https://api.example.com` (no trailing slash).
  static const String baseUrl = String.fromEnvironment(
    'BASE_URL',
    defaultValue: 'http://10.0.2.2:8080', // Android emulator → host machine
  );

  /// OAuth2 *Web* client ID. The Golang backend verifies the Google
  /// `idToken` against this audience (`POST /api/auth/google`).
  static const String googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
  );

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 30);

  /// AI photo analysis can be slower than a plain JSON push.
  static const Duration photoUploadTimeout = Duration(seconds: 60);

  static bool get isConfigured => baseUrl.isNotEmpty && googleWebClientId.isNotEmpty;
}
