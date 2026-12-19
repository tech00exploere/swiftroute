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
            color: AppTheme.isDark(context)
                ? AppTheme.accentOrange.withValues(alpha: 0.16)
                : AppTheme.statusSearchingBg,
            border: Border(
              bottom: BorderSide(color: AppTheme.accentOrange.withValues(alpha: 0.35)),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTheme.isDark(context) ? AppTheme.accentOrangeLight : AppTheme.statusSearchingText,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Reconnecting to live dispatch channel...',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.isDark(context) ? AppTheme.accentOrangeLight : AppTheme.statusSearchingText,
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
    final isDark = AppTheme.isDark(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppTheme.spaceLg),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(context),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.borderColor(context)),
        boxShadow: isDark ? const [] : const [AppTheme.cardShadow],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.subtleColor(context),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 32,
              color: isDark ? AppTheme.highContrastAmber : AppTheme.obsidianslate,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: AppTheme.headingMd.copyWith(color: AppTheme.titleColor(context)),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: AppTheme.caption.copyWith(color: AppTheme.mutedColor(context)),
            textAlign: TextAlign.center,
          ),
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

/// Smooth GPU-accelerated shimmer skeleton placeholder card for loading states.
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
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final baseColor = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final highlightColor = isDark ? const Color(0xFF334155) : const Color(0xFFF8FAFC);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final slide = -1.5 + (_controller.value * 3.0);
        return Container(
          height: widget.height,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(AppTheme.spaceMd),
          decoration: BoxDecoration(
            color: AppTheme.cardColor(context),
            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            border: Border.all(color: AppTheme.borderColor(context)),
          ),
          child: ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) {
              return LinearGradient(
                begin: Alignment(slide - 0.6, 0),
                end: Alignment(slide + 0.6, 0),
                colors: [baseColor, highlightColor, baseColor],
                stops: const [0.1, 0.5, 0.9],
              ).createShader(bounds);
            },
            child: child,
          ),
        );
      },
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
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              Container(
                width: 68,
                height: 20,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ],
          ),
          Container(
            width: double.infinity,
            height: 12,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          Container(
            width: 210,
            height: 12,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ],
      ),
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

/// Reusable SwiftRoute brand lockup matching logo.png (Midnight Navy + Signal Orange).
class SwiftRouteWordmark extends StatelessWidget {
  const SwiftRouteWordmark({super.key, this.logoSize = 28, this.fontSize = 18});

  final double logoSize;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (logoSize > 0) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.asset(
              'assets/images/logo.png',
              height: logoSize,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) {
                return Container(
                  width: logoSize,
                  height: logoSize,
                  decoration: BoxDecoration(
                    color: AppTheme.accentOrange,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.near_me_rounded, color: Colors.white, size: 17),
                );
              },
            ),
          ),
          const SizedBox(width: 10),
        ],
        RichText(
          text: TextSpan(
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontWeight: FontWeight.w800,
              fontSize: fontSize,
              letterSpacing: -0.5,
            ),
            children: const [
              TextSpan(text: 'Swift', style: TextStyle(color: Colors.white)),
              TextSpan(text: 'Route', style: TextStyle(color: AppTheme.accentOrange)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Smooth pulsing telemetry status dot for live dispatches and active deliveries.
class LivePulseDot extends StatefulWidget {
  const LivePulseDot({super.key, required this.color, this.size = 7});

  final Color color;
  final double size;

  @override
  State<LivePulseDot> createState() => _LivePulseDotState();
}

class _LivePulseDotState extends State<LivePulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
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
        final alpha = 0.35 + (_controller.value * 0.65);
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: widget.color.withValues(alpha: alpha),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.45 * _controller.value),
                blurRadius: 6,
                spreadRadius: 1,
              ),
            ],
          ),
        );
      },
    );
  }
}

class DeliveryStatusBadge extends StatelessWidget {
  const DeliveryStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    Color bg = isDark ? AppTheme.accentOrange.withValues(alpha: 0.18) : AppTheme.statusSearchingBg;
    Color fg = isDark ? AppTheme.accentOrangeLight : AppTheme.statusSearchingText;
    bool isLive = status == 'SEARCHING' || status == 'ASSIGNED' || status == 'PICKED_UP' || status == 'IN_TRANSIT';

    if (status == 'DELIVERED') {
      bg = isDark ? AppTheme.emeraldLight.withValues(alpha: 0.18) : AppTheme.statusDeliveredBg;
      fg = isDark ? const Color(0xFF34D399) : AppTheme.statusDeliveredText;
    } else if (status == 'CANCELLED' || status == 'EXPIRED') {
      bg = isDark ? AppTheme.errorRed.withValues(alpha: 0.2) : AppTheme.statusErrorBg;
      fg = isDark ? const Color(0xFFFCA5A5) : AppTheme.statusErrorText;
    } else if (status == 'ASSIGNED' || status == 'PICKED_UP' || status == 'IN_TRANSIT') {
      bg = isDark ? AppTheme.electricBlue.withValues(alpha: 0.22) : AppTheme.statusTransitBg;
      fg = isDark ? AppTheme.skyAccent : AppTheme.statusTransitText;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: isDark ? 0.35 : 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLive) ...[
            LivePulseDot(color: fg, size: 6),
            const SizedBox(width: 6),
          ],
          Text(
            status.replaceAll('_', ' '),
            style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 10.5, letterSpacing: 0.25),
          ),
        ],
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
