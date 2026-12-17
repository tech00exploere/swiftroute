import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/features/auth/auth_controller.dart';
import 'package:swiftroute/features/auth/role_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  int _activeTab = 0; // 0: Login, 1: Create Account
  AppRole _selectedRole = AppRole.customer;

  // Login Form Controllers
  final TextEditingController _loginEmailController = TextEditingController(text: 'priyanshu@swiftroute.app');
  final TextEditingController _loginPasswordController = TextEditingController(text: 'password123');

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
      if (_selectedRole == AppRole.customer) {
        context.go('/customer');
      } else {
        context.go('/courier');
      }
    } else {
      final err = ref.read(authProvider).error ?? 'Invalid email or password.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: Colors.red),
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
          backgroundColor: const Color(0xFF059669),
        ),
      );
      if (_selectedRole == AppRole.customer) {
        context.go('/customer');
      } else {
        context.go('/courier');
      }
    } else {
      final err = ref.read(authProvider).error ?? 'Unable to create account.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: Colors.red),
      );
    }
  }

  void _fillDemoCredentials(AppRole role) {
    setState(() {
      _activeTab = 0;
      _selectedRole = role;
      if (role == AppRole.customer) {
        _loginEmailController.text = 'priyanshu@swiftroute.app';
      } else {
        _loginEmailController.text = 'rajesh.courier@swiftroute.app';
      }
    });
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
                  // 1. General Hero Welcome Banner with Illustration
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
                        const Text('Hyperlocal Delivery & Fleet Dispatch', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        const Text('Send parcels instantly across 25+ zones or earn as a verified courier partner.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 2. Main Auth Mode Segmented Selector (Log In vs Create Account)
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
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
                                color: _activeTab == 0 ? brandBlue : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                'Sign In',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: _activeTab == 0 ? Colors.white : const Color(0xFF64748B),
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
                                color: _activeTab == 1 ? brandBlue : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                'Create Account',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: _activeTab == 1 ? Colors.white : const Color(0xFF64748B),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // 3. Role Selector Pills (Customer vs Courier Partner)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_activeTab == 0 ? 'Sign In As:' : 'Register Account As:', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A))),
                      Row(
                        children: [
                          ChoiceChip(
                            label: const Text('Customer', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            selected: _selectedRole == AppRole.customer,
                            selectedColor: brandBlue.withValues(alpha: 0.15),
                            onSelected: (val) => setState(() => _selectedRole = AppRole.customer),
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            label: const Text('Courier', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                            selected: _selectedRole == AppRole.courier,
                            selectedColor: const Color(0xFF059669).withValues(alpha: 0.15),
                            onSelected: (val) => setState(() => _selectedRole = AppRole.courier),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // 4. TAB 0: LOG IN FORM
                  if (_activeTab == 0) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        children: [
                          TextField(
                            controller: _loginEmailController,
                            decoration: const InputDecoration(
                              labelText: 'Email Address',
                              prefixIcon: Icon(Icons.email_outlined, color: brandBlue),
                              border: InputBorder.none,
                            ),
                          ),
                          const Divider(height: 16, color: Color(0xFFF1F5F9)),
                          TextField(
                            controller: _loginPasswordController,
                            obscureText: true,
                            decoration: const InputDecoration(
                              labelText: 'Password',
                              prefixIcon: Icon(Icons.lock_outline, color: brandBlue),
                              border: InputBorder.none,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Quick Demo Login Chips
                    const Text('Quick 1-Tap Portfolio Demo Logins:', style: TextStyle(color: Color(0xFF64748B), fontSize: 11, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _fillDemoCredentials(AppRole.customer),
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
                            onPressed: () => _fillDemoCredentials(AppRole.courier),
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
                    const SizedBox(height: 20),

                    // Submit Sign In Button
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        key: const Key('sign_in_button'),
                        onPressed: authState.isLoading ? null : _handleLogin,
                        icon: authState.isLoading
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.login_rounded),
                        label: Text(
                          authState.isLoading ? 'Authenticating...' : 'Sign In to SwiftRoute',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: brandBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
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
                        label: Text('Continue with Google', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.textDark)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                      ),
                    ),
                  ] else ...[
                    // 5. TAB 1: CREATE ACCOUNT FORM
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        children: [
                          TextField(
                            controller: _nameController,
                            decoration: const InputDecoration(
                              labelText: 'Full Name',
                              prefixIcon: Icon(Icons.person_outline, color: brandBlue),
                              border: InputBorder.none,
                            ),
                          ),
                          const Divider(height: 16, color: Color(0xFFF1F5F9)),
                          TextField(
                            controller: _signupEmailController,
                            decoration: const InputDecoration(
                              labelText: 'Email Address',
                              prefixIcon: Icon(Icons.email_outlined, color: brandBlue),
                              border: InputBorder.none,
                            ),
                          ),
                          const Divider(height: 16, color: Color(0xFFF1F5F9)),
                          TextField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Phone Number (+91)',
                              prefixIcon: Icon(Icons.phone_outlined, color: brandBlue),
                              border: InputBorder.none,
                            ),
                          ),
                          const Divider(height: 16, color: Color(0xFFF1F5F9)),
                          TextField(
                            controller: _signupPasswordController,
                            obscureText: true,
                            decoration: const InputDecoration(
                              labelText: 'Create Password',
                              prefixIcon: Icon(Icons.lock_outline, color: brandBlue),
                              border: InputBorder.none,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Submit Sign Up Button
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        key: const Key('create_account_button'),
                        onPressed: authState.isLoading ? null : _handleSignUp,
                        icon: authState.isLoading
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.person_add_alt_1_rounded),
                        label: Text(
                          authState.isLoading ? 'Creating Account...' : 'Create SwiftRoute Account',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF059669),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
