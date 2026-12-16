import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repbite/core/network/dio_client.dart';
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

/// Captures the outgoing request and replies with a canned status/body.
final class FakeAdapter implements HttpClientAdapter {
  FakeAdapter({required this.statusCode, this.body = '{}'});

  final int statusCode;
  final String body;
  RequestOptions? captured;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    captured = options;
    return ResponseBody.fromString(
      body,
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late FakeSecureStorage storage;
  late SessionManager session;

  setUp(() async {
    storage = FakeSecureStorage();
    session = SessionManager(storage);
    await session.saveSession(token: 'vps-token-123', userId: 'user-1');
  });

  tearDown(() => session.dispose());

  DioClient clientWith(FakeAdapter adapter) {
    final dio = Dio(BaseOptions(baseUrl: 'https://vps.test'));
    dio.httpClientAdapter = adapter;
    return DioClient(sessionManager: session, dio: dio);
  }

  test('injects Authorization Bearer from session', () async {
    final adapter = FakeAdapter(statusCode: 200, body: '{"ok":true}');
    final client = clientWith(adapter);

    final res = await client.dio.get('/api/sync/pull');
    expect(res.statusCode, 200);
    expect(adapter.captured?.headers[Headers.authorizationHeader], 'Bearer vps-token-123');
  });

  test('skipAuth omits header and never wipes session on 401', () async {
    final adapter = FakeAdapter(statusCode: 401, body: '{"error":"bad id_token"}');
    final client = clientWith(adapter);

    await expectLater(
      client.dio.post(
        '/api/auth/google',
        data: {'id_token': 'x'},
        options: Options(extra: {AuthInterceptor.skipAuthExtra: true}),
      ),
      throwsA(isA<DioException>()),
    );
    expect(adapter.captured?.headers.containsKey(Headers.authorizationHeader), isFalse);
    expect(await session.getToken(), 'vps-token-123', reason: 'skipAuth 401 must not wipe');
  });

  test('401 on authenticated request wipes session, fires callback, surfaces error', () async {
    var unauthorizedCalls = 0;
    final adapter = FakeAdapter(statusCode: 401, body: '{"error":"expired"}');
    final dio = Dio(BaseOptions(baseUrl: 'https://vps.test'));
    dio.httpClientAdapter = adapter;
    final client = DioClient(
      sessionManager: session,
      dio: dio,
      onUnauthorized: () => unauthorizedCalls++,
    );

    await expectLater(
      client.dio.get('/api/sync/pull'),
      throwsA(
        isA<DioException>().having((e) => e.response?.statusCode, 'status', 401),
      ),
    );
    expect(unauthorizedCalls, 1);
    expect(await session.getToken(), isNull);
    expect(session.current.reason, 'unauthorized_401');
  });

  test('200 body round-trips as JSON', () async {
    final adapter = FakeAdapter(statusCode: 200, body: jsonEncode({'a': 1}));
    final client = clientWith(adapter);
    final res = await client.dio.get('/ping');
    expect(res.data, {'a': 1});
  });
}
