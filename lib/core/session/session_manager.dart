import 'dart:async';

import 'package:repbite/core/constants/app_constants.dart';
import 'package:repbite/core/storage/secure_storage_service.dart';

/// Authentication lifecycle as seen by the UI gate.
enum SessionStatus { unknown, authenticated, unauthenticated }

/// Immutable snapshot of the local session.
final class SessionState {
  const SessionState(this.status, {this.userId, this.reason});

  const SessionState.unknown() : status = SessionStatus.unknown, userId = null, reason = null;

  const SessionState.unauthenticated(String this.reason)
    : status = SessionStatus.unauthenticated,
      userId = null;

  const SessionState.authenticated(String this.userId)
    : status = SessionStatus.authenticated,
      reason = null;

  final SessionStatus status;
  final String? userId;

  /// Machine-readable cause for unauthenticated states:
  /// `no_session` | `expired_7_days` | `corrupt_session` | `unauthorized_401` | `logged_out`.
  final String? reason;

  bool get isAuthenticated => status == SessionStatus.authenticated;

  @override
  bool operator ==(Object other) =>
      other is SessionState &&
      other.status == status &&
      other.userId == userId &&
      other.reason == reason;

  @override
  int get hashCode => Object.hash(status, userId, reason);

  @override
  String toString() => 'SessionState($status, userId: $userId, reason: $reason)';
}

/// Owns the sliding 7-day session in secure storage.
///
/// Rules (offline-aware, by design):
///  * No token                     → unauthenticated (`no_session`).
///  * `now - last_active_at > 7d`  → wipe session, unauthenticated
///    (`expired_7_days`) — even with no network. Exactly 7 days is still
///    valid ("≤ 7 hari" per product spec).
///  * Corrupt/missing timestamp with a token present → wipe
///    (`corrupt_session`): a session whose idle time cannot be proven
///    must not be trusted.
///  * Otherwise                    → slide the window: rewrite
///    `last_active_at = now` and continue offline.
///
/// [clock] is injectable for tests. All checks are single-flight so a
/// startup check racing an `AppLifecycleState.resumed` check collapses
/// into one storage pass.
final class SessionManager {
  SessionManager(
    this._storage, {
    DateTime Function()? clock,
    Duration maxIdle = AppConstants.sessionMaxIdle,
  }) : _clock = clock ?? DateTime.now,
       _maxIdle = maxIdle;

  final SecureStorage _storage;
  final DateTime Function() _clock;
  final Duration _maxIdle;

  final StreamController<SessionState> _controller =
      StreamController<SessionState>.broadcast();

  SessionState _current = const SessionState.unknown();
  Future<SessionState>? _inFlightCheck;

  SessionState get current => _current;

  /// Broadcast stream; subscribe once in the Riverpod layer and seed
  /// with [current] (unknown → gate shows a splash while checking).
  Stream<SessionState> get stream => _controller.stream;

  bool get isAuthenticated => _current.isAuthenticated;

  /// Reads fresh storage on every call — deliberately uncached so a
  /// wipe by the 401 interceptor is visible to the very next request.
  Future<String?> getToken() async {
    final token = await _storage.read(AppConstants.secureKeySessionToken);
    return (token == null || token.isEmpty) ? null : token;
  }

  Future<String?> getUserId() =>
      _storage.read(AppConstants.secureKeyUserId);

  /// Startup / resume entry point. Safe to call concurrently.
  Future<SessionState> checkOnStartup() {
    return _inFlightCheck ??= _check().whenComplete(() => _inFlightCheck = null);
  }

  /// Alias used by the lifecycle observer in the app shell.
  Future<SessionState> onAppResumed() => checkOnStartup();

  Future<SessionState> _check() async {
    final now = _clock();
    final token = await getToken();
    if (token == null) {
      return _emit(const SessionState.unauthenticated('no_session'));
    }

    final rawLastActive = await _storage.read(AppConstants.secureKeyLastActiveAt);
    final lastActive = rawLastActive == null ? null : DateTime.tryParse(rawLastActive);
    if (lastActive == null) {
      await _wipeSessionKeys();
      return _emit(const SessionState.unauthenticated('corrupt_session'));
    }

    final idle = now.difference(lastActive);
    if (idle > _maxIdle) {
      await _wipeSessionKeys();
      return _emit(const SessionState.unauthenticated('expired_7_days'));
    }

    // Valid (including a negative idle from a backwards clock jump):
    // slide the window forward and enter the app — online or not.
    await _storage.write(
      AppConstants.secureKeyLastActiveAt,
      now.toIso8601String(),
    );
    final userId = await getUserId();
    return _emit(SessionState.authenticated(userId ?? ''));
  }

  /// Persists a fresh VPS session (called after Google login exchange).
  Future<void> saveSession({required String token, required String userId}) async {
    final now = _clock();
    await _storage.write(AppConstants.secureKeySessionToken, token);
    await _storage.write(AppConstants.secureKeyUserId, userId);
    await _storage.write(AppConstants.secureKeyLastActiveAt, now.toIso8601String());
    _emit(SessionState.authenticated(userId));
  }

  /// Slides the window without changing identity (e.g. after a resume
  /// that was already validated). No-op when logged out.
  Future<void> touch() async {
    if (await getToken() == null) return;
    await _storage.write(
      AppConstants.secureKeyLastActiveAt,
      _clock().toIso8601String(),
    );
  }

  /// Wipes the session (logout, expiry, or HTTP 401 from the VPS).
  Future<void> clearSession({String reason = 'logged_out'}) async {
    await _wipeSessionKeys();
    _emit(SessionState.unauthenticated(reason));
  }

  // ── Sync pull cursor (same secure store; cleared with the session) ─────

  Future<String?> getLastSyncAt() =>
      _storage.read(AppConstants.secureKeyLastSyncAt);

  Future<void> setLastSyncAt(DateTime serverTime) =>
      _storage.write(AppConstants.secureKeyLastSyncAt, serverTime.toIso8601String());

  Future<void> _wipeSessionKeys() async {
    await _storage.delete(AppConstants.secureKeySessionToken);
    await _storage.delete(AppConstants.secureKeyLastActiveAt);
    await _storage.delete(AppConstants.secureKeyUserId);
    await _storage.delete(AppConstants.secureKeyLastSyncAt);
  }

  SessionState _emit(SessionState state) {
    _current = state;
    if (!_controller.isClosed) _controller.add(state);
    return state;
  }

  void dispose() {
    _controller.close();
  }
}
