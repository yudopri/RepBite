import 'package:drift/drift.dart';

/// Singleton daily nutrition targets for the dashboard progress bars.
///
/// This is the one deliberate addition beyond the 7 mandated tables:
/// targets must be editable, persisted offline, and syncable — secure
/// storage (tokens only) is the wrong home. Exactly one row (`id = 'me'`)
/// is expected; DailyTargetDao enforces that by upserting a fixed UUID.
class DailyTargets extends Table {
  TextColumn get id => text()();

  RealColumn get caloriesKcal => real()();
  RealColumn get proteinG => real()();
  RealColumn get carbsG => real()();
  RealColumn get fatG => real()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => const [
        'CHECK (calories_kcal > 0 AND protein_g >= 0 AND carbs_g >= 0 AND fat_g >= 0)',
      ];
}
