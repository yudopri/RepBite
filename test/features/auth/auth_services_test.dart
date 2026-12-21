import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mocktail/mocktail.dart';
import 'package:repbite/core/error/failures.dart';
import 'package:repbite/core/network/dio_client.dart';
import 'package:repbite/core/session/session_manager.dart';
import 'package:repbite/core/storage/secure_storage_service.dart';
import 'package:repbite/features/auth/data/auth_repository.dart';
import 'package:repbite/features/auth/data/google_auth_service.dart';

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

final class FakeAdapter implements HttpClientAdapter {
  FakeAdapter({required this.statusCode, required this.body});

  final int statusCode;
  final Object body;
  RequestOptions? captured;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    captured = options;
    return ResponseBody.fromString(
      jsonEncode(body),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class MockGoogleSignIn extends Mock implements GoogleSignIn {}

class MockGoogleAccount extends Mock implements GoogleSignInAccount {}

class MockGoogleAuth extends Mock implements GoogleSignInAuthentication {}

/// GoogleAuthService backed by a mocked plugin: [idToken] null simulates
/// a Google response without an id token; [cancelled] simulates the
/// user dismissing the picker.
GoogleAuthService googleService({String? idToken, bool cancelled = false}) {
  final signIn = MockGoogleSignIn();
  final account = MockGoogleAccount();
  final auth = MockGoogleAuth();
  when(() => auth.idToken).thenReturn(idToken);
  when(() => auth.accessToken).thenReturn(null);
  when(() => account.authentication).thenAnswer((_) async => auth);
  when(signIn.signIn).thenAnswer((_) async => cancelled ? null : account);
  return GoogleAuthService(googleSignIn: signIn);
}

void main() {
  late FakeSecureStorage storage;
  late SessionManager session;

  setUp(() {
    storage = FakeSecureStorage();
    session = SessionManager(storage);
  });

  tearDown(() => session.dispose());

  AuthRepository repoWith(FakeAdapter adapter, {String? idToken = 'google-id-token'}) {
    final dio = Dio(BaseOptions(baseUrl: 'https://vps.test'));
    dio.httpClientAdapter = adapter;
    return AuthRepository(
      googleAuthService: googleService(idToken: idToken),
      dioClient: DioClient(sessionManager: session, dio: dio),
      sessionManager: session,
    );
  }

  group('GoogleAuthService', () {
    test('cancelled picker → AuthFailure', () async {
      final service = googleService(cancelled: true);
      await expectLater(service.signInAndGetIdToken(), throwsA(isA<AuthFailure>()));
    });

    test('missing idToken → AuthFailure', () async {
      final service = googleService(idToken: null);
      await expectLater(service.signInAndGetIdToken(), throwsA(isA<AuthFailure>()));
    });

    test('happy path returns the idToken', () async {
      expect(await googleService(idToken: 'tok-1').signInAndGetIdToken(), 'tok-1');
    });
  });

  group('AuthRepository.loginWithGoogle', () {
    test('exchanges token without stale Authorization, persists session', () async {
      await session.saveSession(token: 'stale', userId: 'old');
      final adapter = FakeAdapter(
        statusCode: 200,
        body: {
          'session_token': 'fresh-vps-token',
          'user': {'id': 'user-7', 'email': 'a@b.c'},
        },
      );

      final result = await repoWith(adapter).loginWithGoogle();

      expect(result.sessionToken, 'fresh-vps-token');
      expect(adapter.captured?.headers.containsKey('Authorization'), isFalse);
      expect(await session.getToken(), 'fresh-vps-token');
      expect(session.current.userId, 'user-7');
    });

    test('deployed backend shape without user still persists the session', () async {
      final adapter = FakeAdapter(
        statusCode: 200,
        body: {
          'session_token': 'fresh-vps-token',
          'expires_at': '2026-12-28T10:00:00Z',
        },
      );

      final result = await repoWith(adapter).loginWithGoogle();

      expect(result.sessionToken, 'fresh-vps-token');
      expect(result.user, isNull);
      expect(await session.getToken(), 'fresh-vps-token');
      expect(session.current.isAuthenticated, isTrue);
    });

    test('VPS 403 whitelist error surfaces the server message', () async {
      final adapter = FakeAdapter(statusCode: 403, body: {
        'error': 'email_not_allowed',
        'message': 'Email Google ini tidak diizinkan masuk.',
      });

      await expectLater(
        repoWith(adapter).loginWithGoogle(),
        throwsA(
          isA<SyncFailure>().having(
            (e) => e.message,
            'message',
            contains('tidak diizinkan'),
          ),
        ),
      );
      expect(await session.getToken(), isNull);
    });

    test('VPS 401 on Google token → AuthFailure, existing session untouched', () async {
      await session.saveSession(token: 'keep-me', userId: 'user-1');
      // Deployed BE shape: error = machine code, message = human text.
      final adapter = FakeAdapter(statusCode: 401, body: {
        'error': 'invalid_token',
        'message': 'Google ID token tidak valid atau sudah kedaluwarsa.',
      });

      await expectLater(
        repoWith(adapter).loginWithGoogle(),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.message,
            'message',
            contains('Google ID token tidak valid'),
          ),
        ),
      );
      expect(await session.getToken(), 'keep-me');
    });

    test('VPS 500 → SyncFailure via error mapper', () async {
      final adapter = FakeAdapter(statusCode: 500, body: {'error': 'boom'});
      await expectLater(
        repoWith(adapter).loginWithGoogle(),
        throwsA(isA<SyncFailure>()),
      );
      expect(await session.getToken(), isNull);
    });

    test('loginWithIdToken exchanges directly (web credential path)', () async {
      final adapter = FakeAdapter(
        statusCode: 200,
        body: {
          'session_token': 'web-vps-token',
          'user': {'id': 'user-9', 'email': 'w@b.c'},
        },
      );

      final result = await repoWith(adapter).loginWithIdToken('gis-credential-token');

      expect(result.sessionToken, 'web-vps-token');
      expect(adapter.captured?.headers.containsKey('Authorization'), isFalse);
      expect(
        (adapter.captured!.data as Map<String, dynamic>)['id_token'],
        'gis-credential-token',
      );
      expect(await session.getToken(), 'web-vps-token');
      expect(session.current.userId, 'user-9');
    });
  });

  group('AuthRepository.logout', () {
    test('wipes local session first (works offline)', () async {
      await session.saveSession(token: 'tok', userId: 'u1');
      final adapter = FakeAdapter(statusCode: 200, body: {});
      await repoWith(adapter).logout();
      expect(await session.getToken(), isNull);
      expect(session.current.reason, 'logged_out');
      expect(adapter.captured, isNull, reason: 'logout must not hit the network');
    });
  });
}
