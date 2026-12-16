import 'package:flutter_test/flutter_test.dart';
import 'package:repbite/core/error/failures.dart';
import 'package:repbite/features/auth/data/auth_models.dart';

void main() {
  group('AuthExchangeResult.fromJson', () {
    test('parses canonical VPS shape', () {
      final r = AuthExchangeResult.fromJson({
        'session_token': 'sess-1',
        'user': {'id': 'u1', 'email': 'a@b.c', 'name': 'A', 'picture_url': 'https://x/y.png'},
      });
      expect(r.sessionToken, 'sess-1');
      expect(r.user.id, 'u1');
      expect(r.user.pictureUrl, 'https://x/y.png');
    });

    test('accepts token/access_token aliases', () {
      final r = AuthExchangeResult.fromJson({
        'access_token': 'sess-2',
        'user': {'user_id': 'u2'},
      });
      expect(r.sessionToken, 'sess-2');
      expect(r.user.id, 'u2');
    });

    test('missing token → AuthFailure (nothing persisted half-way)', () {
      expect(
        () => AuthExchangeResult.fromJson({'user': {'id': 'u1'}}),
        throwsA(isA<AuthFailure>()),
      );
    });

    test('missing user → AuthFailure', () {
      expect(
        () => AuthExchangeResult.fromJson({'session_token': 't'}),
        throwsA(isA<AuthFailure>()),
      );
    });
  });
}
