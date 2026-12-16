import 'package:drift/drift.dart';
import 'package:repbite/core/constants/app_constants.dart';
import 'package:repbite/core/database/app_database.dart';

/// Migration strategy for [AppDatabase].
///
/// Schema v1 creates every table + the sync-friendly indexes below.
/// Future bumps must add a `stepByStep(from1To2: ...)` branch here and a
/// drift migration test — never edit a released `create` silently, or
/// existing installs will drift from the codegen model.
///
/// ```dart
/// // v2 example (do not enable until the column exists):
/// stepByStep(from1To2: (m, schema) async {
///   await m.addColumn(appDatabase.exercises, appDatabase.exercises.videoUrl);
/// });
/// ```
MigrationStrategy buildMigrationStrategy(AppDatabase db) {
  return MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();

      // Sync queues — Stage 2 SyncService hot paths.
      await m.database.customStatement(
        'CREATE INDEX idx_nutrition_sync_status '
        'ON nutrition_logs (sync_status, logged_at)',
      );
      await m.database.customStatement(
        'CREATE INDEX idx_nutrition_logged_at '
        'ON nutrition_logs (logged_at)',
      );
      await m.database.customStatement(
        'CREATE INDEX idx_sessions_started_at '
        'ON workout_sessions (started_at DESC)',
      );
      await m.database.customStatement(
        'CREATE INDEX idx_setlogs_session_exercise '
        'ON set_logs (session_id, exercise_id, set_index)',
      );
      await m.database.customStatement(
        'CREATE INDEX idx_exercises_day_order '
        'ON exercises (workout_day_id, sort_order)',
      );
      await m.database.customStatement(
        'CREATE INDEX idx_presets_last_used '
        'ON food_presets (last_used_at DESC, usage_count DESC)',
      );
    },
    onUpgrade: (m, from, to) async {
      // No upgrades yet (schemaVersion == 1). Add stepByStep branches here.
      throw StateError('No migration path from v$from to v$to defined yet.');
    },
    beforeOpen: (details) async {
      // Foreign keys are OFF by default in SQLite — turn them on, every open.
      await db.customStatement('PRAGMA foreign_keys = ON');
      await db.customStatement('PRAGMA journal_mode = WAL');
      // Schema version guard for debugging:
      assert(
        details.versionNow == AppConstants.databaseSchemaVersion ||
            details.wasCreated,
        'Unexpected RepBite schema version: ${details.versionNow}',
      );
    },
  );
}
