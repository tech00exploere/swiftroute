import 'package:flutter/material.dart';
import 'package:swiftroute/core/theme/app_theme.dart';

/// Mobile/Desktop custom Google Sign-In button.
Widget buildGoogleSignInButton({
  required VoidCallback? onPressed,
  required bool isLoading,
}) {
  return Builder(
    builder: (context) {
      final p = context.palette;
      return SizedBox(
        width: double.infinity,
        height: 50,
        child: OutlinedButton.icon(
          onPressed: isLoading ? null : onPressed,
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
    },
  );
}
