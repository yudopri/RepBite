import 'package:repbite/core/error/failures.dart';

/// User profile returned by the VPS after a successful Google exchange.
final class AuthUser {
  const AuthUser({required this.id, this.email, this.name, this.pictureUrl});

  final String id;
  final String? email;
  final String? name;
  final String? pictureUrl;

  /// Tolerant parsing: accepts `id`/`user_id`, `picture_url`/`avatar_url`.
  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final id = json['id'] ?? json['user_id'] ?? json['sub'];
    if (id is! String || id.isEmpty) {
      throw const AuthFailure('Respons login server tidak berisi user id.');
    }
    return AuthUser(
      id: id,
      email: json['email'] as String?,
      name: json['name'] as String?,
      pictureUrl: (json['picture_url'] ?? json['avatar_url'] ?? json['picture']) as String?,
    );
  }

  @override
  String toString() => 'AuthUser($id, $email)';
}

/// Result of `POST /api/auth/google`.
final class AuthExchangeResult {
  const AuthExchangeResult({required this.sessionToken, this.user});

  final String sessionToken;

  /// Optional profile echoed by the VPS. The deployed Go backend returns
  /// only `{session_token, expires_at}`, so login must still succeed
  /// without it (a session token is all sync/auth needs).
  final AuthUser? user;

  /// Accepts flat `{session_token, user:{...}}`, the tolerant variants
  /// `{token|access_token, user}`, and the deployed backend shape
  /// `{session_token, expires_at}` with no `user`. Throws [AuthFailure]
  /// only when the token is missing or `user` is present but malformed.
  factory AuthExchangeResult.fromJson(Map<String, dynamic> json) {
    final token = json['session_token'] ?? json['token'] ?? json['access_token'];
    if (token is! String || token.isEmpty) {
      throw const AuthFailure('Server tidak mengembalikan session_token.');
    }
    final userJson = json['user'];
    if (userJson == null) {
      final userId = json['user_id'];
      final user = userId is String && userId.isNotEmpty
          ? AuthUser(id: userId, email: json['email'] as String?)
          : null;
      return AuthExchangeResult(sessionToken: token, user: user);
    }
    if (userJson is! Map<String, dynamic>) {
      throw const AuthFailure('Respons login server tidak berisi data user.');
    }
    return AuthExchangeResult(sessionToken: token, user: AuthUser.fromJson(userJson));
  }
}
