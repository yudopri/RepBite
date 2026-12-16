import 'package:drift/drift.dart';
import 'package:repbite/core/database/tables/splits.dart';

/// One day inside a [Splits] template, e.g. "Upper A" / "Push".
class WorkoutDays extends Table {
  TextColumn get id => text()();

  TextColumn get splitId =>
      text().references(Splits, #id, onDelete: KeyAction.cascade)();

  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get notes => text().nullable()();

  /// ISO-8601 weekday hint: 1 = Monday … 7 = Sunday. Nullable = flexible split.
  IntColumn get weekday => integer().nullable()();

  /// Optional UI accent, `#RRGGBB`. Nullable = theme default.
  TextColumn get colorHex => text().nullable()();

  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => const [
        'CHECK (weekday IS NULL OR (weekday BETWEEN 1 AND 7))',
      ];
}
