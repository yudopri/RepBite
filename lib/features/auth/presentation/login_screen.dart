import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/core/config/env.dart';
import 'package:repbite/features/auth/presentation/providers/auth_controller.dart';

/// Minimalist login: one button, per product spec.
/// Shown by SessionGate whenever there is no valid local session —
/// including after a 7-day expiry while fully offline.
final class LoginScreen extends ConsumerWidget {
  const LoginScreen({super.key, this.reason});

  /// `expired_7_days` | `unauthorized_401` | `no_session` | …
  final String? reason;

  String? get _hint => switch (reason) {
    'expired_7_days' => 'Sesi 7 hari berakhir. Masuk lagi untuk melanjutkan (data lokal tetap aman).',
    'unauthorized_401' => 'Sesi ditolak server. Silakan masuk dengan Google lagi.',
    _ => null,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                FilledButton.icon(
                  onPressed: auth.busy
                      ? null
                      : () => ref.read(authControllerProvider.notifier).loginWithGoogle(),
                  icon: auth.busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.login),
                  label: const Text('Continue with Google'),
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
