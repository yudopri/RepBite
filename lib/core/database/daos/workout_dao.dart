import 'package:drift/drift.dart';
import 'package:repbite/core/constants/db_constants.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/database/tables/exercises.dart';
import 'package:repbite/core/database/tables/set_logs.dart';
import 'package:repbite/core/database/tables/workout_sessions.dart';

part 'workout_dao.g.dart';

/// Performed-workout persistence: sessions, set logging, previous-session
/// lookups for the progressive-overload suggestion (Stage 3).
@DriftAccessor(tables: [WorkoutSessions, SetLogs, Exercises])
class WorkoutDao extends DatabaseAccessor<AppDatabase> with _$WorkoutDaoMixin {
  WorkoutDao(super.db);

  // ── Sessions ────────────────────────────────────────────────────────────
  Stream<List<WorkoutSession>> watchSessions({int limit = 100}) {
    return (select(workoutSessions)
          ..where((t) => t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
          ..limit(limit))
        .watch();
  }

  Future<WorkoutSession?> getSession(String id) {
    return (select(workoutSessions)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  /// The one session the user can still resume (gym interrupted scenario).
  Future<WorkoutSession?> getInProgressSession() async {
    final rows = await (select(workoutSessions)
          ..where(
            (t) =>
                t.status.equals(WorkoutSessionStatus.inProgress) &
                t.isDeleted.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
          ..limit(1))
        .get();
    return rows.isEmpty ? null : rows.first;
  }

  /// Atomically creates a session + all its (unchecked) set rows.
  /// Stage 3 calls this on "Start workout" with previous-session snapshots
  /// already copied into each `SetLogsCompanion`.
  Future<void> insertSessionWithSets(
    WorkoutSessionsCompanion session,
    List<SetLogsCompanion> sets,
  ) {
    return transaction(() async {
      await into(workoutSessions).insert(session);
      for (final set in sets) {
        await into(setLogs).insert(set);
      }
    });
  }

  Future<void> finishSession(String sessionId,
      {required bool completed}) async {
    final now = DateTime.now();
    await (update(workoutSessions)..where((t) => t.id.equals(sessionId))).write(
      WorkoutSessionsCompanion(
        status: Value(completed
            ? WorkoutSessionStatus.completed
            : WorkoutSessionStatus.abandoned),
        finishedAt: Value(now),
        updatedAt: Value(now),
        isSynced: const Value(false),
      ),
    );
  }

  // ── Set logs ────────────────────────────────────────────────────────────
  Stream<List<SetLog>> watchSetsForSession(String sessionId) {
    return (select(setLogs)
          ..where(
              (t) => t.sessionId.equals(sessionId) & t.isDeleted.equals(false))
          ..orderBy([
            (t) => OrderingTerm.asc(t.exerciseSortOrder),
            (t) => OrderingTerm.asc(t.setIndex),
          ]))
        .watch();
  }

  Future<List<SetLog>> getSetsForSession(String sessionId) {
    return (select(setLogs)
          ..where(
              (t) => t.sessionId.equals(sessionId) & t.isDeleted.equals(false))
          ..orderBy([
            (t) => OrderingTerm.asc(t.exerciseSortOrder),
            (t) => OrderingTerm.asc(t.setIndex),
          ]))
        .get();
  }

  /// Toggles one set and refreshes the session's cached total volume.
  /// Volume = Σ weight × reps over completed, non-warmup sets.
  Future<void> updateSetLog(SetLogsCompanion row) async {
    final existing = await getSetLog(row.id.value);
    if (existing == null) {
      throw StateError('Cannot update missing set log "${row.id.value}".');
    }
    if (row.sessionId.present && row.sessionId.value != existing.sessionId) {
      throw ArgumentError.value(row.sessionId.value, 'sessionId',
          'cannot move a set to another session');
    }

    final now = DateTime.now();
    await (update(setLogs)..where((t) => t.id.equals(row.id.value))).write(
      row.copyWith(updatedAt: Value(now), isSynced: const Value(false)),
    );

    final sets = await getSetsForSession(existing.sessionId);
    final volume = sets
        .where((s) => s.isCompleted && !s.isWarmup)
        .fold<double>(0, (sum, s) => sum + s.weightKg * s.reps);
    await (update(workoutSessions)
          ..where((t) => t.id.equals(existing.sessionId)))
        .write(
      WorkoutSessionsCompanion(
        totalVolumeKg: Value(volume),
        updatedAt: Value(now),
        isSynced: const Value(false),
      ),
    );
  }

  // ── Previous session (progressive overload source, Stage 3) ────────────
  /// Most recent COMPLETED session (excluding [excludeSessionId]) that
  /// contains sets for [exerciseId], newest first. Returns null on the
  /// exercise's first-ever session — UI then shows template targets only.
  Future<WorkoutSession?> lastCompletedSessionForExercise(
    String exerciseId, {
    String? excludeSessionId,
  }) async {
    final sessions = await (select(workoutSessions)
          ..where(
            (t) =>
                t.status.equals(WorkoutSessionStatus.completed) &
                t.isDeleted.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
        .get();

    for (final session in sessions) {
      if (session.id == excludeSessionId) continue;
      final sets = await getSetsForSession(session.id);
      if (sets.any((s) => s.exerciseId == exerciseId)) return session;
    }
    return null;
  }

  /// Completed sets of [sessionId] for one exercise, in set order.
  Future<List<SetLog>> completedSetsForExercise(
    String sessionId,
    String exerciseId,
  ) async {
    final sets = await getSetsForSession(sessionId);
    return sets
        .where(
            (s) => s.exerciseId == exerciseId && s.isCompleted && !s.isWarmup)
        .toList()
      ..sort((a, b) => a.setIndex.compareTo(b.setIndex));
  }

  // ── Stage 2 sync helpers (isSynced flip only — never bump updatedAt) ───

  Future<SetLog?> getSetLog(String id) {
    return (select(setLogs)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<List<WorkoutSession>> pendingSessions({int limit = 50}) {
    return (select(workoutSessions)
          ..where((t) => t.isSynced.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.updatedAt)])
          ..limit(limit))
        .get();
  }

  Future<List<SetLog>> pendingSetLogs({int limit = 50}) {
    return (select(setLogs)
          ..where((t) => t.isSynced.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.updatedAt)])
          ..limit(limit))
        .get();
  }

  Future<void> markSessionsSynced(List<String> ids) async {
    if (ids.isEmpty) return;
    await (update(workoutSessions)..where((t) => t.id.isIn(ids))).write(
      const WorkoutSessionsCompanion(isSynced: Value(true)),
    );
  }

  Future<void> markSetLogsSynced(List<String> ids) async {
    if (ids.isEmpty) return;
    await (update(setLogs)..where((t) => t.id.isIn(ids))).write(
      const SetLogsCompanion(isSynced: Value(true)),
    );
  }

  Future<void> upsertRemoteSession(WorkoutSessionsCompanion row) =>
      into(workoutSessions).insertOnConflictUpdate(row);
  Future<void> upsertRemoteSetLog(SetLogsCompanion row) =>
      into(setLogs).insertOnConflictUpdate(row);

  /// Completed sessions newest-first — chart source (volume & 1RM, Stage 3).
  Future<List<WorkoutSession>> completedSessionsNewestFirst() {
    return (select(workoutSessions)
          ..where(
            (t) =>
                t.status.equals(WorkoutSessionStatus.completed) &
                t.isDeleted.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
        .get();
  }
}
