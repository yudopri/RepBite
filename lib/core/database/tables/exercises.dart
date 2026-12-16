import 'package:drift/drift.dart';
import 'package:repbite/core/constants/app_constants.dart';
import 'package:repbite/core/database/tables/workout_days.dart';

/// A planned movement inside a [WorkoutDays] template, with its targets.
///
/// NOTE: this is the *template* row. Actual performed sets live in
/// `set_logs`; history keeps an `exerciseNameSnapshot` so renaming a
/// template exercise never rewrites past sessions.
class Exercises extends Table {
  TextColumn get id => text()();

  TextColumn get workoutDayId =>
      text().references(WorkoutDays, #id, onDelete: KeyAction.cascade)();

  TextColumn get name => text().withLength(min: 1, max: 120)();

  /// Free-text hint from `MuscleGroup` (picker list, not enforced by CHECK).
  TextColumn get muscleGroup => text().nullable()();
  TextColumn get notes => text().nullable()();

  // ── Targets (progressive-overload contract with Stage 3 UI) ─────────────
  IntColumn get targetSets => integer().withDefault(const Constant(3))();
  IntColumn get targetRepsMin => integer().withDefault(const Constant(6))();
  IntColumn get targetRepsMax => integer().withDefault(const Constant(10))();

  /// Starting/current working weight hint (kg). Null = bodyweight/tbd.
  RealColumn get targetWeightKg => real().nullable()();

  /// Jump suggested by the overload badge once every set hits
  /// [targetRepsMax]. Default 2.5 kg (see AppConstants).
  RealColumn get weightIncrementKg => real()
      .withDefault(const Constant(AppConstants.defaultWeightIncrementKg))();

  /// Per-exercise rest timer (seconds) used by ActiveWorkoutScreen.
  IntColumn get restSeconds =>
      integer().withDefault(const Constant(AppConstants.defaultRestSeconds))();

  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => const [
        'CHECK (target_sets >= 1)',
        'CHECK (target_reps_min >= 1 AND target_reps_max >= target_reps_min)',
        'CHECK (rest_seconds >= 0)',
        'CHECK (weight_increment_kg > 0)',
      ];
}
