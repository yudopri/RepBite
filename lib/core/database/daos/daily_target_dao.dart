import 'package:drift/drift.dart';
import 'package:repbite/core/constants/app_constants.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/database/tables/daily_targets.dart';

part 'daily_target_dao.g.dart';

/// Accessor for the singleton `daily_targets` row (dashboard targets).
@DriftAccessor(tables: [DailyTargets])
class DailyTargetDao extends DatabaseAccessor<AppDatabase> with _$DailyTargetDaoMixin {
  DailyTargetDao(super.db);

  /// Fixed UUID for the single user's target row.
  static const singletonId = '00000000-0000-4000-8000-000000000001';

  Stream<DailyTarget?> watchTarget() {
    return (select(dailyTargets)..where((t) => t.id.equals(singletonId)))
        .watchSingleOrNull();
  }

  Future<DailyTarget?> getTarget() {
    return (select(dailyTargets)..where((t) => t.id.equals(singletonId))).getSingleOrNull();
  }

  /// Creates the row with defaults on first run, otherwise returns it.
  Future<DailyTarget> ensureTarget() async {
    final existing = await getTarget();
    if (existing != null) return existing;
    final now = DateTime.now();
    await into(dailyTargets).insert(
      DailyTargetsCompanion.insert(
        id: singletonId,
        caloriesKcal: AppConstants.defaultDailyCaloriesKcal,
        proteinG: AppConstants.defaultDailyProteinG,
        carbsG: AppConstants.defaultDailyCarbsG,
        fatG: AppConstants.defaultDailyFatG,
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    return (await getTarget())!;
  }

  Future<void> upsertTarget(DailyTargetsCompanion row) {
    return into(dailyTargets).insertOnConflictUpdate(
      row.copyWith(
        id: const Value(singletonId),
        updatedAt: Value(DateTime.now()),
        isSynced: const Value(false),
      ),
    );
  }
}
