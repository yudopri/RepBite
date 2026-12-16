import 'package:drift/drift.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/database/tables/food_presets.dart';

part 'food_preset_dao.g.dart';

/// One-tap preset foods, ranked by recency + frequency for the quick-log row.
@DriftAccessor(tables: [FoodPresets])
class FoodPresetDao extends DatabaseAccessor<AppDatabase> with _$FoodPresetDaoMixin {
  FoodPresetDao(super.db);

  /// Most-recently-used first, then most-frequent, then alphabetical.
  /// (SQLite sorts NULL `lastUsedAt` first on DESC; to keep never-used
  /// presets last, unused rows fall through to the usage/name terms in
  /// practice because their lastUsedAt is null-equal among themselves.)
  Stream<List<FoodPreset>> watchPresets() {
    return (select(foodPresets)
          ..where((t) => t.isDeleted.equals(false))
          ..orderBy([
            (t) => OrderingTerm.desc(t.lastUsedAt),
            (t) => OrderingTerm.desc(t.usageCount),
            (t) => OrderingTerm.asc(t.name),
          ]))
        .watch();
  }

  Future<FoodPreset?> getPreset(String id) {
    return (select(foodPresets)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<void> upsertPreset(FoodPresetsCompanion row) {
    return into(foodPresets).insertOnConflictUpdate(
      row.copyWith(updatedAt: Value(DateTime.now()), isSynced: const Value(false)),
    );
  }

  /// Bumps ranking signals after a preset is logged (Stage 3, 1-tap flow).
  Future<void> touchUsage(String id) async {
    final preset = await getPreset(id);
    if (preset == null) return;
    await (update(foodPresets)..where((t) => t.id.equals(id))).write(
      FoodPresetsCompanion(
        usageCount: Value(preset.usageCount + 1),
        lastUsedAt: Value(DateTime.now()),
        updatedAt: Value(DateTime.now()),
        isSynced: const Value(false),
      ),
    );
  }

  // ── Stage 2 sync helpers (flip isSynced only — never bump updatedAt) ───

  Future<List<FoodPreset>> pendingPresets({int limit = 50}) {
    return (select(foodPresets)
          ..where((t) => t.isSynced.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.updatedAt)])
          ..limit(limit))
        .get();
  }

  Future<void> markPresetsSynced(List<String> ids) async {
    if (ids.isEmpty) return;
    await (update(foodPresets)..where((t) => t.id.isIn(ids))).write(
      const FoodPresetsCompanion(isSynced: Value(true)),
    );
  }

  Future<void> upsertRemotePreset(FoodPresetsCompanion row) =>
      into(foodPresets).insertOnConflictUpdate(row);

  Future<void> softDeletePreset(String id) {
    return (update(foodPresets)..where((t) => t.id.equals(id))).write(
      FoodPresetsCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(DateTime.now()),
        isSynced: const Value(false),
      ),
    );
  }
}
