import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/core/database/seeds/default_seed.dart';
import 'package:repbite/core/providers/app_providers.dart';
import 'package:repbite/core/session/session_manager.dart';
import 'package:repbite/features/auth/presentation/login_screen.dart';
import 'package:repbite/features/home/presentation/screens/main_shell.dart';

/// Root gate: decides Login vs MainShell from the sliding 7-day session.
///
///  * Startup: `SessionManager.checkOnStartup()` (wipes + login when the
///    app was idle > 7 days — even offline; otherwise slides `last_active_at`
///    and enters the app without network).
///  * `AppLifecycleState.resumed`: same check, then a background sync.
///  * HTTP 401 anywhere: `DioClient` wipes the session → this gate
///    rebuilds straight into [LoginScreen]. No manual navigation needed.
final class SessionGate extends ConsumerStatefulWidget {
  const SessionGate({super.key});

  @override
  ConsumerState<SessionGate> createState() => _SessionGateState();
}

final class _SessionGateState extends ConsumerState<SessionGate>
    with WidgetsBindingObserver {
  bool _checkingSession = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkAndSync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_checkAndSync());
    }
  }

  Future<void> _checkAndSync() async {
    if (_checkingSession) return;
    _checkingSession = true;
    try {
      final session = ref.read(sessionManagerProvider);
      final result = await session.checkOnStartup();
      if (!result.isAuthenticated || !mounted) return;

      if (kDebugMode) {
        await seedSampleDataIfEmpty(ref.read(appDatabaseProvider));
      }
      // Ensure the singleton daily-target row exists before first sync/UI.
      await ref.read(dailyTargetDaoProvider).ensureTarget();
      unawaited(ref.read(syncServiceProvider).syncNow(trigger: 'session_gate'));
    } finally {
      _checkingSession = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionAsync = ref.watch(sessionStateProvider);

    return sessionAsync.when(
      data: (session) => switch (session.status) {
        SessionStatus.unknown => const _Splash(),
        SessionStatus.authenticated => const MainShell(),
        SessionStatus.unauthenticated => LoginScreen(reason: session.reason),
      },
      loading: () => const _Splash(),
      error: (error, _) => _Splash(
        message: 'Gagal membaca sesi lokal.\n$error',
        onRetry: () => ref.read(sessionManagerProvider).checkOnStartup(),
      ),
    );
  }
}

final class _Splash extends StatelessWidget {
  const _Splash({this.message, this.onRetry});

  final String? message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/images/logo.png',
                width: 176,
                semanticLabel: 'RepBite',
              ),
              const SizedBox(height: 24),
              const CircularProgressIndicator(),
              if (message != null) ...[
                const SizedBox(height: 16),
                Text(message!, textAlign: TextAlign.center),
                if (onRetry != null) ...[
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: onRetry, child: const Text('Coba lagi')),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
