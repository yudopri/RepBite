import 'package:flutter_test/flutter_test.dart';
import 'package:repbite/core/constants/db_constants.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/database/connection.dart';
import 'package:repbite/features/nutrition/data/nutrition_service.dart';

void main() {
  late AppDatabase db;
  late NutritionService service;

  setUp(() {
    db = AppDatabase(inMemoryDatabase());
    service = NutritionService(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('preset logging scales macros, snapshots values, and ranks usage',
      () async {
    final presetId = await service.savePreset(
      name: 'Ayam panggang',
      mealType: MealType.lunch,
      servingGrams: 100,
      caloriesKcal: 165,
      proteinG: 31,
      carbsG: 0,
      fatG: 3.6,
    );
    final preset = await db.foodPresetDao.getPreset(presetId);
    final oneTapLogId = await service.logPreset(preset!);
    final logId = await service.logPreset(preset, grams: 150);
    final oneTapLog = await db.nutritionDao.getLog(oneTapLogId);
    final log = await db.nutritionDao.getLog(logId);
    final updatedPreset = await db.foodPresetDao.getPreset(presetId);

    expect(oneTapLog?.grams, 100);
    expect(oneTapLog?.caloriesKcal, 165);
    expect(log?.mealType, MealType.lunch);
    expect(log?.foodPresetId, presetId);
    expect(log?.grams, 150);
    expect(log?.caloriesKcal, 247.5);
    expect(log?.proteinG, 46.5);
    expect(log?.syncStatus, NutritionSyncStatus.pending);
    expect(updatedPreset?.usageCount, 2);
    expect(updatedPreset?.lastUsedAt, isNotNull);
  });

  test('manual and photo logs enter their respective offline queues', () async {
    final day = DateTime(2026, 12, 16);
    final manualId = await service.logManual(
      name: 'Nasi putih',
      mealType: MealType.dinner,
      grams: 150,
      caloriesKcal: 195,
      proteinG: 4.2,
      carbsG: 43,
      fatG: 0.5,
      loggedAt: day,
    );
    final photoId = await service.logPhoto(
      localImagePath: '/local/nutrition_photos/meal.jpg',
      mealType: MealType.lunch,
      loggedAt: day,
    );

    final manual = await db.nutritionDao.getLog(manualId);
    final photo = await db.nutritionDao.getLog(photoId);
    expect(manual?.mealType, MealType.dinner);
    expect(manual?.loggedAt.year, day.year);
    expect(manual?.syncStatus, NutritionSyncStatus.pending);
    expect(photo?.source, NutritionSource.photoAi);
    expect(photo?.localImagePath, '/local/nutrition_photos/meal.jpg');
    expect(photo?.syncStatus, NutritionSyncStatus.pendingPhoto);
    expect(photo?.isSynced, isFalse);
    expect(await db.nutritionDao.pendingPhotoLogs(), hasLength(1));
    final totals = await db.nutritionDao.dayTotals(day);
    expect(totals.count, 2);
    expect(totals.caloriesKcal, 195);
  });

  test('daily target is persisted as an unsynced singleton', () async {
    await service.saveDailyTarget(
      caloriesKcal: 2100,
      proteinG: 150,
      carbsG: 220,
      fatG: 65,
    );

    final target = await db.dailyTargetDao.getTarget();
    expect(target?.caloriesKcal, 2100);
    expect(target?.proteinG, 150);
    expect(target?.isSynced, isFalse);
    expect(await db.select(db.dailyTargets).get(), hasLength(1));
  });

  test('rejects invalid quantities before writing to SQLite', () async {
    await expectLater(
      service.logManual(
        name: 'Air',
        mealType: MealType.snack,
        grams: 0,
        caloriesKcal: 0,
        proteinG: 0,
        carbsG: 0,
        fatG: 0,
      ),
      throwsArgumentError,
    );
    expect(await db.select(db.nutritionLogs).get(), isEmpty);
  });
}
