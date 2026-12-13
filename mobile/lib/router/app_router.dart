import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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

      // Role-Based Route Guards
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
        title: Text(
          'SwiftRoute [${currentRole.name.toUpperCase()}]',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          overflow: TextOverflow.ellipsis,
        ),
        backgroundColor: Colors.deepOrange,
        foregroundColor: Colors.white,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: ActionChip(
              avatar: Icon(
                currentRole == AppRole.customer ? Icons.person : Icons.delivery_dining,
                size: 16,
                color: Colors.deepOrange,
              ),
              label: Text(
                currentRole == AppRole.customer ? 'Customer' : 'Courier',
                style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange, fontSize: 12),
              ),
              backgroundColor: Colors.white,
              onPressed: () {
                ref.read(roleProvider.notifier).toggleRole();
                final newRole = ref.read(roleProvider);
                if (newRole == AppRole.customer) {
                  context.go('/customer');
                } else {
                  context.go('/courier');
                }
              },
            ),
          ),
        ],
      ),
      body: child,
      bottomNavigationBar: NavigationBar(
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
                NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
                NavigationDestination(icon: Icon(Icons.local_shipping), label: 'Deliveries'),
                NavigationDestination(icon: Icon(Icons.account_balance_wallet), label: 'Wallet'),
                NavigationDestination(icon: Icon(Icons.person), label: 'Profile'),
              ]
            : const [
                NavigationDestination(icon: Icon(Icons.radar), label: 'Radar'),
                NavigationDestination(icon: Icon(Icons.directions_bike), label: 'Active Job'),
                NavigationDestination(icon: Icon(Icons.payments), label: 'Earnings'),
                NavigationDestination(icon: Icon(Icons.person), label: 'Profile'),
              ],
      ),
    );
  }
}
