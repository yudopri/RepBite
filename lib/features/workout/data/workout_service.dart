import 'package:drift/drift.dart';
import 'package:repbite/core/constants/app_constants.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/utils/id_generator.dart';
import 'package:repbite/core/utils/progressive_overload.dart';

/// Workout session lifecycle logic (UI-free, unit-tested with real Drift).
///
/// Starting a workout snapshots, per set:
///  * previous session's weight/reps (`previousWeightKg/Reps`) for display,
///  * the initial weight/reps to pre-fill steppers — from the progressive
///    overload suggestion when it fires (all sets hit the top of the range
///    → `+incrementKg`; all in-range → weakest reps + 1), otherwise the
///    previous session's same-index set, otherwise template targets.
final class WorkoutService {
  WorkoutService(this._db);

  final AppDatabase _db;

  /// Creates a session + unchecked sets for [day] and returns its id.
  /// Throws [StateError] when the day has no (non-deleted) exercises.
  Future<String> startWorkout(WorkoutDay day) async {
    final exercises = await _db.splitDao.getExercisesForDay(day.id);
    if (exercises.isEmpty) {
      throw StateError(
          'Hari "${day.name}" belum punya gerakan. Tambah gerakan dulu.');
    }

    final now = DateTime.now();
    final sessionId = IdGenerator.newId();
    final sets = <SetLogsCompanion>[];

    for (final exercise in exercises) {
      final prevSession =
          await _db.workoutDao.lastCompletedSessionForExercise(exercise.id);
      final prevSets = prevSession == null
          ? const <SetLog>[]
          : await _db.workoutDao
              .completedSetsForExercise(prevSession.id, exercise.id);

      final suggestion = suggestNextLoad(
        previousSets:
            prevSets.map((s) => (weightKg: s.weightKg, reps: s.reps)).toList(),
        targetRepsMin: exercise.targetRepsMin,
        targetRepsMax: exercise.targetRepsMax,
        incrementKg: exercise.weightIncrementKg,
      );

      for (var i = 1; i <= exercise.targetSets; i++) {
        final prev = i - 1 < prevSets.length ? prevSets[i - 1] : null;

        final (initialWeight, initialReps) = switch (suggestion.type) {
          OverloadSuggestionType.increaseWeight ||
          OverloadSuggestionType.increaseReps =>
            (
              suggestion.suggestedWeightKg ??
                  prev?.weightKg ??
                  exercise.targetWeightKg ??
                  0.0,
              suggestion.suggestedReps ?? prev?.reps ?? exercise.targetRepsMin,
            ),
          _ => (
              prev?.weightKg ?? exercise.targetWeightKg ?? 0.0,
              prev?.reps ?? exercise.targetRepsMin,
            ),
        };

        sets.add(
          SetLogsCompanion(
            id: Value(IdGenerator.newId()),
            sessionId: Value(sessionId),
            exerciseId: Value(exercise.id),
            exerciseNameSnapshot: Value(exercise.name),
            exerciseSortOrder: Value(exercise.sortOrder),
            setIndex: Value(i),
            weightKg: Value(initialWeight),
            reps: Value(initialReps),
            previousWeightKg: Value(prev?.weightKg),
            previousReps: Value(prev?.reps),
            restSeconds: Value(exercise.restSeconds),
          ),
        );
      }
    }

    await _db.workoutDao.insertSessionWithSets(
      WorkoutSessionsCompanion(
        id: Value(sessionId),
        workoutDayId: Value(day.id),
        titleSnapshot: Value(day.name),
        startedAt: Value(now),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
      sets,
    );
    return sessionId;
  }

  /// Persists stepper changes (weight/reps) for one set.
  Future<void> updateSetValues(String setId,
      {required double weightKg, required int reps}) {
    return _db.workoutDao.updateSetLog(
      SetLogsCompanion(
        id: Value(setId),
        weightKg: Value(weightKg < 0 ? 0 : weightKg),
        reps: Value(reps < 0 ? 0 : reps),
      ),
    );
  }

  /// Checks/unchecks a set. Checking stamps `completedAt` (Dao recomputes
  /// the session's cached volume); callers start the rest timer on check.
  Future<void> setSetCompleted(SetLog set, {required bool completed}) {
    return _db.workoutDao.updateSetLog(
      SetLogsCompanion(
        id: Value(set.id),
        sessionId: Value(set.sessionId),
        isCompleted: Value(completed),
        completedAt: Value(completed ? DateTime.now() : null),
        weightKg: Value(set.weightKg),
        reps: Value(set.reps),
      ),
    );
  }

  /// Rest duration after [set]: its own snapshot, else the template
  /// exercise's current rest, else the app default (90s).
  Future<Duration> restDurationForSet(SetLog set) async {
    if (set.restSeconds != null) return Duration(seconds: set.restSeconds!);
    final exerciseId = set.exerciseId;
    if (exerciseId != null) {
      final exercise = await _db.splitDao.getExercise(exerciseId);
      if (exercise != null) return Duration(seconds: exercise.restSeconds);
    }
    return const Duration(seconds: AppConstants.defaultRestSeconds);
  }

  Future<void> finishWorkout(String sessionId) {
    return _db.workoutDao.finishSession(sessionId, completed: true);
  }

  Future<void> abandonWorkout(String sessionId) {
    return _db.workoutDao.finishSession(sessionId, completed: false);
  }
}
