/// Typed failures shared by repositories/services (Stage 2).
/// UI maps these to messages; raw Dio/SQLite exceptions never leak upward.
library;

sealed class AppFailure implements Exception {
  const AppFailure(this.message, {this.cause});
  final String message;
  final Object? cause;

  @override
  String toString() => '$runtimeType: $message';
}

/// No connectivity / timeout talking to the VPS. The app stays usable —
/// only sync is deferred.
final class NetworkFailure extends AppFailure {
  const NetworkFailure([super.message = 'Tidak ada koneksi ke server.', super.cause]);
}

/// VPS rejected the session token (HTTP 401). Stage 2 `DioClient` wipes
/// the local session and routes to Google login on this failure.
final class UnauthorizedFailure extends AppFailure {
  const UnauthorizedFailure([super.message = 'Sesi berakhir. Silakan masuk lagi.', super.cause]);
}

/// Google sign-in cancelled or failed before any token existed.
final class AuthFailure extends AppFailure {
  const AuthFailure(super.message, [super.cause]);
}

/// Local Drift/SQLite problem (constraint, IO, migration).
final class DatabaseFailure extends AppFailure {
  const DatabaseFailure(super.message, [super.cause]);
}

/// Push/pull or photo-analysis failure. Row stays queued for retry.
final class SyncFailure extends AppFailure {
  const SyncFailure(super.message, [super.cause]);
}
