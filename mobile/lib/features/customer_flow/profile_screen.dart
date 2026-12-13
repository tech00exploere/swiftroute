import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/features/auth/auth_controller.dart';
import 'package:swiftroute/features/auth/role_controller.dart';
import 'package:swiftroute/features/support/support_screen.dart';

class CustomerProfileScreen extends ConsumerWidget {
  const CustomerProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const brandBlue = Color(0xFF1D4ED8);
    const bgSoft = Color(0xFFF1F5F9);
    final currentRole = ref.watch(roleProvider);

    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 440),
        decoration: BoxDecoration(
          color: bgSoft,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Scaffold(
            backgroundColor: bgSoft,
            appBar: AppBar(
              title: const Text('Profile & Settings', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF0F172A))),
              backgroundColor: Colors.white,
              elevation: 0,
            ),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Humanized Profile Hero Card & 3-Column Quick Stats
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Stack(
                          alignment: Alignment.bottomRight,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: [Color(0xFF3B82F6), brandBlue],
                                ),
                              ),
                              child: const CircleAvatar(
                                radius: 36,
                                backgroundColor: Color(0xFF0F172A),
                                child: Text('P', style: TextStyle(fontSize: 28, color: Colors.white, fontWeight: FontWeight.bold)),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(color: brandBlue, shape: BoxShape.circle),
                              child: const Icon(Icons.camera_alt, color: Colors.white, size: 14),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          currentRole == AppRole.customer ? 'Priyanshu Sharma' : 'Rajesh Kumar',
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          currentRole == AppRole.customer ? '+91 98765 43210 · priyanshu@swiftroute.app' : '+91 91234 56789 · Vehicle: KA-01-HQ-8821',
                          style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCFCE7),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.verified, color: Color(0xFF059669), size: 14),
                              const SizedBox(width: 4),
                              Text(
                                currentRole == AppRole.customer ? 'Verified Member' : 'Verified Partner (4.9 ★)',
                                style: const TextStyle(color: Color(0xFF059669), fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 24, color: Color(0xFFF1F5F9)),

                        // 3-Column Quick Stats Bar
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _buildStatItem(context, 'Total Trips', '14', () => context.go('/customer/deliveries')),
                            Container(width: 1, height: 28, color: const Color(0xFFE2E8F0)),
                            _buildStatItem(context, 'Coins', '280 🪙', () {}),
                            Container(width: 1, height: 28, color: const Color(0xFFE2E8F0)),
                            _buildStatItem(context, 'Wallet', '₹450', () => context.go('/wallet')),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 2. Courier Partner Mode Switcher Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: brandBlue,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            currentRole == AppRole.customer ? Icons.delivery_dining : Icons.person,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                currentRole == AppRole.customer ? 'Drive & Earn with SwiftRoute' : 'Switch to Customer View',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF1E3A8A)),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                currentRole == AppRole.customer ? 'Switch to Courier Partner mode to accept live dispatches' : 'Return to customer parcel booking & live tracking',
                                style: const TextStyle(color: Color(0xFF3B82F6), fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: currentRole == AppRole.courier,
                          activeThumbColor: brandBlue,
                          onChanged: (val) {
                            ref.read(roleProvider.notifier).toggleRole();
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
                  const SizedBox(height: 20),

                  // 3. Grouped Settings Section 1: Account & Payments
                  const Text('Account & Payments', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A))),
                  const SizedBox(height: 10),
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        children: [
                          _buildSettingRow(
                            context,
                            icon: Icons.location_on_outlined,
                            iconBg: const Color(0xFFDCFCE7),
                            iconColor: const Color(0xFF059669),
                            title: 'Saved Addresses',
                            subtitle: 'Central Hub, Indiranagar & 2 saved',
                            onTap: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Saved addresses: Central Hub, Indiranagar, Whitefield')),
                              );
                            },
                          ),
                          const Divider(height: 1, color: Color(0xFFF1F5F9)),
                          _buildSettingRow(
                            context,
                            icon: Icons.account_balance_wallet_outlined,
                            iconBg: const Color(0xFFDBEAFE),
                            iconColor: brandBlue,
                            title: 'Payment Methods & UPI',
                            subtitle: 'priyanshu@okaxis · Primary',
                            onTap: () => context.go('/wallet'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Grouped Settings Section 2: Support & Security
                  const Text('Support & Security', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A))),
                  const SizedBox(height: 10),
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        children: [
                          _buildSettingRow(
                            context,
                            icon: Icons.headset_mic_outlined,
                            iconBg: const Color(0xFFFEF3C7),
                            iconColor: const Color(0xFFD97706),
                            title: 'Help & Support Center',
                            subtitle: '24/7 live order assistance & FAQs',
                            onTap: () {
                              Navigator.push(context, MaterialPageRoute(builder: (_) => const SupportScreen()));
                            },
                          ),
                          const Divider(height: 1, color: Color(0xFFF1F5F9)),
                          _buildSettingRow(
                            context,
                            icon: Icons.notifications_none_outlined,
                            iconBg: const Color(0xFFF3E8FF),
                            iconColor: const Color(0xFF9333EA),
                            title: 'Notification Preferences',
                            subtitle: 'Live tracking & promo alerts',
                            onTap: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Push notifications enabled for live delivery tracking.')),
                              );
                            },
                          ),
                          const Divider(height: 1, color: Color(0xFFF1F5F9)),
                          _buildSettingRow(
                            context,
                            icon: Icons.lock_outline,
                            iconBg: const Color(0xFFFFE4E6),
                            iconColor: const Color(0xFFE11D48),
                            title: 'Privacy & Security',
                            subtitle: 'JWT session & OTP delivery lock',
                            onTap: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Security: Active HS256 JWT session & 4-digit OTP lock enabled.')),
                              );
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
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  ref.read(authProvider.notifier).logout();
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
        ),
      ),
    );
  }

  Widget _buildStatItem(BuildContext context, String label, String value, VoidCallback onTap) {
    const brandBlue = Color(0xFF1D4ED8);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Column(
          children: [
            Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: brandBlue)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(color: Color(0xFF64748B), fontSize: 11)),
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
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A))),
      subtitle: Text(subtitle, style: const TextStyle(color: Color(0xFF64748B), fontSize: 11)),
      trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
      onTap: onTap,
    );
  }
}
