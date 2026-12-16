/// String constants stored in Drift TEXT columns.
///
/// Plain strings (not Drift `textEnum`) are deliberate:
///  1. The wire format to the Golang VPS is exactly these strings.
///  2. Adding a value later is a data migration, not a codegen breaking change.
///  3. `CHECK` constraints in each table keep the DB honest.
library;

/// Lifecycle of a workout session.
final class WorkoutSessionStatus {
  WorkoutSessionStatus._();

  static const inProgress = 'in_progress';
  static const completed = 'completed';
  static const abandoned = 'abandoned';

  static const values = {inProgress, completed, abandoned};
}

/// Where a nutrition log row came from.
final class NutritionSource {
  NutritionSource._();

  static const manual = 'manual';
  static const preset = 'preset';
  static const photoAi = 'photo_ai';

  static const values = {manual, preset, photoAi};
}

/// Meal buckets for dashboard grouping & preset filtering.
final class MealType {
  MealType._();

  static const breakfast = 'breakfast';
  static const lunch = 'lunch';
  static const dinner = 'dinner';
  static const snack = 'snack';

  static const values = {breakfast, lunch, dinner, snack};

  static String label(String value) => switch (value) {
    breakfast => 'Sarapan',
    lunch => 'Makan siang',
    dinner => 'Makan malam',
    snack => 'Camilan',
    _ => value,
  };
}

/// Sync state of a `nutrition_logs` row.
///
/// Invariant (enforced by NutritionDao, never by hand):
///   `is_synced == (sync_status == NutritionSyncStatus.synced)`
///
/// `pending_photo` is the offline-AI queue: the row + compressed photo exist
/// locally, but macros are still estimates typed by the user (or zero) until
/// `POST /api/nutrition/analyze-photo` returns. UI must show
/// "Menunggu koneksi untuk analisis AI" for these rows.
final class NutritionSyncStatus {
  NutritionSyncStatus._();

  /// Pushed to VPS and acknowledged.
  static const synced = 'synced';

  /// Manual/preset row not yet pushed.
  static const pending = 'pending';

  /// Photo row waiting for AI analysis upload (offline, or upload failed).
  static const pendingPhoto = 'pending_photo';

  /// Last push/analyze failed; will be retried by SyncService (Stage 2).
  static const failed = 'failed';

  static const values = {synced, pending, pendingPhoto, failed};
}

/// Muscle-group hints used by the exercise form. Free-text is still allowed
/// in the DB (this is only a picker list), so no CHECK constraint on it.
final class MuscleGroup {
  MuscleGroup._();

  static const chest = 'chest';
  static const back = 'back';
  static const shoulders = 'shoulders';
  static const biceps = 'biceps';
  static const triceps = 'triceps';
  static const legs = 'legs';
  static const glutes = 'glutes';
  static const calves = 'calves';
  static const core = 'core';
  static const fullBody = 'full_body';
  static const other = 'other';

  static const values = [
    chest,
    back,
    shoulders,
    biceps,
    triceps,
    legs,
    glutes,
    calves,
    core,
    fullBody,
    other,
  ];
}
