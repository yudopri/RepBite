import 'package:flutter/material.dart';

/// Minimal Material 3 dark theme. Stage 3 screens consume this and may
/// refine tokens (spacing, typography) — keep colors here, not in widgets.
final class AppTheme {
  AppTheme._();

  static const _seed = Color(0xFFB7E04B); // gym "energy" lime on near-black

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: Brightness.dark,
    );
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: scheme.surface,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }
}
