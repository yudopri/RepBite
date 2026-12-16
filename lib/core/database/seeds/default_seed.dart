import 'package:drift/drift.dart';
import 'package:repbite/core/constants/db_constants.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:uuid/uuid.dart';

/// Dev-only sample data so Stage 3 screens have something to render
/// offline. Idempotent: does nothing when any split already exists.
///
/// Call explicitly from a dev bootstrap (Stage 2), e.g.
/// `if (kDebugMode) await seedSampleDataIfEmpty(db);` — never auto-seed
/// a production build silently.
Future<void> seedSampleDataIfEmpty(
  AppDatabase db, {
  Uuid uuid = const Uuid(),
}) async {
  final existing = await db.select(db.splits).get();
  if (existing.isNotEmpty) return;
  final now = DateTime.now();

  await db.transaction(() async {
    final splitId = uuid.v4();
    await db.into(db.splits).insert(
          SplitsCompanion.insert(
            id: splitId,
            name: 'Upper / Lower',
            description:
                const Value('Sample split — edit or delete in the app.'),
            isActive: const Value(true),
            sortOrder: const Value(0),
            isSynced: const Value(true),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );

    const days = [
      ('Upper A', 1),
      ('Lower A', 2),
      ('Upper B', 4),
      ('Lower B', 5),
    ];
    const exercisesByDay = <String, List<(String, String, int)>>{
      'Upper A': [
        ('Bench Press', MuscleGroup.chest, 1),
        ('Barbell Row', MuscleGroup.back, 2),
        ('Overhead Press', MuscleGroup.shoulders, 3),
      ],
      'Lower A': [
        ('Squat', MuscleGroup.legs, 1),
        ('Romanian Deadlift', MuscleGroup.glutes, 2),
        ('Leg Curl', MuscleGroup.legs, 3),
      ],
      'Upper B': [
        ('Incline Dumbbell Press', MuscleGroup.chest, 1),
        ('Lat Pulldown', MuscleGroup.back, 2),
        ('Biceps Curl', MuscleGroup.biceps, 3),
      ],
      'Lower B': [
        ('Deadlift', MuscleGroup.legs, 1),
        ('Walking Lunge', MuscleGroup.legs, 2),
        ('Calf Raise', MuscleGroup.calves, 3),
      ],
    };

    for (var i = 0; i < days.length; i++) {
      final (dayName, weekday) = days[i];
      final dayId = uuid.v4();
      await db.into(db.workoutDays).insert(
            WorkoutDaysCompanion.insert(
              id: dayId,
              splitId: splitId,
              name: dayName,
              weekday: Value(weekday),
              sortOrder: Value(i),
              isSynced: const Value(true),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );
      for (final (exName, muscle, order) in exercisesByDay[dayName]!) {
        await db.into(db.exercises).insert(
              ExercisesCompanion.insert(
                id: uuid.v4(),
                workoutDayId: dayId,
                name: exName,
                muscleGroup: Value(muscle),
                targetSets: const Value(3),
                targetRepsMin: const Value(6),
                targetRepsMax: const Value(10),
                sortOrder: Value(order),
                isSynced: const Value(true),
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );
      }
    }

    Future<void> preset(
      String name,
      double grams,
      double kcal,
      double protein,
      double carbs,
      double fat,
      String mealType,
    ) {
      return db.into(db.foodPresets).insert(
            FoodPresetsCompanion.insert(
              id: uuid.v4(),
              name: name,
              servingGrams: Value(grams),
              caloriesKcal: Value(kcal),
              proteinG: Value(protein),
              carbsG: Value(carbs),
              fatG: Value(fat),
              mealType: Value(mealType),
              isSynced: const Value(true),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );
    }

    await preset('Nasi putih 150g', 150, 195, 4.2, 43, 0.5, MealType.lunch);
    await preset(
        'Dada ayam panggang 150g', 150, 248, 46, 0, 5.4, MealType.lunch);
    await preset(
        'Telur rebus 2 butir', 100, 143, 12.6, 1.1, 9.5, MealType.breakfast);
    await preset('Susu UHT 250ml', 250, 160, 8, 12, 7.5, MealType.snack);
  });

  final existingTarget = await db.dailyTargetDao.getTarget();
  await db.dailyTargetDao.ensureTarget();
  if (existingTarget == null) {
    await db.dailyTargetDao.markTargetSynced();
  }
}
