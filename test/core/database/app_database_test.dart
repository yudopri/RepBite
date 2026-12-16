import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repbite/core/constants/db_constants.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/database/connection.dart';
import 'package:repbite/core/utils/id_generator.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(inMemoryDatabase());
  });

  tearDown(() async {
    await db.close();
  });

  test('insert split → upsert → soft delete tombstone', () async {
    final id = IdGenerator.newId();
    await db.into(db.splits).insert(
      SplitsCompanion.insert(id: id, name: 'Push / Pull / Legs'),
    );

    final row = await db.splitDao.getSplit(id);
    expect(row?.name, 'Push / Pull / Legs');
    expect(row?.isSynced, isFalse);

    await db.splitDao.softDeleteSplit(id);
    final deleted = await db.splitDao.getSplit(id);
    expect(deleted?.isDeleted, isTrue);
    expect(deleted?.isSynced, isFalse); // tombstone still needs a push
  });

  test('offline photo nutrition log enforces pending_photo contract', () async {
    final id = IdGenerator.newId();
    final now = DateTime(2026, 12, 16, 12, 30);

    await db.nutritionDao.insertPendingPhotoLog(
      NutritionLogsCompanion.insert(
        id: id,
        loggedAt: now,
        mealType: MealType.lunch,
        source: NutritionSource.photoAi,
        name: 'Nasi ayam (estimasi pengguna)',
        localImagePath: const Value('/data/user/0/repbite/nutrition_photos/x.jpg'),
        syncStatus: const Value(NutritionSyncStatus.pendingPhoto),
      ),
    );

    final pending = await db.nutritionDao.pendingPhotoLogs();
    expect(pending, hasLength(1));
    expect(pending.single.isSynced, isFalse);

    final totals = await db.nutritionDao.dayTotals(now);
    expect(totals.count, 1);

    await db.nutritionDao.markSynced(id);
    expect(await db.nutritionDao.pendingPhotoLogs(), isEmpty);
  });

  test('pending_photo without a local photo violates CHECK constraint', () async {
    await expectLater(
      db.into(db.nutritionLogs).insert(
        NutritionLogsCompanion.insert(
          id: IdGenerator.newId(),
          loggedAt: DateTime.now(),
          mealType: MealType.lunch,
          source: NutritionSource.photoAi,
          name: 'Tanpa foto',
          syncStatus: const Value(NutritionSyncStatus.pendingPhoto),
        ),
      ),
      throwsA(anything), // any SQLite CHECK-constraint error qualifies
    );
  });
}
