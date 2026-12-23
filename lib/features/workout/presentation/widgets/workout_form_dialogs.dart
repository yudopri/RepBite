import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart' hide Split;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/core/constants/db_constants.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/providers/app_providers.dart';
import 'package:repbite/core/utils/id_generator.dart';
import 'package:repbite/features/workout/data/exercise_catalog.dart';

/// Minimal template editors (split → day → exercise) as dialogs.
/// Editing a template never rewrites history (set_logs are snapshots).

Future<void> showSplitForm(BuildContext context, WidgetRef ref, {Split? existing}) {
  final name = TextEditingController(text: existing?.name ?? '');
  final desc = TextEditingController(text: existing?.description ?? '');
  String? nameError;
  return showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(existing == null ? 'Split baru' : 'Ubah split'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Nama split (mis. Push/Pull/Legs)',
                errorText: nameError,
              ),
              onChanged: (_) {
                if (nameError != null) setDialogState(() => nameError = null);
              },
            ),
            TextField(controller: desc, decoration: const InputDecoration(labelText: 'Deskripsi (opsional)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              final trimmed = name.text.trim();
              if (trimmed.isEmpty) {
                setDialogState(() => nameError = 'Nama split wajib diisi.');
                return;
              }
              final now = DateTime.now();
              try {
                await ref.read(splitDaoProvider).upsertSplit(
                  SplitsCompanion(
                    id: Value(existing?.id ?? IdGenerator.newId()),
                    name: Value(trimmed),
                    description: Value(desc.text.trim().isEmpty ? null : desc.text.trim()),
                    isActive: Value(existing?.isActive ?? true),
                    sortOrder: Value(existing?.sortOrder ?? 0),
                    createdAt: Value(existing?.createdAt ?? now),
                    updatedAt: Value(now),
                  ),
                );
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Gagal menyimpan split: $e')));
                }
                return;
              }
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
}

Future<void> showWorkoutDayForm(
  BuildContext context,
  WidgetRef ref, {
  required String splitId,
  WorkoutDay? existing,
}) {
  final name = TextEditingController(text: existing?.name ?? '');
  var weekday = existing?.weekday; // null = fleksibel
  String? nameError;
  return showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(existing == null ? 'Hari latihan baru' : 'Ubah hari'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Nama hari (mis. Upper A)',
                errorText: nameError,
              ),
              onChanged: (_) {
                if (nameError != null) setDialogState(() => nameError = null);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              value: weekday,
              decoration: const InputDecoration(labelText: 'Hari dalam seminggu'),
              items: const [
                DropdownMenuItem<int?>(value: null, child: Text('Fleksibel')),
                DropdownMenuItem(value: 1, child: Text('Senin')),
                DropdownMenuItem(value: 2, child: Text('Selasa')),
                DropdownMenuItem(value: 3, child: Text('Rabu')),
                DropdownMenuItem(value: 4, child: Text('Kamis')),
                DropdownMenuItem(value: 5, child: Text('Jumat')),
                DropdownMenuItem(value: 6, child: Text('Sabtu')),
                DropdownMenuItem(value: 7, child: Text('Minggu')),
              ],
              onChanged: (v) => setDialogState(() => weekday = v),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              final trimmed = name.text.trim();
              if (trimmed.isEmpty) {
                setDialogState(() => nameError = 'Nama hari wajib diisi.');
                return;
              }
              final now = DateTime.now();
              try {
                await ref.read(splitDaoProvider).upsertWorkoutDay(
                  WorkoutDaysCompanion(
                    id: Value(existing?.id ?? IdGenerator.newId()),
                    splitId: Value(existing?.splitId ?? splitId),
                    name: Value(trimmed),
                    weekday: Value(weekday),
                    sortOrder: Value(existing?.sortOrder ?? 0),
                    createdAt: Value(existing?.createdAt ?? now),
                    updatedAt: Value(now),
                  ),
                );
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Gagal menyimpan hari latihan: $e')));
                }
                return;
              }
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
}

Future<void> showExerciseForm(
  BuildContext context,
  WidgetRef ref, {
  required String workoutDayId,
  Exercise? existing,
}) async {
  // Names already used in templates become one-tap shortcuts ("Gerakanmu")
  // at the top of the picker, so repeat picks never need typing either.
  // A load failure must not block the form — the static catalog still works.
  var recent = const <ExerciseCatalogItem>[];
  try {
    final all = await ref.read(splitDaoProvider).getAllExercises();
    final seen = <String>{};
    recent = [
      for (final ex in all)
        if (seen.add(ex.name.trim().toLowerCase()))
          ExerciseCatalogItem(
            name: ex.name,
            muscleGroup: MuscleGroup.values.contains(ex.muscleGroup)
                ? ex.muscleGroup!
                : MuscleGroup.other,
            equipment: findInExerciseCatalog(ex.name)?.equipment ?? 'Gerakanmu',
          ),
    ];
  } catch (_) {
    recent = const <ExerciseCatalogItem>[];
  }
  if (!context.mounted) return;

  final name = TextEditingController(text: existing?.name ?? '');
  final sets = TextEditingController(text: '${existing?.targetSets ?? 3}');
  final repsMin = TextEditingController(text: '${existing?.targetRepsMin ?? 6}');
  final repsMax = TextEditingController(text: '${existing?.targetRepsMax ?? 10}');
  final weight = TextEditingController(text: existing?.targetWeightKg?.toString() ?? '');
  final increment = TextEditingController(text: '${existing?.weightIncrementKg ?? 2.5}');
  final rest = TextEditingController(text: '${existing?.restSeconds ?? 90}');
  var muscle = existing?.muscleGroup ?? MuscleGroup.other;
  String? nameError;

  Widget numField(String label, TextEditingController c, {bool decimal = false}) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: TextField(
        controller: c,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        decoration: InputDecoration(labelText: label),
      ),
    );
  }

  return showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(existing == null ? 'Gerakan baru' : 'Ubah gerakan'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Read-only on purpose: the name is picked from the catalog
              // (or "Gerakanmu" shortcuts), never typed by hand. Tapping
              // the field opens the picker; picking sets name + muscle.
              TextField(
                controller: name,
                readOnly: true,
                enableInteractiveSelection: false,
                decoration: InputDecoration(
                  labelText: 'Gerakan / alat',
                  hintText: 'Pilih dari katalog',
                  errorText: nameError,
                  suffixIcon: const Icon(Icons.list),
                ),
                onTap: () async {
                  final picked = await _showExercisePicker(
                    context,
                    selectedName: name.text.trim().isEmpty ? null : name.text.trim(),
                    recent: recent,
                  );
                  if (picked == null || !context.mounted) return;
                  setDialogState(() {
                    name.text = picked.name;
                    muscle = picked.muscleGroup;
                    nameError = null;
                  });
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: MuscleGroup.values.contains(muscle) ? muscle : MuscleGroup.other,
                decoration: const InputDecoration(labelText: 'Kelompok otot'),
                items: MuscleGroup.values.map((m) => DropdownMenuItem(value: m, child: Text(muscleGroupLabel(m)))).toList(),
                onChanged: (v) => setDialogState(() => muscle = v ?? MuscleGroup.other),
              ),
              numField('Target set', sets),
              numField('Repetisi minimum', repsMin),
              numField('Repetisi maksimum', repsMax),
              numField('Beban awal kg (kosongkan bila bodyweight)', weight, decimal: true),
              numField('Kenaikan beban progresif kg', increment, decimal: true),
              numField('Istirahat (detik)', rest),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              final trimmed = name.text.trim();
              if (trimmed.isEmpty) {
                setDialogState(() => nameError = 'Pilih gerakan dari katalog.');
                return;
              }
              // Accept Indonesian decimal commas ("2,5") as well as dots.
              String normalized(TextEditingController c) =>
                  c.text.trim().replaceAll(',', '.');
              int parseInt(TextEditingController c, int fallback) =>
                  int.tryParse(normalized(c)) ?? fallback;
              double? parseDouble(TextEditingController c) =>
                  double.tryParse(normalized(c));
              final now = DateTime.now();
              try {
                await ref.read(splitDaoProvider).upsertExercise(
                  ExercisesCompanion(
                    id: Value(existing?.id ?? IdGenerator.newId()),
                    workoutDayId: Value(existing?.workoutDayId ?? workoutDayId),
                    name: Value(trimmed),
                    muscleGroup: Value(muscle),
                    targetSets: Value(parseInt(sets, 3).clamp(1, 99)),
                    targetRepsMin: Value(parseInt(repsMin, 6).clamp(1, 999)),
                    targetRepsMax: Value((parseInt(repsMax, 10)).clamp(parseInt(repsMin, 6), 999)),
                    targetWeightKg: Value(parseDouble(weight)),
                    weightIncrementKg: Value(parseDouble(increment) ?? 2.5),
                    restSeconds: Value(parseInt(rest, 90).clamp(0, 3600)),
                    sortOrder: Value(existing?.sortOrder ?? 0),
                    createdAt: Value(existing?.createdAt ?? now),
                    updatedAt: Value(now),
                  ),
                );
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Gagal menyimpan gerakan: $e')));
                }
                return;
              }
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
}

/// Tap-to-pick catalog dialog for the exercise name.
///
/// Two no-typing paths: the "Gerakanmu" shortcuts (names already in the
/// user's templates) and muscle-group chips that filter the static
/// catalog. The search field is only an optional filter aid for finding
/// an item in a long list — a name can never be saved from it directly.
Future<ExerciseCatalogItem?> _showExercisePicker(
  BuildContext context, {
  required String? selectedName,
  required List<ExerciseCatalogItem> recent,
}) {
  final search = TextEditingController();
  String? muscleFilter;
  final selectedLower = selectedName?.toLowerCase();

  return showDialog<ExerciseCatalogItem>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setPickerState) {
        final query = search.text;
        final showRecent =
            query.trim().isEmpty && muscleFilter == null && recent.isNotEmpty;
        final recentNames = {
          for (final item in recent) item.name.toLowerCase(),
        };
        final items = filterExerciseCatalog(
          query: query,
          muscleGroup: muscleFilter,
        ).where(
          (item) => !showRecent || !recentNames.contains(item.name.toLowerCase()),
        ).toList();

        Widget tile(ExerciseCatalogItem item) => ListTile(
              dense: true,
              title: Text(item.name),
              subtitle: Text(item.subtitle),
              trailing: selectedLower == item.name.toLowerCase()
                  ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                  : null,
              onTap: () => Navigator.pop(context, item),
            );

        return AlertDialog(
          title: const Text('Pilih gerakan'),
          content: SizedBox(
            width: double.maxFinite,
            height: MediaQuery.of(context).size.height * 0.65,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: search,
                  decoration: InputDecoration(
                    labelText: 'Cari (opsional)',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: search.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () => setPickerState(search.clear),
                          ),
                  ),
                  onChanged: (_) => setPickerState(() {}),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Semua'),
                        selected: muscleFilter == null,
                        onSelected: (_) => setPickerState(() => muscleFilter = null),
                      ),
                      for (final m in MuscleGroup.values
                          .where((m) => m != MuscleGroup.other)) ...[
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: Text(muscleGroupLabel(m)),
                          selected: muscleFilter == m,
                          onSelected: (_) => setPickerState(() => muscleFilter = m),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: items.isEmpty && !showRecent
                      ? const Center(child: Text('Tidak ada gerakan yang cocok.'))
                      : ListView(
                          children: [
                            if (showRecent) ...[
                              const Padding(
                                padding: EdgeInsets.only(top: 4, bottom: 4),
                                child: Text('Gerakanmu'),
                              ),
                              for (final item in recent) tile(item),
                              const Divider(),
                              const Padding(
                                padding: EdgeInsets.only(top: 4, bottom: 4),
                                child: Text('Katalog'),
                              ),
                            ],
                            for (final item in items) tile(item),
                          ],
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Batal'),
            ),
          ],
        );
      },
    ),
  );
}
