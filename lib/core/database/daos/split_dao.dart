import 'package:drift/drift.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/database/tables/exercises.dart';
import 'package:repbite/core/database/tables/splits.dart';
import 'package:repbite/core/database/tables/workout_days.dart';

part 'split_dao.g.dart';

/// Template reads/writes: splits → days → exercises.
///
/// Every write that goes through this DAO stamps `updatedAt = now` and
/// `isSynced = false`, so Stage 2 SyncService can trust `isSynced` as the
/// single push-queue predicate across all tables.
@DriftAccessor(tables: [Splits, WorkoutDays, Exercises])
class SplitDao extends DatabaseAccessor<AppDatabase> with _$SplitDaoMixin {
  SplitDao(super.db);

  // ── Splits ──────────────────────────────────────────────────────────────
  Stream<List<Split>> watchActiveSplits() {
    return (select(splits)
          ..where((t) => t.isDeleted.equals(false) & t.isActive.equals(true))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  Future<Split?> getSplit(String id) {
    return (select(splits)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<void> upsertSplit(SplitsCompanion row) {
    return into(splits).insertOnConflictUpdate(
      row.copyWith(
        updatedAt: Value(DateTime.now()),
        isSynced: const Value(false),
      ),
    );
  }

  /// Soft-delete tombstone — never hard-delete a synced template locally,
  /// or the VPS copy would resurrect on the next pull (Stage 2).
  Future<void> softDeleteSplit(String id) async {
    await (update(splits)..where((t) => t.id.equals(id))).write(
      SplitsCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(DateTime.now()),
        isSynced: const Value(false),
      ),
    );
  }

  // ── Workout days ────────────────────────────────────────────────────────
  Stream<List<WorkoutDay>> watchDaysForSplit(String splitId) {
    return (select(workoutDays)
          ..where((t) => t.splitId.equals(splitId) & t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .watch();
  }

  Future<void> upsertWorkoutDay(WorkoutDaysCompanion row) {
    return into(workoutDays).insertOnConflictUpdate(
      row.copyWith(
        updatedAt: Value(DateTime.now()),
        isSynced: const Value(false),
      ),
    );
  }

  // ── Planned exercises ───────────────────────────────────────────────────
  Stream<List<Exercise>> watchExercisesForDay(String workoutDayId) {
    return (select(exercises)
          ..where((t) => t.workoutDayId.equals(workoutDayId) & t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .watch();
  }

  Future<List<Exercise>> getExercisesForDay(String workoutDayId) {
    return (select(exercises)
          ..where((t) => t.workoutDayId.equals(workoutDayId) & t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
  }

  /// Every (non-deleted) planned exercise, newest first — feeds the
  /// "Gerakanmu" shortcuts at the top of the exercise picker so names
  /// already used in templates can be re-picked with one tap.
  Future<List<Exercise>> getAllExercises() {
    return (select(exercises)
          ..where((t) => t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .get();
  }

  Future<List<WorkoutDay>> getDaysForSplit(String splitId) {
    return (select(workoutDays)
          ..where((t) => t.splitId.equals(splitId) & t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
  }

  Future<void> softDeleteWorkoutDay(String id) {
    return (update(workoutDays)..where((t) => t.id.equals(id))).write(
      WorkoutDaysCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(DateTime.now()),
        isSynced: const Value(false),
      ),
    );
  }

  Future<void> softDeleteExercise(String id) {
    return (update(exercises)..where((t) => t.id.equals(id))).write(
      ExercisesCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(DateTime.now()),
        isSynced: const Value(false),
      ),
    );
  }

  Future<void> upsertExercise(ExercisesCompanion row) {
    return into(exercises).insertOnConflictUpdate(
      row.copyWith(
        updatedAt: Value(DateTime.now()),
        isSynced: const Value(false),
      ),
    );
  }

  /// Rows changed locally since the last successful push (Stage 2 queue).
  Future<List<Split>> pendingSplits({int limit = 50}) {
    return (select(splits)
          ..where((t) => t.isSynced.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.updatedAt)])
          ..limit(limit))
        .get();
  }

  // ── Stage 2 sync helpers ────────────────────────────────────────────────
  // mark*Synced flips ONLY isSynced — never updatedAt — so the LWW clock
  // the server sees stays the edit time. upsertRemote* writes the server
  // row verbatim (isSynced=true, server updatedAt) for the pull path.

  Future<WorkoutDay?> getWorkoutDay(String id) {
    return (select(workoutDays)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<Exercise?> getExercise(String id) {
    return (select(exercises)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<List<WorkoutDay>> pendingWorkoutDays({int limit = 50}) {
    return (select(workoutDays)
          ..where((t) => t.isSynced.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.updatedAt)])
          ..limit(limit))
        .get();
  }

  Future<List<Exercise>> pendingExercises({int limit = 50}) {
    return (select(exercises)
          ..where((t) => t.isSynced.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.updatedAt)])
          ..limit(limit))
        .get();
  }

  Future<void> markSplitsSynced(List<String> ids) async {
    if (ids.isEmpty) return;
    await (update(splits)..where((t) => t.id.isIn(ids))).write(
      const SplitsCompanion(isSynced: Value(true)),
    );
  }

  Future<void> markWorkoutDaysSynced(List<String> ids) async {
    if (ids.isEmpty) return;
    await (update(workoutDays)..where((t) => t.id.isIn(ids))).write(
      const WorkoutDaysCompanion(isSynced: Value(true)),
    );
  }

  Future<void> markExercisesSynced(List<String> ids) async {
    if (ids.isEmpty) return;
    await (update(exercises)..where((t) => t.id.isIn(ids))).write(
      const ExercisesCompanion(isSynced: Value(true)),
    );
  }

  Future<void> upsertRemoteSplit(SplitsCompanion row) =>
      into(splits).insertOnConflictUpdate(row);
  Future<void> upsertRemoteWorkoutDay(WorkoutDaysCompanion row) =>
      into(workoutDays).insertOnConflictUpdate(row);
  Future<void> upsertRemoteExercise(ExercisesCompanion row) =>
      into(exercises).insertOnConflictUpdate(row);
}
