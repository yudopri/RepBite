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
  bool _rerunRequested = false;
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
    final inFlight = _inFlight;
    if (inFlight != null) {
      // A caller (e.g. a photo just logged) needs a cycle that *sees* its
      // new work: flag a follow-up run instead of silently joining a cycle
      // that already passed the photo-upload query.
      _rerunRequested = true;
      return inFlight;
    }
    late final Future<SyncReport> future;
    future = _runLoop(trigger).whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
    _inFlight = future;
    return future;
  }

  Future<SyncReport> _runLoop(String trigger) async {
    var report = await _run(trigger);
    while (_rerunRequested) {
      _rerunRequested = false;
      // Offline/unauthenticated cycles never touched the network queue —
      // re-running immediately would just spin.
      if (report.skippedReason != null) break;
      report = await _run(trigger);
    }
    return report;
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

    var pushed = 0;
    var uploaded = 0;
    var pulled = 0;
    AppFailure? firstError;

    // Phases are isolated: a failing JSON push (e.g. the server rejects
    // one template row) must not strand pending photos forever, and a
    // failing pull must not hide that photos were uploaded. Only a 401
    // aborts the cycle (the interceptor already wiped the session).
    Future<void> phase(Future<void> Function() body) async {
      try {
        await body();
      } on DioException catch (e) {
        if (e.response?.statusCode == 401) rethrow;
        firstError ??= mapDioException(e);
      } catch (e) {
        firstError ??= SyncFailure('Sinkronisasi gagal.', e);
      }
    }

    try {
      _emit(_current.copyWith(phase: SyncPhase.pushing, lastError: null));
      await phase(() async => pushed = await _pushJson());

      _emit(_current.copyWith(phase: SyncPhase.uploadingPhotos));
      await phase(() async {
        final result = await _uploadPendingPhotos();
        uploaded = result.uploaded;
        if (result.errorMessage != null) {
          firstError ??= SyncFailure(result.errorMessage!);
        }
      });

      _emit(_current.copyWith(phase: SyncPhase.pulling));
      await phase(() async => pulled = await _pull());
    } on DioException catch (e) {
      final failure = mapDioException(e);
      _emit(_current.copyWith(phase: SyncPhase.failed, lastError: failure.message));
      return SyncReport(
          pushedJson: pushed, uploadedPhotos: uploaded, pulled: pulled, error: failure);
    } catch (e) {
      final failure = SyncFailure('Sinkronisasi gagal.', e);
      _emit(_current.copyWith(phase: SyncPhase.failed, lastError: failure.message));
      return SyncReport(
          pushedJson: pushed, uploadedPhotos: uploaded, pulled: pulled, error: failure);
    }

    final error = firstError;
    if (error != null) {
      _emit(_current.copyWith(phase: SyncPhase.failed, lastError: error.message));
      return SyncReport(
          pushedJson: pushed, uploadedPhotos: uploaded, pulled: pulled, error: error);
    }

    final now = DateTime.now();
    _emit(SyncStatus(SyncPhase.done, lastSyncAt: now));
    return SyncReport(pushedJson: pushed, uploadedPhotos: uploaded, pulled: pulled);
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

  Future<({int uploaded, String? errorMessage})> _uploadPendingPhotos() async {
    final rows = await _db.nutritionDao.retryablePhotoLogs(limit: _batchSize);
    var uploaded = 0;
    String? errorMessage;

    for (final row in rows) {
      final path = row.localImagePath;
      if (path == null || path.isEmpty) continue;
      final photo = await readPhotoFile(path);
      if (photo == null) {
        // File gone from disk: keep pending_photo (badge stays), but say so
        // instead of failing silently forever.
        errorMessage ??= 'File foto tidak ditemukan di perangkat.';
        continue;
      }

      try {
        final form = FormData.fromMap({
          // The deployed backend reads the file from field `image`
          // (400 invalid_multipart otherwise); the contract doc says
          // `photo`. Send the same bytes under both names so either
          // backend version accepts the upload.
          'image': MultipartFile.fromBytes(photo.bytes, filename: photo.filename),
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
        if (analyzed == null) {
          errorMessage ??= 'Respons analisis AI tidak berisi nama makanan.';
          await _db.nutritionDao.markFailed(row.id);
          continue;
        }

        if (analyzed.remoteLogIds.isNotEmpty) {
          // Deployed BE created its OWN nutrition_logs rows for this photo
          // (one per item, server ids) and ignored our log_id. Retire the
          // local placeholder (deleted + synced, so no tombstone push) and
          // let the pull phase in this same cycle fetch the server rows —
          // copying aggregated macros onto the placeholder as well would
          // double-count them in the dashboard.
          await _db.nutritionDao.softDeleteLog(row.id);
          await _db.nutritionDao.markSynced(row.id);
          uploaded++;
          continue;
        }

        await _db.nutritionDao.markSynced(
          row.id,
          remoteAiResult: NutritionLogsCompanion(
            name: Value(analyzed.name!),
            brand: Value(analyzed.brand),
            grams: Value(_positiveOr(analyzed.grams, row.grams)),
            caloriesKcal: Value(_nonNegativeOr(analyzed.caloriesKcal, row.caloriesKcal)),
            proteinG: Value(_nonNegativeOr(analyzed.proteinG, row.proteinG)),
            carbsG: Value(_nonNegativeOr(analyzed.carbsG, row.carbsG)),
            fatG: Value(_nonNegativeOr(analyzed.fatG, row.fatG)),
            remoteImageUrl: Value(analyzed.imageUrl ?? row.remoteImageUrl),
            aiConfidence: Value(_normalizeConfidence(analyzed.confidence) ?? row.aiConfidence),
          ),
        );
        uploaded++;
      } on DioException catch (e) {
        if (e.response?.statusCode == 401) rethrow; // session dead — abort cycle
        // Record the real server/network reason and mark the row failed
        // (still retryable) instead of silently looping on "waiting for
        // connection" — the UI surfaces this message + a manual retry.
        errorMessage ??= mapDioException(e).message;
        await _db.nutritionDao.markFailed(row.id);
        continue;
      }
    }
    return (uploaded: uploaded, errorMessage: errorMessage);
  }

  /// AI macros must satisfy the table CHECKs (grams > 0, macros >= 0):
  /// a rogue negative/zero from the server falls back to the local estimate
  /// instead of aborting the whole sync with a constraint error.
  static double _nonNegativeOr(double? value, double fallback) =>
      (value == null || !value.isFinite || value < 0) ? fallback : value;

  static double _positiveOr(double? value, double fallback) =>
      (value == null || !value.isFinite || value <= 0) ? fallback : value;

  /// `ai_confidence` CHECK is 0..1, but servers occasionally answer with a
  /// percentage (85 instead of 0.85) — normalize instead of violating it.
  static double? _normalizeConfidence(double? value) {
    if (value == null || !value.isFinite) return null;
    final fraction = value > 1 ? value / 100 : value;
    return fraction.clamp(0.0, 1.0);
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
