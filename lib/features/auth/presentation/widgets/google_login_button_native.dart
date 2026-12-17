import 'package:flutter/material.dart';

/// Mobile: the custom filled button that drives the interactive
/// Google picker via [onPressed].
final class GoogleLoginButton extends StatelessWidget {
  const GoogleLoginButton({super.key, required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: busy ? null : onPressed,
      icon: busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.login),
      label: const Text('Continue with Google'),
    );
  }
}
