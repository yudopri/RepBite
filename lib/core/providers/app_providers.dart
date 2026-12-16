import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/core/database/connection.dart';
import 'package:repbite/core/database/daos/daily_target_dao.dart';
import 'package:repbite/core/database/daos/food_preset_dao.dart';
import 'package:repbite/core/database/daos/nutrition_dao.dart';
import 'package:repbite/core/database/daos/split_dao.dart';
import 'package:repbite/core/database/daos/workout_dao.dart';
import 'package:repbite/core/network/dio_client.dart';
import 'package:repbite/core/session/session_manager.dart';
import 'package:repbite/core/storage/secure_storage_service.dart';
import 'package:repbite/core/sync/connectivity_service.dart';
import 'package:repbite/core/sync/sync_service.dart';
import 'package:repbite/features/auth/data/auth_repository.dart';
import 'package:repbite/features/auth/data/google_auth_service.dart';

/// Database + DAO providers (Stage 1). Stage 2 session/dio/sync/auth
/// providers are at the bottom of this file; feature-level UI providers
/// live under `features/*/presentation/`.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase(openRepbiteDatabase());
  ref.onDispose(db.close);
  return db;
});

final splitDaoProvider = Provider<SplitDao>(
  (ref) => ref.watch(appDatabaseProvider).splitDao,
);
final workoutDaoProvider = Provider<WorkoutDao>(
  (ref) => ref.watch(appDatabaseProvider).workoutDao,
);
final nutritionDaoProvider = Provider<NutritionDao>(
  (ref) => ref.watch(appDatabaseProvider).nutritionDao,
);
final foodPresetDaoProvider = Provider<FoodPresetDao>(
  (ref) => ref.watch(appDatabaseProvider).foodPresetDao,
);
final dailyTargetDaoProvider = Provider<DailyTargetDao>(
  (ref) => ref.watch(appDatabaseProvider).dailyTargetDao,
);

// ── Stage 2: session / network / sync / auth ────────────────────────────────

final secureStorageProvider = Provider<SecureStorage>(
  (ref) => FlutterSecureStorageService(),
);

final sessionManagerProvider = Provider<SessionManager>((ref) {
  final manager = SessionManager(ref.watch(secureStorageProvider));
  ref.onDispose(manager.dispose);
  return manager;
});

/// Session state for the app gate. The gate calls
/// `SessionManager.checkOnStartup()` on launch/resume, which always emits.
final sessionStateProvider = StreamProvider<SessionState>(
  (ref) => ref.watch(sessionManagerProvider).stream,
);

final dioClientProvider = Provider<DioClient>((ref) {
  return DioClient(
    sessionManager: ref.watch(sessionManagerProvider),
    // The 401 wipe already emitted on sessionStateProvider, which routes
    // to LoginScreen. Hook reserved for future analytics/navigation.
    onUnauthorized: () {},
  );
});

final connectivityCheckerProvider = Provider<ConnectivityChecker>(
  (ref) => PluginConnectivityChecker(),
);

final syncServiceProvider = Provider<SyncService>((ref) {
  final service = SyncService(
    database: ref.watch(appDatabaseProvider),
    dioClient: ref.watch(dioClientProvider),
    sessionManager: ref.watch(sessionManagerProvider),
    connectivity: ref.watch(connectivityCheckerProvider),
  );
  service.start(); // auto-sync when connectivity returns
  ref.onDispose(service.dispose);
  return service;
});

final syncStatusProvider = StreamProvider<SyncStatus>(
  (ref) => ref.watch(syncServiceProvider).statusStream,
);

final googleAuthServiceProvider = Provider<GoogleAuthService>(
  (ref) => GoogleAuthService(),
);

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    googleAuthService: ref.watch(googleAuthServiceProvider),
    dioClient: ref.watch(dioClientProvider),
    sessionManager: ref.watch(sessionManagerProvider),
  );
});
