import 'package:flutter/material.dart';

/// Fallback for platforms without a GIS/native login button.
final class GoogleLoginButton extends StatelessWidget {
  const GoogleLoginButton({super.key, required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.login),
      label: const Text('Continue with Google'),
    );
  }
}
