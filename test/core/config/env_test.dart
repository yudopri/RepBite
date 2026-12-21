import 'package:flutter_test/flutter_test.dart';
import 'package:repbite/core/config/env.dart';

const _validId =
    '123456789012-abcdefghijklmnopqrstuvwxyz123456.apps.googleusercontent.com';

void main() {
  group('Env.cleanClientId', () {
    test('leaves a clean client ID unchanged', () {
      expect(Env.cleanClientId(_validId), _validId);
    });

    test('strips a trailing // comment a hand-edited .env may carry', () {
      expect(Env.cleanClientId('$_validId // mobile'), _validId);
      expect(Env.cleanClientId('$_validId //web'), _validId);
    });

    test('strips a trailing # comment and surrounding whitespace', () {
      expect(Env.cleanClientId('  $_validId # web  '), _validId);
    });

    test('strips surrounding quotes', () {
      expect(Env.cleanClientId('"$_validId"'), _validId);
      expect(Env.cleanClientId("'$_validId'"), _validId);
    });

    test('empty / blank input stays empty', () {
      expect(Env.cleanClientId(''), '');
      expect(Env.cleanClientId('   '), '');
    });
  });

  group('Env.isValidGoogleWebClientId', () {
    test('accepts a real client ID shape', () {
      expect(Env.isValidGoogleWebClientId(_validId), isTrue);
    });

    test('rejects empty, suffix-only, and .env.example placeholder', () {
      expect(Env.isValidGoogleWebClientId(''), isFalse);
      expect(
        Env.isValidGoogleWebClientId('.apps.googleusercontent.com'),
        isFalse,
      );
      expect(
        Env.isValidGoogleWebClientId(
          'YOUR_WEB_CLIENT_ID.apps.googleusercontent.com',
        ),
        isFalse,
      );
    });
  });

  group('Env.cleanBaseUrl', () {
    test('strips trailing slash and trailing comment text', () {
      expect(
        Env.cleanBaseUrl('https://api.example.com/'),
        'https://api.example.com',
      );
      expect(
        Env.cleanBaseUrl('https://api.example.com # prod'),
        'https://api.example.com',
      );
    });
  });
}
