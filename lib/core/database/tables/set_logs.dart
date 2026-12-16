import 'package:drift/drift.dart';
import 'package:repbite/core/database/tables/exercises.dart';
import 'package:repbite/core/database/tables/workout_sessions.dart';

/// One performed set inside a session.
///
/// [previousWeightKg]/[previousReps] are snapshots copied from the last
/// completed session at workout-start time. That makes ActiveWorkoutScreen
/// trivial offline (Stage 3): render the snapshot, never a live JOIN that
/// would change mid-workout when an earlier set is edited.
///
/// [exerciseNameSnapshot] freezes the exercise label for history/charts.
class SetLogs extends Table {
  TextColumn get id => text()();

  TextColumn get sessionId =>
      text().references(WorkoutSessions, #id, onDelete: KeyAction.cascade)();

  /// SET NULL if the template exercise is deleted; history row survives.
  TextColumn get exerciseId => text()
      .nullable()
      .references(Exercises, #id, onDelete: KeyAction.setNull)();

  TextColumn get exerciseNameSnapshot => text().withLength(min: 1, max: 120)();

  /// Template order at session start, so the UI renders exercises in the
  /// planned sequence without joining back to the (mutable) template.
  IntColumn get exerciseSortOrder => integer().withDefault(const Constant(0))();

  /// 1-based position within the exercise for this session.
  IntColumn get setIndex => integer()();

  // ── Performed values ────────────────────────────────────────────────────
  RealColumn get weightKg => real().withDefault(const Constant(0))();
  IntColumn get reps => integer().withDefault(const Constant(0))();

  // ── Previous-session snapshot (read-only display in Stage 3) ────────────
  RealColumn get previousWeightKg => real().nullable()();
  IntColumn get previousReps => integer().nullable()();

  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  BoolColumn get isWarmup => boolean().withDefault(const Constant(false))();

  /// Optional effort 1–10. Nullable = not tracked for this set.
  IntColumn get rpe => integer().nullable()();

  /// Rest planned/used after this set (seconds). Null = exercise default.
  IntColumn get restSeconds => integer().nullable()();

  DateTimeColumn get completedAt => dateTime().nullable()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {sessionId, exerciseId, setIndex},
      ];

  @override
  List<String> get customConstraints => const [
        'CHECK (set_index >= 1)',
        'CHECK (weight_kg >= 0 AND reps >= 0)',
        'CHECK (rpe IS NULL OR (rpe BETWEEN 1 AND 10))',
      ];
}
