import 'package:drift/drift.dart';
import 'package:repbite/core/constants/db_constants.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/utils/id_generator.dart';
import 'package:repbite/core/utils/date_utils.dart';

/// Nutrition write operations (UI-free, unit-tested with real Drift).
///
/// Every log snapshots its macros at log time: editing a preset later
/// never rewrites history. Photo logs enter as `pending_photo` with
/// zero macros; SyncService overwrites them with the VPS AI result.
final class NutritionService {
  NutritionService(this._db);

  final AppDatabase _db;

  void _requirePositive(String name, double value) {
    if (!value.isFinite || value <= 0) {
      throw ArgumentError.value(
          value, name, 'must be a finite number greater than zero');
    }
  }

  void _requireNonNegative(String name, double value) {
    if (!value.isFinite || value < 0) {
      throw ArgumentError.value(
          value, name, 'must be a finite non-negative number');
    }
  }

  void _validateMealType(String mealType) {
    if (!MealType.values.contains(mealType)) {
      throw ArgumentError.value(
          mealType, 'mealType', 'is not a supported meal type');
    }
  }

  DateTime _withNowTime(DateTime day) {
    final now = DateTime.now();
    return DateTime(
        day.year, day.month, day.day, now.hour, now.minute, now.second);
  }

  /// 1-tap preset log: macros scaled from the preset's serving.
  /// [grams] defaults to the preset serving itself (true one-tap).
  Future<String> logPreset(FoodPreset preset,
      {DateTime? loggedAt, double? grams}) async {
    final portionGrams = grams ?? preset.servingGrams;
    _requirePositive('grams', portionGrams);
    _requirePositive('servingGrams', preset.servingGrams);
    _validateMealType(preset.mealType ?? MealType.snack);
    final scale = portionGrams / preset.servingGrams;
    final id = IdGenerator.newId();
    final when = startOfDay(loggedAt ?? DateTime.now());
    final timestamp = loggedAt == null ? DateTime.now() : _withNowTime(when);

    await _db.nutritionDao.upsertLog(
      NutritionLogsCompanion(
        id: Value(id),
        loggedAt: Value(timestamp),
        mealType: Value(preset.mealType ?? MealType.snack),
        source: const Value(NutritionSource.preset),
        foodPresetId: Value(preset.id),
        name: Value(preset.name),
        brand: Value(preset.brand),
        grams: Value(portionGrams),
        caloriesKcal: Value(preset.caloriesKcal * scale),
        proteinG: Value(preset.proteinG * scale),
        carbsG: Value(preset.carbsG * scale),
        fatG: Value(preset.fatG * scale),
        syncStatus: const Value(NutritionSyncStatus.pending),
      ),
    );
    await _db.foodPresetDao.touchUsage(preset.id);
    return id;
  }

  /// Manual entry (also used for "log with edited preset values").
  Future<String> logManual({
    required String name,
    required String mealType,
    required double grams,
    required double caloriesKcal,
    required double proteinG,
    required double carbsG,
    required double fatG,
    String? brand,
    String source = NutritionSource.manual,
    String? foodPresetId,
    DateTime? loggedAt,
  }) async {
    if (name.trim().isEmpty || name.trim().length > 200) {
      throw ArgumentError.value(
          name, 'name', 'must contain 1 to 200 characters');
    }
    _validateMealType(mealType);
    if (!NutritionSource.values.contains(source)) {
      throw ArgumentError.value(
          source, 'source', 'is not a supported nutrition source');
    }
    _requirePositive('grams', grams);
    _requireNonNegative('caloriesKcal', caloriesKcal);
    _requireNonNegative('proteinG', proteinG);
    _requireNonNegative('carbsG', carbsG);
    _requireNonNegative('fatG', fatG);
    final id = IdGenerator.newId();
    await _db.nutritionDao.upsertLog(
      NutritionLogsCompanion(
        id: Value(id),
        loggedAt:
            Value(loggedAt == null ? DateTime.now() : _withNowTime(loggedAt)),
        mealType: Value(mealType),
        source: Value(source),
        foodPresetId: Value(foodPresetId),
        name: Value(name),
        brand: Value(brand),
        grams: Value(grams),
        caloriesKcal: Value(caloriesKcal),
        proteinG: Value(proteinG),
        carbsG: Value(carbsG),
        fatG: Value(fatG),
        syncStatus: const Value(NutritionSyncStatus.pending),
      ),
    );
    if (foodPresetId != null) {
      await _db.foodPresetDao.touchUsage(foodPresetId);
    }
    return id;
  }

  /// Queues a locally compressed photo for AI analysis. Works fully
  /// offline: the row waits as `pending_photo` until SyncService uploads
  /// it and overwrites macros with the VPS result.
  Future<String> logPhoto({
    required String localImagePath,
    required String mealType,
    DateTime? loggedAt,
    String name = 'Foto makanan',
  }) async {
    if (localImagePath.trim().isEmpty) {
      throw ArgumentError.value(
          localImagePath, 'localImagePath', 'must not be empty');
    }
    _validateMealType(mealType);
    final id = IdGenerator.newId();
    await _db.nutritionDao.insertPendingPhotoLog(
      NutritionLogsCompanion(
        id: Value(id),
        loggedAt:
            Value(loggedAt == null ? DateTime.now() : _withNowTime(loggedAt)),
        mealType: Value(mealType),
        source: const Value(NutritionSource.photoAi),
        name: Value(name),
        grams: const Value(100),
        localImagePath: Value(localImagePath),
        syncStatus: const Value(NutritionSyncStatus.pendingPhoto),
      ),
    );
    return id;
  }

  Future<String> savePreset({
    String? id,
    required String name,
    String? brand,
    String? mealType,
    String? category,
    required double servingGrams,
    required double caloriesKcal,
    required double proteinG,
    required double carbsG,
    required double fatG,
  }) async {
    if (name.trim().isEmpty || name.trim().length > 120) {
      throw ArgumentError.value(
          name, 'name', 'must contain 1 to 120 characters');
    }
    _requirePositive('servingGrams', servingGrams);
    _requireNonNegative('caloriesKcal', caloriesKcal);
    _requireNonNegative('proteinG', proteinG);
    _requireNonNegative('carbsG', carbsG);
    _requireNonNegative('fatG', fatG);
    if (mealType != null) _validateMealType(mealType);
    final presetId = id ?? IdGenerator.newId();
    final existing = id == null ? null : await _db.foodPresetDao.getPreset(id);
    await _db.foodPresetDao.upsertPreset(
      FoodPresetsCompanion(
        id: Value(presetId),
        name: Value(name),
        brand: Value(brand),
        mealType: Value(mealType),
        category: Value(category),
        servingGrams: Value(servingGrams),
        caloriesKcal: Value(caloriesKcal),
        proteinG: Value(proteinG),
        carbsG: Value(carbsG),
        fatG: Value(fatG),
        usageCount: Value(existing?.usageCount ?? 0),
        lastUsedAt: Value(existing?.lastUsedAt),
        createdAt: Value(existing?.createdAt ?? DateTime.now()),
      ),
    );
    return presetId;
  }

  Future<void> deleteLog(String id) => _db.nutritionDao.softDeleteLog(id);
  Future<void> deletePreset(String id) =>
      _db.foodPresetDao.softDeletePreset(id);

  Future<void> saveDailyTarget({
    required double caloriesKcal,
    required double proteinG,
    required double carbsG,
    required double fatG,
  }) {
    _requirePositive('caloriesKcal', caloriesKcal);
    _requireNonNegative('proteinG', proteinG);
    _requireNonNegative('carbsG', carbsG);
    _requireNonNegative('fatG', fatG);
    return _db.dailyTargetDao.upsertTarget(
      DailyTargetsCompanion(
        caloriesKcal: Value(caloriesKcal),
        proteinG: Value(proteinG),
        carbsG: Value(carbsG),
        fatG: Value(fatG),
      ),
    );
  }
}
