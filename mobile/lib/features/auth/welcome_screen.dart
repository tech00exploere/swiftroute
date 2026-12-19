import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/core/theme/components.dart';
import 'package:swiftroute/core/theme/theme_provider.dart';
import 'package:swiftroute/features/auth/auth_controller.dart';
import 'package:swiftroute/features/auth/google_sign_in_button.dart';
import 'package:swiftroute/features/auth/role_controller.dart';

class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  AppRole _selectedRole = AppRole.customer;

  Future<void> _handleGoogleSignIn() async {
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
    } else {
      final err = ref.read(authProvider).error ?? 'Google Sign-In failed.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: AppTheme.errorRed),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final isDark = ref.watch(themeModeProvider) == ThemeMode.dark;
    final p = context.palette;
    final width = MediaQuery.sizeOf(context).width;
    final isWideDesktop = width >= AppTheme.splitAuthBreakpoint;

    if (isWideDesktop) {
      return Scaffold(
        backgroundColor: p.canvas,
        body: Row(
          children: [
            // Left Showcase Column (Midnight Navy + Ambient Glow + Brand Showcase)
            Expanded(
              flex: 11,
              child: _DesktopBrandShowcase(
                p: p,
                subtitle: 'Fast, verified hyperlocal deliveries across your city with real-time GPS tracking and instant UPI escrow.',
              ),
            ),

            // Right Auth Column
            Expanded(
              flex: 10,
              child: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IconButton(
                            tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
                            onPressed: () {
                              ref.read(themeModeProvider.notifier).state =
                                  isDark ? ThemeMode.light : ThemeMode.dark;
                            },
                            icon: Icon(
                              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 20),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Container(
                              padding: const EdgeInsets.all(28),
                              decoration: BoxDecoration(
                                color: p.surface,
                                borderRadius: BorderRadius.circular(AppTheme.radiusXl),
                                border: Border.all(color: p.border),
                                boxShadow: isDark ? const [] : const [AppTheme.elevatedShadow],
                              ),
                              child: _buildAuthActionColumn(context, p, authState),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Mobile & Narrow Tablet Stacked Layout
    return Scaffold(
      backgroundColor: p.canvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Full-Width Broad Hero Brand Card (stretches edge-to-edge flush with cards below)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [p.heroStart, p.heroEnd],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                      boxShadow: isDark ? const [] : const [AppTheme.elevatedShadow],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              const SwiftRouteWordmark(logoSize: 28, fontSize: 18),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    LivePulseDot(color: AppTheme.skyAccent, size: 6),
                                    SizedBox(width: 6),
                                    Text(
                                      'Live Dispatch',
                                      style: TextStyle(color: AppTheme.skyAccent, fontSize: 11, fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        const Text(
                          'Hyperlocal Logistics & Live Fleet Dispatch',
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Fast, verified hyperlocal deliveries across your city.',
                          style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                        ),
                        const SizedBox(height: 14),
                        InkWell(
                          onTap: () => context.go('/intro'),
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.play_circle_outline_rounded, color: AppTheme.accentOrangeLight, size: 15),
                                SizedBox(width: 6),
                                Text(
                                  'Replay Intro Video',
                                  style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Elevated Auth Actions Card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: p.border),
                      boxShadow: isDark ? const [] : const [AppTheme.cardShadow],
                    ),
                    child: _buildAuthActionColumn(context, p, authState),
                  ),
                  const SizedBox(height: 20),

                  // Fleet Capabilities Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: p.border),
                      boxShadow: isDark ? const [] : const [AppTheme.cardShadow],
                    ),
                    child: Column(
                      children: [
                        _buildFeatureRow(context, Icons.two_wheeler_rounded, p.brandPrimary, '2-Wheeler Instant Bike', 'Docs & small items delivered in 15 mins'),
                        Divider(height: 18, color: p.border),
                        _buildFeatureRow(context, Icons.local_shipping_rounded, p.telemetryBlue, 'Trucks & Commercial Tempo', 'Heavy goods up to 750 kg'),
                        Divider(height: 18, color: p.border),
                        _buildFeatureRow(context, Icons.inventory_2_rounded, p.success, 'Packers & Movers', 'House & office relocation services'),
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

  Widget _buildAuthActionColumn(BuildContext context, SwiftRoutePalette p, AuthState authState) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Get Started with SwiftRoute',
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontWeight: FontWeight.w800,
            fontSize: 18,
            color: p.textPrimary,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Choose your workspace role and sign in securely.',
          style: TextStyle(fontSize: 12.5, color: p.textSecondary),
        ),
        const SizedBox(height: 16),

        // Role Selector Pills (Customer vs Courier Partner)
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                'Choose Role',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: p.textPrimary),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    key: const Key('welcome_role_customer'),
                    label: Text(
                      'Customer',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _selectedRole == AppRole.customer ? p.brandPrimary : p.textSecondary,
                      ),
                    ),
                    selected: _selectedRole == AppRole.customer,
                    selectedColor: p.brandPrimary.withValues(alpha: 0.14),
                    side: BorderSide(
                      color: _selectedRole == AppRole.customer ? p.brandPrimary : p.border,
                    ),
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _selectedRole = AppRole.customer),
                  ),
                  ChoiceChip(
                    key: const Key('welcome_role_courier'),
                    label: Text(
                      'Courier',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _selectedRole == AppRole.courier ? p.telemetryBlue : p.textSecondary,
                      ),
                    ),
                    selected: _selectedRole == AppRole.courier,
                    selectedColor: p.telemetryBlue.withValues(alpha: 0.14),
                    side: BorderSide(
                      color: _selectedRole == AppRole.courier ? p.telemetryBlue : p.border,
                    ),
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _selectedRole = AppRole.courier),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Option 1 — Log In (Primary Signal Orange CTA)
        Container(
          width: double.infinity,
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            boxShadow: const [AppTheme.brandGlowShadow],
          ),
          child: ElevatedButton.icon(
            key: const Key('welcome_login_btn'),
            onPressed: () => context.go('/login'),
            icon: const Icon(Icons.login_rounded, size: 19),
            label: const Text('Log In to SwiftRoute', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            style: ElevatedButton.styleFrom(
              backgroundColor: p.brandPrimary,
              foregroundColor: p.onBrandPrimary,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Option 2 — Create Account (Crisp Secondary Outlined CTA)
        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton.icon(
            key: const Key('welcome_signup_btn'),
            onPressed: () => context.go('/login'),
            icon: Icon(Icons.person_add_alt_1_rounded, size: 19, color: p.textPrimary),
            label: Text(
              'Create New Account',
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: p.textPrimary),
            ),
            style: OutlinedButton.styleFrom(
              backgroundColor: p.subtleSurface.withValues(alpha: 0.45),
              side: BorderSide(color: p.border, width: 1.2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
            ),
          ),
        ),
        const SizedBox(height: 16),

        Row(
          children: [
            Expanded(child: Divider(color: p.border)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text('or continue with', style: TextStyle(fontSize: 11.5, color: p.textSubtle, fontWeight: FontWeight.w500)),
            ),
            Expanded(child: Divider(color: p.border)),
          ],
        ),
        const SizedBox(height: 16),

        // Option 3 — Google OAuth Sign In
        buildGoogleSignInButton(
          isLoading: authState.isLoading,
          onPressed: _handleGoogleSignIn,
        ),
      ],
    );
  }

  Widget _buildFeatureRow(BuildContext context, IconData icon, Color color, String title, String desc) {
    final p = context.palette;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(11)),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: p.textPrimary)),
              const SizedBox(height: 2),
              Text(desc, style: TextStyle(fontSize: 11.5, color: p.textSecondary)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Shared Midnight Navy desktop left showcase panel with ambient radial glow.
class _DesktopBrandShowcase extends StatelessWidget {
  const _DesktopBrandShowcase({
    required this.p,
    required this.subtitle,
  });

  final SwiftRoutePalette p;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [p.heroStart, p.heroEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Stack(
        children: [
          // Ambient Signal Orange glow top-left
          Positioned(
            top: -120,
            left: -80,
            child: Container(
              width: 340,
              height: 340,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppTheme.accentOrange.withValues(alpha: 0.22),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          // Ambient Route Azure glow bottom-right
          Positioned(
            bottom: -140,
            right: -60,
            child: Container(
              width: 380,
              height: 380,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppTheme.electricBlue.withValues(alpha: 0.26),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 36),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const SwiftRouteWordmark(logoSize: 34, fontSize: 22),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                LivePulseDot(color: AppTheme.skyAccent, size: 6),
                                SizedBox(width: 6),
                                Text(
                                  'Live Fleet Dispatch',
                                  style: TextStyle(color: AppTheme.skyAccent, fontSize: 11, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      const Text(
                        'Hyperlocal Logistics &\nLive Fleet Dispatch',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                          letterSpacing: -0.8,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        subtitle,
                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14, height: 1.5),
                      ),
                      const SizedBox(height: 22),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: SizedBox(
                          width: double.infinity,
                          height: 190,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.asset(
                                'assets/images/homepagesw.png',
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(color: AppTheme.slateSurface),
                              ),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      AppTheme.obsidianslate.withValues(alpha: 0.88),
                                    ],
                                  ),
                                ),
                              ),
                              Positioned(
                                right: 12,
                                top: 12,
                                child: InkWell(
                                  onTap: () => context.go('/intro'),
                                  borderRadius: BorderRadius.circular(999),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: AppTheme.obsidianslate.withValues(alpha: 0.72),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.play_arrow_rounded, color: AppTheme.accentOrangeLight, size: 15),
                                        SizedBox(width: 4),
                                        Text('Replay Intro', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const Positioned(
                                left: 16,
                                right: 16,
                                bottom: 12,
                                child: Row(
                                  children: [
                                    Icon(Icons.shield_outlined, color: AppTheme.skyAccent, size: 16),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'GPS-tracked fleet · Instant & Scheduled Deliveries',
                                        style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      const _ShowcaseFeatureTile(
                        icon: Icons.two_wheeler_rounded,
                        accent: AppTheme.accentOrangeLight,
                        title: '2-Wheeler Instant Bike',
                        subtitle: 'Docs & small parcels delivered across the city',
                      ),
                      const SizedBox(height: 10),
                      const _ShowcaseFeatureTile(
                        icon: Icons.local_shipping_rounded,
                        accent: AppTheme.skyAccent,
                        title: 'Trucks & Commercial Tempo',
                        subtitle: 'Verified multi-parcel fleet up to 750 kg',
                      ),
                      const SizedBox(height: 10),
                      const _ShowcaseFeatureTile(
                        icon: Icons.verified_user_rounded,
                        accent: AppTheme.emeraldLight,
                        title: 'Dual OTP & Escrow Ledger',
                        subtitle: 'HMAC-verified UPI payments & live OSRM routes',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShowcaseFeatureTile extends StatelessWidget {
  const _ShowcaseFeatureTile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: accent, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                Text(subtitle, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
