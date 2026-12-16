import 'package:drift/drift.dart';
import 'package:repbite/core/constants/db_constants.dart';
import 'package:repbite/core/database/tables/workout_days.dart';

/// One performed workout (a day's template executed at a point in time).
///
/// [workoutDayId] is nullable + `SET NULL` on template delete: deleting a
/// template must never delete training history. [titleSnapshot] preserves
/// the label shown at execution time.
class WorkoutSessions extends Table {
  TextColumn get id => text()();

  TextColumn get workoutDayId => text()
      .nullable()
      .references(WorkoutDays, #id, onDelete: KeyAction.setNull)();

  TextColumn get titleSnapshot => text().withLength(min: 1, max: 120)();
  TextColumn get notes => text().nullable()();

  DateTimeColumn get startedAt => dateTime()();

  /// Null while [WorkoutSessionStatus.inProgress].
  DateTimeColumn get finishedAt => dateTime().nullable()();

  /// One of `WorkoutSessionStatus.values`.
  TextColumn get status =>
      text().withDefault(const Constant(WorkoutSessionStatus.inProgress))();

  /// Cached SUM(weight × reps) over completed sets, refreshed by
  /// WorkoutDao on every set toggle. The chart query uses this column so
  /// history stays O(sessions), not O(sets). Recomputable from set_logs.
  RealColumn get totalVolumeKg => real().withDefault(const Constant(0))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => const [
        'CHECK (status IN (\'in_progress\', \'completed\', \'abandoned\'))',
        'CHECK (finished_at IS NULL OR finished_at >= started_at)',
        'CHECK (total_volume_kg >= 0)',
      ];
}
