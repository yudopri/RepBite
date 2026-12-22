import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:repbite/core/constants/db_constants.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/database/connection.dart';
import 'package:repbite/core/network/dio_client.dart';
import 'package:repbite/core/session/session_manager.dart';
import 'package:repbite/core/storage/secure_storage_service.dart';
import 'package:repbite/core/sync/connectivity_service.dart';
import 'package:repbite/core/sync/sync_service.dart';

final class FakeSecureStorage implements SecureStorage {
  final Map<String, String> data = {};
  @override
  Future<String?> read(String key) async => data[key];
  @override
  Future<void> write(String key, String value) async => data[key] = value;
  @override
  Future<void> delete(String key) async => data.remove(key);
  @override
  Future<void> deleteAll() async => data.clear();
}

final class FakeConnectivity implements ConnectivityChecker {
  FakeConnectivity(this.online);
  bool online;
  @override
  Future<bool> isOnline() async => online;
  @override
  Stream<bool> get onOnlineChanged => const Stream.empty();
}

/// Scripted VPS: push accepts `split-1`, photo returns AI macros,
/// pull returns a NEWER split (LWW must overwrite local name).
final class ScriptedVpsAdapter implements HttpClientAdapter {
  final List<String> paths = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add(options.uri.path);
    final Map<String, Object?> body;
    switch (options.uri.path) {
      case '/api/sync/push':
        body = {
          'accepted': {
            'splits': ['split-1'],
          },
        };
      case '/api/nutrition/analyze-photo':
        body = {
          'name': 'Nasi ayam',
          'grams': 200,
          'calories_kcal': 500,
          'protein_g': 30,
          'carbs_g': 55,
          'fat_g': 18,
          'confidence': 0.9,
          'image_url': 'https://vps.test/img/n1.jpg',
        };
      case '/api/sync/pull':
        body = {
          'server_time': '2026-12-16T10:00:00Z',
          'changes': {
            'splits': [
              {
                'id': 'split-1',
                'name': 'PPL (server rename)',
                'is_active': true,
                'sort_order': 0,
                'created_at': '2026-12-01T00:00:00Z',
                'updated_at': '2026-12-16T10:00:00Z',
                'is_deleted': false,
              },
            ],
          },
        };
      default:
        body = {'error': 'not found'};
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Mirrors the DEPLOYED backend (real capture): analyze-photo creates its
/// own server-side nutrition_logs (one per item, Indonesian keys, server
/// ids — the client's log_id is ignored) and pull returns those rows.
final class DeployedBeAdapter implements HttpClientAdapter {
  int analyzeCalls = 0;

  static const _srv1 = <String, Object?>{
    'id': 'srv-1',
    'logged_at': '2026-12-16T09:00:00Z',
    'meal_type': 'lunch',
    'food_name': 'nasi putih',
    'estimasi_gram': 150,
    'kalori_kkal': 195,
    'protein_g': 4.3,
    'karbohidrat_g': 42.8,
    'lemak_g': 0.5,
    'source': 'photo_ai',
    'preset_id': null,
    'photo_analysis': {
      'items': [
        {'nama_makanan': 'nasi putih', 'kalori_kkal': 195},
        {'nama_makanan': 'ayam goreng', 'kalori_kkal': 192},
      ],
      'total': {
        'estimasi_gram': 225,
        'kalori_kkal': 387,
        'protein_g': 22.8,
        'karbohidrat_g': 42.8,
        'lemak_g': 13,
      },
    },
    'created_at': '2026-12-16T10:00:00Z',
    'updated_at': '2026-12-16T10:00:00Z',
    'is_deleted': false,
  };

  static const _srv2 = <String, Object?>{
    'id': 'srv-2',
    'logged_at': '2026-12-16T09:00:00Z',
    'meal_type': 'lunch',
    'food_name': 'ayam goreng',
    'estimasi_gram': 75,
    'kalori_kkal': 192,
    'protein_g': 18.5,
    'karbohidrat_g': 0,
    'lemak_g': 12.5,
    'source': 'photo_ai',
    'preset_id': null,
    'created_at': '2026-12-16T10:00:00Z',
    'updated_at': '2026-12-16T10:00:00Z',
    'is_deleted': false,
  };

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final Map<String, Object?> body;
    switch (options.uri.path) {
      case '/api/sync/push':
        body = {'accepted': <String, Object?>{}};
      case '/api/nutrition/analyze-photo':
        analyzeCalls++;
        body = {
          'logs': [_srv1, _srv2],
          'items': [
            {'nama_makanan': 'nasi putih', 'kalori_kkal': 195},
            {'nama_makanan': 'ayam goreng', 'kalori_kkal': 192},
          ],
          'total': {
            'estimasi_gram': 225,
            'kalori_kkal': 387,
            'protein_g': 22.8,
            'karbohidrat_g': 42.8,
            'lemak_g': 13,
          },
        };
      case '/api/sync/pull':
        body = {
          'server_time': '2026-12-16T10:05:00Z',
          'changes': {
            'nutrition_logs': [_srv1, _srv2],
          },
        };
      default:
        body = {'error': 'not found'};
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late AppDatabase db;
  late SessionManager session;
  late FakeSecureStorage storage;
  late Directory tempDir;
  late ScriptedVpsAdapter adapter;
  late SyncService service;
  late FakeConnectivity connectivity;

  final t0 = DateTime.utc(2026, 12, 16, 9);

  setUp(() async {
    db = AppDatabase(inMemoryDatabase());
    storage = FakeSecureStorage();
    session = SessionManager(storage, clock: () => t0);
    await session.saveSession(token: 'tok', userId: 'u1');

    tempDir = await Directory.systemTemp.createTemp('repbite_sync_test');
    adapter = ScriptedVpsAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://vps.test'));
    dio.httpClientAdapter = adapter;
    connectivity = FakeConnectivity(true);
    service = SyncService(
      database: db,
      dioClient: DioClient(sessionManager: session, dio: dio),
      sessionManager: session,
      connectivity: connectivity,
    );
  });

  tearDown(() async {
    service.dispose();
    session.dispose();
    await db.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test(
      'full cycle: push marks synced (updatedAt untouched), photo analyzed, pull LWW wins',
      () async {
    await db.into(db.splits).insert(
          SplitsCompanion.insert(
            id: 'split-1',
            name: 'PPL',
            createdAt: Value(t0),
            updatedAt: Value(t0),
          ),
        );
    final photo = File('${tempDir.path}/food.jpg');
    await photo.writeAsBytes([1, 2, 3]);

    await db.nutritionDao.insertPendingPhotoLog(
      NutritionLogsCompanion.insert(
        id: 'n1',
        loggedAt: t0,
        mealType: MealType.lunch,
        source: NutritionSource.photoAi,
        name: 'estimasi',
        localImagePath: Value(photo.path),
        syncStatus: const Value(NutritionSyncStatus.pendingPhoto),
        createdAt: Value(t0),
        updatedAt: Value(t0),
      ),
    );

    final report = await service.syncNow();
    expect(report.error, isNull, reason: '${report.error}');
    expect(report.pushedJson, 1);
    expect(report.uploadedPhotos, 1);
    expect(report.pulled, greaterThanOrEqualTo(1));

    final split = await db.splitDao.getSplit('split-1');
    expect(split?.name, 'PPL (server rename)',
        reason: 'newer server row must win LWW');
    expect(split?.isSynced, isTrue);

    final log = await db.nutritionDao.getLog('n1');
    expect(log?.syncStatus, NutritionSyncStatus.synced);
    expect(log?.isSynced, isTrue);
    expect(log?.name, 'Nasi ayam');
    expect(log?.caloriesKcal, 500.0);
    expect(log?.remoteImageUrl, 'https://vps.test/img/n1.jpg');
    expect(log?.localImagePath, photo.path,
        reason: 'device path never overwritten');

    expect(adapter.paths, [
      '/api/sync/push',
      '/api/nutrition/analyze-photo',
      '/api/sync/pull',
    ]);
  });

  test('offline → skipped without any network call', () async {
    connectivity.online = false;
    final report = await service.syncNow();
    expect(report.skippedReason, 'offline');
    expect(adapter.paths, isEmpty);
  });

  test('missing photo file keeps row pending_photo (no crash)', () async {
    await db.nutritionDao.insertPendingPhotoLog(
      NutritionLogsCompanion.insert(
        id: 'n-missing',
        loggedAt: t0,
        mealType: MealType.dinner,
        source: NutritionSource.photoAi,
        name: 'estimasi',
        localImagePath: Value('${tempDir.path}/does-not-exist.jpg'),
        syncStatus: const Value(NutritionSyncStatus.pendingPhoto),
        createdAt: Value(t0),
        updatedAt: Value(t0),
      ),
    );

    final report = await service.syncNow();
    expect(report.uploadedPhotos, 0);
    final log = await db.nutritionDao.getLog('n-missing');
    expect(log?.syncStatus, NutritionSyncStatus.pendingPhoto);
    expect(log?.isSynced, isFalse);
  });

  test(
      'deployed BE shape: placeholder retired, server rows pulled once, no re-upload',
      () async {
    final deployed = DeployedBeAdapter();
    final dio2 = Dio(BaseOptions(baseUrl: 'https://vps.test'));
    dio2.httpClientAdapter = deployed;
    final svc = SyncService(
      database: db,
      dioClient: DioClient(sessionManager: session, dio: dio2),
      sessionManager: session,
      connectivity: connectivity,
    );
    addTearDown(svc.dispose);

    final photo = File('${tempDir.path}/food2.jpg');
    await photo.writeAsBytes([1, 2, 3]);
    await db.nutritionDao.insertPendingPhotoLog(
      NutritionLogsCompanion.insert(
        id: 'n-local',
        loggedAt: t0,
        mealType: MealType.lunch,
        source: NutritionSource.photoAi,
        name: 'Foto makanan',
        localImagePath: Value(photo.path),
        syncStatus: const Value(NutritionSyncStatus.pendingPhoto),
        createdAt: Value(t0),
        updatedAt: Value(t0),
      ),
    );

    final report = await svc.syncNow();
    expect(report.error, isNull, reason: '${report.error}');
    expect(report.uploadedPhotos, 1);
    expect(deployed.analyzeCalls, 1);

    // The local placeholder is retired (deleted), NOT overwritten with
    // aggregated macros — the server rows replace it via pull.
    final placeholder = await db.nutritionDao.getLog('n-local');
    expect(placeholder?.isDeleted, isTrue,
        reason: 'placeholder must retire so macros are not double-counted');
    expect(await db.nutritionDao.watchPendingPhotoCount().first, 0);

    // Pulled server rows carry the Indonesian-key macros correctly.
    final srv1 = await db.nutritionDao.getLog('srv-1');
    expect(srv1?.name, 'nasi putih');
    expect(srv1?.grams, 150.0);
    expect(srv1?.caloriesKcal, 195.0);
    expect(srv1?.carbsG, 42.8,
        reason: 'karbohidrat_g alias must map to carbsG');
    expect(srv1?.fatG, 0.5);
    final srv2 = await db.nutritionDao.getLog('srv-2');
    expect(srv2?.name, 'ayam goreng');
    expect(srv2?.caloriesKcal, 192.0);

    // A second cycle must NOT re-upload the photo (that would create
    // duplicate server rows on every sync).
    final report2 = await svc.syncNow();
    expect(report2.error, isNull, reason: '${report2.error}');
    expect(report2.uploadedPhotos, 0);
    expect(deployed.analyzeCalls, 1);
  });
}
