/// VPS REST API surface used by the Flutter client.
///
/// Contract details (request/response examples) live in
/// `docs/backend-api-contract.md` — keep them in sync when the Golang
/// handlers change.
final class ApiEndpoints {
  ApiEndpoints._();

  /// Exchange a Google `idToken` for a RepBite `session_token`.
  static const googleAuth = '/api/auth/google';

  /// Upload one compressed food photo for AI analysis (multipart).
  static const analyzePhoto = '/api/nutrition/analyze-photo';

  /// Push locally changed rows (grouped by table) to the VPS.
  static const syncPush = '/api/sync/push';

  /// Pull server rows changed since `?since=<iso8601>` (omit = full pull).
  static const syncPull = '/api/sync/pull';
}
