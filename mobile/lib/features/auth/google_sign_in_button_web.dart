import 'package:flutter/material.dart';
// ignore: depend_on_referenced_packages
import 'package:google_sign_in_web/web_only.dart' as web;
import 'package:swiftroute/features/auth/auth_controller.dart';

/// Web Google Identity Services button with safe fallback rendering.
Widget buildGoogleSignInButton({
  required VoidCallback? onPressed,
  required bool isLoading,
}) {
  if (isLoading) {
    return const SizedBox(
      height: 48,
      child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
    );
  }

  return SafeGoogleSignInWebButton(onPressed: onPressed);
}

class SafeGoogleSignInWebButton extends StatefulWidget {
  final VoidCallback? onPressed;

  const SafeGoogleSignInWebButton({super.key, this.onPressed});

  @override
  State<SafeGoogleSignInWebButton> createState() => _SafeGoogleSignInWebButtonState();
}

class _SafeGoogleSignInWebButtonState extends State<SafeGoogleSignInWebButton> {
  bool _renderFailed = false;

  @override
  Widget build(BuildContext context) {
    final canRenderWebButton = AuthNotifier.googleWebClientId.isNotEmpty &&
        AuthNotifier.isGoogleWebInitialized &&
        !_renderFailed;

    if (canRenderWebButton) {
      try {
        return SizedBox(
          width: double.infinity,
          height: 48,
          child: Center(
            child: web.renderButton(
              configuration: web.GSIButtonConfiguration(
                theme: web.GSIButtonTheme.outline,
                size: web.GSIButtonSize.large,
                text: web.GSIButtonText.continueWith,
                shape: web.GSIButtonShape.pill,
              ),
            ),
          ),
        );
      } catch (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _renderFailed = true);
        });
      }
    }

    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: widget.onPressed,
        icon: const Icon(Icons.g_mobiledata_rounded, color: Color(0xFF1D4ED8), size: 24),
        label: const Text(
          'Continue with Google',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
        ),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Color(0xFFCBD5E1)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }
}
