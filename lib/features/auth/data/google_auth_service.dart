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
    : _googleSignIn =
          googleSignIn ??
          GoogleSignIn(
            // The Golang backend verifies the idToken audience against
            // this Web client ID.
            serverClientId: Env.googleWebClientId.isEmpty ? null : Env.googleWebClientId,
          );

  final GoogleSignIn _googleSignIn;

  /// Interactive sign-in → Google `idToken`.
  ///
  /// Throws [AuthFailure] when the user cancels the picker, when Google
  /// returns no idToken (misconfigured client ID / scopes), or on any
  /// platform exception (already mapped — callers never see raw errors).
  Future<String> signInAndGetIdToken() async {
    try {
      final account = await _googleSignIn.signIn();
      if (account == null) {
        throw const AuthFailure('Login Google dibatalkan.');
      }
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
