import 'package:repbite/core/constants/app_constants.dart';

/// Pure progressive-overload suggestion logic (Stage 3 badge source).
library;

/// What the Active Workout screen should badge on an exercise row.
enum OverloadSuggestionType {
  /// No previous completed session — show template targets only.
  none,

  /// All sets hit the top of the rep range → suggest `+incrementKg`.
  increaseWeight,

  /// Top set(s) reached the max but not all → suggest `+1 rep`.
  increaseReps,

  /// Previous session incomplete → repeat same load, no badge.
  repeat,
}

typedef OverloadSuggestion = ({
  OverloadSuggestionType type,
  double? suggestedWeightKg,
  int? suggestedReps,
});

/// Suggests the next target from the previous session's completed sets.
///
/// Rules (conservative, personal-trainer style):
///  * Empty previous sets → [OverloadSuggestionType.none].
///  * EVERY set at/above [targetRepsMax] → increase weight by
///    [incrementKg] (default +2.5 kg), keep reps at the bottom of range
///    so the lifter re-earns the range at the heavier load.
///  * Every set completed but not all at max → add +1 rep to the
///    suggested reps of the weakest set, same weight.
///  * Otherwise (a set missed its minimum) → repeat previous load.
///
/// [previousSets] must be completed, non-warmup sets of ONE exercise.
/// Weight is taken from the heaviest set (mixed-load sessions use max).
OverloadSuggestion suggestNextLoad({
  required List<({double weightKg, int reps})> previousSets,
  required int targetRepsMin,
  required int targetRepsMax,
  double incrementKg = AppConstants.defaultWeightIncrementKg,
}) {
  if (previousSets.isEmpty) {
    return (type: OverloadSuggestionType.none, suggestedWeightKg: null, suggestedReps: null);
  }

  final workingWeight = previousSets.map((s) => s.weightKg).reduce((a, b) => a > b ? a : b);
  final weakestReps = previousSets.map((s) => s.reps).reduce((a, b) => a < b ? a : b);

  final allHitMax = previousSets.every((s) => s.reps >= targetRepsMax);
  if (allHitMax) {
    return (
      type: OverloadSuggestionType.increaseWeight,
      suggestedWeightKg: workingWeight + incrementKg,
      suggestedReps: targetRepsMin,
    );
  }

  final allHitMin = previousSets.every((s) => s.reps >= targetRepsMin);
  if (allHitMin) {
    return (
      type: OverloadSuggestionType.increaseReps,
      suggestedWeightKg: workingWeight,
      suggestedReps: weakestReps + 1,
    );
  }

  return (
    type: OverloadSuggestionType.repeat,
    suggestedWeightKg: workingWeight,
    suggestedReps: weakestReps,
  );
}
