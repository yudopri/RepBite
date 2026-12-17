import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:repbite/core/config/env.dart';
import 'package:repbite/core/constants/app_constants.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/error/failures.dart';
import 'package:repbite/core/network/api_endpoints.dart';
import 'package:repbite/core/network/dio_client.dart';
import 'package:repbite/core/network/error_mapper.dart';
import 'package:repbite/core/session/session_manager.dart';
import 'package:repbite/core/sync/connectivity_service.dart';
import 'package:repbite/core/sync/photo_file.dart';
import 'package:repbite/core/sync/sync_mappers.dart';

/// Where a sync cycle currently is (drives the home-screen status chip).
enum SyncPhase { idle, pushing, uploadingPhotos, pulling, done, failed, skipped }

final class SyncStatus {
  const SyncStatus(this.phase, {this.lastSyncAt, this.lastError});

  const SyncStatus.idle() : phase = SyncPhase.idle, lastSyncAt = null, lastError = null;

  final SyncPhase phase;
  final DateTime? lastSyncAt;
  final String? lastError;

  bool get isSyncing =>
      phase == SyncPhase.pushing || phase == SyncPhase.uploadingPhotos || phase == SyncPhase.pulling;

  SyncStatus copyWith({SyncPhase? phase, DateTime? lastSyncAt, String? lastError}) {
    return SyncStatus(
      phase ?? this.phase,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      lastError: lastError ?? this.lastError,
    );
  }
}

/// Outcome of one [SyncService.syncNow] cycle. Background-safe: sync
/// failures are returned, never thrown — the app keeps working offline.
final class SyncReport {
  const SyncReport({
    this.pushedJson = 0,
    this.uploadedPhotos = 0,
    this.pulled = 0,
    this.skippedReason,
    this.error,
  });

  final int pushedJson;
  final int uploadedPhotos;
  final int pulled;

  /// `offline` | `unauthenticated` when the cycle never hit the network.
  final String? skippedReason;
  final AppFailure? error;

  bool get hasError => error != null;
}

/// Offline-first synchronisation engine.
///
/// Cycle order is deliberate:
///   1. **Push JSON** — parents before children payload order, batched.
///      Server-accepted ids are flipped to `isSynced` WITHOUT touching
///      `updated_at` (LWW clock preserved).
///   2. **Upload pending photos** — oldest first; a failed/missing photo
///      stays `pending_photo` (badge keeps showing, next cycle retries).
///      A successful AI response overwrites name/grams/macros locally.
///   3. **Pull** — `?since=<server_time cursor>`; per-row LWW:
///      remote wins only when strictly newer than the local row. Rows
///      still awaiting photo analysis are never overwritten by an echo.
///
/// Single-flight: concurrent triggers (manual button + connectivity
/// regain + resume) collapse into one cycle. A 401 anywhere aborts the
/// cycle — the interceptor has already wiped the session.
final class SyncService {
  SyncService({
    required AppDatabase database,
    required DioClient dioClient,
    required SessionManager sessionManager,
    required ConnectivityChecker connectivity,
    int batchSize = AppConstants.syncBatchSize,
  }) : _db = database,
       _dio = dioClient.dio,
       _session = sessionManager,
       _connectivity = connectivity,
       _batchSize = batchSize;

  final AppDatabase _db;
  final Dio _dio;
  final SessionManager _session;
  final ConnectivityChecker _connectivity;
  final int _batchSize;

  final StreamController<SyncStatus> _controller = StreamController<SyncStatus>.broadcast();
  SyncStatus _current = const SyncStatus.idle();
  Future<SyncReport>? _inFlight;
  StreamSubscription<bool>? _connectivitySub;

  SyncStatus get current => _current;
  Stream<SyncStatus> get statusStream => _controller.stream;

  /// Starts auto-sync whenever the device comes back online.
  /// Call once from the provider layer; [dispose] unsubscribes.
  void start() {
    _connectivitySub ??= _connectivity.onOnlineChanged.listen((online) {
      if (online) {
        unawaited(syncNow(trigger: 'connectivity'));
      }
    });
  }

  // `trigger` is retained for future telemetry/logging hooks.
  // ignore: unused_parameter
  Future<SyncReport> syncNow({String trigger = 'manual'}) {
    return _inFlight ??= _run(trigger).whenComplete(() => _inFlight = null);
  }

  Future<SyncReport> _run(String trigger) async {
    if (!await _connectivity.isOnline()) {
      _emit(_current.copyWith(phase: SyncPhase.skipped, lastError: 'offline'));
      return const SyncReport(skippedReason: 'offline');
    }
    if (await _session.getToken() == null) {
      _emit(_current.copyWith(phase: SyncPhase.skipped, lastError: 'unauthenticated'));
      return const SyncReport(skippedReason: 'unauthenticated');
    }

    try {
      _emit(_current.copyWith(phase: SyncPhase.pushing, lastError: null));
      final pushed = await _pushJson();

      _emit(_current.copyWith(phase: SyncPhase.uploadingPhotos));
      final uploaded = await _uploadPendingPhotos();

      _emit(_current.copyWith(phase: SyncPhase.pulling));
      final pulled = await _pull();

      final now = DateTime.now();
      _emit(SyncStatus(SyncPhase.done, lastSyncAt: now));
      return SyncReport(pushedJson: pushed, uploadedPhotos: uploaded, pulled: pulled);
    } on DioException catch (e) {
      final failure = mapDioException(e);
      _emit(_current.copyWith(phase: SyncPhase.failed, lastError: failure.message));
      return SyncReport(error: failure);
    } catch (e) {
      final failure = SyncFailure('Sinkronisasi gagal.', e);
      _emit(_current.copyWith(phase: SyncPhase.failed, lastError: failure.message));
      return SyncReport(error: failure);
    }
  }

  // ── Push ────────────────────────────────────────────────────────────────

  Future<int> _pushJson() async {
    final splits = await _db.splitDao.pendingSplits(limit: _batchSize);
    final days = await _db.splitDao.pendingWorkoutDays(limit: _batchSize);
    final exercises = await _db.splitDao.pendingExercises(limit: _batchSize);
    final sessions = await _db.workoutDao.pendingSessions(limit: _batchSize);
    final setLogs = await _db.workoutDao.pendingSetLogs(limit: _batchSize);
    final presets = await _db.foodPresetDao.pendingPresets(limit: _batchSize);
    final logs = await _db.nutritionDao.pushableLogs(limit: _batchSize);
    final target = await _db.dailyTargetDao.pendingTarget();

    final sent = <String, List<String>>{
      'splits': splits.map((r) => r.id).toList(),
      'workout_days': days.map((r) => r.id).toList(),
      'exercises': exercises.map((r) => r.id).toList(),
      'workout_sessions': sessions.map((r) => r.id).toList(),
      'set_logs': setLogs.map((r) => r.id).toList(),
      'food_presets': presets.map((r) => r.id).toList(),
      'nutrition_logs': logs.map((r) => r.id).toList(),
      'daily_targets': target == null ? <String>[] : [target.id],
    };
    if (sent.values.every((ids) => ids.isEmpty)) return 0;

    final payload = <String, dynamic>{
      'splits': splits.map(splitToJson).toList(),
      'workout_days': days.map(workoutDayToJson).toList(),
      'exercises': exercises.map(exerciseToJson).toList(),
      'workout_sessions': sessions.map(workoutSessionToJson).toList(),
      'set_logs': setLogs.map(setLogToJson).toList(),
      'food_presets': presets.map(foodPresetToJson).toList(),
      'nutrition_logs': logs.map(nutritionLogToJson).toList(),
      'daily_targets': target == null ? <dynamic>[] : [dailyTargetToJson(target)],
    };

    final response = await _dio.post<dynamic>(ApiEndpoints.syncPush, data: payload);
    final accepted = _parseAcceptedIds(response.data, sent);

    int marked = 0;
    Future<void> mark(Future<void> Function(List<String>) fn, String key) async {
      final ids = accepted[key] ?? const <String>[];
      marked += ids.length;
      await fn(ids);
    }

    await mark(_db.splitDao.markSplitsSynced, 'splits');
    await mark(_db.splitDao.markWorkoutDaysSynced, 'workout_days');
    await mark(_db.splitDao.markExercisesSynced, 'exercises');
    await mark(_db.workoutDao.markSessionsSynced, 'workout_sessions');
    await mark(_db.workoutDao.markSetLogsSynced, 'set_logs');
    await mark(_db.foodPresetDao.markPresetsSynced, 'food_presets');
    await mark(_db.nutritionDao.markLogsSynced, 'nutrition_logs');
    if ((accepted['daily_targets'] ?? const <String>[]).isNotEmpty) {
      await _db.dailyTargetDao.markTargetSynced();
      marked += 1;
    }
    return marked;
  }

  /// Accepted ids per table. Lenient fallback: when the server returns no
  /// `accepted` object at all, assume the whole batch was accepted
  /// (dev servers); when present, only listed ids are marked.
  Map<String, List<String>> _parseAcceptedIds(
    Object? data,
    Map<String, List<String>> sent,
  ) {
    if (data is! Map) return sent;
    final raw = data['accepted'] ?? data['accepted_ids'];
    if (raw == null) return sent;
    if (raw is! Map) return sent;

    final result = <String, List<String>>{};
    for (final entry in sent.entries) {
      final value = raw[entry.key];
      if (value is List) {
        final acceptedIds = value.whereType<String>().toSet();
        result[entry.key] = entry.value.where(acceptedIds.contains).toList();
      } else {
        result[entry.key] = const [];
      }
    }
    return result;
  }

  // ── Photo upload queue ──────────────────────────────────────────────────

  Future<int> _uploadPendingPhotos() async {
    final rows = await _db.nutritionDao.retryablePhotoLogs(limit: _batchSize);
    var uploaded = 0;

    for (final row in rows) {
      final path = row.localImagePath;
      if (path == null || path.isEmpty) continue;
      final photo = await readPhotoFile(path);
      if (photo == null) continue; // stays pending_photo; badge remains

      try {
        final form = FormData.fromMap({
          'photo': MultipartFile.fromBytes(photo.bytes, filename: photo.filename),
          'log_id': row.id,
          'logged_at': row.loggedAt.toUtc().toIso8601String(),
          'meal_type': row.mealType,
        });
        final response = await _dio.post<dynamic>(
          ApiEndpoints.analyzePhoto,
          data: form,
          options: Options(
            contentType: 'multipart/form-data',
            sendTimeout: Env.photoUploadTimeout,
            receiveTimeout: Env.photoUploadTimeout,
          ),
        );

        final analyzed = parseAnalyzePhotoResponse(response.data);
        if (analyzed == null) continue; // unusable body → stays queued

        await _db.nutritionDao.markSynced(
          row.id,
          remoteAiResult: NutritionLogsCompanion(
            name: Value(analyzed.name!),
            brand: Value(analyzed.brand),
            grams: Value(analyzed.grams ?? row.grams),
            caloriesKcal: Value(analyzed.caloriesKcal ?? row.caloriesKcal),
            proteinG: Value(analyzed.proteinG ?? row.proteinG),
            carbsG: Value(analyzed.carbsG ?? row.carbsG),
            fatG: Value(analyzed.fatG ?? row.fatG),
            remoteImageUrl: Value(analyzed.imageUrl ?? row.remoteImageUrl),
            aiConfidence: Value(analyzed.confidence ?? row.aiConfidence),
          ),
        );
        uploaded++;
      } on DioException catch (e) {
        if (e.response?.statusCode == 401) rethrow; // session dead — abort cycle
        // Otherwise: leave the row pending_photo and try the next photo.
        continue;
      }
    }
    return uploaded;
  }

  // ── Pull (LWW) ──────────────────────────────────────────────────────────

  Future<int> _pull() async {
    final since = await _session.getLastSyncAt();
    final response = await _dio.get<dynamic>(
      ApiEndpoints.syncPull,
      queryParameters: {
        if (since != null) 'since': since,
        'limit': _batchSize,
      },
    );

    final data = response.data;
    if (data is! Map<String, dynamic>) return 0;
    final changesRaw = data['changes'] ?? data['data'] ?? data;
    if (changesRaw is! Map<String, dynamic>) return 0;

    // Never let a server echo overwrite a photo still awaiting analysis.
    final pendingPhotoIds =
        (await _db.nutritionDao.retryablePhotoLogs(limit: _batchSize)).map((r) => r.id).toSet();

    var applied = 0;

    List<Map<String, dynamic>> rowsOf(String key) {
      final v = changesRaw[key];
      if (v is! List) return const [];
      return v.whereType<Map<String, dynamic>>().toList();
    }

    for (final j in rowsOf('splits')) {
      final c = splitFromJson(j);
      if (c == null) continue;
      final local = await _db.splitDao.getSplit(c.id.value);
      if (_remoteWins(local?.updatedAt, c.updatedAt.value)) {
        await _db.splitDao.upsertRemoteSplit(c);
        applied++;
      }
    }
    for (final j in rowsOf('workout_days')) {
      final c = workoutDayFromJson(j);
      if (c == null) continue;
      final local = await _db.splitDao.getWorkoutDay(c.id.value);
      if (_remoteWins(local?.updatedAt, c.updatedAt.value)) {
        await _db.splitDao.upsertRemoteWorkoutDay(c);
        applied++;
      }
    }
    for (final j in rowsOf('exercises')) {
      final c = exerciseFromJson(j);
      if (c == null) continue;
      final local = await _db.splitDao.getExercise(c.id.value);
      if (_remoteWins(local?.updatedAt, c.updatedAt.value)) {
        await _db.splitDao.upsertRemoteExercise(c);
        applied++;
      }
    }
    for (final j in rowsOf('workout_sessions')) {
      final c = workoutSessionFromJson(j);
      if (c == null) continue;
      final local = await _db.workoutDao.getSession(c.id.value);
      if (_remoteWins(local?.updatedAt, c.updatedAt.value)) {
        await _db.workoutDao.upsertRemoteSession(c);
        applied++;
      }
    }
    for (final j in rowsOf('set_logs')) {
      final c = setLogFromJson(j);
      if (c == null) continue;
      final local = await _db.workoutDao.getSetLog(c.id.value);
      if (_remoteWins(local?.updatedAt, c.updatedAt.value)) {
        await _db.workoutDao.upsertRemoteSetLog(c);
        applied++;
      }
    }
    for (final j in rowsOf('food_presets')) {
      final c = foodPresetFromJson(j);
      if (c == null) continue;
      final local = await _db.foodPresetDao.getPreset(c.id.value);
      if (_remoteWins(local?.updatedAt, c.updatedAt.value)) {
        await _db.foodPresetDao.upsertRemotePreset(c);
        applied++;
      }
    }
    for (final j in rowsOf('nutrition_logs')) {
      final c = nutritionLogFromJson(j);
      if (c == null || pendingPhotoIds.contains(c.id.value)) continue;
      final local = await _db.nutritionDao.getLog(c.id.value);
      if (_remoteWins(local?.updatedAt, c.updatedAt.value)) {
        await _db.nutritionDao.upsertRemoteLog(c);
        applied++;
      }
    }
    for (final j in rowsOf('daily_targets')) {
      final c = dailyTargetFromJson(j);
      if (c == null) continue;
      final local = await _db.dailyTargetDao.getTarget();
      if (_remoteWins(local?.updatedAt, c.updatedAt.value)) {
        await _db.dailyTargetDao.upsertRemoteTarget(c);
        applied++;
      }
    }

    final serverTimeRaw = data['server_time'] ?? data['serverTime'];
    final serverTime = serverTimeRaw is String ? DateTime.tryParse(serverTimeRaw) : null;
    await _session.setLastSyncAt(serverTime ?? DateTime.now().toUtc());
    return applied;
  }

  /// Last-write-wins: remote applies only when strictly newer. Equal
  /// timestamps mean "same row we both have" — keep local untouched.
  bool _remoteWins(DateTime? localUpdatedAt, DateTime remoteUpdatedAt) {
    if (localUpdatedAt == null) return true;
    return remoteUpdatedAt.isAfter(localUpdatedAt);
  }

  void _emit(SyncStatus status) {
    _current = status;
    if (!_controller.isClosed) _controller.add(status);
  }

  void dispose() {
    unawaited(_connectivitySub?.cancel());
    _controller.close();
  }
}
