import 'package:flutter/material.dart';
// ignore: depend_on_referenced_packages
import 'package:google_sign_in_web/web_only.dart' as web;

/// Web Google Identity Services button (does not call authenticate() from a custom button).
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
}
