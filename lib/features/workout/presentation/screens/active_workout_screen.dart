import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/core/constants/app_constants.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/providers/app_providers.dart';
import 'package:repbite/core/utils/progressive_overload.dart';
import 'package:repbite/features/workout/presentation/providers/rest_timer_provider.dart';
import 'package:repbite/features/workout/presentation/providers/workout_providers.dart';
import 'package:repbite/features/workout/presentation/widgets/rest_timer_bar.dart';
import 'package:repbite/features/workout/presentation/widgets/set_row.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Live workout screen.
///
///  * Each set row shows the previous session's weight×reps (snapshot),
///    big −/+ steppers, and a complete toggle — no keyboard needed.
///  * Checking a set auto-starts the rest timer (exercise rest or 90s).
///  * Exercise headers carry the progressive-overload badge computed
///    from the previous-session snapshots + template target range.
///  * Screen stays awake (wakelock) while training.
final class ActiveWorkoutScreen extends ConsumerStatefulWidget {
  const ActiveWorkoutScreen({super.key, required this.sessionId, required this.title});

  final String sessionId;
  final String title;

  @override
  ConsumerState<ActiveWorkoutScreen> createState() => _ActiveWorkoutScreenState();
}

final class _ActiveWorkoutScreenState extends ConsumerState<ActiveWorkoutScreen> {
  @override
  void initState() {
    super.initState();
    unawaited(WakelockPlus.enable());
  }

  @override
  void dispose() {
    unawaited(WakelockPlus.disable());
    ref.read(restTimerProvider.notifier).cancel();
    super.dispose();
  }

  Future<void> _onToggle(SetLog set, bool completed) async {
    final service = ref.read(workoutServiceProvider);
    await service.setSetCompleted(set, completed: completed);
    if (completed && mounted) {
      final rest = await service.restDurationForSet(set);
      ref
          .read(restTimerProvider.notifier)
          .start(duration: rest, label: set.exerciseNameSnapshot);
    }
  }

  Future<void> _finish() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Selesaikan latihan?'),
        content: Text('Sesi "${widget.title}" akan disimpan sebagai selesai.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Selesai')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await ref.read(workoutServiceProvider).finishWorkout(widget.sessionId);
    if (!mounted) return;
    ref.read(restTimerProvider.notifier).cancel();
    unawaited(ref.read(syncServiceProvider).syncNow(trigger: 'workout_finished'));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final setsAsync = ref.watch(setsForSessionProvider(widget.sessionId));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: theme.textTheme.titleLarge),
            Text(
              'Ketuk ✓ untuk mulai istirahat otomatis',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _finish,
            icon: const Icon(Icons.check),
            label: const Text('Selesai'),
          ),
        ],
      ),
      body: setsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Gagal memuat set:\n$e', textAlign: TextAlign.center))),
        data: (sets) {
          if (sets.isEmpty) {
            return const Center(child: Text('Sesi ini belum punya set.'));
          }
          final groups = _groupByExercise(sets);
          final completedCount = sets.where((s) => s.isCompleted).length;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: LinearProgressIndicator(
                        value: sets.isEmpty ? 0 : completedCount / sets.length,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text('$completedCount/${sets.length} set'),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    for (final group in groups) ...[
                      _ExerciseHeader(exerciseId: group.exerciseId, sets: group.sets),
                      for (final set in group.sets)
                        SetRow(
                          set: set,
                          onWeightChanged: (w) => unawaited(
                            ref.read(workoutServiceProvider).updateSetValues(set.id, weightKg: w, reps: set.reps),
                          ),
                          onRepsChanged: (r) => unawaited(
                            ref.read(workoutServiceProvider).updateSetValues(set.id, weightKg: set.weightKg, reps: r),
                          ),
                          onToggleCompleted: (completed) => unawaited(_onToggle(set, completed)),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: const RestTimerBar(),
    );
  }

  List<({String? exerciseId, List<SetLog> sets})> _groupByExercise(List<SetLog> sets) {
    final groups = <({String? exerciseId, List<SetLog> sets})>[];
    for (final set in sets) {
      if (groups.isEmpty ||
          setsExerciseKey(groups.last.sets.first) != setsExerciseKey(set)) {
        groups.add((exerciseId: set.exerciseId, sets: [set]));
      } else {
        groups.last.sets.add(set);
      }
    }
    return groups;
  }

  /// Group key: template exercise id when present, else frozen name.
  String setsExerciseKey(SetLog s) => s.exerciseId ?? s.exerciseNameSnapshot;
}

/// Exercise banner: name + previous-session summary + overload badge.
/// Stateful only to cache the template-exercise lookup future.
final class _ExerciseHeader extends ConsumerStatefulWidget {
  const _ExerciseHeader({required this.exerciseId, required this.sets});

  final String? exerciseId;
  final List<SetLog> sets;

  @override
  ConsumerState<_ExerciseHeader> createState() => _ExerciseHeaderState();
}

final class _ExerciseHeaderState extends ConsumerState<_ExerciseHeader> {
  Future<Exercise?>? _exerciseFuture;

  String? get exerciseId => widget.exerciseId;
  List<SetLog> get sets => widget.sets;

  @override
  void initState() {
    super.initState();
    final id = widget.exerciseId;
    if (id != null) {
      _exerciseFuture = ref.read(splitDaoProvider).getExercise(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = sets.first.exerciseNameSnapshot;
    final prevSummary = sets
        .where((s) => s.previousReps != null)
        .map((s) => '${_fmt(s.previousWeightKg ?? 0)}×${s.previousReps}')
        .join(', ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(name, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
              _OverloadBadge(exerciseFuture: _exerciseFuture, sets: sets),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            prevSummary.isEmpty ? 'Sesi pertama gerakan ini' : 'Terakhir: $prevSummary',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  String _fmt(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
}

final class _OverloadBadge extends StatelessWidget {
  const _OverloadBadge({required this.exerciseFuture, required this.sets});

  final Future<Exercise?>? exerciseFuture;
  final List<SetLog> sets;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Badge needs the template target range; without a template exercise
    // (deleted) we cannot judge overload — show nothing.
    if (exerciseFuture == null) return const SizedBox.shrink();

    return FutureBuilder<Exercise?>(
      future: exerciseFuture,
      builder: (context, snapshot) {
        final exercise = snapshot.data;
        if (exercise == null) return const SizedBox.shrink();

        final suggestion = suggestionForExerciseSets(
          targetRepsMin: exercise.targetRepsMin,
          targetRepsMax: exercise.targetRepsMax,
          incrementKg: exercise.weightIncrementKg,
          snapshots: sets
              .map((s) => (previousWeightKg: s.previousWeightKg, previousReps: s.previousReps))
              .toList(),
        );

        final (label, icon) = switch (suggestion.type) {
          OverloadSuggestionType.increaseWeight => (
            '+${exercise.weightIncrementKg} kg disarankan',
            Icons.trending_up,
          ),
          OverloadSuggestionType.increaseReps => ('+1 rep disarankan', Icons.trending_up),
          OverloadSuggestionType.repeat => ('Ulangi beban lalu', Icons.replay),
          OverloadSuggestionType.none => ('', Icons.flag_outlined),
        };
        if (label.isEmpty) return const SizedBox.shrink();

        return Chip(
          avatar: Icon(icon, size: 16),
          label: Text(label),
          backgroundColor: suggestion.type == OverloadSuggestionType.repeat
              ? theme.colorScheme.surfaceContainerHighest
              : theme.colorScheme.primaryContainer,
          side: BorderSide.none,
          visualDensity: VisualDensity.compact,
        );
      },
    );
  }
}

/// Default rest hint used in copy/tests (actual rest comes from the template).
const defaultRestHintSeconds = AppConstants.defaultRestSeconds;
