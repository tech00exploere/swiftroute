import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/core/network/dio_client.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/core/theme/components.dart';
import 'package:swiftroute/core/theme/theme_provider.dart';
import 'package:swiftroute/core/websocket/ws_manager.dart';
import 'package:swiftroute/features/auth/auth_controller.dart';
import 'package:swiftroute/features/auth/role_controller.dart';
import 'package:swiftroute/features/customer_flow/privacy_security_screen.dart';
import 'package:swiftroute/features/support/support_screen.dart';

class CustomerProfileScreen extends ConsumerStatefulWidget {
  const CustomerProfileScreen({super.key});

  @override
  ConsumerState<CustomerProfileScreen> createState() => _CustomerProfileScreenState();
}

class _CustomerProfileScreenState extends ConsumerState<CustomerProfileScreen> {
  StreamSubscription? _wsSub;
  int _totalTrips = 0;
  int _coins = 0;
  int _walletBalancePaise = 0;

  @override
  void initState() {
    super.initState();
    _fetchProfileStats();
    _initWebSocket();
  }

  void _initWebSocket() {
    final ws = WebSocketManager();
    _wsSub = ws.messages.listen((msg) {
      final type = msg['type'] as String?;
      if (type == 'wallet_updated' ||
          type == 'order_assigned' ||
          type == 'delivery_completed' ||
          type == 'order_status_changed') {
        _fetchProfileStats();
      }
    });
  }

  Future<void> _fetchProfileStats() async {
    final auth = ref.read(authProvider);
    if (!auth.isAuthenticated) {
      if (mounted) {
        setState(() {
          _totalTrips = 0;
          _coins = 0;
          _walletBalancePaise = 0;
        });
      }
      return;
    }
    try {
      final dio = ref.read(dioClientProvider).dio;

      // 1. Fetch live wallet balance
      final walletResp = await dio.get('/wallet/balance');
      if (walletResp.statusCode == 200 && walletResp.data['wallet_balance_paise'] != null) {
        if (mounted) {
          setState(() {
            _walletBalancePaise = (walletResp.data['wallet_balance_paise'] as num).toInt();
          });
        }
      }

      // 2. Fetch live orders count
      final ordersResp = await dio.get('/orders');
      if (ordersResp.statusCode == 200 && ordersResp.data['orders'] != null) {
        final List orders = ordersResp.data['orders'];
        if (mounted) {
          setState(() {
            _totalTrips = orders.length;
            _coins = _totalTrips * 20; // 20 coins per order
          });
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authProvider, (prev, next) {
      if (prev?.userId != next.userId || prev?.role != next.role || prev?.token != next.token) {
        _fetchProfileStats();
      }
    });

    final authState = ref.watch(authProvider);
    final currentRole = authState.isAuthenticated ? authState.role : ref.watch(roleProvider);
    final themeMode = ref.watch(themeModeProvider);
    final isDark = themeMode == ThemeMode.dark;

    final fallbackName = authState.email.isNotEmpty
        ? authState.email.split('@').first
        : (currentRole == AppRole.customer ? 'SwiftRoute Customer' : 'SwiftRoute Courier');
    final userName = authState.name.isNotEmpty ? authState.name : fallbackName;
    final userPhone = authState.email.isNotEmpty ? authState.email : 'Signed in account';

    return ColoredBox(
      color: AppTheme.canvasColor(context),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        child: ResponsivePageContainer(
          padding: const EdgeInsets.fromLTRB(AppTheme.spaceMd, AppTheme.spaceMd, AppTheme.spaceMd, 96),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            // Sub-Header Title
            Row(
              children: [
                Text('Profile & Settings', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppTheme.titleColor(context))),
              ],
            ),
            const SizedBox(height: 12),

            // 1. Refined Avatar Hero Card & 3-Column Quick Stats
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.cardColor(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.borderColor(context)),
                      boxShadow: isDark ? const [] : const [AppTheme.cardShadow],
                    ),
                    child: Column(
                      children: [
                        Stack(
                          alignment: Alignment.bottomRight,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: context.palette.brandPrimary, width: 2.5),
                              ),
                              child: CircleAvatar(
                                radius: 36,
                                backgroundColor: AppTheme.obsidianslate,
                                child: Text(
                                  userName.isNotEmpty ? userName[0].toUpperCase() : 'U',
                                  style: const TextStyle(fontSize: 28, color: Colors.white, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.all(5),
                              decoration: const BoxDecoration(color: AppTheme.obsidianslate, shape: BoxShape.circle),
                              child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 12),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          userName,
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.titleColor(context)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$userPhone • verified',
                          style: TextStyle(color: AppTheme.mutedColor(context), fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppTheme.statusDeliveredBg,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.verified, color: AppTheme.statusDeliveredText, size: 14),
                              const SizedBox(width: 4),
                              Text(
                                currentRole == AppRole.customer ? 'Verified Member' : 'Verified Partner (4.9 ★)',
                                style: const TextStyle(color: AppTheme.statusDeliveredText, fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                        Divider(height: 24, color: AppTheme.borderColor(context)),

                        // Dynamic 3-Column Quick Stats Bar with Clean Vertical Dividers
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _buildStatItem(context, 'Total Trips', '$_totalTrips', () => context.go('/customer/deliveries')),
                            Container(width: 1, height: 28, color: AppTheme.borderColor(context)),
                            _buildStatItem(context, 'Coins', '$_coins 🪙', () {}),
                            Container(width: 1, height: 28, color: AppTheme.borderColor(context)),
                            _buildStatItem(context, 'Wallet', '₹${(_walletBalancePaise / 100).toStringAsFixed(0)}', () => context.go('/wallet')),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2. Courier Partner Mode Card with Inset Surface
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.cardColor(context),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppTheme.borderColor(context)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.obsidianslate,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            currentRole == AppRole.customer ? Icons.delivery_dining_rounded : Icons.person_rounded,
                            color: AppTheme.highContrastAmber,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                currentRole == AppRole.customer ? 'Drive & Earn with SwiftRoute' : 'Switch to Customer View',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.titleColor(context)),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                currentRole == AppRole.customer ? 'Switch to Courier Partner mode for live dispatches' : 'Return to parcel booking & live tracking',
                                style: TextStyle(color: AppTheme.mutedColor(context), fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: currentRole == AppRole.courier,
                          activeThumbColor: Colors.white,
                          activeTrackColor: context.palette.brandPrimary,
                          onChanged: (!authState.canSwitchToCourier && currentRole == AppRole.customer) || authState.isLoading
                              ? null
                              : (val) async {
                                  final nextRole = val ? AppRole.courier : AppRole.customer;
                                  final ok = await ref.read(authProvider.notifier).switchRole(nextRole);
                                  if (!context.mounted) return;
                                  if (!ok) {
                                    final err = ref.read(authProvider).error ?? 'Account is not authorized for Courier mode.';
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(err), backgroundColor: Colors.red),
                                    );
                                    return;
                                  }
                                  if (val) {
                                    context.go('/courier');
                                  } else {
                                    context.go('/customer');
                                  }
                                },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2b. Material 3 Dark Mode Switch Card
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppTheme.cardColor(context),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppTheme.borderColor(context)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isDark ? AppTheme.highContrastAmber.withValues(alpha: 0.16) : AppTheme.subtleColor(context),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                            color: isDark ? AppTheme.highContrastAmber : AppTheme.obsidianslate,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Dark Mode',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.titleColor(context)),
                              ),
                              Text(
                                isDark ? 'Material 3 slate theme active' : 'Switch to low-glare dark interface',
                                style: TextStyle(color: AppTheme.mutedColor(context), fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: isDark,
                          activeThumbColor: Colors.white,
                          activeTrackColor: context.palette.brandPrimary,
                          onChanged: (val) {
                            ref.read(themeModeProvider.notifier).state = val ? ThemeMode.dark : ThemeMode.light;
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 3. Grouped Settings Section 1: Account & Payments
                  Text('Account & Payments', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.titleColor(context))),
                  const SizedBox(height: 10),
                  Material(
                    color: AppTheme.cardColor(context),
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppTheme.borderColor(context)),
                        boxShadow: isDark ? const [] : const [AppTheme.cardShadow],
                      ),
                      child: Column(
                        children: [
                          _buildSettingRow(
                            context,
                            icon: Icons.location_on_outlined,
                            iconBg: const Color(0xFFDCFCE7),
                            iconColor: const Color(0xFF059669),
                            title: 'Saved Addresses',
                            subtitle: 'Manage pickup & drop-off addresses',
                            onTap: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Search and select live addresses from the Home booking screen.')),
                              );
                            },
                          ),
                          Divider(height: 1, color: AppTheme.borderColor(context)),
                          _buildSettingRow(
                            context,
                            icon: Icons.account_balance_wallet_outlined,
                            iconBg: const Color(0xFFDBEAFE),
                            iconColor: AppTheme.obsidianslate,
                            title: 'Payment Methods & UPI',
                            subtitle: 'Live UPI Ready • Escrow Protected',
                            onTap: () => context.go('/wallet'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Grouped Settings Section 2: Support & Security
                  Text('Support & Security', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.titleColor(context))),
                  const SizedBox(height: 10),
                  Material(
                    color: AppTheme.cardColor(context),
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppTheme.borderColor(context)),
                        boxShadow: isDark ? const [] : const [AppTheme.cardShadow],
                      ),
                      child: Column(
                        children: [
                          _buildSettingRow(
                            context,
                            icon: Icons.headset_mic_outlined,
                            iconBg: const Color(0xFFFEF3C7),
                            iconColor: const Color(0xFFD97706),
                            title: 'Help & Support Center',
                            subtitle: '24/7 AI Customer Care Assistance',
                            onTap: () {
                              Navigator.push(context, MaterialPageRoute(builder: (_) => const SupportScreen()));
                            },
                          ),
                          Divider(height: 1, color: AppTheme.borderColor(context)),
                          _buildSettingRow(
                            context,
                            icon: Icons.notifications_none_outlined,
                            iconBg: const Color(0xFFF3E8FF),
                            iconColor: const Color(0xFF9333EA),
                            title: 'Notification Preferences',
                            subtitle: 'Live tracking & order status alerts',
                            onTap: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Push notifications enabled for live delivery tracking.')),
                              );
                            },
                          ),
                          Divider(height: 1, color: AppTheme.borderColor(context)),
                          _buildSettingRow(
                            context,
                            icon: Icons.lock_outline,
                            iconBg: const Color(0xFFFFE4E6),
                            iconColor: const Color(0xFFE11D48),
                            title: 'Privacy & Security',
                            subtitle: 'JWT session, telemetry & OTP security',
                            onTap: () {
                              Navigator.push(context, MaterialPageRoute(builder: (_) => const PrivacySecurityScreen()));
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // 4. Refined Sign Out Button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton.icon(
                      key: const Key('logout_button'),
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Log Out'),
                            content: const Text('Are you sure you want to log out of SwiftRoute?'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                              ElevatedButton(
                                key: const Key('confirm_logout_btn'),
                                onPressed: () async {
                                  Navigator.pop(ctx);
                                  await ref.read(authProvider.notifier).logout();
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Logged out successfully.')),
                                  );
                                  try {
                                    context.go('/login');
                                  } catch (_) {}
                                },
                                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                                child: const Text('Log Out'),
                              ),
                            ],
                          ),
                        );
                      },
                      icon: const Icon(Icons.logout, color: Colors.red),
                      label: const Text('Log Out', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.red),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
  }

  Widget _buildStatItem(BuildContext context, String label, String value, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Column(
          children: [
            Text(value, style: AppTheme.currencyStyle(fontSize: 16, color: AppTheme.titleColor(context))),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: AppTheme.mutedColor(context), fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingRow(
    BuildContext context, {
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.titleColor(context))),
      subtitle: Text(subtitle, style: TextStyle(color: AppTheme.mutedColor(context), fontSize: 11)),
      trailing: Icon(Icons.chevron_right_rounded, color: AppTheme.mutedColor(context)),
      onTap: onTap,
    );
  }
}
