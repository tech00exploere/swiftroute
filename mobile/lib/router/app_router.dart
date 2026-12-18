import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/core/theme/components.dart';
import 'package:swiftroute/features/auth/auth_controller.dart';
import 'package:swiftroute/features/auth/login_screen.dart';
import 'package:swiftroute/features/auth/welcome_screen.dart';
import 'package:swiftroute/features/auth/role_controller.dart';
import 'package:swiftroute/features/customer_flow/customer_screen.dart';
import 'package:swiftroute/features/customer_flow/deliveries_screen.dart';
import 'package:swiftroute/features/customer_flow/profile_screen.dart';
import 'package:swiftroute/features/customer_flow/tracking_screen.dart';
import 'package:swiftroute/features/courier_flow/courier_screen.dart';
import 'package:swiftroute/features/courier_flow/active_delivery_screen.dart';
import 'package:swiftroute/features/wallet/wallet_screen.dart';
import 'package:swiftroute/screens/support_chat_sheet.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authProvider);
  final role = ref.watch(roleProvider);

  return GoRouter(
    initialLocation: auth.isAuthenticated
        ? (role == AppRole.customer ? '/customer' : '/courier')
        : '/welcome',
    redirect: (context, state) {
      final path = state.uri.path;

      // Unauthenticated Guard
      if (!auth.isAuthenticated && path != '/welcome' && path != '/login') {
        return '/welcome';
      }

      // Authenticated Login/Welcome Bypass
      if (auth.isAuthenticated && (path == '/welcome' || path == '/login')) {
        return role == AppRole.customer ? '/customer' : '/courier';
      }

      // Role-Based Identity Route Guards
      if (auth.isAuthenticated && role == AppRole.customer && path.startsWith('/courier')) {
        return '/customer';
      }
      if (auth.isAuthenticated && role == AppRole.courier && path.startsWith('/customer')) {
        return '/courier';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/welcome',
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) {
          return ScaffoldShell(child: child);
        },
        routes: [
          // Customer Routes
          GoRoute(
            path: '/customer',
            builder: (context, state) => const CustomerScreen(),
          ),
          GoRoute(
            path: '/customer/deliveries',
            builder: (context, state) => const DeliveriesScreen(),
          ),
          GoRoute(
            path: '/customer/profile',
            builder: (context, state) => const CustomerProfileScreen(),
          ),

          // Courier Routes
          GoRoute(
            path: '/courier',
            builder: (context, state) => const CourierScreen(),
          ),
          GoRoute(
            path: '/courier/active',
            builder: (context, state) => const ActiveDeliveryScreen(),
          ),
          GoRoute(
            path: '/courier/profile',
            builder: (context, state) => const CustomerProfileScreen(),
          ),

          // Wallet & Ledger Route (Shared)
          GoRoute(
            path: '/wallet',
            builder: (context, state) => const WalletScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/tracking/:orderId',
        builder: (context, state) {
          final orderId = state.pathParameters['orderId'] ?? 'unknown';
          return TrackingScreen(orderId: orderId);
        },
      ),
    ],
  );
});

class ScaffoldShell extends ConsumerWidget {
  const ScaffoldShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentRole = ref.watch(roleProvider);
    final location = GoRouterState.of(context).uri.path;

    int currentIndex = 0;
    if (currentRole == AppRole.customer) {
      if (location.startsWith('/customer/deliveries')) {
        currentIndex = 1;
      } else if (location.startsWith('/wallet')) {
        currentIndex = 2;
      } else if (location.startsWith('/customer/profile')) {
        currentIndex = 3;
      } else {
        currentIndex = 0;
      }
    } else {
      if (location.startsWith('/courier/active')) {
        currentIndex = 1;
      } else if (location.startsWith('/wallet')) {
        currentIndex = 2;
      } else if (location.startsWith('/courier/profile')) {
        currentIndex = 3;
      } else {
        currentIndex = 0;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/logo.png',
                height: 28,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: AppTheme.warmAmber,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.near_me_rounded, color: AppTheme.obsidianslate, size: 18),
                  );
                },
              ),
            ),
            const SizedBox(width: 10),
            RichText(
              text: const TextSpan(
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: -0.4),
                children: [
                  TextSpan(text: 'Swift', style: TextStyle(color: Colors.white)),
                  TextSpan(text: 'Route', style: TextStyle(color: AppTheme.warmAmber)),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: AppTheme.obsidianslate,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14.0),
            child: InkWell(
              onTap: () => SupportChatSheet.show(context),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white24),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.support_agent_rounded, size: 16, color: Color(0xFF38BDF8)),
                    SizedBox(width: 6),
                    Text(
                      'Support',
                      style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          const ConnectionStatusBanner(),
          Expanded(child: child),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppTheme.borderSubtle, width: 1)),
        ),
        child: NavigationBar(
          backgroundColor: Colors.white,
          elevation: 0,
          indicatorColor: AppTheme.obsidianslate,
          selectedIndex: currentIndex,
          onDestinationSelected: (index) {
            if (currentRole == AppRole.customer) {
              if (index == 0) context.go('/customer');
              if (index == 1) context.go('/customer/deliveries');
              if (index == 2) context.go('/wallet');
              if (index == 3) context.go('/customer/profile');
            } else {
              if (index == 0) context.go('/courier');
              if (index == 1) context.go('/courier/active');
              if (index == 2) context.go('/wallet');
              if (index == 3) context.go('/courier/profile');
            }
          },
          destinations: currentRole == AppRole.customer
              ? const [
                  NavigationDestination(
                    icon: Icon(Icons.home_outlined, color: AppTheme.textMuted),
                    selectedIcon: Icon(Icons.home_rounded, color: Colors.white),
                    label: 'Home',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.local_shipping_outlined, color: AppTheme.textMuted),
                    selectedIcon: Icon(Icons.local_shipping_rounded, color: Colors.white),
                    label: 'Deliveries',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.account_balance_wallet_outlined, color: AppTheme.textMuted),
                    selectedIcon: Icon(Icons.account_balance_wallet_rounded, color: Colors.white),
                    label: 'Wallet',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.person_outline, color: AppTheme.textMuted),
                    selectedIcon: Icon(Icons.person_rounded, color: Colors.white),
                    label: 'Profile',
                  ),
                ]
              : const [
                  NavigationDestination(
                    icon: Icon(Icons.radar_outlined, color: AppTheme.textMuted),
                    selectedIcon: Icon(Icons.radar_rounded, color: Colors.white),
                    label: 'Radar',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.directions_bike_outlined, color: AppTheme.textMuted),
                    selectedIcon: Icon(Icons.directions_bike_rounded, color: Colors.white),
                    label: 'Active Job',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.payments_outlined, color: AppTheme.textMuted),
                    selectedIcon: Icon(Icons.payments_rounded, color: Colors.white),
                    label: 'Earnings',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.person_outline, color: AppTheme.textMuted),
                    selectedIcon: Icon(Icons.person_rounded, color: Colors.white),
                    label: 'Profile',
                  ),
                ],
        ),
      ),
    );
  }
}
