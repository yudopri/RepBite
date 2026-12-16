import 'package:drift/drift.dart';
import 'package:repbite/core/constants/db_constants.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/database/tables/nutrition_logs.dart';
import 'package:repbite/core/utils/date_utils.dart';

part 'nutrition_dao.g.dart';

/// Aggregated macros for one local calendar day (dashboard progress bars).
typedef NutritionDayTotals = ({
  double caloriesKcal,
  double proteinG,
  double carbsG,
  double fatG,
  int count,
});

/// Nutrition log persistence + the offline photo queue predicates that
/// Stage 2 `SyncService` polls.
@DriftAccessor(tables: [NutritionLogs])
class NutritionDao extends DatabaseAccessor<AppDatabase> with _$NutritionDaoMixin {
  NutritionDao(super.db);

  /// All (non-deleted) logs whose local date equals [day], oldest first.
  Stream<List<NutritionLog>> watchLogsForDay(DateTime day) {
    final start = startOfDay(day);
    final end = start.add(const Duration(days: 1));
    return (select(nutritionLogs)
          ..where(
            (t) =>
                t.isDeleted.equals(false) &
                t.loggedAt.isSmallerThanValue(end) &
                t.loggedAt.isBiggerOrEqualValue(start),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.loggedAt)]))
        .watch();
  }

  /// Same window as [watchLogsForDay], summed in Dart.
  /// Personal scale (< ~100 rows/day) — a SQL `SUM()` can replace this
  /// later without changing the API.
  Future<NutritionDayTotals> dayTotals(DateTime day) async {
    final start = startOfDay(day);
    final end = start.add(const Duration(days: 1));
    final rows =
        await (select(nutritionLogs)..where(
              (t) =>
                  t.isDeleted.equals(false) &
                  t.loggedAt.isSmallerThanValue(end) &
                  t.loggedAt.isBiggerOrEqualValue(start),
            ))
            .get();
    return (
      caloriesKcal: rows.fold<double>(0, (s, r) => s + r.caloriesKcal),
      proteinG: rows.fold<double>(0, (s, r) => s + r.proteinG),
      carbsG: rows.fold<double>(0, (s, r) => s + r.carbsG),
      fatG: rows.fold<double>(0, (s, r) => s + r.fatG),
      count: rows.length,
    );
  }

  /// Generic insert/update. Callers MUST keep the invariant
  /// `isSynced ⇔ syncStatus == synced` (use the helpers below for
  /// state transitions; use this only for brand-new rows).
  Future<void> upsertLog(NutritionLogsCompanion row) {
    return into(nutritionLogs).insertOnConflictUpdate(
      row.copyWith(updatedAt: Value(DateTime.now())),
    );
  }

  /// Inserts a freshly photographed meal into the offline AI queue.
  /// Stage 3 builds the companion with:
  ///   source=photo_ai, syncStatus=pending_photo, isSynced=false,
  ///   localImagePath=<compressed file>, macros=user estimate or 0.
  /// The CHECK constraint rejects pending_photo rows without a photo.
  Future<void> insertPendingPhotoLog(NutritionLogsCompanion row) {
    assert(row.source.value == NutritionSource.photoAi);
    assert(row.syncStatus.value == NutritionSyncStatus.pendingPhoto);
    assert(row.localImagePath.value != null);
    return into(nutritionLogs).insert(
      row.copyWith(
        updatedAt: Value(DateTime.now()),
        isSynced: const Value(false),
        syncStatus: const Value(NutritionSyncStatus.pendingPhoto),
      ),
    );
  }

  /// Marks a row acknowledged by the VPS (JSON push OR photo analysis).
  /// [remoteAiResult] carries the backend's analysed name/grams/macros
  /// for photo rows; ignored for plain manual/preset pushes.
  Future<void> markSynced(
    String id, {
    NutritionLogsCompanion? remoteAiResult,
  }) async {
    final now = DateTime.now();
    await (update(nutritionLogs)..where((t) => t.id.equals(id))).write(
      NutritionLogsCompanion(
        syncStatus: const Value(NutritionSyncStatus.synced),
        isSynced: const Value(true),
        updatedAt: Value(now),
      ),
    );
    if (remoteAiResult != null) {
      await (update(nutritionLogs)..where((t) => t.id.equals(id))).write(
        remoteAiResult.copyWith(
          syncStatus: const Value(NutritionSyncStatus.synced),
          isSynced: const Value(true),
          updatedAt: Value(now),
          // localImagePath is device-local: never let a server payload
          // overwrite it.
          localImagePath: const Value.absent(),
        ),
      );
    }
  }

  /// Records a failed push/analyze attempt for retry (Stage 2 backoff).
  Future<void> markFailed(String id) {
    return (update(nutritionLogs)..where((t) => t.id.equals(id))).write(
      NutritionLogsCompanion(
        syncStatus: const Value(NutritionSyncStatus.failed),
        isSynced: const Value(false),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> softDeleteLog(String id) {
    return (update(nutritionLogs)..where((t) => t.id.equals(id))).write(
      NutritionLogsCompanion(
        isDeleted: const Value(true),
        // Tombstones still need a push so the VPS deletes its copy.
        isSynced: const Value(false),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  // ── SyncService queue predicates (Stage 2) ──────────────────────────────

  /// Manual/preset rows waiting for a plain JSON push.
  Future<List<NutritionLog>> pendingLogs({int limit = 50}) {
    return (select(nutritionLogs)
          ..where(
            (t) =>
                t.syncStatus.equals(NutritionSyncStatus.pending) &
                t.isDeleted.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.loggedAt)])
          ..limit(limit))
        .get();
  }

  /// Photo rows waiting for upload + AI analysis, oldest first.
  Future<List<NutritionLog>> pendingPhotoLogs({int limit = 50}) {
    return (select(nutritionLogs)
          ..where(
            (t) =>
                t.syncStatus.equals(NutritionSyncStatus.pendingPhoto) &
                t.isDeleted.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.loggedAt)])
          ..limit(limit))
        .get();
  }

  /// Count for the "Menunggu koneksi…" badge in the UI.
  Stream<int> watchPendingPhotoCount() {
    return (select(nutritionLogs)..where(
          (t) =>
              t.syncStatus.equals(NutritionSyncStatus.pendingPhoto) &
              t.isDeleted.equals(false),
        ))
        .watch()
        .map((rows) => rows.length);
  }
}
