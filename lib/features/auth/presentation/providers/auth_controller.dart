import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:repbite/core/error/failures.dart';
import 'package:repbite/core/providers/app_providers.dart';

/// UI state for the login/logout actions.
final class AuthUiState {
  const AuthUiState({this.busy = false, this.error});

  final bool busy;
  final String? error;

  AuthUiState copyWith({bool? busy, String? error, bool clearError = false}) {
    return AuthUiState(
      busy: busy ?? this.busy,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Drives Google login/logout from widgets.
///
/// Login success needs no navigation call: `SessionManager.saveSession`
/// emits `authenticated`, and the SessionGate swaps Login → MainShell.
/// A first sync is kicked off in the background (offline-safe report).
final class AuthController extends Notifier<AuthUiState> {
  @override
  AuthUiState build() => const AuthUiState();

  /// Mobile picker path (login screen button on non-web).
  Future<void> loginWithGoogle() =>
      _runLogin(() => ref.read(authRepositoryProvider).loginWithGoogle());

  /// Web path: account from the GIS button credential stream.
  Future<void> loginWithGoogleAccount(GoogleSignInAccount account) => _runLogin(
    () => ref.read(authRepositoryProvider).loginWithGoogleAccount(account),
  );

  /// Web path with an already-extracted idToken.
  Future<void> loginWithIdToken(String idToken) =>
      _runLogin(() => ref.read(authRepositoryProvider).loginWithIdToken(idToken));

  Future<void> _runLogin(Future<dynamic> Function() action) async {
    if (state.busy) return;
    state = state.copyWith(busy: true, clearError: true);
    try {
      await action();
      unawaited(ref.read(syncServiceProvider).syncNow(trigger: 'post_login'));
    } on AppFailure catch (e) {
      state = state.copyWith(error: e.message);
    } catch (_) {
      state = state.copyWith(error: 'Login gagal. Coba lagi.');
    } finally {
      state = state.copyWith(busy: false);
    }
  }

  Future<void> logout() async {
    if (state.busy) return;
    state = state.copyWith(busy: true, clearError: true);
    try {
      await ref.read(authRepositoryProvider).logout();
    } catch (_) {
      // Local wipe happens first inside logout(); the gate has already
      // routed to login even if Google sign-out hiccuped.
    } finally {
      state = state.copyWith(busy: false);
    }
  }
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthUiState>(AuthController.new);
