import 'package:drift/drift.dart';
import 'package:repbite/core/constants/app_constants.dart';
// Required here (not only in table files): generated defaults in
// app_database.g.dart reference WorkoutSessionStatus/NutritionSyncStatus.
import 'package:repbite/core/constants/db_constants.dart';
import 'package:repbite/core/database/daos/daily_target_dao.dart';
import 'package:repbite/core/database/daos/food_preset_dao.dart';
import 'package:repbite/core/database/daos/nutrition_dao.dart';
import 'package:repbite/core/database/daos/split_dao.dart';
import 'package:repbite/core/database/daos/workout_dao.dart';
import 'package:repbite/core/database/migrations/migrations.dart';
import 'package:repbite/core/database/tables/tables.dart';

part 'app_database.g.dart';

/// RepBite local database — the offline source of truth.
///
/// Every table carries the sync contract Stage 2 relies on:
///   `id` (client UUID) · `created_at` · `updated_at` (LWW clock) ·
///   `is_synced` (push queue) · `is_deleted` (tombstone, never hard-delete
///   a synced row locally).
///
/// After editing any table, regenerate:
///   dart run build_runner build --delete-conflicting-outputs
@DriftDatabase(
  tables: [
    Splits,
    WorkoutDays,
    Exercises,
    WorkoutSessions,
    SetLogs,
    FoodPresets,
    NutritionLogs,
    DailyTargets,
  ],
  daos: [SplitDao, WorkoutDao, NutritionDao, FoodPresetDao, DailyTargetDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => AppConstants.databaseSchemaVersion;

  @override
  MigrationStrategy get migration => buildMigrationStrategy(this);
}
