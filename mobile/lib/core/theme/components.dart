import 'package:flutter/material.dart';
import 'package:swiftroute/core/theme/app_theme.dart';

class SwiftRouteAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SwiftRouteAppBar({
    super.key,
    required this.title,
    this.actions,
    this.showBack = true,
  });

  final String title;
  final List<Widget>? actions;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: Text(title),
      automaticallyImplyLeading: showBack,
      backgroundColor: AppTheme.deepCharcoal,
      foregroundColor: Colors.white,
      elevation: 0,
      actions: actions,
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.onPressed,
    required this.label,
    this.isLoading = false,
    this.icon,
  });

  final VoidCallback? onPressed;
  final String label;
  final bool isLoading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: isLoading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: AppTheme.deliveryOrange,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      child: isLoading
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20),
                  const SizedBox(width: 8),
                ],
                Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
    );
  }
}

class DeliveryStatusBadge extends StatelessWidget {
  const DeliveryStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    Color color = AppTheme.deliveryOrange;
    if (status == 'DELIVERED') color = AppTheme.successGreen;
    if (status == 'CANCELLED') color = AppTheme.errorRed;
    if (status == 'ASSIGNED' || status == 'IN_TRANSIT') color = Colors.blue;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        status.replaceAll('_', ' '),
        style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12),
      ),
    );
  }
}

class SyncStatusIndicator extends StatelessWidget {
  const SyncStatusIndicator({super.key, required this.isSynced, required this.pendingCount});

  final bool isSynced;
  final int pendingCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: isSynced && pendingCount == 0 ? AppTheme.successGreen.withOpacity(0.1) : Colors.orange.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isSynced && pendingCount == 0 ? AppTheme.successGreen : Colors.orange,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isSynced && pendingCount == 0 ? Icons.cloud_done : Icons.cloud_sync,
            size: 16,
            color: isSynced && pendingCount == 0 ? AppTheme.successGreen : Colors.orange,
          ),
          const SizedBox(width: 6),
          Text(
            isSynced && pendingCount == 0 ? 'Synced (Online)' : '$pendingCount Queued (Offline)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: isSynced && pendingCount == 0 ? AppTheme.successGreen : Colors.orange.shade800,
            ),
          ),
        ],
      ),
    );
  }
}
