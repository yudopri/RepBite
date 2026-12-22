import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:repbite/core/constants/app_constants.dart';
import 'package:repbite/core/constants/db_constants.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/providers/app_providers.dart';
import 'package:repbite/features/nutrition/presentation/providers/nutrition_providers.dart';
import 'package:repbite/features/nutrition/presentation/screens/nutrition_forms.dart';
import 'package:repbite/features/nutrition/presentation/widgets/photo_thumbnail.dart';

/// Daily nutrition dashboard (100% offline):
/// macro progress vs targets, 1-tap presets, manual entry, and photo
/// capture → compress → `pending_photo` queue (label shows while the
/// VPS AI analysis is still waiting for a connection).
final class NutritionDashboardScreen extends ConsumerStatefulWidget {
  const NutritionDashboardScreen({super.key});

  @override
  ConsumerState<NutritionDashboardScreen> createState() =>
      _NutritionDashboardState();
}

final class _NutritionDashboardState
    extends ConsumerState<NutritionDashboardScreen> {
  bool _busy = false;

  static const _weekdays = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu'
  ];
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des'
  ];

  String _fmtDay(DateTime d) =>
      '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}';

  String _fmtNum(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _logPhoto(ImageSource source) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final mealType = await showModalBottomSheet<String>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final meal in MealType.values)
                ListTile(
                  title: Text(MealType.label(meal)),
                  onTap: () => Navigator.pop(context, meal),
                ),
            ],
          ),
        ),
      );
      if (mealType == null || !mounted) return;

      final path =
          await ref.read(foodPhotoServiceProvider).pickCompressAndSave(source);
      if (path == null || !mounted) return;
      final day = ref.read(selectedNutritionDateProvider);
      final logId = await ref.read(nutritionServiceProvider).logPhoto(
            localImagePath: path,
            mealType: mealType,
            loggedAt: day,
          );
      // Online → analyze now and report the real outcome; offline (or a
      // server failure) → the row stays queued and the banner shows why.
      final report =
          await ref.read(syncServiceProvider).syncNow(trigger: 'photo_logged');
      if (!mounted) return;
      if (report.uploadedPhotos > 0) {
        final log = await ref.read(nutritionDaoProvider).getLog(logId);
        // Placeholder retired after a multi-item server analysis: the real
        // per-item rows arrive via pull in the same sync cycle.
        _snack(log == null || log.isDeleted
            ? 'Foto dianalisis AI.'
            : 'Foto dianalisis AI: ${log.name}.');
      } else if (report.error != null) {
        _snack('Foto tersimpan, tetapi analisis AI gagal: '
            '${report.error!.message} '
            'Foto tetap di antrean dan akan dicoba lagi.');
      } else if (report.skippedReason == 'offline') {
        _snack('Foto tersimpan. Menunggu koneksi untuk analisis AI.');
      } else {
        _snack('Foto tersimpan. Analisis AI menunggu giliran sinkron.');
      }
    } catch (e) {
      if (mounted) _snack('Gagal mencatat foto makanan: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logPreset(FoodPreset preset) async {
    try {
      final day = ref.read(selectedNutritionDateProvider);
      await ref.read(nutritionServiceProvider).logPreset(preset, loggedAt: day);
      if (mounted) _snack('${preset.name} tercatat.');
    } catch (error) {
      if (mounted) _snack('Gagal mencatat makanan: $error');
    }
  }

  void _openForm({FoodPreset? preset}) {
    final day = ref.read(selectedNutritionDateProvider);
    unawaited(
      Navigator.push<void>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                NutritionLogFormScreen(preset: preset, loggedAtDay: day)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final day = ref.watch(selectedNutritionDateProvider);
    final logsAsync = ref.watch(logsForDayProvider(day));
    final presetsAsync = ref.watch(presetsProvider);
    final target = ref.watch(dailyTargetProvider).value;
    final pendingPhotos = ref.watch(pendingPhotoCountProvider).value ?? 0;
    final sync = ref.watch(syncStatusProvider).value;
    final syncing = sync?.isSyncing ?? false;
    final lastError = sync?.lastError;
    final bannerSubtitle = syncing
        ? 'Mengunggah foto untuk analisis AI…'
        : lastError != null && lastError != 'offline'
            ? 'Terakhir gagal: $lastError '
                'Ketuk ikon sinkron untuk mencoba lagi.'
            : 'Menunggu koneksi untuk analisis AI — akan otomatis diunggah saat online.';

    final logs = logsAsync.value ?? const <NutritionLog>[];
    final totals = (
      kcal: logs.fold<double>(0, (s, r) => s + r.caloriesKcal),
      protein: logs.fold<double>(0, (s, r) => s + r.proteinG),
      carbs: logs.fold<double>(0, (s, r) => s + r.carbsG),
      fat: logs.fold<double>(0, (s, r) => s + r.fatG),
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // ── Date navigation ────────────────────────────────────────────
        Row(
          children: [
            IconButton(
              tooltip: 'Hari sebelumnya',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => ref
                  .read(selectedNutritionDateProvider.notifier)
                  .shiftDays(-1),
            ),
            Expanded(
              child: TextButton.icon(
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(_fmtDay(day)),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: day,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) {
                    ref
                        .read(selectedNutritionDateProvider.notifier)
                        .setDay(picked);
                  }
                },
              ),
            ),
            IconButton(
              tooltip: 'Hari berikutnya',
              icon: const Icon(Icons.chevron_right),
              onPressed: () =>
                  ref.read(selectedNutritionDateProvider.notifier).shiftDays(1),
            ),
            IconButton(
              tooltip: 'Ke hari ini',
              icon: const Icon(Icons.today),
              onPressed: () =>
                  ref.read(selectedNutritionDateProvider.notifier).goToday(),
            ),
          ],
        ),

        // ── Macro progress ─────────────────────────────────────────────
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Nutrisi — ${_fmtDay(day)}',
                    style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                _MacroBar(
                  label: 'Kalori',
                  value: totals.kcal,
                  target: target?.caloriesKcal ??
                      AppConstants.defaultDailyCaloriesKcal,
                  unit: 'kkal',
                  fmt: _fmtNum,
                ),
                _MacroBar(
                  label: 'Protein',
                  value: totals.protein,
                  target: target?.proteinG ?? AppConstants.defaultDailyProteinG,
                  unit: 'g',
                  fmt: _fmtNum,
                ),
                _MacroBar(
                  label: 'Karbohidrat',
                  value: totals.carbs,
                  target: target?.carbsG ?? AppConstants.defaultDailyCarbsG,
                  unit: 'g',
                  fmt: _fmtNum,
                ),
                _MacroBar(
                  label: 'Lemak',
                  value: totals.fat,
                  target: target?.fatG ?? AppConstants.defaultDailyFatG,
                  unit: 'g',
                  fmt: _fmtNum,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    icon: const Icon(Icons.track_changes, size: 18),
                    label: const Text('Ubah target'),
                    onPressed: () => unawaited(
                      Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              DailyTargetFormScreen(existing: target),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        if (pendingPhotos > 0) ...[
          const SizedBox(height: 12),
          Card(
            color: theme.colorScheme.tertiaryContainer,
            child: ListTile(
              leading: Icon(syncing
                  ? Icons.cloud_upload_outlined
                  : Icons.hourglass_top),
              title: Text('$pendingPhotos foto menunggu analisis AI'),
              subtitle: Text(bannerSubtitle),
              trailing: IconButton(
                tooltip: 'Coba unggah sekarang',
                icon: const Icon(Icons.sync),
                onPressed: syncing
                    ? null
                    : () => unawaited(ref
                        .read(syncServiceProvider)
                        .syncNow(trigger: 'nutrition_retry')),
              ),
            ),
          ),
        ],

        // ── Capture / manual actions ───────────────────────────────────
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () => unawaited(_logPhoto(ImageSource.camera)),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Foto'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _busy
                    ? null
                    : () => unawaited(_logPhoto(ImageSource.gallery)),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Galeri'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => _openForm(),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Manual'),
              ),
            ),
          ],
        ),
        if (_busy) ...[
          const SizedBox(height: 8),
          const LinearProgressIndicator(),
        ],

        // ── 1-tap presets ──────────────────────────────────────────────
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
                child: Text('Preset favorit — 1 ketuk',
                    style: theme.textTheme.titleMedium)),
            IconButton(
              tooltip: 'Preset baru',
              icon: const Icon(Icons.add),
              onPressed: () => unawaited(
                Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const PresetFormScreen())),
              ),
            ),
          ],
        ),
        presetsAsync.when(
          loading: () => const Padding(
              padding: EdgeInsets.all(12), child: CircularProgressIndicator()),
          error: (e, _) => Text('Gagal memuat preset: $e'),
          data: (presets) => presets.isEmpty
              ? const Text(
                  'Belum ada preset. Tambah menu yang sering kamu makan agar pencatatan cukup 1 ketuk (offline).')
              : SizedBox(
                  height: 104,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: presets.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final p = presets[i];
                      return SizedBox(
                        width: 168,
                        child: Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => unawaited(_logPreset(p)),
                            onLongPress: () => unawaited(
                              Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                    builder: (_) =>
                                        PresetFormScreen(existing: p)),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(p.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall),
                                  const Spacer(),
                                  Text(
                                    '${_fmtNum(p.caloriesKcal)} kkal · ${_fmtNum(p.servingGrams)}g',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  Text(
                                      'P${_fmtNum(p.proteinG)} C${_fmtNum(p.carbsG)} L${_fmtNum(p.fatG)}',
                                      style: theme.textTheme.bodySmall),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),

        // ── Day logs grouped by meal ───────────────────────────────────
        const SizedBox(height: 20),
        Text('Makanan tercatat', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        logsAsync.when(
          loading: () => const Padding(
              padding: EdgeInsets.all(16), child: CircularProgressIndicator()),
          error: (e, _) => Text('Gagal memuat catatan: $e'),
          data: (_) {
            final byMeal = <String, List<NutritionLog>>{
              for (final m in MealType.values)
                m: logs.where((l) => l.mealType == m).toList(),
            };
            if (logs.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Belum ada makanan tercatat untuk hari ini.'),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final meal in MealType.values)
                  if ((byMeal[meal] ?? const []).isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 4),
                      child: Text(MealType.label(meal),
                          style: theme.textTheme.titleSmall),
                    ),
                    for (final log in byMeal[meal]!)
                      Card(
                        child: ListTile(
                          leading: _leading(log),
                          title: Text(log.name),
                          subtitle: Text(
                            '${_fmtNum(log.grams)} g · ${_fmtNum(log.caloriesKcal)} kkal · '
                            'P${_fmtNum(log.proteinG)} C${_fmtNum(log.carbsG)} L${_fmtNum(log.fatG)}'
                            '${_photoWaitingLabel(log)}',
                          ),
                          trailing: IconButton(
                            tooltip: 'Hapus',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              await ref
                                  .read(nutritionServiceProvider)
                                  .deleteLog(log.id);
                              if (mounted) _snack('Catatan dihapus.');
                            },
                          ),
                        ),
                      ),
                  ],
              ],
            );
          },
        ),
        const SizedBox(height: 80),
      ],
    );
  }

  String _photoWaitingLabel(NutritionLog log) {
    if (log.syncStatus == NutritionSyncStatus.pendingPhoto) {
      return '\nMenunggu koneksi untuk analisis AI';
    }
    if (log.syncStatus == NutritionSyncStatus.failed &&
        log.source == NutritionSource.photoAi) {
      return '\nAnalisis AI gagal — akan dicoba lagi saat sinkron';
    }
    return '';
  }

  Widget _leading(NutritionLog log) {
    final path = log.localImagePath;
    if (path != null && path.isNotEmpty) {
      return buildPhotoThumbnail(path);
    }
    return const Icon(Icons.restaurant);
  }
}

final class _MacroBar extends StatelessWidget {
  const _MacroBar({
    required this.label,
    required this.value,
    required this.target,
    required this.unit,
    required this.fmt,
  });

  final String label;
  final double value;
  final double target;
  final String unit;
  final String Function(double) fmt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = target <= 0 ? 0.0 : (value / target).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text(
                '${fmt(value)} / ${fmt(target)} $unit',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: progress),
        ],
      ),
    );
  }
}
