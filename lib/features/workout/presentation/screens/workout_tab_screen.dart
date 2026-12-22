import 'dart:async';

import 'package:flutter/material.dart' hide Split;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/features/workout/presentation/providers/workout_providers.dart';
import 'package:repbite/features/workout/presentation/screens/active_workout_screen.dart';
import 'package:repbite/features/workout/presentation/screens/progress_screen.dart';
import 'package:repbite/features/workout/presentation/widgets/workout_form_dialogs.dart';

/// Tab "Latihan": template splits → days → exercises, plus start/resume.
///
/// Templates are editable here (split/day/exercise dialogs). Starting a
/// day delegates snapshotting + overload pre-fill to `WorkoutService`.
final class WorkoutTabScreen extends ConsumerWidget {
  const WorkoutTabScreen({super.key});

  void _openSession(BuildContext context, String sessionId, String title) {
    unawaited(
      Navigator.push<void>(
        context,
        MaterialPageRoute(builder: (_) => ActiveWorkoutScreen(sessionId: sessionId, title: title)),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final splitsAsync = ref.watch(splitsProvider);
    final inProgress = ref.watch(inProgressSessionProvider).value;
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(child: Text('Jadwal latihan', style: theme.textTheme.titleLarge)),
            IconButton(
              tooltip: 'Grafik progres',
              icon: const Icon(Icons.show_chart),
              onPressed: () => unawaited(
                Navigator.push<void>(
                  context,
                  MaterialPageRoute(builder: (_) => const ProgressScreen()),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Split baru',
              icon: const Icon(Icons.add),
              onPressed: () => unawaited(showSplitForm(context, ref)),
            ),
          ],
        ),

        if (inProgress != null) ...[
          Card(
            color: theme.colorScheme.primaryContainer,
            child: ListTile(
              leading: const Icon(Icons.play_circle_fill),
              title: Text('Sesi berjalan: ${inProgress.titleSnapshot}'),
              subtitle: const Text('Ketuk untuk melanjutkan latihanmu.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openSession(context, inProgress.id, inProgress.titleSnapshot),
            ),
          ),
          const SizedBox(height: 12),
        ],

        ...splitsAsync.when(
          loading: () => const [Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))],
          error: (e, _) => [Text('Gagal memuat split: $e')],
          data: (splits) => [
            if (splits.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Belum ada jadwal latihan.'),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: () => unawaited(showSplitForm(context, ref)),
                        icon: const Icon(Icons.add),
                        label: const Text('Buat split pertama'),
                      ),
                    ],
                  ),
                ),
              ),
            for (final split in splits) _SplitCard(split: split),
          ],
        ),
      ],
    );
  }
}

final class _SplitCard extends ConsumerWidget {
  const _SplitCard({required this.split});

  final Split split;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final daysAsync = ref.watch(daysForSplitProvider(split.id));

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        title: Text(split.name, style: theme.textTheme.titleMedium),
        subtitle: Text(split.description ?? 'Split latihan'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Ubah split',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => unawaited(showSplitForm(context, ref, existing: split)),
            ),
            IconButton(
              tooltip: 'Hari baru',
              icon: const Icon(Icons.add),
              onPressed: () => unawaited(showWorkoutDayForm(context, ref, splitId: split.id)),
            ),
          ],
        ),
        children: [
          ...daysAsync.when(
            loading: () => const [Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator())],
            error: (e, _) => [Padding(padding: const EdgeInsets.all(16), child: Text('Gagal memuat hari: $e'))],
            data: (days) => [
              if (days.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Align(alignment: Alignment.centerLeft, child: Text('Belum ada hari. Tambah hari latihan.')),
                ),
              for (final day in days) _DayTile(day: day),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => unawaited(
                    showWorkoutDayForm(context, ref, splitId: split.id)),
                icon: const Icon(Icons.add),
                label: const Text('Tambah hari'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

final class _DayTile extends ConsumerWidget {
  const _DayTile({required this.day});

  final WorkoutDay day;

  static const _weekdayLabels = ['', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final exercisesAsync = ref.watch(exercisesForDayProvider(day.id));
    final weekdayLabel = day.weekday == null ? null : _weekdayLabels[day.weekday!.clamp(1, 7)];

    return ExpansionTile(
      leading: const Icon(Icons.fitness_center),
      title: Text(day.name),
      subtitle: Text(
        [
          if (weekdayLabel != null) weekdayLabel,
          exercisesAsync.whenOrNull(
                data: (exercises) => exercises.isEmpty ? 'Belum ada gerakan' : '${exercises.length} gerakan',
              ) ??
              '…',
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Ubah hari',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => unawaited(showWorkoutDayForm(context, ref, splitId: day.splitId, existing: day)),
          ),
          IconButton(
            tooltip: 'Gerakan baru',
            icon: const Icon(Icons.playlist_add),
            onPressed: () => unawaited(showExerciseForm(context, ref, workoutDayId: day.id)),
          ),
        ],
      ),
      children: [
        ...exercisesAsync.when(
          loading: () => const [Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator())],
          error: (e, _) => [Padding(padding: const EdgeInsets.all(12), child: Text('Gagal memuat gerakan: $e'))],
          data: (exercises) => [
            for (final ex in exercises)
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.only(left: 56, right: 8),
                title: Text(ex.name),
                subtitle: Text(
                  '${ex.targetSets} set × ${ex.targetRepsMin}-${ex.targetRepsMax} rep'
                  '${ex.targetWeightKg == null ? '' : ' @ ${ex.targetWeightKg} kg'}'
                  '${ex.muscleGroup == null ? '' : ' · ${ex.muscleGroup}'}',
                ),
                trailing: IconButton(
                  tooltip: 'Ubah gerakan',
                  icon: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: () => unawaited(showExerciseForm(context, ref, workoutDayId: day.id, existing: ex)),
                ),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  unawaited(showExerciseForm(context, ref, workoutDayId: day.id)),
              icon: const Icon(Icons.playlist_add),
              label: const Text('Tambah gerakan'),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => unawaited(_start(context, ref)),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Mulai latihan hari ini'),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    try {
      final sessionId = await ref.read(workoutServiceProvider).startWorkout(day);
      if (!context.mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(builder: (_) => ActiveWorkoutScreen(sessionId: sessionId, title: day.name)),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}
