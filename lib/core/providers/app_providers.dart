import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/database/connection.dart';
import 'package:repbite/core/database/daos/daily_target_dao.dart';
import 'package:repbite/core/database/daos/food_preset_dao.dart';
import 'package:repbite/core/database/daos/nutrition_dao.dart';
import 'package:repbite/core/database/daos/split_dao.dart';
import 'package:repbite/core/database/daos/workout_dao.dart';

/// Stage 1 wiring only. Stage 2 adds session/dio/sync providers beside
/// these (feature-level providers live under `features/*/presentation/`).
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase(openRepbiteDatabase());
  ref.onDispose(db.close);
  return db;
});

final splitDaoProvider = Provider<SplitDao>(
  (ref) => ref.watch(appDatabaseProvider).splitDao,
);
final workoutDaoProvider = Provider<WorkoutDao>(
  (ref) => ref.watch(appDatabaseProvider).workoutDao,
);
final nutritionDaoProvider = Provider<NutritionDao>(
  (ref) => ref.watch(appDatabaseProvider).nutritionDao,
);
final foodPresetDaoProvider = Provider<FoodPresetDao>(
  (ref) => ref.watch(appDatabaseProvider).foodPresetDao,
);
final dailyTargetDaoProvider = Provider<DailyTargetDao>(
  (ref) => ref.watch(appDatabaseProvider).dailyTargetDao,
);
