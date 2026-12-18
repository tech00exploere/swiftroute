import 'package:flutter/material.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/core/websocket/ws_manager.dart';

/// Constrains forms and feeds on wide desktop/web viewports while staying edge-to-edge on phones.
class ResponsivePageContainer extends StatelessWidget {
  const ResponsivePageContainer({
    super.key,
    required this.child,
    this.maxWidth = AppTheme.maxContentWidth,
    this.padding = const EdgeInsets.all(AppTheme.spaceMd),
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Padding(
            padding: padding,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Subtle logistics-themed banner shown whenever the live WebSocket telemetry channel is reconnecting.
class ConnectionStatusBanner extends StatelessWidget {
  const ConnectionStatusBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final ws = WebSocketManager();
    return StreamBuilder<bool>(
      stream: ws.connectionState,
      initialData: ws.isConnected,
      builder: (context, snapshot) {
        final connected = snapshot.data ?? false;
        if (connected) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppTheme.statusSearchingBg,
            border: Border(
              bottom: BorderSide(color: AppTheme.warmAmber.withValues(alpha: 0.45)),
            ),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTheme.statusSearchingText,
                ),
              ),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Reconnecting to live dispatch channel...',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.statusSearchingText,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Reusable, high-contrast empty state card for deliveries, radar offers, and wallet history.
class EmptyStateCard extends StatelessWidget {
  const EmptyStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppTheme.spaceLg),
      decoration: BoxDecoration(
        color: AppTheme.cardWhite,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.borderSubtle),
        boxShadow: const [AppTheme.cardShadow],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              color: AppTheme.softSurface,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 32, color: AppTheme.obsidianslate),
          ),
          const SizedBox(height: 12),
          Text(title, style: AppTheme.headingMd, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(subtitle, style: AppTheme.caption, textAlign: TextAlign.center),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: onAction,
                icon: Icon(actionIcon ?? Icons.arrow_forward_rounded, size: 18),
                label: Text(actionLabel!),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Animated skeleton placeholder card for loading states.
class SkeletonCard extends StatefulWidget {
  const SkeletonCard({super.key, this.height = 112});

  final double height;

  @override
  State<SkeletonCard> createState() => _SkeletonCardState();
}

class _SkeletonCardState extends State<SkeletonCard> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final alpha = 0.45 + (_controller.value * 0.4);
        return Container(
          height: widget.height,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(AppTheme.spaceMd),
          decoration: BoxDecoration(
            color: AppTheme.cardWhite,
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            border: Border.all(color: AppTheme.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 130,
                    height: 14,
                    decoration: BoxDecoration(
                      color: AppTheme.borderSubtle.withValues(alpha: alpha),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  Container(
                    width: 64,
                    height: 18,
                    decoration: BoxDecoration(
                      color: AppTheme.borderSubtle.withValues(alpha: alpha),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ],
              ),
              Container(
                width: double.infinity,
                height: 12,
                decoration: BoxDecoration(
                  color: AppTheme.softSurface.withValues(alpha: alpha),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              Container(
                width: 200,
                height: 12,
                decoration: BoxDecoration(
                  color: AppTheme.softSurface.withValues(alpha: alpha),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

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
        backgroundColor: AppTheme.obsidianslate,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        ),
      ),
      child: isLoading
          ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20),
                  const SizedBox(width: 8),
                ],
                Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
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
    Color bg = AppTheme.statusSearchingBg;
    Color fg = AppTheme.statusSearchingText;
    if (status == 'DELIVERED') {
      bg = AppTheme.statusDeliveredBg;
      fg = AppTheme.statusDeliveredText;
    } else if (status == 'CANCELLED' || status == 'EXPIRED') {
      bg = AppTheme.statusErrorBg;
      fg = AppTheme.statusErrorText;
    } else if (status == 'ASSIGNED' || status == 'PICKED_UP' || status == 'IN_TRANSIT') {
      bg = AppTheme.statusTransitBg;
      fg = AppTheme.statusTransitText;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        status.replaceAll('_', ' '),
        style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: 11),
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
    final bg = isSynced && pendingCount == 0 ? AppTheme.statusDeliveredBg : AppTheme.statusSearchingBg;
    final fg = isSynced && pendingCount == 0 ? AppTheme.statusDeliveredText : AppTheme.statusSearchingText;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isSynced && pendingCount == 0 ? Icons.cloud_done_rounded : Icons.cloud_sync_rounded,
            size: 16,
            color: fg,
          ),
          const SizedBox(width: 6),
          Text(
            isSynced && pendingCount == 0 ? 'Synced' : '$pendingCount Queued',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
