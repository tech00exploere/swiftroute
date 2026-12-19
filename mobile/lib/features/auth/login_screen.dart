import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/core/theme/components.dart';
import 'package:swiftroute/core/theme/theme_provider.dart';
import 'package:swiftroute/features/auth/auth_controller.dart';
import 'package:swiftroute/features/auth/google_sign_in_button.dart';
import 'package:swiftroute/features/auth/role_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({
    super.key,
    this.initialTab = 0,
    this.initialRole,
  });

  final int initialTab;
  final AppRole? initialRole;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  late int _activeTab; // 0: Login, 1: Create Account
  late AppRole _selectedRole;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
    _selectedRole = widget.initialRole ?? ref.read(roleProvider);
  }

  @override
  void didUpdateWidget(covariant LoginScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab) {
      _activeTab = widget.initialTab;
    }
    if (widget.initialRole != null && widget.initialRole != oldWidget.initialRole) {
      _selectedRole = widget.initialRole!;
    }
  }

  // Login Form Controllers
  final TextEditingController _loginEmailController = TextEditingController();
  final TextEditingController _loginPasswordController = TextEditingController();

  // Sign Up Form Controllers
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _signupEmailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _signupPasswordController = TextEditingController();

  @override
  void dispose() {
    _loginEmailController.dispose();
    _loginPasswordController.dispose();
    _nameController.dispose();
    _signupEmailController.dispose();
    _phoneController.dispose();
    _signupPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    final success = await ref.read(authProvider.notifier).login(
          _loginEmailController.text,
          _loginPasswordController.text,
          _selectedRole,
        );

    if (!mounted) return;
    if (success) {
      final returnedRole = ref.read(authProvider).role;
      if (returnedRole == AppRole.courier) {
        context.go('/courier');
      } else {
        context.go('/customer');
      }
    } else {
      final err = ref.read(authProvider).error ?? 'Invalid email or password.';
      final isCourierRoleMismatch = _selectedRole == AppRole.courier &&
          (err.toLowerCase().contains('customer') || err.toLowerCase().contains('not authorized'));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err),
          backgroundColor: AppTheme.errorRed,
          action: isCourierRoleMismatch
              ? SnackBarAction(
                  label: 'Sign In as Customer',
                  textColor: Colors.white,
                  onPressed: () {
                    setState(() => _selectedRole = AppRole.customer);
                    ref.read(roleProvider.notifier).setRole(AppRole.customer);
                    _handleLogin();
                  },
                )
              : null,
        ),
      );
    }
  }

  Future<void> _handleSignUp() async {
    if (_nameController.text.trim().isEmpty ||
        _signupEmailController.text.trim().isEmpty ||
        _signupPasswordController.text.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your name, email, and a password (min 6 characters).')),
      );
      return;
    }

    final success = await ref.read(authProvider.notifier).register(
          name: _nameController.text,
          email: _signupEmailController.text,
          phone: _phoneController.text,
          password: _signupPasswordController.text,
          selectedRole: _selectedRole,
        );

    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Account created successfully! Welcome to SwiftRoute, ${_nameController.text}.'),
          backgroundColor: AppTheme.successGreen,
        ),
      );
      final returnedRole = ref.read(authProvider).role;
      if (returnedRole == AppRole.courier) {
        context.go('/courier');
      } else {
        context.go('/customer');
      }
    } else {
      final err = ref.read(authProvider).error ?? 'Unable to create account.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: AppTheme.errorRed),
      );
    }
  }

  Future<void> _handleGoogleSignIn() async {
    ref.read(roleProvider.notifier).setRole(_selectedRole);
    final ok = await ref.read(authProvider.notifier).loginWithGoogle(_selectedRole);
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
            // Left Midnight Showcase Panel
            Expanded(
              flex: 10,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [p.heroStart, p.heroEnd],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      top: -110,
                      left: -70,
                      child: Container(
                        width: 320,
                        height: 320,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [AppTheme.accentOrange.withValues(alpha: 0.22), Colors.transparent],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: -120,
                      right: -60,
                      child: Container(
                        width: 360,
                        height: 360,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [AppTheme.electricBlue.withValues(alpha: 0.24), Colors.transparent],
                          ),
                        ),
                      ),
                    ),
                    SafeArea(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 32),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 480),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                InkWell(
                                  onTap: () => context.go('/welcome'),
                                  borderRadius: BorderRadius.circular(10),
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 4),
                                    child: SwiftRouteWordmark(logoSize: 32, fontSize: 21),
                                  ),
                                ),
                                const SizedBox(height: 28),
                                const Text(
                                  'Real-Time Delivery,\nEngineered for Speed',
                                  style: TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    color: Colors.white,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w800,
                                    height: 1.15,
                                    letterSpacing: -0.7,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                const Text(
                                  'Send parcels instantly across your city or earn as a verified courier partner with atomic batch dispatch.',
                                  style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13.5, height: 1.5),
                                ),
                                const SizedBox(height: 24),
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
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Right Form Panel
            Expanded(
              flex: 11,
              child: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton.icon(
                            onPressed: () => context.go('/welcome'),
                            icon: Icon(Icons.arrow_back_rounded, size: 18, color: p.textSecondary),
                            label: Text('Welcome', style: TextStyle(color: p.textSecondary, fontWeight: FontWeight.w600)),
                          ),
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
                          padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 16),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: Container(
                              padding: const EdgeInsets.all(28),
                              decoration: BoxDecoration(
                                color: p.surface,
                                borderRadius: BorderRadius.circular(AppTheme.radiusXl),
                                border: Border.all(color: p.border),
                                boxShadow: isDark ? const [] : const [AppTheme.elevatedShadow],
                              ),
                              child: _buildAuthFormContent(context, p, authState),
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

    // Mobile / Compact Layout
    return Scaffold(
      backgroundColor: p.canvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Full-Width Broad Hero Header (flush with form card below)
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
                              InkWell(
                                onTap: () => context.go('/welcome'),
                                child: const SwiftRouteWordmark(logoSize: 28, fontSize: 18),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(999),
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
                        const SizedBox(height: 16),
                        const Text(
                          'Hyperlocal Delivery & Fleet Dispatch',
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Send parcels instantly across 25+ zones or earn as a verified courier partner.',
                          style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: p.border),
                      boxShadow: isDark ? const [] : const [AppTheme.cardShadow],
                    ),
                    child: _buildAuthFormContent(context, p, authState),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAuthFormContent(BuildContext context, SwiftRoutePalette p, AuthState authState) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Segmented Mode Selector (Sign In vs Create Account)
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: p.subtleSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  key: const Key('tab_login_btn'),
                  onTap: () => setState(() => _activeTab = 0),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: _activeTab == 0 ? p.brandPrimary : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Sign In',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: _activeTab == 0 ? Colors.white : p.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  key: const Key('tab_signup_btn'),
                  onTap: () => setState(() => _activeTab = 1),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: _activeTab == 1 ? p.brandPrimary : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Create Account',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: _activeTab == 1 ? Colors.white : p.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Role Selector Pills
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                _activeTab == 0 ? 'Sign In As:' : 'Register Account As:',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: p.textPrimary),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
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
                    side: BorderSide(color: _selectedRole == AppRole.customer ? p.brandPrimary : p.border),
                    showCheckmark: false,
                    onSelected: (_) {
                      setState(() => _selectedRole = AppRole.customer);
                      ref.read(roleProvider.notifier).setRole(AppRole.customer);
                    },
                  ),
                  ChoiceChip(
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
                    side: BorderSide(color: _selectedRole == AppRole.courier ? p.telemetryBlue : p.border),
                    showCheckmark: false,
                    onSelected: (_) {
                      setState(() => _selectedRole = AppRole.courier);
                      ref.read(roleProvider.notifier).setRole(AppRole.courier);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
        if (authState.error != null && authState.error!.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: p.error.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.error.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Icon(Icons.error_outline_rounded, color: p.error, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    authState.error!,
                    style: TextStyle(color: p.error, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),

        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: _activeTab == 0
              ? Column(
                  key: const ValueKey('login_tab'),
                  children: [
                    TextField(
                      controller: _loginEmailController,
                      style: TextStyle(color: p.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Email Address',
                        prefixIcon: Icon(Icons.email_outlined, color: p.brandPrimary),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _loginPasswordController,
                      obscureText: true,
                      style: TextStyle(color: p.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: Icon(Icons.lock_outline, color: p.brandPrimary),
                      ),
                    ),
                    const SizedBox(height: 20),

                    Container(
                      width: double.infinity,
                      height: 52,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                        boxShadow: authState.isLoading ? const [] : const [AppTheme.brandGlowShadow],
                      ),
                      child: ElevatedButton.icon(
                        key: const Key('sign_in_button'),
                        onPressed: authState.isLoading ? null : _handleLogin,
                        icon: authState.isLoading
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.login_rounded, size: 19),
                        label: Text(
                          authState.isLoading ? 'Authenticating...' : 'Sign In to SwiftRoute',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: p.brandPrimary,
                          foregroundColor: p.onBrandPrimary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    buildGoogleSignInButton(
                      isLoading: authState.isLoading,
                      onPressed: _handleGoogleSignIn,
                    ),
                  ],
                )
              : Column(
                  key: const ValueKey('signup_tab'),
                  children: [
                    TextField(
                      controller: _nameController,
                      style: TextStyle(color: p.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Full Name',
                        prefixIcon: Icon(Icons.person_outline, color: p.brandPrimary),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _signupEmailController,
                      style: TextStyle(color: p.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Email Address',
                        prefixIcon: Icon(Icons.email_outlined, color: p.brandPrimary),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      style: TextStyle(color: p.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Phone Number (+91)',
                        prefixIcon: Icon(Icons.phone_outlined, color: p.brandPrimary),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _signupPasswordController,
                      obscureText: true,
                      style: TextStyle(color: p.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Create Password',
                        prefixIcon: Icon(Icons.lock_outline, color: p.brandPrimary),
                      ),
                    ),
                    const SizedBox(height: 20),

                    Container(
                      width: double.infinity,
                      height: 52,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                        boxShadow: authState.isLoading ? const [] : const [AppTheme.brandGlowShadow],
                      ),
                      child: ElevatedButton.icon(
                        key: const Key('create_account_button'),
                        onPressed: authState.isLoading ? null : _handleSignUp,
                        icon: authState.isLoading
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.person_add_alt_1_rounded, size: 19),
                        label: Text(
                          authState.isLoading ? 'Creating Account...' : 'Create SwiftRoute Account',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: p.brandPrimary,
                          foregroundColor: p.onBrandPrimary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}
