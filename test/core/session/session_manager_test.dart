import 'package:flutter_test/flutter_test.dart';
import 'package:repbite/core/constants/app_constants.dart';
import 'package:repbite/core/session/session_manager.dart';
import 'package:repbite/core/storage/secure_storage_service.dart';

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

void main() {
  late FakeSecureStorage storage;
  late DateTime now;
  late SessionManager manager;

  setUp(() {
    storage = FakeSecureStorage();
    now = DateTime(2026, 12, 16, 9);
    manager = SessionManager(storage, clock: () => now);
  });

  tearDown(() => manager.dispose());

  Future<void> seed({required DateTime lastActive}) async {
    storage.data[AppConstants.secureKeySessionToken] = 'vps-token';
    storage.data[AppConstants.secureKeyUserId] = 'user-1';
    storage.data[AppConstants.secureKeyLastActiveAt] = lastActive.toIso8601String();
  }

  test('no token → unauthenticated(no_session)', () async {
    final state = await manager.checkOnStartup();
    expect(state.status, SessionStatus.unauthenticated);
    expect(state.reason, 'no_session');
  });

  test('within 7 days → authenticated offline and window slides', () async {
    await seed(lastActive: now.subtract(const Duration(days: 6, hours: 23)));
    final state = await manager.checkOnStartup();
    expect(state.isAuthenticated, isTrue);
    expect(state.userId, 'user-1');
    expect(
      storage.data[AppConstants.secureKeyLastActiveAt],
      now.toIso8601String(),
      reason: 'last_active_at must be rewritten to now',
    );
  });

  test('exactly 7 days idle is still valid (≤ 7 hari)', () async {
    await seed(lastActive: now.subtract(const Duration(days: 7)));
    final state = await manager.checkOnStartup();
    expect(state.isAuthenticated, isTrue);
  });

  test('7 days + 1 second idle → session wiped, expired_7_days', () async {
    await seed(lastActive: now.subtract(const Duration(days: 7, seconds: 1)));
    final state = await manager.checkOnStartup();
    expect(state.status, SessionStatus.unauthenticated);
    expect(state.reason, 'expired_7_days');
    expect(storage.data, isEmpty, reason: 'all session keys must be deleted');
    expect(await manager.getToken(), isNull);
  });

  test('corrupt last_active_at with token → wiped (corrupt_session)', () async {
    await seed(lastActive: now);
    storage.data[AppConstants.secureKeyLastActiveAt] = 'bukan-tanggal';
    final state = await manager.checkOnStartup();
    expect(state.reason, 'corrupt_session');
    expect(await manager.getToken(), isNull);
  });

  test('missing last_active_at with token → wiped (corrupt_session)', () async {
    storage.data[AppConstants.secureKeySessionToken] = 'vps-token';
    final state = await manager.checkOnStartup();
    expect(state.reason, 'corrupt_session');
  });

  test('saveSession persists token+user+timestamp and emits authenticated', () async {
    final states = <SessionState>[];
    final sub = manager.stream.listen(states.add);
    addTearDown(sub.cancel);

    await manager.saveSession(token: 'tok', userId: 'u-9');
    expect(await manager.getToken(), 'tok');
    expect(manager.current.userId, 'u-9');
    expect(states.last.isAuthenticated, isTrue);
  });

  test('clearSession (401 path) wipes token and emits reason', () async {
    await manager.saveSession(token: 'tok', userId: 'u-1');
    await manager.clearSession(reason: 'unauthorized_401');
    expect(await manager.getToken(), isNull);
    expect(manager.current.reason, 'unauthorized_401');
  });

  test('sliding window: repeated resumes keep session alive indefinitely', () async {
    await manager.saveSession(token: 'tok', userId: 'u-1');
    // Simulate daily opens for 30 days — never idle > 7d, never expires.
    for (var day = 0; day < 30; day++) {
      now = now.add(const Duration(days: 1));
      final state = await manager.onAppResumed();
      expect(state.isAuthenticated, isTrue, reason: 'day ${day + 1}');
    }
  });
}
