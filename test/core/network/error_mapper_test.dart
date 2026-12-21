import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repbite/core/error/failures.dart';
import 'package:repbite/core/network/error_mapper.dart';

DioException _badResponse(int status, Object? data) {
  final options = RequestOptions(path: '/test');
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: options, statusCode: status, data: data),
  );
}

void main() {
  group('mapDioException', () {
    test('403 surfaces the server message', () {
      final failure = mapDioException(
        _badResponse(403, {
          'error': 'email_not_allowed',
          'message': 'Email Google ini tidak diizinkan masuk.',
        }),
      );
      expect(failure, isA<SyncFailure>());
      expect(failure.message, 'Email Google ini tidak diizinkan masuk.');
    });

    test('400 surfaces the server message', () {
      final failure = mapDioException(
        _badResponse(400, {
          'error': 'invalid_request',
          'message': 'Field id_token wajib diisi.',
        }),
      );
      expect(failure.message, 'Field id_token wajib diisi.');
    });

    test('4xx without a server message falls back to a generic text', () {
      final failure = mapDioException(_badResponse(403, ''));
      expect(failure.message, 'Permintaan ditolak server (HTTP 403).');
    });

    test('5xx keeps the safe local-data message', () {
      final failure = mapDioException(_badResponse(500, {'error': 'boom'}));
      expect(
        failure.message,
        'Server bermasalah (HTTP 500). Data lokal tetap aman.',
      );
    });
  });
}
