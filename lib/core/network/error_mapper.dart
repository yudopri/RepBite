import 'package:dio/dio.dart';
import 'package:repbite/core/error/failures.dart';

/// Maps a [DioException] to the typed [AppFailure] hierarchy so services
/// and UI never pattern-match raw Dio/DioExceptionType values.
AppFailure mapDioException(DioException e) {
  final status = e.response?.statusCode;
  if (status == 401) {
    return UnauthorizedFailure('Sesi berakhir (401). Silakan masuk dengan Google lagi.', e);
  }

  final type = e.type;
  if (type == DioExceptionType.connectionTimeout ||
      type == DioExceptionType.sendTimeout ||
      type == DioExceptionType.receiveTimeout ||
      type == DioExceptionType.connectionError) {
    return NetworkFailure('Tidak dapat menjangkau server. Coba lagi saat online.', e);
  }

  if (type == DioExceptionType.cancel) {
    return const SyncFailure('Permintaan dibatalkan.');
  }

  if (status != null && status >= 500) {
    // Surface the server's human `message` when present (e.g. "Layanan
    // analisis AI sedang tidak tersedia…") so the UI shows the real
    // reason — but never the machine `error` code, which stays internal.
    final data = e.response?.data;
    final serverMessage = data is Map ? data['message'] : null;
    return SyncFailure(
      serverMessage is String && serverMessage.isNotEmpty
          ? serverMessage
          : 'Server bermasalah (HTTP $status). Data lokal tetap aman.',
      e,
    );
  }
  if (status != null && status >= 400) {
    return SyncFailure(
      serverErrorMessage(
        e.response?.data,
        'Permintaan ditolak server (HTTP $status).',
      ),
      e,
    );
  }
  return SyncFailure('Terjadi kesalahan jaringan.', e);
}

/// Human-readable server message. The deployed Golang API returns
/// `{"error": "<code>", "message": "<human>"}` (e.g. `invalid_token`),
/// so `message` wins; `error`/`detail` are fallbacks for the legacy
/// `{"error": "<human>"}` shape still used by tests/dev stubs.
String serverErrorMessage(Object? data, String fallback) {
  if (data is Map) {
    final msg = data['message'] ?? data['error'] ?? data['detail'];
    if (msg is String && msg.isNotEmpty) return msg;
  }
  return fallback;
}
