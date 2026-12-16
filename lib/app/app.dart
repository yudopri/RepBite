import 'package:flutter/material.dart';
import 'package:repbite/core/constants/app_constants.dart';
import 'package:repbite/shared/theme/app_theme.dart';

/// Root widget. Stage 2 replaces [home] with the session gate:
/// `SessionManager.checkOnStartup()` → Login (expired/none) or MainShell
/// (sliding 7-day session, works offline). The router is added then too.
class RepBiteApp extends StatelessWidget {
  const RepBiteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: const _StageOneHome(),
    );
  }
}

class _StageOneHome extends StatelessWidget {
  const _StageOneHome();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'RepBite — Tahap 1 selesai\nStruktur proyek & skema Drift aktif.\n'
            'Login Google + SessionManager menyusul di Tahap 2.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
