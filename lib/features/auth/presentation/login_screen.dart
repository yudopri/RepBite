import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:repbite/core/config/env.dart';
import 'package:repbite/core/providers/app_providers.dart';
import 'package:repbite/features/auth/presentation/providers/auth_controller.dart';
import 'package:repbite/features/auth/presentation/widgets/google_login_button.dart';

/// Minimalist login: one button, per product spec.
/// Shown by SessionGate whenever there is no valid local session —
/// including after a 7-day expiry while fully offline.
final class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.reason});

  /// `expired_7_days` | `unauthorized_401` | `no_session` | …
  final String? reason;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

final class _LoginScreenState extends ConsumerState<LoginScreen> {
  StreamSubscription<GoogleSignInAccount?>? _webAccountSub;
  bool _webExchangeStarted = false;

  String? get _hint => switch (widget.reason) {
    'expired_7_days' =>
      'Sesi 7 hari berakhir. Masuk lagi untuk melanjutkan (data lokal tetap aman).',
    'unauthorized_401' => 'Sesi ditolak server. Silakan masuk dengan Google lagi.',
    _ => null,
  };

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      // Web: the GIS renderButton returns its credential here; the
      // programmatic signIn() popup yields no idToken on web.
      _webAccountSub = ref
          .read(googleAuthServiceProvider)
          .onCurrentUserChanged
          .listen(_onWebAccount, onError: (_) {});
    }
  }

  @override
  void dispose() {
    _webAccountSub?.cancel();
    super.dispose();
  }

  /// Web: GIS credential arrived — exchange it exactly once; a failed
  /// exchange (error state set) re-arms for the next button tap.
  void _onWebAccount(GoogleSignInAccount? account) {
    if (account == null || _webExchangeStarted || !mounted) return;
    _webExchangeStarted = true;
    unawaited(_exchangeWebAccount(account));
  }

  Future<void> _exchangeWebAccount(GoogleSignInAccount account) async {
    await ref.read(authControllerProvider.notifier).loginWithGoogleAccount(account);
    if (mounted && ref.read(authControllerProvider).error != null) {
      _webExchangeStarted = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final theme = Theme.of(context);

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(Icons.fitness_center, size: 72, color: theme.colorScheme.primary),
                const SizedBox(height: 16),
                Text(
                  'RepBite',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Catat latihan & makananmu — tetap bisa dipakai 100% offline, '
                  'tersinkron otomatis ke server pribadimu saat online.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                if (_hint != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _hint!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 32),
                GoogleLoginButton(
                  busy: auth.busy,
                  onPressed: () =>
                      ref.read(authControllerProvider.notifier).loginWithGoogle(),
                ),
                if (auth.error != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    auth.error!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
                if (!Env.isConfigured) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Dev: GOOGLE_WEB_CLIENT_ID belum di-set '
                    '(--dart-define saat flutter run).',
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
