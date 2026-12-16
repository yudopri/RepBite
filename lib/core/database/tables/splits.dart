import 'package:drift/drift.dart';

/// A named training split template, e.g. "Push / Pull / Legs".
///
/// Synced via LWW on [updatedAt]; soft-deleted via [isDeleted] tombstone.
class Splits extends Table {
  /// Client-generated UUID v4 — the permanent identity on device AND server.
  TextColumn get id => text()();

  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get description => text().nullable()();

  /// At most one split should be active in the UI; `isActive` is a UI hint,
  /// not a DB-enforced singleton (kept simple for a single-user app).
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}
