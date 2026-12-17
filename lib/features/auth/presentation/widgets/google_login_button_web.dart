import 'package:flutter/material.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:google_sign_in_web/google_sign_in_web.dart';

/// Web: the official GIS button. Clicking it returns a credential
/// through `GoogleSignIn.onCurrentUserChanged` (see LoginScreen) —
/// [onPressed] is unused here; [busy] swaps in a spinner while the
/// token exchange runs.
final class GoogleLoginButton extends StatelessWidget {
  const GoogleLoginButton({super.key, required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return const SizedBox(
        height: 48,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final button =
        (GoogleSignInPlatform.instance as GoogleSignInPlugin).renderButton();
    return SizedBox(height: 48, child: button);
  }
}
