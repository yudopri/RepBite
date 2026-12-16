import 'package:flutter_test/flutter_test.dart';
import 'package:repbite/core/constants/db_constants.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/database/connection.dart';
import 'package:repbite/core/database/seeds/default_seed.dart';
import 'package:repbite/features/workout/data/workout_service.dart';

void main() {
  late AppDatabase db;
  late WorkoutService service;

  setUp(() {
    db = AppDatabase(inMemoryDatabase());
    service = WorkoutService(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('workout completion snapshots sets and suggests next load', () async {
    await seedSampleDataIfEmpty(db);
    final split = (await db.select(db.splits).getSingle());
    final day = (await db.splitDao.getDaysForSplit(split.id)).first;

    final firstSessionId = await service.startWorkout(day);
    final firstSets = await db.workoutDao.getSetsForSession(firstSessionId);
    expect(firstSets, hasLength(9));
    expect(firstSets.first.previousReps, isNull);
    expect(await service.restDurationForSet(firstSets.first),
        const Duration(seconds: 90));

    for (final set in firstSets) {
      await service.updateSetValues(set.id, weightKg: 40, reps: 10);
      final updated = await db.workoutDao.getSetLog(set.id);
      await service.setSetCompleted(updated!, completed: true);
    }

    final completedFirst = await db.workoutDao.getSession(firstSessionId);
    expect(completedFirst?.totalVolumeKg, 40 * 10 * 9);
    await service.finishWorkout(firstSessionId);
    expect(
      (await db.workoutDao.getSession(firstSessionId))?.status,
      WorkoutSessionStatus.completed,
    );

    final nextSessionId = await service.startWorkout(day);
    final nextSets = await db.workoutDao.getSetsForSession(nextSessionId);
    expect(nextSets, hasLength(9));
    expect(nextSets.first.previousWeightKg, 40);
    expect(nextSets.first.previousReps, 10);
    expect(nextSets.first.weightKg, 42.5);
    expect(nextSets.first.reps, 6);
  });
}
