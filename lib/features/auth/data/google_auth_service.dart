import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:repbite/core/config/env.dart';
import 'package:repbite/core/error/failures.dart';

/// Thin wrapper around `google_sign_in` (v6 API, pinned in pubspec).
///
/// Only job: get a Google `idToken` (or fail typed) and sign out.
/// Exchanging the token with the VPS is [AuthRepository]'s job, which
/// keeps this class trivially replaceable in tests.
final class GoogleAuthService {
  GoogleAuthService({GoogleSignIn? googleSignIn})
      : _googleSignIn = googleSignIn ??
            GoogleSignIn(
              // Web (GIS): clientId selects the Web OAuth client; the
              // `<meta name="google-signin-client_id">` tag is only a
              // fallback when this is null. serverClientId MUST stay null
              // on web — google_sign_in_web asserts it in initWithParams,
              // which crashes every debug web login before any popup.
              clientId:
                  kIsWeb && Env.isValidGoogleWebClientId(Env.googleWebClientId)
                      ? Env.googleWebClientId
                      : null,
              // Mobile: the Golang backend verifies the idToken audience
              // against this Web client ID. clientId is ignored on
              // Android, serverClientId is the supported knob there.
              serverClientId:
                  !kIsWeb && Env.isValidGoogleWebClientId(Env.googleWebClientId)
                      ? Env.googleWebClientId
                      : null,
            );

  final GoogleSignIn _googleSignIn;

  /// Account changes from the plugin. On web this emits when the GIS
  /// renderButton credential returns — the programmatic `signIn()`
  /// popup is deprecated there and yields no idToken.
  Stream<GoogleSignInAccount?> get onCurrentUserChanged =>
      _googleSignIn.onCurrentUserChanged;

  /// Interactive sign-in → Google `idToken` (mobile picker path).
  ///
  /// Throws [AuthFailure] when the user cancels the picker, when Google
  /// returns no idToken (misconfigured client ID / scopes), or on any
  /// platform exception (already mapped — callers never see raw errors).
  Future<String> signInAndGetIdToken() async {
    final GoogleSignInAccount? account;
    try {
      account = await _googleSignIn.signIn();
    } catch (e) {
      if (kDebugMode) debugPrint('[auth] Google signIn() failed: $e');
      throw AuthFailure('Login Google gagal.', e);
    }
    if (account == null) {
      throw const AuthFailure('Login Google dibatalkan.');
    }
    return idTokenFromAccount(account);
  }

  /// Extracts the idToken from an already-authenticated account (web
  /// GIS-button credential path via [onCurrentUserChanged]).
  Future<String> idTokenFromAccount(GoogleSignInAccount account) async {
    try {
      final auth = await account.authentication;
      final idToken = auth.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AuthFailure(
          'Google tidak mengembalikan id_token. Periksa konfigurasi client ID.',
        );
      }
      return idToken;
    } on AuthFailure {
      rethrow;
    } catch (e) {
      if (kDebugMode) debugPrint('[auth] idTokenFromAccount failed: $e');
      throw AuthFailure('Login Google gagal.', e);
    }
  }

  /// Best-effort Google sign-out. Local session wiping happens in
  /// [AuthRepository.logout] BEFORE this is called, so a failure here
  /// can never strand the user in a half-logged-in state.
  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {
      // Intentionally swallowed: local logout already succeeded.
    }
  }
}
