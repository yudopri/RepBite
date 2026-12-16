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
  const AuthExchangeResult({required this.sessionToken, required this.user});

  final String sessionToken;
  final AuthUser user;

  /// Accepts flat `{session_token, user:{...}}` and the tolerant variants
  /// `{token|access_token, user}`. Throws [AuthFailure] on malformed bodies
  /// instead of persisting a half-session.
  factory AuthExchangeResult.fromJson(Map<String, dynamic> json) {
    final token = json['session_token'] ?? json['token'] ?? json['access_token'];
    if (token is! String || token.isEmpty) {
      throw const AuthFailure('Server tidak mengembalikan session_token.');
    }
    final userJson = json['user'];
    if (userJson is! Map<String, dynamic>) {
      throw const AuthFailure('Respons login server tidak berisi data user.');
    }
    return AuthExchangeResult(sessionToken: token, user: AuthUser.fromJson(userJson));
  }
}
