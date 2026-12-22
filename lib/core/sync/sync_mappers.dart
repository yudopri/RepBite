/// JSON ⇄ Drift row mappers for the sync protocol (see
/// `docs/backend-api-contract.md`).
///
/// Push (`*ToJson`): dates are emitted in UTC ISO-8601 so the Golang
/// `time.Time` RFC3339 parser accepts them; `local_image_path` is NEVER
/// sent (device path, meaningless on the VPS).
///
/// Pull (`*FromJson`): tolerant key aliases, returns `null` for rows
/// without a usable `id`/`updated_at` so the caller can skip-and-count
/// instead of aborting the whole pull. Applying a remote companion
/// always marks it `isSynced = true` with the SERVER `updated_at`
/// (LWW clock intact) via the DAO `upsertRemote*` methods.
library;

import 'package:drift/drift.dart';
import 'package:repbite/core/constants/db_constants.dart';
import 'package:repbite/core/database/app_database.dart';

// ── Parsing helpers ─────────────────────────────────────────────────────────

String? _str(Map<String, dynamic> j, List<String> keys) {
  for (final k in keys) {
    final v = j[k];
    if (v is String && v.isNotEmpty) return v;
  }
  return null;
}

double? _dbl(Map<String, dynamic> j, List<String> keys) {
  for (final k in keys) {
    final v = j[k];
    if (v is num) return v.toDouble();
    if (v is String) {
      final parsed = double.tryParse(v);
      if (parsed != null) return parsed;
    }
  }
  return null;
}

int? _int(Map<String, dynamic> j, List<String> keys) {
  for (final k in keys) {
    final v = j[k];
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) {
      final parsed = int.tryParse(v);
      if (parsed != null) return parsed;
    }
  }
  return null;
}

bool _bool(Map<String, dynamic> j, List<String> keys, {bool fallback = false}) {
  for (final k in keys) {
    final v = j[k];
    if (v is bool) return v;
    if (v is num) return v != 0;
  }
  return fallback;
}

DateTime? _date(Map<String, dynamic> j, List<String> keys) {
  for (final k in keys) {
    final v = j[k];
    if (v is String) {
      final parsed = DateTime.tryParse(v);
      if (parsed != null) return parsed;
    }
    if (v is num) {
      // Epoch seconds (or millis if implausibly large).
      final ms = v > 100000000000 ? v.toInt() : v.toInt() * 1000;
      return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    }
  }
  return null;
}

String? _iso(DateTime? d) => d?.toUtc().toIso8601String();

DateTime _epoch0() => DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

Map<String, dynamic> _base({
  required String id,
  required DateTime createdAt,
  required DateTime updatedAt,
  required bool isDeleted,
}) {
  return {
    'id': id,
    'created_at': _iso(createdAt),
    'updated_at': _iso(updatedAt),
    'is_deleted': isDeleted,
  };
}

// ── Splits ──────────────────────────────────────────────────────────────────

Map<String, dynamic> splitToJson(Split r) => {
  ..._base(id: r.id, createdAt: r.createdAt, updatedAt: r.updatedAt, isDeleted: r.isDeleted),
  'name': r.name,
  'description': r.description,
  'is_active': r.isActive,
  'sort_order': r.sortOrder,
};

SplitsCompanion? splitFromJson(Map<String, dynamic> j) {
  final id = _str(j, ['id']);
  final name = _str(j, ['name']);
  if (id == null || name == null) return null;
  return SplitsCompanion(
    id: Value(id),
    name: Value(name),
    description: Value(_str(j, ['description', 'desc'])),
    isActive: Value(_bool(j, ['is_active', 'isActive'], fallback: true)),
    sortOrder: Value(_int(j, ['sort_order', 'sortOrder']) ?? 0),
    createdAt: Value(_date(j, ['created_at', 'createdAt']) ?? _epoch0()),
    updatedAt: Value(_date(j, ['updated_at', 'updatedAt']) ?? _epoch0()),
    isSynced: const Value(true),
    isDeleted: Value(_bool(j, ['is_deleted', 'isDeleted'])),
  );
}

// ── Workout days ────────────────────────────────────────────────────────────

Map<String, dynamic> workoutDayToJson(WorkoutDay r) => {
  ..._base(id: r.id, createdAt: r.createdAt, updatedAt: r.updatedAt, isDeleted: r.isDeleted),
  'split_id': r.splitId,
  'name': r.name,
  'notes': r.notes,
  'weekday': r.weekday,
  'color_hex': r.colorHex,
  'sort_order': r.sortOrder,
};

WorkoutDaysCompanion? workoutDayFromJson(Map<String, dynamic> j) {
  final id = _str(j, ['id']);
  final splitId = _str(j, ['split_id', 'splitId']);
  final name = _str(j, ['name']);
  if (id == null || splitId == null || name == null) return null;
  return WorkoutDaysCompanion(
    id: Value(id),
    splitId: Value(splitId),
    name: Value(name),
    notes: Value(_str(j, ['notes'])),
    weekday: Value(_int(j, ['weekday'])),
    colorHex: Value(_str(j, ['color_hex', 'colorHex'])),
    sortOrder: Value(_int(j, ['sort_order', 'sortOrder']) ?? 0),
    createdAt: Value(_date(j, ['created_at', 'createdAt']) ?? _epoch0()),
    updatedAt: Value(_date(j, ['updated_at', 'updatedAt']) ?? _epoch0()),
    isSynced: const Value(true),
    isDeleted: Value(_bool(j, ['is_deleted', 'isDeleted'])),
  );
}

// ── Exercises ───────────────────────────────────────────────────────────────

Map<String, dynamic> exerciseToJson(Exercise r) => {
  ..._base(id: r.id, createdAt: r.createdAt, updatedAt: r.updatedAt, isDeleted: r.isDeleted),
  'workout_day_id': r.workoutDayId,
  'name': r.name,
  'muscle_group': r.muscleGroup,
  'notes': r.notes,
  'target_sets': r.targetSets,
  'target_reps_min': r.targetRepsMin,
  'target_reps_max': r.targetRepsMax,
  'target_weight_kg': r.targetWeightKg,
  'weight_increment_kg': r.weightIncrementKg,
  'rest_seconds': r.restSeconds,
  'sort_order': r.sortOrder,
};

ExercisesCompanion? exerciseFromJson(Map<String, dynamic> j) {
  final id = _str(j, ['id']);
  final dayId = _str(j, ['workout_day_id', 'workoutDayId']);
  final name = _str(j, ['name']);
  if (id == null || dayId == null || name == null) return null;
  return ExercisesCompanion(
    id: Value(id),
    workoutDayId: Value(dayId),
    name: Value(name),
    muscleGroup: Value(_str(j, ['muscle_group', 'muscleGroup'])),
    notes: Value(_str(j, ['notes'])),
    targetSets: Value(_int(j, ['target_sets', 'targetSets']) ?? 3),
    targetRepsMin: Value(_int(j, ['target_reps_min', 'targetRepsMin']) ?? 6),
    targetRepsMax: Value(_int(j, ['target_reps_max', 'targetRepsMax']) ?? 10),
    targetWeightKg: Value(_dbl(j, ['target_weight_kg', 'targetWeightKg'])),
    weightIncrementKg: Value(_dbl(j, ['weight_increment_kg', 'weightIncrementKg']) ?? 2.5),
    restSeconds: Value(_int(j, ['rest_seconds', 'restSeconds']) ?? 90),
    sortOrder: Value(_int(j, ['sort_order', 'sortOrder']) ?? 0),
    createdAt: Value(_date(j, ['created_at', 'createdAt']) ?? _epoch0()),
    updatedAt: Value(_date(j, ['updated_at', 'updatedAt']) ?? _epoch0()),
    isSynced: const Value(true),
    isDeleted: Value(_bool(j, ['is_deleted', 'isDeleted'])),
  );
}

// ── Workout sessions ────────────────────────────────────────────────────────

Map<String, dynamic> workoutSessionToJson(WorkoutSession r) => {
  ..._base(id: r.id, createdAt: r.createdAt, updatedAt: r.updatedAt, isDeleted: r.isDeleted),
  'workout_day_id': r.workoutDayId,
  'title_snapshot': r.titleSnapshot,
  'notes': r.notes,
  'started_at': _iso(r.startedAt),
  'finished_at': _iso(r.finishedAt),
  'status': r.status,
  'total_volume_kg': r.totalVolumeKg,
};

WorkoutSessionsCompanion? workoutSessionFromJson(Map<String, dynamic> j) {
  final id = _str(j, ['id']);
  final title = _str(j, ['title_snapshot', 'titleSnapshot', 'title', 'name']);
  final startedAt = _date(j, ['started_at', 'startedAt']);
  if (id == null || title == null || startedAt == null) return null;
  final statusRaw = _str(j, ['status']) ?? WorkoutSessionStatus.inProgress;
  return WorkoutSessionsCompanion(
    id: Value(id),
    workoutDayId: Value(_str(j, ['workout_day_id', 'workoutDayId'])),
    titleSnapshot: Value(title),
    notes: Value(_str(j, ['notes'])),
    startedAt: Value(startedAt),
    finishedAt: Value(_date(j, ['finished_at', 'finishedAt'])),
    status: Value(WorkoutSessionStatus.values.contains(statusRaw) ? statusRaw : WorkoutSessionStatus.completed),
    totalVolumeKg: Value(_dbl(j, ['total_volume_kg', 'totalVolumeKg']) ?? 0),
    createdAt: Value(_date(j, ['created_at', 'createdAt']) ?? _epoch0()),
    updatedAt: Value(_date(j, ['updated_at', 'updatedAt']) ?? _epoch0()),
    isSynced: const Value(true),
    isDeleted: Value(_bool(j, ['is_deleted', 'isDeleted'])),
  );
}

// ── Set logs ────────────────────────────────────────────────────────────────

Map<String, dynamic> setLogToJson(SetLog r) => {
  ..._base(id: r.id, createdAt: r.createdAt, updatedAt: r.updatedAt, isDeleted: r.isDeleted),
  'session_id': r.sessionId,
  'exercise_id': r.exerciseId,
  'exercise_name_snapshot': r.exerciseNameSnapshot,
  'exercise_sort_order': r.exerciseSortOrder,
  'set_index': r.setIndex,
  'weight_kg': r.weightKg,
  'reps': r.reps,
  'previous_weight_kg': r.previousWeightKg,
  'previous_reps': r.previousReps,
  'is_completed': r.isCompleted,
  'is_warmup': r.isWarmup,
  'rpe': r.rpe,
  'rest_seconds': r.restSeconds,
  'completed_at': _iso(r.completedAt),
};

SetLogsCompanion? setLogFromJson(Map<String, dynamic> j) {
  final id = _str(j, ['id']);
  final sessionId = _str(j, ['session_id', 'sessionId']);
  final name = _str(j, ['exercise_name_snapshot', 'exerciseNameSnapshot', 'exercise_name']);
  final setIndex = _int(j, ['set_index', 'setIndex']);
  if (id == null || sessionId == null || name == null || setIndex == null) return null;
  return SetLogsCompanion(
    id: Value(id),
    sessionId: Value(sessionId),
    exerciseId: Value(_str(j, ['exercise_id', 'exerciseId'])),
    exerciseNameSnapshot: Value(name),
    exerciseSortOrder: Value(_int(j, ['exercise_sort_order', 'exerciseSortOrder']) ?? 0),
    setIndex: Value(setIndex),
    weightKg: Value(_dbl(j, ['weight_kg', 'weightKg']) ?? 0),
    reps: Value(_int(j, ['reps']) ?? 0),
    previousWeightKg: Value(_dbl(j, ['previous_weight_kg', 'previousWeightKg'])),
    previousReps: Value(_int(j, ['previous_reps', 'previousReps'])),
    isCompleted: Value(_bool(j, ['is_completed', 'isCompleted'])),
    isWarmup: Value(_bool(j, ['is_warmup', 'isWarmup'])),
    rpe: Value(_int(j, ['rpe'])),
    restSeconds: Value(_int(j, ['rest_seconds', 'restSeconds'])),
    completedAt: Value(_date(j, ['completed_at', 'completedAt'])),
    createdAt: Value(_date(j, ['created_at', 'createdAt']) ?? _epoch0()),
    updatedAt: Value(_date(j, ['updated_at', 'updatedAt']) ?? _epoch0()),
    isSynced: const Value(true),
    isDeleted: Value(_bool(j, ['is_deleted', 'isDeleted'])),
  );
}

// ── Food presets ────────────────────────────────────────────────────────────

Map<String, dynamic> foodPresetToJson(FoodPreset r) => {
  ..._base(id: r.id, createdAt: r.createdAt, updatedAt: r.updatedAt, isDeleted: r.isDeleted),
  'name': r.name,
  'brand': r.brand,
  'meal_type': r.mealType,
  'category': r.category,
  'notes': r.notes,
  // Macro keys follow the deployed BE contract (Indonesian names).
  'serving_gram': r.servingGrams,
  'kalori_kkal': r.caloriesKcal,
  'protein_g': r.proteinG,
  'karbohidrat_g': r.carbsG,
  'lemak_g': r.fatG,
  'usage_count': r.usageCount,
  'last_used_at': _iso(r.lastUsedAt),
};

FoodPresetsCompanion? foodPresetFromJson(Map<String, dynamic> j) {
  final id = _str(j, ['id']);
  final name = _str(j, ['name']);
  if (id == null || name == null) return null;
  return FoodPresetsCompanion(
    id: Value(id),
    name: Value(name),
    brand: Value(_str(j, ['brand'])),
    mealType: Value(_str(j, ['meal_type', 'mealType'])),
    category: Value(_str(j, ['category'])),
    notes: Value(_str(j, ['notes'])),
    servingGrams: Value(_dbl(j, ['serving_grams', 'servingGrams']) ?? 100),
    caloriesKcal: Value(_dbl(j, ['calories_kcal', 'caloriesKcal', 'calories']) ?? 0),
    proteinG: Value(_dbl(j, ['protein_g', 'proteinG', 'protein']) ?? 0),
    carbsG: Value(_dbl(j, ['carbs_g', 'carbsG', 'carbs']) ?? 0),
    fatG: Value(_dbl(j, ['fat_g', 'fatG', 'fat']) ?? 0),
    usageCount: Value(_int(j, ['usage_count', 'usageCount']) ?? 0),
    lastUsedAt: Value(_date(j, ['last_used_at', 'lastUsedAt'])),
    createdAt: Value(_date(j, ['created_at', 'createdAt']) ?? _epoch0()),
    updatedAt: Value(_date(j, ['updated_at', 'updatedAt']) ?? _epoch0()),
    isSynced: const Value(true),
    isDeleted: Value(_bool(j, ['is_deleted', 'isDeleted'])),
  );
}

// ── Nutrition logs ──────────────────────────────────────────────────────────

Map<String, dynamic> nutritionLogToJson(NutritionLog r) => {
  ..._base(id: r.id, createdAt: r.createdAt, updatedAt: r.updatedAt, isDeleted: r.isDeleted),
  'logged_at': _iso(r.loggedAt),
  'meal_type': r.mealType,
  'source': r.source,
  // Keys follow the deployed BE contract: it only reads the Indonesian
  // column names and rejects the batch (400) when food_name is absent.
  'preset_id': r.foodPresetId,
  'food_name': r.name,
  'brand': r.brand,
  'notes': r.notes,
  'estimasi_gram': r.grams,
  'kalori_kkal': r.caloriesKcal,
  'protein_g': r.proteinG,
  'karbohidrat_g': r.carbsG,
  'lemak_g': r.fatG,
  // local_image_path intentionally omitted: device-only.
  'remote_image_url': r.remoteImageUrl,
  'ai_confidence': r.aiConfidence,
  'sync_status': r.syncStatus,
};

NutritionLogsCompanion? nutritionLogFromJson(Map<String, dynamic> j) {
  final id = _str(j, ['id']);
  final loggedAt = _date(j, ['logged_at', 'loggedAt']);
  final name = _str(j, ['name', 'food_name']);
  if (id == null || loggedAt == null || name == null) return null;
  final mealRaw = _str(j, ['meal_type', 'mealType']) ?? MealType.snack;
  final sourceRaw = _str(j, ['source']) ?? NutritionSource.manual;
  return NutritionLogsCompanion(
    id: Value(id),
    loggedAt: Value(loggedAt),
    mealType: Value(MealType.values.contains(mealRaw) ? mealRaw : MealType.snack),
    source: Value(NutritionSource.values.contains(sourceRaw) ? sourceRaw : NutritionSource.manual),
    foodPresetId: Value(_str(j, ['food_preset_id', 'foodPresetId', 'preset_id'])),
    name: Value(name),
    brand: Value(_str(j, ['brand'])),
    notes: Value(_str(j, ['notes'])),
    // Indonesian aliases: the deployed BE's photo-analysis rows use
    // estimasi_gram/kalori_kkal/karbohidrat_g/lemak_g.
    grams: Value(_dbl(j, ['grams', 'weight_g', 'amount_g', 'estimasi_gram']) ?? 100),
    caloriesKcal: Value(_dbl(j, ['calories_kcal', 'caloriesKcal', 'calories', 'kalori_kkal']) ?? 0),
    proteinG: Value(_dbl(j, ['protein_g', 'proteinG', 'protein']) ?? 0),
    carbsG: Value(_dbl(j, ['carbs_g', 'carbsG', 'carbs', 'karbohidrat_g', 'karbohidrat']) ?? 0),
    fatG: Value(_dbl(j, ['fat_g', 'fatG', 'fat', 'lemak_g']) ?? 0),
    // localImagePath: absent — server payloads never own the device path.
    remoteImageUrl: Value(_str(j, ['remote_image_url', 'remoteImageUrl', 'image_url'])),
    aiConfidence: Value(_dbl(j, ['ai_confidence', 'aiConfidence', 'confidence'])),
    syncStatus: const Value(NutritionSyncStatus.synced),
    createdAt: Value(_date(j, ['created_at', 'createdAt']) ?? _epoch0()),
    updatedAt: Value(_date(j, ['updated_at', 'updatedAt']) ?? _epoch0()),
    isSynced: const Value(true),
    isDeleted: Value(_bool(j, ['is_deleted', 'isDeleted'])),
  );
}

// ── Daily targets ───────────────────────────────────────────────────────────

Map<String, dynamic> dailyTargetToJson(DailyTarget r) => {
  ..._base(id: r.id, createdAt: r.createdAt, updatedAt: r.updatedAt, isDeleted: r.isDeleted),
  'calories_kcal': r.caloriesKcal,
  'protein_g': r.proteinG,
  'carbs_g': r.carbsG,
  'fat_g': r.fatG,
};

DailyTargetsCompanion? dailyTargetFromJson(Map<String, dynamic> j) {
  final id = _str(j, ['id']);
  final kcal = _dbl(j, ['calories_kcal', 'caloriesKcal', 'calories']);
  if (id == null || kcal == null) return null;
  return DailyTargetsCompanion(
    id: Value(id),
    caloriesKcal: Value(kcal),
    proteinG: Value(_dbl(j, ['protein_g', 'proteinG', 'protein']) ?? 0),
    carbsG: Value(_dbl(j, ['carbs_g', 'carbsG', 'carbs']) ?? 0),
    fatG: Value(_dbl(j, ['fat_g', 'fatG', 'fat']) ?? 0),
    createdAt: Value(_date(j, ['created_at', 'createdAt']) ?? _epoch0()),
    updatedAt: Value(_date(j, ['updated_at', 'updatedAt']) ?? _epoch0()),
    isSynced: const Value(true),
    isDeleted: Value(_bool(j, ['is_deleted', 'isDeleted'])),
  );
}

// ── AI photo analysis result ────────────────────────────────────────────────

/// Parsed `POST /api/nutrition/analyze-photo` response.
final class AnalyzedPhoto {
  const AnalyzedPhoto({
    this.name,
    this.brand,
    this.grams,
    this.caloriesKcal,
    this.proteinG,
    this.carbsG,
    this.fatG,
    this.confidence,
    this.imageUrl,
    this.remoteLogIds = const [],
  });

  final String? name;
  final String? brand;
  final double? grams;
  final double? caloriesKcal;
  final double? proteinG;
  final double? carbsG;
  final double? fatG;
  final double? confidence;
  final String? imageUrl;

  /// Ids of nutrition_logs the SERVER created for this photo (deployed BE
  /// returns `logs[]`, one row per detected item, with its own ids — our
  /// `log_id` is ignored). Non-empty means: retire the local placeholder
  /// row and let those rows arrive via pull, instead of overwriting the
  /// placeholder with aggregated macros (which would double-count).
  final List<String> remoteLogIds;

  /// A result is only safe to overwrite local estimates when it carries
  /// at least a food name; macros may legitimately be zero for water etc.
  bool get hasUsableName => name != null && name!.trim().isNotEmpty;
}

/// Tolerant parser: flat root, or nested under `log`/`result`/`data`/
/// `nutrition` (nested keys win). Returns null when nothing usable exists.
///
/// Also understands the DEPLOYED backend's multi-item shape:
/// `{logs: [...], items: [{nama_makanan, estimasi_gram, kalori_kkal, ...}],
/// total: {estimasi_gram, kalori_kkal, protein_g, karbohidrat_g, lemak_g}}`
/// where macros/name come from `total` + the item names, and `logs[]`
/// carries the server-created row ids (see [AnalyzedPhoto.remoteLogIds]).
AnalyzedPhoto? parseAnalyzePhotoResponse(Object? data) {
  if (data is! Map) return null;
  final root = Map<String, dynamic>.from(data);
  final merged = <String, dynamic>{...root};
  for (final key in ['log', 'result', 'data', 'nutrition', 'analysis']) {
    final nested = root[key];
    if (nested is Map) merged.addAll(Map<String, dynamic>.from(nested));
  }

  // Server-created rows (deployed BE): collect ids; use `total` for the
  // aggregated macros and the joined item names as the display name.
  final remoteLogIds = <String>[];
  final logsRaw = root['logs'];
  if (logsRaw is List) {
    for (final entry in logsRaw) {
      if (entry is Map) {
        final id = entry['id'];
        if (id is String && id.isNotEmpty) remoteLogIds.add(id);
      }
    }
  }
  final totalRaw = root['total'];
  if (totalRaw is Map) merged.addAll(Map<String, dynamic>.from(totalRaw));
  final itemsRaw = root['items'];
  if (itemsRaw is List && itemsRaw.isNotEmpty) {
    final names = <String>[];
    for (final entry in itemsRaw) {
      if (entry is Map) {
        final n = _str(Map<String, dynamic>.from(entry),
            ['nama_makanan', 'name', 'food_name']);
        if (n != null) names.add(n);
      }
    }
    if (names.isNotEmpty) {
      final joined = names.join(', ');
      merged['name'] =
          joined.length > 200 ? joined.substring(0, 200) : joined;
    }
  }
  // Fallback only: first server log (+ its photo_analysis.total) fills
  // anything still missing (e.g. a response with `logs` but no `total`).
  if (logsRaw is List && logsRaw.isNotEmpty && logsRaw.first is Map) {
    final first = Map<String, dynamic>.from(logsRaw.first);
    final analysis = first['photo_analysis'];
    final analysisTotal =
        analysis is Map && analysis['total'] is Map
            ? Map<String, dynamic>.from(analysis['total'])
            : const <String, dynamic>{};
    for (final source in [first, analysisTotal]) {
      for (final k in source.keys) {
        merged.putIfAbsent(k, () => source[k]);
      }
    }
  }

  final result = AnalyzedPhoto(
    name: _str(merged, ['name', 'food_name', 'nama_makanan', 'title', 'label']),
    brand: _str(merged, ['brand']),
    grams: _dbl(merged, ['grams', 'weight_g', 'amount_g', 'serving_grams', 'estimasi_gram']),
    caloriesKcal: _dbl(merged, ['calories_kcal', 'caloriesKcal', 'calories', 'energy_kcal', 'kalori_kkal']),
    proteinG: _dbl(merged, ['protein_g', 'proteinG', 'protein']),
    carbsG: _dbl(merged, ['carbs_g', 'carbsG', 'carbs', 'carbohydrates_g', 'carbohydrate_g', 'karbohidrat_g', 'karbohidrat']),
    fatG: _dbl(merged, ['fat_g', 'fatG', 'fat', 'lemak_g']),
    confidence: _dbl(merged, ['confidence', 'ai_confidence', 'aiConfidence']),
    imageUrl: _str(merged, ['image_url', 'remote_image_url', 'remoteImageUrl', 'url']),
    remoteLogIds: remoteLogIds,
  );
  return result.hasUsableName ? result : null;
}
