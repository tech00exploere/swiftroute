import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/features/auth/auth_controller.dart';
import 'package:swiftroute/features/auth/role_controller.dart';

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  AppRole _selectedRole = AppRole.customer;

  Future<void> _quickDemoLogin(AppRole role) async {
    final success = await ref.read(authProvider.notifier).login(
          role == AppRole.customer ? 'priyanshu@swiftroute.app' : 'rajesh.courier@swiftroute.app',
          'password123',
          role,
        );

    if (mounted && success) {
      if (role == AppRole.customer) {
        context.go('/customer');
      } else {
        context.go('/courier');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const brandBlue = Color(0xFF1D4ED8);
    const bgSoft = Color(0xFFF1F5F9);
    final authState = ref.watch(authProvider);

    return Scaffold(
      backgroundColor: bgSoft,
      body: Center(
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
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 12),
                  // Top Hero Brand Card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.18),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.asset(
                                  'assets/images/logo.png',
                                  height: 30,
                                  fit: BoxFit.contain,
                                  errorBuilder: (context, error, stackTrace) {
                                    return const Text('SwiftRoute', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.5), overflow: TextOverflow.ellipsis);
                                  },
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text('Live Dispatch ⚡', style: TextStyle(color: Color(0xFF38BDF8), fontSize: 11, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Text('Hyperlocal Logistics & Live Fleet Dispatch', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        const Text('Fast, verified hyperlocal deliveries across your city.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Upfront Role Selector Pill (Customer vs Courier Partner)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Flexible(
                        child: Text('Choose Role:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)), overflow: TextOverflow.ellipsis),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        children: [
                          ChoiceChip(
                            key: const Key('welcome_role_customer'),
                            label: const Text('Customer', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            selected: _selectedRole == AppRole.customer,
                            selectedColor: brandBlue.withValues(alpha: 0.15),
                            onSelected: (val) => setState(() => _selectedRole = AppRole.customer),
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            key: const Key('welcome_role_courier'),
                            label: const Text('Courier', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            selected: _selectedRole == AppRole.courier,
                            selectedColor: const Color(0xFF059669).withValues(alpha: 0.15),
                            onSelected: (val) => setState(() => _selectedRole = AppRole.courier),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // City Logistics Banner Asset
                  ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Stack(
                      alignment: Alignment.bottomLeft,
                      children: [
                        Image.asset(
                          'assets/images/homepagesw.png',
                          width: double.infinity,
                          height: 180,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return Image.asset(
                              'assets/images/homepage.png',
                              width: double.infinity,
                              height: 180,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) {
                                return Container(
                                  width: double.infinity,
                                  height: 160,
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                  ),
                                  child: const Center(
                                    child: Icon(Icons.alt_route_rounded, color: Color(0xFF38BDF8), size: 48),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                const Color(0xFF0F172A).withValues(alpha: 0.8),
                              ],
                            ),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.shield_outlined, color: Color(0xFF38BDF8), size: 16),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'GPS-tracked fleet · Instant & Scheduled Deliveries',
                                  style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // TWO PRIMARY OPTIONS: LOGIN & CREATE ACCOUNT
                  const Text('Get Started with SwiftRoute', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A))),
                  const SizedBox(height: 14),

                  // Option 1 — Log In (Primary Filled Button #1D4ED8)
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      key: const Key('welcome_login_btn'),
                      onPressed: () => context.go('/login'),
                      icon: const Icon(Icons.login_rounded),
                      label: const Text('Log In to SwiftRoute', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: brandBlue,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Option 2 — Create Account (Secondary Outlined Button #059669)
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: OutlinedButton.icon(
                      key: const Key('welcome_signup_btn'),
                      onPressed: () => context.go('/login'),
                      icon: const Icon(Icons.person_add_alt_1_rounded),
                      label: const Text('Create New Account', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF059669),
                        side: const BorderSide(color: Color(0xFF059669), width: 1.5),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Option 3 — Google OAuth Sign In
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: authState.isLoading
                          ? null
                          : () async {
                              final role = ref.read(roleProvider);
                              final ok = await ref.read(authProvider.notifier).loginWithGoogle(role);
                              if (!mounted) return;
                              if (ok) {
                                final updatedRole = ref.read(authProvider).role;
                                if (updatedRole == AppRole.courier) {
                                  context.go('/courier');
                                } else {
                                  context.go('/customer');
                                }
                              }
                            },
                      icon: Image.network(
                        'https://upload.wikimedia.org/wikipedia/commons/5/53/Google_%22G%22_Logo.svg',
                        height: 20,
                        errorBuilder: (_, __, ___) => const Icon(Icons.g_mobiledata_rounded, color: Colors.blue, size: 24),
                      ),
                      label: const Text('Continue with Google', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Quick Demo One-Tap Sign In Pill
                  const Text('Quick 1-Tap Portfolio Demo Logins:', style: TextStyle(color: Color(0xFF64748B), fontSize: 11, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('quick_demo_customer_btn'),
                          onPressed: authState.isLoading ? null : () => _quickDemoLogin(AppRole.customer),
                          icon: const Icon(Icons.person_outline, size: 16),
                          label: const Text('Customer Demo', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: brandBlue,
                            side: BorderSide(color: brandBlue.withValues(alpha: 0.3)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('quick_demo_courier_btn'),
                          onPressed: authState.isLoading ? null : () => _quickDemoLogin(AppRole.courier),
                          icon: const Icon(Icons.directions_bike_outlined, size: 16),
                          label: const Text('Courier Demo', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF059669),
                            side: BorderSide(color: const Color(0xFF059669).withValues(alpha: 0.3)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Porter Fleet Features Preview
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      children: [
                        _buildFeatureRow(Icons.two_wheeler_rounded, const Color(0xFF2563EB), '2-Wheeler Instant Bike', 'Docs & small items delivered in 15 mins'),
                        const Divider(height: 16, color: Color(0xFFF1F5F9)),
                        _buildFeatureRow(Icons.local_shipping_rounded, const Color(0xFF059669), 'Trucks & Commercial Tempo', 'Heavy goods up to 750 kg'),
                        const Divider(height: 16, color: Color(0xFFF1F5F9)),
                        _buildFeatureRow(Icons.inventory_2_rounded, const Color(0xFFD97706), 'Packers & Movers', 'House & office relocation services'),
                      ],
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

  Widget _buildFeatureRow(IconData icon, Color color, String title, String desc) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A))),
              const SizedBox(height: 2),
              Text(desc, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
            ],
          ),
        ),
      ],
    );
  }
}
