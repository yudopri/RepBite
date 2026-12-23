import 'package:repbite/core/constants/db_constants.dart';

/// Difficulty levels for catalog movements (picker filter metadata only;
/// not stored on the planned exercise, so no schema change is needed).
final class ExerciseDifficulty {
  ExerciseDifficulty._();

  static const beginner = 'beginner';
  static const intermediate = 'intermediate';
  static const advanced = 'advanced';

  static const values = [beginner, intermediate, advanced];
}

/// Indonesian label for a stored [ExerciseDifficulty] value.
String exerciseDifficultyLabel(String value) => switch (value) {
      ExerciseDifficulty.beginner => 'Pemula',
      ExerciseDifficulty.intermediate => 'Menengah',
      ExerciseDifficulty.advanced => 'Lanjutan',
      _ => value,
    };

/// Suggested starting targets for a movement. Applied by the exercise form
/// only when a movement is first picked for a *new* exercise — editing an
/// existing one never overwrites its saved targets.
final class ExerciseSuggestion {
  const ExerciseSuggestion(this.sets, this.repsMin, this.repsMax, this.restSeconds);

  final int sets;
  final int repsMin;
  final int repsMax;
  final int restSeconds;
}

/// One selectable movement in the exercise catalog.
///
/// The catalog is deliberately static and offline: picking an item only
/// sets the planned exercise's stored `name` (free text in Drift) and
/// `muscleGroup`. No schema or sync change is needed.
final class ExerciseCatalogItem {
  const ExerciseCatalogItem({
    required this.name,
    required this.muscleGroup,
    required this.equipment,
  });

  /// Display name stored on the template exercise, e.g. "Bench Press".
  final String name;

  /// One of [MuscleGroup] values.
  final String muscleGroup;

  /// Short Indonesian equipment hint, e.g. "Barbel", "Dumbel", "Mesin".
  final String equipment;

  String get muscleLabel => muscleGroupLabel(muscleGroup);

  /// Bundled photo for the pilot movements; null for the rest (the picker
  /// falls back to a placeholder icon, so images can roll out gradually).
  String? get imageAsset => pilotExerciseImages[name];

  /// Beginner/intermediate/advanced, mostly from explicit lists below with
  /// an equipment-based fallback for the remaining movements.
  String get difficulty => difficultyForExercise(this);

  /// Starting sets/reps/rest suggestion for this movement.
  ExerciseSuggestion get suggestion => suggestionForExercise(this);

  /// "Bench Press · Barbel · Dada · Menengah" — subtitle shown in the picker.
  String get subtitle =>
      '$equipment · $muscleLabel · ${exerciseDifficultyLabel(difficulty)}';
}

/// Indonesian label for a stored [MuscleGroup] value (falls back to raw).
String muscleGroupLabel(String value) => switch (value) {
      MuscleGroup.chest => 'Dada',
      MuscleGroup.back => 'Punggung',
      MuscleGroup.shoulders => 'Bahu',
      MuscleGroup.biceps => 'Bisep',
      MuscleGroup.triceps => 'Trisep',
      MuscleGroup.legs => 'Kaki',
      MuscleGroup.glutes => 'Bokong',
      MuscleGroup.calves => 'Betis',
      MuscleGroup.core => 'Perut',
      MuscleGroup.fullBody => 'Seluruh tubuh',
      _ => value,
    };

const _barbell = 'Barbel';
const _dumbbell = 'Dumbel';
const _machine = 'Mesin';
const _cable = 'Kabel';
const _bodyweight = 'Bodyweight';
const _smith = 'Smith Machine';
const _kettlebell = 'Kettlebell';
const _ezBar = 'EZ Bar';
const _trapBar = 'Trap Bar';
const _band = 'Resistance Band';
const _cardio = 'Mesin Kardio';

/// Common gym movements, grouped by primary muscle. Keep this list
/// tap-friendly: one entry per distinct movement, no near-duplicates
/// that differ only by brand/machine model.
const exerciseCatalog = <ExerciseCatalogItem>[
  // ── Dada ────────────────────────────────────────────────────────────────
  ExerciseCatalogItem(
      name: 'Bench Press', muscleGroup: MuscleGroup.chest, equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Incline Bench Press',
      muscleGroup: MuscleGroup.chest,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Decline Bench Press',
      muscleGroup: MuscleGroup.chest,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Dumbbell Press',
      muscleGroup: MuscleGroup.chest,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Incline Dumbbell Press',
      muscleGroup: MuscleGroup.chest,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Chest Fly', muscleGroup: MuscleGroup.chest, equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Cable Fly', muscleGroup: MuscleGroup.chest, equipment: _cable),
  ExerciseCatalogItem(
      name: 'Chest Press Machine',
      muscleGroup: MuscleGroup.chest,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'Pec Deck', muscleGroup: MuscleGroup.chest, equipment: _machine),
  ExerciseCatalogItem(
      name: 'Push-Up', muscleGroup: MuscleGroup.chest, equipment: _bodyweight),

  ExerciseCatalogItem(
      name: 'Decline Dumbbell Press',
      muscleGroup: MuscleGroup.chest,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Floor Press', muscleGroup: MuscleGroup.chest, equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Smith Machine Bench Press',
      muscleGroup: MuscleGroup.chest,
      equipment: _smith),
  ExerciseCatalogItem(
      name: 'Smith Machine Incline Press',
      muscleGroup: MuscleGroup.chest,
      equipment: _smith),
  ExerciseCatalogItem(
      name: 'Incline Chest Fly',
      muscleGroup: MuscleGroup.chest,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Incline Cable Fly',
      muscleGroup: MuscleGroup.chest,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Cable Chest Press',
      muscleGroup: MuscleGroup.chest,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Single-Arm Cable Press',
      muscleGroup: MuscleGroup.chest,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Chest Dip',
      muscleGroup: MuscleGroup.chest,
      equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Incline Push-Up',
      muscleGroup: MuscleGroup.chest,
      equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Decline Push-Up',
      muscleGroup: MuscleGroup.chest,
      equipment: _bodyweight),

  // ── Punggung ────────────────────────────────────────────────────────────
  ExerciseCatalogItem(
      name: 'Barbell Row', muscleGroup: MuscleGroup.back, equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Dumbbell Row',
      muscleGroup: MuscleGroup.back,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Lat Pulldown', muscleGroup: MuscleGroup.back, equipment: _cable),
  ExerciseCatalogItem(
      name: 'Pull-Up', muscleGroup: MuscleGroup.back, equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Chin-Up', muscleGroup: MuscleGroup.back, equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Seated Cable Row',
      muscleGroup: MuscleGroup.back,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Chest-Supported Row',
      muscleGroup: MuscleGroup.back,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'T-Bar Row', muscleGroup: MuscleGroup.back, equipment: _machine),
  ExerciseCatalogItem(
      name: 'Straight-Arm Pulldown',
      muscleGroup: MuscleGroup.back,
      equipment: _cable),

  ExerciseCatalogItem(
      name: 'Pendlay Row', muscleGroup: MuscleGroup.back, equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Seal Row', muscleGroup: MuscleGroup.back, equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Wide-Grip Lat Pulldown',
      muscleGroup: MuscleGroup.back,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Single-Arm Lat Pulldown',
      muscleGroup: MuscleGroup.back,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Close-Grip Cable Row',
      muscleGroup: MuscleGroup.back,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'One-Arm Cable Row',
      muscleGroup: MuscleGroup.back,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Assisted Pull-Up',
      muscleGroup: MuscleGroup.back,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'Inverted Row',
      muscleGroup: MuscleGroup.back,
      equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Dumbbell Pullover',
      muscleGroup: MuscleGroup.back,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Back Extension',
      muscleGroup: MuscleGroup.back,
      equipment: _machine),

  // ── Bahu ────────────────────────────────────────────────────────────────
  ExerciseCatalogItem(
      name: 'Overhead Press',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Dumbbell Shoulder Press',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Shoulder Press Machine',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'Lateral Raise',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Cable Lateral Raise',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Front Raise',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Rear Delt Fly',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Face Pull', muscleGroup: MuscleGroup.shoulders, equipment: _cable),
  ExerciseCatalogItem(
      name: 'Shrugs', muscleGroup: MuscleGroup.shoulders, equipment: _dumbbell),

  ExerciseCatalogItem(
      name: 'Arnold Press',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Landmine Press',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Machine Lateral Raise',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'Cable Front Raise',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Upright Row',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _ezBar),
  ExerciseCatalogItem(
      name: 'Barbell Shrugs',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Reverse Pec Deck',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'Band Pull-Apart',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _band),
  ExerciseCatalogItem(
      name: 'Pike Push-Up',
      muscleGroup: MuscleGroup.shoulders,
      equipment: _bodyweight),

  // ── Bisep ───────────────────────────────────────────────────────────────
  ExerciseCatalogItem(
      name: 'Barbell Curl',
      muscleGroup: MuscleGroup.biceps,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Dumbbell Curl',
      muscleGroup: MuscleGroup.biceps,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Hammer Curl',
      muscleGroup: MuscleGroup.biceps,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Incline Dumbbell Curl',
      muscleGroup: MuscleGroup.biceps,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Cable Curl', muscleGroup: MuscleGroup.biceps, equipment: _cable),
  ExerciseCatalogItem(
      name: 'Concentration Curl',
      muscleGroup: MuscleGroup.biceps,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Preacher Curl',
      muscleGroup: MuscleGroup.biceps,
      equipment: _machine),

  ExerciseCatalogItem(
      name: 'EZ Bar Curl', muscleGroup: MuscleGroup.biceps, equipment: _ezBar),
  ExerciseCatalogItem(
      name: 'Reverse Curl', muscleGroup: MuscleGroup.biceps, equipment: _ezBar),
  ExerciseCatalogItem(
      name: 'Spider Curl',
      muscleGroup: MuscleGroup.biceps,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Cable Hammer Curl',
      muscleGroup: MuscleGroup.biceps,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Bayesian Curl',
      muscleGroup: MuscleGroup.biceps,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Machine Biceps Curl',
      muscleGroup: MuscleGroup.biceps,
      equipment: _machine),

  // ── Trisep ──────────────────────────────────────────────────────────────
  ExerciseCatalogItem(
      name: 'Triceps Pushdown',
      muscleGroup: MuscleGroup.triceps,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Overhead Triceps Extension',
      muscleGroup: MuscleGroup.triceps,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Lying Triceps Extension',
      muscleGroup: MuscleGroup.triceps,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Close-Grip Bench Press',
      muscleGroup: MuscleGroup.triceps,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Dips', muscleGroup: MuscleGroup.triceps, equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Diamond Push-Up',
      muscleGroup: MuscleGroup.triceps,
      equipment: _bodyweight),

  ExerciseCatalogItem(
      name: 'Dumbbell Kickback',
      muscleGroup: MuscleGroup.triceps,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'EZ Bar Triceps Extension',
      muscleGroup: MuscleGroup.triceps,
      equipment: _ezBar),
  ExerciseCatalogItem(
      name: 'Single-Arm Cable Extension',
      muscleGroup: MuscleGroup.triceps,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Machine Triceps Extension',
      muscleGroup: MuscleGroup.triceps,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'Bench Dip',
      muscleGroup: MuscleGroup.triceps,
      equipment: _bodyweight),

  // ── Kaki ────────────────────────────────────────────────────────────────
  ExerciseCatalogItem(
      name: 'Squat', muscleGroup: MuscleGroup.legs, equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Front Squat', muscleGroup: MuscleGroup.legs, equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Leg Press', muscleGroup: MuscleGroup.legs, equipment: _machine),
  ExerciseCatalogItem(
      name: 'Hack Squat', muscleGroup: MuscleGroup.legs, equipment: _machine),
  ExerciseCatalogItem(
      name: 'Leg Extension',
      muscleGroup: MuscleGroup.legs,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'Leg Curl', muscleGroup: MuscleGroup.legs, equipment: _machine),
  ExerciseCatalogItem(
      name: 'Walking Lunge',
      muscleGroup: MuscleGroup.legs,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Bulgarian Split Squat',
      muscleGroup: MuscleGroup.legs,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Smith Machine Squat',
      muscleGroup: MuscleGroup.legs,
      equipment: _machine),

  ExerciseCatalogItem(
      name: 'Goblet Squat',
      muscleGroup: MuscleGroup.legs,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Dumbbell Squat',
      muscleGroup: MuscleGroup.legs,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Box Squat', muscleGroup: MuscleGroup.legs, equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Zercher Squat',
      muscleGroup: MuscleGroup.legs,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Belt Squat', muscleGroup: MuscleGroup.legs, equipment: _machine),
  ExerciseCatalogItem(
      name: 'Pendulum Squat',
      muscleGroup: MuscleGroup.legs,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'Seated Leg Curl',
      muscleGroup: MuscleGroup.legs,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'Lying Leg Curl',
      muscleGroup: MuscleGroup.legs,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'Nordic Curl',
      muscleGroup: MuscleGroup.legs,
      equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Good Morning', muscleGroup: MuscleGroup.legs, equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Step-Up', muscleGroup: MuscleGroup.legs, equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Reverse Lunge',
      muscleGroup: MuscleGroup.legs,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Barbell Lunge',
      muscleGroup: MuscleGroup.legs,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Split Squat', muscleGroup: MuscleGroup.legs, equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Adductor Machine',
      muscleGroup: MuscleGroup.legs,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'Abductor Machine',
      muscleGroup: MuscleGroup.legs,
      equipment: _machine),

  // ── Bokong ──────────────────────────────────────────────────────────────
  ExerciseCatalogItem(
      name: 'Hip Thrust', muscleGroup: MuscleGroup.glutes, equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Romanian Deadlift',
      muscleGroup: MuscleGroup.glutes,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Glute Bridge',
      muscleGroup: MuscleGroup.glutes,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Cable Kickback',
      muscleGroup: MuscleGroup.glutes,
      equipment: _cable),

  ExerciseCatalogItem(
      name: 'Smith Machine Hip Thrust',
      muscleGroup: MuscleGroup.glutes,
      equipment: _smith),
  ExerciseCatalogItem(
      name: 'Dumbbell Hip Thrust',
      muscleGroup: MuscleGroup.glutes,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Sumo Deadlift',
      muscleGroup: MuscleGroup.glutes,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Cable Hip Abduction',
      muscleGroup: MuscleGroup.glutes,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Frog Pump', muscleGroup: MuscleGroup.glutes, equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Lateral Band Walk',
      muscleGroup: MuscleGroup.glutes,
      equipment: _band),

  // ── Betis ───────────────────────────────────────────────────────────────
  ExerciseCatalogItem(
      name: 'Standing Calf Raise',
      muscleGroup: MuscleGroup.calves,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'Seated Calf Raise',
      muscleGroup: MuscleGroup.calves,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'Dumbbell Calf Raise',
      muscleGroup: MuscleGroup.calves,
      equipment: _dumbbell),

  ExerciseCatalogItem(
      name: 'Leg Press Calf Raise',
      muscleGroup: MuscleGroup.calves,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'Smith Machine Calf Raise',
      muscleGroup: MuscleGroup.calves,
      equipment: _smith),
  ExerciseCatalogItem(
      name: 'Single-Leg Calf Raise',
      muscleGroup: MuscleGroup.calves,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Donkey Calf Raise',
      muscleGroup: MuscleGroup.calves,
      equipment: _machine),

  // ── Perut ───────────────────────────────────────────────────────────────
  ExerciseCatalogItem(
      name: 'Plank', muscleGroup: MuscleGroup.core, equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Crunch', muscleGroup: MuscleGroup.core, equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Cable Crunch', muscleGroup: MuscleGroup.core, equipment: _cable),
  ExerciseCatalogItem(
      name: 'Hanging Leg Raise',
      muscleGroup: MuscleGroup.core,
      equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Russian Twist',
      muscleGroup: MuscleGroup.core,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Ab Wheel Rollout',
      muscleGroup: MuscleGroup.core,
      equipment: _bodyweight),

  ExerciseCatalogItem(
      name: 'Sit-Up', muscleGroup: MuscleGroup.core, equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Bicycle Crunch',
      muscleGroup: MuscleGroup.core,
      equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Lying Leg Raise',
      muscleGroup: MuscleGroup.core,
      equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Dead Bug', muscleGroup: MuscleGroup.core, equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Bird Dog', muscleGroup: MuscleGroup.core, equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Mountain Climber',
      muscleGroup: MuscleGroup.core,
      equipment: _bodyweight),
  ExerciseCatalogItem(
      name: 'Ab Crunch Machine',
      muscleGroup: MuscleGroup.core,
      equipment: _machine),
  ExerciseCatalogItem(
      name: 'Cable Woodchopper',
      muscleGroup: MuscleGroup.core,
      equipment: _cable),
  ExerciseCatalogItem(
      name: 'Pallof Press', muscleGroup: MuscleGroup.core, equipment: _cable),
  ExerciseCatalogItem(
      name: 'Medicine Ball Slam',
      muscleGroup: MuscleGroup.core,
      equipment: 'Medicine Ball'),

  // ── Seluruh tubuh ───────────────────────────────────────────────────────
  ExerciseCatalogItem(
      name: 'Deadlift', muscleGroup: MuscleGroup.fullBody, equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Kettlebell Swing',
      muscleGroup: MuscleGroup.fullBody,
      equipment: _kettlebell),
  ExerciseCatalogItem(
      name: "Farmer's Walk",
      muscleGroup: MuscleGroup.fullBody,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Trap Bar Deadlift',
      muscleGroup: MuscleGroup.fullBody,
      equipment: _trapBar),
  ExerciseCatalogItem(
      name: 'Power Clean',
      muscleGroup: MuscleGroup.fullBody,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Hang Clean',
      muscleGroup: MuscleGroup.fullBody,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Clean and Press',
      muscleGroup: MuscleGroup.fullBody,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Barbell Snatch',
      muscleGroup: MuscleGroup.fullBody,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Barbell Thruster',
      muscleGroup: MuscleGroup.fullBody,
      equipment: _barbell),
  ExerciseCatalogItem(
      name: 'Dumbbell Thruster',
      muscleGroup: MuscleGroup.fullBody,
      equipment: _dumbbell),
  ExerciseCatalogItem(
      name: 'Kettlebell Goblet Clean',
      muscleGroup: MuscleGroup.fullBody,
      equipment: _kettlebell),
  ExerciseCatalogItem(
      name: 'Sled Push', muscleGroup: MuscleGroup.fullBody, equipment: 'Sled'),
  ExerciseCatalogItem(
      name: 'Battle Ropes',
      muscleGroup: MuscleGroup.fullBody,
      equipment: 'Battle Rope'),
  ExerciseCatalogItem(
      name: 'Rowing Machine',
      muscleGroup: MuscleGroup.fullBody,
      equipment: _cardio),
  ExerciseCatalogItem(
      name: 'Stationary Bike',
      muscleGroup: MuscleGroup.fullBody,
      equipment: _cardio),
  ExerciseCatalogItem(
      name: 'Elliptical Machine',
      muscleGroup: MuscleGroup.fullBody,
      equipment: _cardio),
  ExerciseCatalogItem(
      name: 'Stair Climber',
      muscleGroup: MuscleGroup.fullBody,
      equipment: _cardio),
  ExerciseCatalogItem(
      name: 'Treadmill Walking',
      muscleGroup: MuscleGroup.fullBody,
      equipment: _cardio),
];

/// Pilot photos bundled with the app (30 most common movements). Missing
/// assets fall back to a placeholder icon in the picker, so the remaining
/// movements can be photographed gradually without code changes.
const pilotExerciseImages = <String, String>{
  'Bench Press': 'assets/images/exercises/bench_press.jpg',
  'Incline Bench Press': 'assets/images/exercises/incline_bench_press.jpg',
  'Dumbbell Press': 'assets/images/exercises/dumbbell_press.jpg',
  'Incline Dumbbell Press': 'assets/images/exercises/incline_dumbbell_press.jpg',
  'Chest Fly': 'assets/images/exercises/chest_fly.jpg',
  'Push-Up': 'assets/images/exercises/push_up.jpg',
  'Barbell Row': 'assets/images/exercises/barbell_row.jpg',
  'Lat Pulldown': 'assets/images/exercises/lat_pulldown.jpg',
  'Pull-Up': 'assets/images/exercises/pull_up.jpg',
  'Seated Cable Row': 'assets/images/exercises/seated_cable_row.jpg',
  'Overhead Press': 'assets/images/exercises/overhead_press.jpg',
  'Dumbbell Shoulder Press': 'assets/images/exercises/dumbbell_shoulder_press.jpg',
  'Lateral Raise': 'assets/images/exercises/lateral_raise.jpg',
  'Barbell Curl': 'assets/images/exercises/barbell_curl.jpg',
  'Dumbbell Curl': 'assets/images/exercises/dumbbell_curl.jpg',
  'Hammer Curl': 'assets/images/exercises/hammer_curl.jpg',
  'Triceps Pushdown': 'assets/images/exercises/triceps_pushdown.jpg',
  'Overhead Triceps Extension': 'assets/images/exercises/overhead_triceps_extension.jpg',
  'Squat': 'assets/images/exercises/squat.jpg',
  'Leg Press': 'assets/images/exercises/leg_press.jpg',
  'Leg Extension': 'assets/images/exercises/leg_extension.jpg',
  'Leg Curl': 'assets/images/exercises/leg_curl.jpg',
  'Walking Lunge': 'assets/images/exercises/walking_lunge.jpg',
  'Hip Thrust': 'assets/images/exercises/hip_thrust.jpg',
  'Romanian Deadlift': 'assets/images/exercises/romanian_deadlift.jpg',
  'Standing Calf Raise': 'assets/images/exercises/standing_calf_raise.jpg',
  'Plank': 'assets/images/exercises/plank.jpg',
  'Cable Crunch': 'assets/images/exercises/cable_crunch.jpg',
  'Deadlift': 'assets/images/exercises/deadlift.jpg',
  'Kettlebell Swing': 'assets/images/exercises/kettlebell_swing.jpg',
};

/// Movements that need real technique/strength before they are safe picks.
const _advancedExercises = <String>{
  'Power Clean',
  'Hang Clean',
  'Clean and Press',
  'Barbell Snatch',
  'Barbell Thruster',
  'Nordic Curl',
  'Zercher Squat',
  'Ab Wheel Rollout',
};

/// Guided, light, or otherwise beginner-friendly movements.
const _beginnerExercises = <String>{
  // Dada
  'Chest Press Machine', 'Pec Deck', 'Push-Up', 'Incline Push-Up',
  'Decline Push-Up', 'Cable Chest Press', 'Single-Arm Cable Press',
  'Smith Machine Bench Press', 'Smith Machine Incline Press',
  // Punggung (mesin/kabel yang terarah)
  'Lat Pulldown', 'Wide-Grip Lat Pulldown', 'Single-Arm Lat Pulldown',
  'Seated Cable Row', 'Close-Grip Cable Row', 'One-Arm Cable Row',
  'Straight-Arm Pulldown', 'Chest-Supported Row', 'Assisted Pull-Up',
  'Back Extension', 'Inverted Row',
  // Bahu
  'Lateral Raise', 'Cable Lateral Raise', 'Machine Lateral Raise',
  'Front Raise', 'Cable Front Raise', 'Band Pull-Apart', 'Reverse Pec Deck',
  // Bisep & trisep (isolasi ringan)
  'Barbell Curl', 'Dumbbell Curl', 'Hammer Curl', 'Incline Dumbbell Curl',
  'Cable Curl', 'Cable Hammer Curl', 'Concentration Curl', 'Preacher Curl',
  'EZ Bar Curl', 'Reverse Curl', 'Spider Curl', 'Bayesian Curl',
  'Machine Biceps Curl',
  'Triceps Pushdown', 'Overhead Triceps Extension',
  'Single-Arm Cable Extension', 'Machine Triceps Extension', 'Bench Dip',
  'Dumbbell Kickback',
  // Kaki & bokong (mesin/terarah)
  'Leg Press', 'Hack Squat', 'Leg Extension', 'Leg Curl',
  'Seated Leg Curl', 'Lying Leg Curl', 'Belt Squat', 'Pendulum Squat',
  'Smith Machine Squat', 'Goblet Squat', 'Adductor Machine',
  'Abductor Machine', 'Step-Up',
  'Glute Bridge', 'Cable Kickback', 'Frog Pump',
  'Lateral Band Walk', 'Smith Machine Hip Thrust', 'Dumbbell Hip Thrust',
  // Betis, perut, kardio
  'Standing Calf Raise', 'Seated Calf Raise', 'Dumbbell Calf Raise',
  'Leg Press Calf Raise', 'Smith Machine Calf Raise',
  'Single-Leg Calf Raise', 'Donkey Calf Raise',
  'Plank', 'Crunch', 'Sit-Up', 'Bicycle Crunch', 'Cable Crunch',
  'Dead Bug', 'Bird Dog', 'Ab Crunch Machine', 'Lying Leg Raise',
  'Rowing Machine', 'Stationary Bike', 'Elliptical Machine',
  'Stair Climber', 'Treadmill Walking',
};

/// Difficulty of a catalog item: explicit lists first (right for the
/// movements people actually filter by), then a guided-equipment fallback.
String difficultyForExercise(ExerciseCatalogItem item) {
  if (_advancedExercises.contains(item.name)) {
    return ExerciseDifficulty.advanced;
  }
  if (_beginnerExercises.contains(item.name)) {
    return ExerciseDifficulty.beginner;
  }
  if (item.equipment == _machine ||
      item.equipment == _smith ||
      item.equipment == _cable) {
    return ExerciseDifficulty.beginner;
  }
  return ExerciseDifficulty.intermediate;
}

/// Per-movement exceptions to the suggestion rules below.
const _suggestionOverrides = <String, ExerciseSuggestion>{
  'Deadlift': ExerciseSuggestion(4, 5, 8, 180),
  'Plank': ExerciseSuggestion(3, 6, 10, 90), // duration-based; keep legacy
  'Ab Wheel Rollout': ExerciseSuggestion(3, 8, 12, 90),
  'Hip Thrust': ExerciseSuggestion(4, 8, 12, 120),
  'Romanian Deadlift': ExerciseSuggestion(4, 8, 12, 120),
  'Close-Grip Bench Press': ExerciseSuggestion(4, 6, 8, 120),
  'Pull-Up': ExerciseSuggestion(3, 5, 8, 120),
  'Chin-Up': ExerciseSuggestion(3, 5, 8, 120),
  'Nordic Curl': ExerciseSuggestion(3, 5, 8, 120),
  "Farmer's Walk": ExerciseSuggestion(4, 20, 20, 120),
  'Battle Ropes': ExerciseSuggestion(4, 15, 20, 60),
  'Sled Push': ExerciseSuggestion(4, 20, 20, 120),
};

/// Starting targets for a movement. Rules by movement type:
/// heavy barbell compounds 4×6–8 with long rest, isolations 3×10–15 with
/// short rest, calves/core higher reps. Cardio machines keep the legacy
/// form defaults (they are duration work; the schema has no duration).
ExerciseSuggestion suggestionForExercise(ExerciseCatalogItem item) {
  final override = _suggestionOverrides[item.name];
  if (override != null) return override;
  if (item.equipment == _cardio) return const ExerciseSuggestion(3, 6, 10, 90);
  if (item.muscleGroup == MuscleGroup.calves) {
    return const ExerciseSuggestion(4, 12, 20, 60);
  }
  if (item.muscleGroup == MuscleGroup.core) {
    return const ExerciseSuggestion(3, 12, 20, 60);
  }
  if (_advancedExercises.contains(item.name)) {
    return const ExerciseSuggestion(4, 3, 5, 180); // power/Olympic work
  }
  final isCompoundBarbell = item.equipment == _barbell ||
      item.equipment == _smith ||
      item.equipment == _trapBar;
  if (isCompoundBarbell &&
      (item.muscleGroup == MuscleGroup.legs ||
          item.muscleGroup == MuscleGroup.fullBody)) {
    return const ExerciseSuggestion(4, 6, 8, 180);
  }
  if (isCompoundBarbell &&
      (item.muscleGroup == MuscleGroup.chest ||
          item.muscleGroup == MuscleGroup.back ||
          item.muscleGroup == MuscleGroup.glutes ||
          item.muscleGroup == MuscleGroup.shoulders)) {
    return const ExerciseSuggestion(4, 6, 8, 120);
  }
  if (item.equipment == _bodyweight) {
    return const ExerciseSuggestion(3, 8, 12, 90);
  }
  return const ExerciseSuggestion(3, 10, 15, 60);
}

/// Case-insensitive catalog lookup by exact name; null when not catalogued
/// (e.g. a legacy/custom exercise typed before the catalog existed).
ExerciseCatalogItem? findInExerciseCatalog(String name) {
  final needle = name.trim().toLowerCase();
  for (final item in exerciseCatalog) {
    if (item.name.toLowerCase() == needle) return item;
  }
  return null;
}

/// Catalog items filtered by optional muscle group, difficulty level, and
/// search text. Search is a filter aid only — the picker also works by
/// tapping a muscle/level chip, with no typing at all.
List<ExerciseCatalogItem> filterExerciseCatalog({
  String query = '',
  String? muscleGroup,
  String? difficulty,
}) {
  final needle = query.trim().toLowerCase();
  return exerciseCatalog.where((item) {
    if (muscleGroup != null && item.muscleGroup != muscleGroup) return false;
    if (difficulty != null && item.difficulty != difficulty) return false;
    if (needle.isEmpty) return true;
    return item.name.toLowerCase().contains(needle) ||
        item.equipment.toLowerCase().contains(needle) ||
        item.muscleLabel.toLowerCase().contains(needle) ||
        exerciseDifficultyLabel(item.difficulty).toLowerCase().contains(needle);
  }).toList();
}
