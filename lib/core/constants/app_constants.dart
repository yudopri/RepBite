/// App-wide business constants (single source of truth for Stage 2/3).
library;

final class AppConstants {
  AppConstants._();

  static const appName = 'RepBite';

  /// Sliding session lifetime. If the app is not opened within this window
  /// the local session is wiped — even offline (see SessionManager, Stage 2).
  static const sessionMaxIdle = Duration(days: 7);

  /// Photo pipeline: compress to at most 800×800 JPEG @75% before queueing
  /// or uploading to `POST /api/nutrition/analyze-photo`.
  static const photoMaxWidth = 800;
  static const photoMaxHeight = 800;
  static const photoJpegQuality = 75;

  /// Default progressive-overload jump when all sets hit the top of the
  /// rep range (Stage 3 badge: `+2.5 kg`).
  static const defaultWeightIncrementKg = 2.5;

  /// Default rest timer when an exercise has no explicit target (seconds).
  static const defaultRestSeconds = 90;

  /// SyncService batch size per push/pull cycle (Stage 2).
  static const syncBatchSize = 50;

  /// SQLite file created under the application documents directory.
  static const databaseFileName = 'repbite.sqlite';

  /// Drift schema version. Bump ONLY together with a migration in
  /// `core/database/migrations/migrations.dart`.
  static const databaseSchemaVersion = 1;

  /// Secure-storage keys (Stage 2 SessionManager).
  static const secureKeySessionToken = 'session_token';
  static const secureKeyLastActiveAt = 'last_active_at';
  static const secureKeyUserId = 'user_id';

  /// Sync pull cursor (ISO-8601 `server_time` of the last successful pull).
  /// Stored beside the session — it is meaningless without an account.
  static const secureKeyLastSyncAt = 'last_sync_at';

  /// Default daily targets until first sync/onboarding writes real values
  /// into `daily_targets`. Overridable per-user, never hardcoded in UI.
  static const defaultDailyCaloriesKcal = 2200.0;
  static const defaultDailyProteinG = 140.0;
  static const defaultDailyCarbsG = 230.0;
  static const defaultDailyFatG = 70.0;
}
