import 'package:drift/drift.dart';

/// One-tap favourite food (offline preset). Macros are for [servingGrams]
/// of food; logging multiplies by `grams / servingGrams` (Stage 3).
///
/// Editing a preset must NOT rewrite past `nutrition_logs`: logs snapshot
/// the macros at log time (see `foodPresetId` on nutrition_logs).
class FoodPresets extends Table {
  TextColumn get id => text()();

  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get brand => text().nullable()();

  /// Typical meal bucket hint from `MealType` (filtering only, no CHECK).
  TextColumn get mealType => text().nullable()();
  TextColumn get category => text().nullable()();
  TextColumn get notes => text().nullable()();

  /// Reference serving (g) the macros below describe. Default 100 g.
  RealColumn get servingGrams => real().withDefault(const Constant(100))();

  RealColumn get caloriesKcal => real().withDefault(const Constant(0))();
  RealColumn get proteinG => real().withDefault(const Constant(0))();
  RealColumn get carbsG => real().withDefault(const Constant(0))();
  RealColumn get fatG => real().withDefault(const Constant(0))();

  /// Ranking signals for the "recent / frequent" preset row.
  IntColumn get usageCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get lastUsedAt => dateTime().nullable()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => const [
        'CHECK (serving_grams > 0)',
        'CHECK (calories_kcal >= 0 AND protein_g >= 0 AND carbs_g >= 0 AND fat_g >= 0)',
        'CHECK (usage_count >= 0)',
      ];
}
