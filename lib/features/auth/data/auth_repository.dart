import 'package:dio/dio.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:repbite/core/error/failures.dart';
import 'package:repbite/core/network/api_endpoints.dart';
import 'package:repbite/core/network/dio_client.dart';
import 'package:repbite/core/network/error_mapper.dart';
import 'package:repbite/core/session/session_manager.dart';
import 'package:repbite/features/auth/data/auth_models.dart';
import 'package:repbite/features/auth/data/google_auth_service.dart';

/// Coordinates Google sign-in → VPS exchange → local session persistence.
final class AuthRepository {
  AuthRepository({
    required GoogleAuthService googleAuthService,
    required DioClient dioClient,
    required SessionManager sessionManager,
  }) : _google = googleAuthService,
       _dio = dioClient.dio,
       _session = sessionManager;

  final GoogleAuthService _google;
  final Dio _dio;
  final SessionManager _session;

  /// Full login flow (mobile picker). On success the session is
  /// persisted (token + user id + `last_active_at = now`) and the app
  /// gate enters offline-capable authenticated mode. Throws typed
  /// [AppFailure] on any failure — nothing is persisted unless the VPS
  /// exchange fully succeeded.
  Future<AuthExchangeResult> loginWithGoogle() async {
    final idToken = await _google.signInAndGetIdToken();
    return loginWithIdToken(idToken);
  }

  /// Web login flow: the account already came from the GIS button /
  /// OneTap credential stream — only the exchange remains.
  Future<AuthExchangeResult> loginWithGoogleAccount(GoogleSignInAccount account) async {
    final idToken = await _google.idTokenFromAccount(account);
    return loginWithIdToken(idToken);
  }

  /// Exchanges a Google `idToken` for a RepBite session and persists
  /// it. Shared by the mobile picker and web credential paths.
  Future<AuthExchangeResult> loginWithIdToken(String idToken) async {
    final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        ApiEndpoints.googleAuth,
        data: {'id_token': idToken},
        // No (stale) Bearer token on the exchange, and a 401 here means
        // "bad Google token", not "wipe the existing local session".
        options: Options(extra: {AuthInterceptor.skipAuthExtra: true}),
      );
    } on DioException catch (e) {
      // 401 here = the VPS rejected the *Google* idToken (or Google is
      // misconfigured server-side) — an auth failure, not a session wipe.
      if (e.response?.statusCode == 401) {
        throw AuthFailure(
          serverErrorMessage(e.response?.data, 'Login Google ditolak server.'),
          e,
        );
      }
      throw mapDioException(e);
    }

    final data = response.data;
    if (data is! Map<String, dynamic>) {
      throw const AuthFailure('Respons server untuk login tidak valid.');
    }
    final result = AuthExchangeResult.fromJson(data);
    await _session.saveSession(
      token: result.sessionToken,
      userId: result.user?.id ?? '',
    );
    return result;
  }

  /// Logout: wipe the local session FIRST (gate reacts immediately),
  /// then best-effort Google sign-out. Works fully offline.
  Future<void> logout() async {
    await _session.clearSession(reason: 'logged_out');
    await _google.signOut();
  }
}
