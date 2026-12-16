import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/core/providers/app_providers.dart';
import 'package:repbite/core/utils/date_utils.dart';
import 'package:repbite/features/nutrition/data/nutrition_service.dart';
import 'package:repbite/features/nutrition/data/photo_service.dart';

final nutritionServiceProvider = Provider<NutritionService>(
  (ref) => NutritionService(ref.watch(appDatabaseProvider)),
);

final foodPhotoServiceProvider = Provider<FoodPhotoService>((ref) => FoodPhotoService());

/// Selected dashboard day (local calendar day). Defaults to today.
final class SelectedNutritionDate extends Notifier<DateTime> {
  @override
  DateTime build() => startOfDay(DateTime.now());

  void setDay(DateTime day) => state = startOfDay(day);

  /// Calendar-safe day shift (DateTime constructor normalizes overflow,
  /// DST-correct unlike adding 24h durations).
  void shiftDays(int days) => state = DateTime(state.year, state.month, state.day + days);

  void goToday() => state = startOfDay(DateTime.now());
}

final selectedNutritionDateProvider =
    NotifierProvider<SelectedNutritionDate, DateTime>(SelectedNutritionDate.new);

final logsForDayProvider = StreamProvider.autoDispose.family(
  (ref, DateTime day) => ref.watch(nutritionDaoProvider).watchLogsForDay(day),
);

final presetsProvider = StreamProvider.autoDispose(
  (ref) => ref.watch(foodPresetDaoProvider).watchPresets(),
);

final dailyTargetProvider = StreamProvider.autoDispose(
  (ref) => ref.watch(dailyTargetDaoProvider).watchTarget(),
);

final pendingPhotoCountProvider = StreamProvider.autoDispose(
  (ref) => ref.watch(nutritionDaoProvider).watchPendingPhotoCount(),
);
