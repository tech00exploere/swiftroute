import 'package:flutter/material.dart';
// ignore: depend_on_referenced_packages
import 'package:google_sign_in_web/web_only.dart' as web;
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/features/auth/auth_controller.dart';

/// Web Google Identity Services button with safe fallback rendering.
Widget buildGoogleSignInButton({
  required VoidCallback? onPressed,
  required bool isLoading,
}) {
  if (isLoading) {
    return const SizedBox(
      height: 50,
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
    final p = context.palette;
    final canRenderWebButton = AuthNotifier.googleWebClientId.isNotEmpty &&
        AuthNotifier.isGoogleWebInitialized &&
        !_renderFailed;

    if (canRenderWebButton) {
      try {
        return SizedBox(
          width: double.infinity,
          height: 50,
          child: Center(
            child: web.renderButton(
              configuration: web.GSIButtonConfiguration(
                theme: AppTheme.isDark(context)
                    ? web.GSIButtonTheme.filledBlack
                    : web.GSIButtonTheme.outline,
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
      height: 50,
      child: OutlinedButton.icon(
        onPressed: widget.onPressed,
        icon: Icon(Icons.g_mobiledata_rounded, color: p.telemetryBlue, size: 26),
        label: Text(
          'Continue with Google',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: p.textPrimary),
        ),
        style: OutlinedButton.styleFrom(
          backgroundColor: p.surface,
          side: BorderSide(color: p.border, width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
        ),
      ),
    );
  }
}
