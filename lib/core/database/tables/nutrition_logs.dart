import 'package:drift/drift.dart';
import 'package:repbite/core/constants/db_constants.dart';
import 'package:repbite/core/database/tables/food_presets.dart';

/// One logged meal/snack — manual, preset, or AI-photographed.
///
/// OFFLINE PHOTO FLOW (core contract with Stage 2/3):
///   1. Photo is compressed (≤800×800, JPEG 75%) and saved locally.
///   2. Row is inserted with macros = user estimate (or 0),
///      `source = photo_ai`, `syncStatus = pending_photo`,
///      `isSynced = false`, `localImagePath = <file path>`.
///   3. SyncService uploads the file when online and OVERWRITES
///      name/grams/macros from the VPS JSON, then flips the row to
///      `synced` / `isSynced = true` and fills `remoteImageUrl`.
///
/// `isSynced` ⇔ `syncStatus == synced` — always mutate both together
/// via NutritionDao helpers, never directly from UI code.
class NutritionLogs extends Table {
  TextColumn get id => text()();

  /// When the food was eaten (not when it was typed). Dashboard queries
  /// use the local calendar day of this timestamp.
  DateTimeColumn get loggedAt => dateTime()();

  /// One of `MealType.values` (breakfast/lunch/dinner/snack).
  TextColumn get mealType => text()();

  /// One of `NutritionSource.values` (manual/preset/photo_ai).
  TextColumn get source => text()();

  /// SET NULL if the preset is later deleted; macro snapshot remains.
  TextColumn get foodPresetId => text()
      .nullable()
      .references(FoodPresets, #id, onDelete: KeyAction.setNull)();

  TextColumn get name => text().withLength(min: 1, max: 200)();
  TextColumn get brand => text().nullable()();
  TextColumn get notes => text().nullable()();

  /// Portion actually eaten (g). AI flow overwrites this from VPS JSON.
  RealColumn get grams => real().withDefault(const Constant(100))();

  /// Macro snapshot FOR [grams] (already scaled — never recompute at read).
  RealColumn get caloriesKcal => real().withDefault(const Constant(0))();
  RealColumn get proteinG => real().withDefault(const Constant(0))();
  RealColumn get carbsG => real().withDefault(const Constant(0))();
  RealColumn get fatG => real().withDefault(const Constant(0))();

  // ── Photo / AI fields ───────────────────────────────────────────────────
  /// Absolute path under app documents, e.g.
  /// `<docs>/nutrition_photos/<uuid>.jpg`. Null for manual/preset rows.
  TextColumn get localImagePath => text().nullable()();

  /// VPS URL after a successful analyze-photo upload. Null until synced.
  TextColumn get remoteImageUrl => text().nullable()();

  /// 0.0–1.0 confidence returned by the AI endpoint, when available.
  RealColumn get aiConfidence => real().nullable()();

  // ── Sync fields ─────────────────────────────────────────────────────────
  /// One of `NutritionSyncStatus.values` (see constants for semantics).
  TextColumn get syncStatus =>
      text().withDefault(const Constant(NutritionSyncStatus.pending))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => const [
        'CHECK (meal_type IN (\'breakfast\', \'lunch\', \'dinner\', \'snack\'))',
        'CHECK (source IN (\'manual\', \'preset\', \'photo_ai\'))',
        'CHECK (sync_status IN (\'synced\', \'pending\', \'pending_photo\', \'failed\'))',
        'CHECK (grams > 0)',
        'CHECK (calories_kcal >= 0 AND protein_g >= 0 AND carbs_g >= 0 AND fat_g >= 0)',
        'CHECK (ai_confidence IS NULL OR (ai_confidence BETWEEN 0 AND 1))',
        // pending_photo rows must reference a photo still on disk.
        'CHECK (sync_status != \'pending_photo\' OR local_image_path IS NOT NULL)',
      ];
}
