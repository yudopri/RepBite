import 'package:flutter/material.dart';
import 'package:repbite/app/session_gate.dart';
import 'package:repbite/core/constants/app_constants.dart';
import 'package:repbite/shared/theme/app_theme.dart';

/// Root widget. [SessionGate] routes between login and the authenticated
/// Home / Workout / Nutrition shell using the sliding 7-day session.
final class RepBiteApp extends StatelessWidget {
  const RepBiteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: const SessionGate(),
    );
  }
}
