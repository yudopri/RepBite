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
}
