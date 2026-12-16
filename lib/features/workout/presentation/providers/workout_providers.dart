import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/core/providers/app_providers.dart';
import 'package:repbite/core/utils/progressive_overload.dart';
import 'package:repbite/features/workout/data/workout_service.dart';

final workoutServiceProvider = Provider<WorkoutService>(
  (ref) => WorkoutService(ref.watch(appDatabaseProvider)),
);

final splitsProvider = StreamProvider.autoDispose(
  (ref) => ref.watch(splitDaoProvider).watchActiveSplits(),
);

final daysForSplitProvider = StreamProvider.autoDispose.family(
  (ref, String splitId) => ref.watch(splitDaoProvider).watchDaysForSplit(splitId),
);

final exercisesForDayProvider = StreamProvider.autoDispose.family(
  (ref, String workoutDayId) => ref.watch(splitDaoProvider).watchExercisesForDay(workoutDayId),
);

final sessionsProvider = StreamProvider.autoDispose(
  (ref) => ref.watch(workoutDaoProvider).watchSessions(),
);

final setsForSessionProvider = StreamProvider.autoDispose.family(
  (ref, String sessionId) => ref.watch(workoutDaoProvider).watchSetsForSession(sessionId),
);

/// The resumable session, if any (gym interrupted → come back later).
final inProgressSessionProvider = StreamProvider.autoDispose((ref) {
  return ref
      .watch(workoutDaoProvider)
      .watchSessions(limit: 20)
      .map((sessions) {
        for (final s in sessions) {
          if (s.status == 'in_progress') return s;
        }
        return null;
      });
});

/// Badge suggestion for one exercise group on the active screen, from
/// the previous-session snapshots baked into its sets.
OverloadSuggestion suggestionForExerciseSets({
  required int targetRepsMin,
  required int targetRepsMax,
  required double incrementKg,
  required List<({double? previousWeightKg, int? previousReps})> snapshots,
}) {
  final prev = snapshots
      .where((s) => s.previousReps != null)
      .map((s) => (weightKg: s.previousWeightKg ?? 0.0, reps: s.previousReps!))
      .toList();
  return suggestNextLoad(
    previousSets: prev,
    targetRepsMin: targetRepsMin,
    targetRepsMax: targetRepsMax,
    incrementKg: incrementKg,
  );
}
