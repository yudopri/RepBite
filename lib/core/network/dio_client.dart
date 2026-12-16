import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:repbite/core/config/env.dart';
import 'package:repbite/core/session/session_manager.dart';

/// Factory + holder for the single configured [Dio] instance.
///
/// Responsibilities:
///  * `Authorization: Bearer <session_token>` from [SessionManager]
///    on every authenticated request (fresh read, never cached).
///  * On HTTP 401: wipe the local session (the gate then routes to the
///    Google login screen) and surface the error — there is intentionally
///    NO refresh-token retry: the product contract is "401 = login ulang".
///  * `extra: {'skipAuth': true}` opts a request out (Google exchange).
final class DioClient {
  DioClient({
    required SessionManager sessionManager,
    String? baseUrl,
    Dio? dio,
    this.onUnauthorized,
  }) : _sessionManager = sessionManager {
    final resolvedBase = _normalizeBaseUrl(baseUrl ?? Env.baseUrl);
    _dio =
        dio ??
        Dio(
          BaseOptions(
            baseUrl: resolvedBase,
            connectTimeout: Env.connectTimeout,
            receiveTimeout: Env.receiveTimeout,
            headers: const {
              Headers.acceptHeader: 'application/json',
              Headers.contentTypeHeader: 'application/json',
            },
          ),
        );

    // Tests inject a Dio with a fake adapter: never swap its baseUrl.
    if (dio == null) _dio.options.baseUrl = resolvedBase;

    _dio.interceptors.add(
      AuthInterceptor(sessionManager: _sessionManager, onUnauthorized: onUnauthorized),
    );
    if (kDebugMode) {
      _dio.interceptors.add(_SafeDebugLogInterceptor());
    }
  }

  final SessionManager _sessionManager;
  late final Dio _dio;

  /// Hook fired after a 401 wipe (analytics / navigation side effects).
  /// The session stream already drives the login gate, so this is optional.
  final void Function()? onUnauthorized;

  Dio get dio => _dio;
  SessionManager get sessionManager => _sessionManager;

  static String _normalizeBaseUrl(String url) {
    final trimmed = url.trim();
    return trimmed.endsWith('/') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
  }
}

/// Bearer-token injection + 401 session wipe.
final class AuthInterceptor extends Interceptor {
  AuthInterceptor({required SessionManager sessionManager, this.onUnauthorized})
    : _sessionManager = sessionManager;

  /// `Options(extra: {AuthInterceptor.skipAuthExtra: true})` skips the
  /// Authorization header AND the 401 wipe (used by `/api/auth/google`).
  static const skipAuthExtra = 'skipAuth';

  final SessionManager _sessionManager;
  final void Function()? onUnauthorized;

  bool _skipped(RequestOptions options) => options.extra[skipAuthExtra] == true;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_skipped(options)) {
      final token = await _sessionManager.getToken();
      if (token != null) {
        options.headers[Headers.authorizationHeader] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final status = err.response?.statusCode;
    if (status == 401 && !_skipped(err.requestOptions)) {
      // Server rejected the token: the local session is dead. Wipe it —
      // the SessionGate listening to SessionManager.stream immediately
      // routes to Google login, even if this request was a background sync.
      await _sessionManager.clearSession(reason: 'unauthorized_401');
      onUnauthorized?.call();
    }
    handler.next(err);
  }
}

/// Debug-only one-line logs. Headers/bodies are never printed:
/// Authorization tokens and id_tokens must not reach logcat.
final class _SafeDebugLogInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    debugPrint('[dio] → ${options.method} ${options.uri.path}');
    handler.next(options);
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    debugPrint('[dio] ← ${response.statusCode} ${response.requestOptions.uri.path}');
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    debugPrint('[dio] ✕ ${err.response?.statusCode ?? err.type.name} ${err.requestOptions.uri.path}');
    handler.next(err);
  }
}
