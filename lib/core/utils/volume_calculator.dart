/// Pure workout math (unit-tested, no Flutter/Drift imports).
library;

/// Total training volume: Σ weight(kg) × reps.
double totalVolumeKg(Iterable<({double weightKg, int reps})> sets) {
  return sets.fold<double>(0, (sum, s) => sum + s.weightKg * s.reps);
}

/// Estimated one-rep max via the Epley formula: `w × (1 + reps/30)`.
/// Returns [weightKg] for a true single; 0 for empty/invalid input.
double estimateOneRepMaxKg(double weightKg, int reps) {
  if (weightKg <= 0 || reps <= 0) return 0;
  if (reps == 1) return weightKg;
  return weightKg * (1 + reps / 30);
}

/// Best (max) estimated 1RM across a set of performed sets — the value
/// plotted by the Stage 3 progress chart.
double bestEstimatedOneRepMaxKg(
  Iterable<({double weightKg, int reps})> sets,
) {
  var best = 0.0;
  for (final s in sets) {
    final est = estimateOneRepMaxKg(s.weightKg, s.reps);
    if (est > best) best = est;
  }
  return best;
}
