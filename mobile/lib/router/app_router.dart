import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/core/theme/components.dart';
import 'package:swiftroute/core/theme/theme_provider.dart';
import 'package:swiftroute/features/auth/auth_controller.dart';
import 'package:swiftroute/features/auth/login_screen.dart';
import 'package:swiftroute/features/auth/starter_intro_screen.dart';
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
  final role = auth.role;
  final introCompleted = ref.read(introCompletedProvider);

  return GoRouter(
    initialLocation: auth.isAuthenticated
        ? (role == AppRole.customer ? '/customer' : '/courier')
        : (introCompleted ? '/welcome' : '/intro'),
    redirect: (context, state) {
      final path = state.uri.path;
      final doneIntro = ref.read(introCompletedProvider);

      // Unauthenticated Guard
      if (!auth.isAuthenticated && path != '/intro' && path != '/welcome' && path != '/login') {
        return doneIntro ? '/welcome' : '/intro';
      }

      // Authenticated Intro/Login/Welcome Bypass
      if (auth.isAuthenticated && (path == '/intro' || path == '/welcome' || path == '/login')) {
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
        path: '/intro',
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          child: const StarterIntroScreen(),
          transitionDuration: const Duration(milliseconds: 300),
          transitionsBuilder: (context, animation, secondaryAnimation, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      ),
      GoRoute(
        path: '/welcome',
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          child: const WelcomeScreen(),
          transitionDuration: const Duration(milliseconds: 420),
          transitionsBuilder: (context, animation, secondaryAnimation, child) =>
              FadeTransition(opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut), child: child),
        ),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) {
          final tabParam = state.uri.queryParameters['tab'];
          final roleParam = state.uri.queryParameters['role'];
          final initialTab = tabParam == 'signup' ? 1 : 0;
          final initialRole = roleParam == 'courier'
              ? AppRole.courier
              : (roleParam == 'customer' ? AppRole.customer : null);
          return LoginScreen(initialTab: initialTab, initialRole: initialRole);
        },
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return ScaffoldShell(navigationShell: navigationShell);
        },
        branches: [
          // Customer Branches (0..3)
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/customer',
                builder: (context, state) => const CustomerScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/customer/deliveries',
                builder: (context, state) => const DeliveriesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/wallet',
                builder: (context, state) => const WalletScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/customer/profile',
                builder: (context, state) => const CustomerProfileScreen(),
              ),
            ],
          ),

          // Courier Branches (4..6, sharing /wallet branch 2)
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/courier',
                builder: (context, state) => const CourierScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/courier/active',
                builder: (context, state) => const ActiveDeliveryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/courier/profile',
                builder: (context, state) => const CustomerProfileScreen(),
              ),
            ],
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
  const ScaffoldShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final currentRole = auth.isAuthenticated ? auth.role : ref.watch(roleProvider);
    final themeMode = ref.watch(themeModeProvider);
    final isDark = themeMode == ThemeMode.dark;
    final location = GoRouterState.of(context).uri.path;
    final width = MediaQuery.sizeOf(context).width;
    final useRail = width >= AppTheme.desktopBreakpoint;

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

    void onDestinationSelected(int index) {
      final branchMap = currentRole == AppRole.customer
          ? const [0, 1, 2, 3]
          : const [4, 5, 2, 6];
      final targetBranch = branchMap[index];
      navigationShell.goBranch(
        targetBranch,
        initialLocation: targetBranch == navigationShell.currentIndex,
      );
    }

    final p = context.palette;
    final selectedIconColor = p.brandPrimary;
    final unselectedIconColor = p.textSubtle;

    final destinations = currentRole == AppRole.customer
        ? const [
            (
              icon: Icons.home_outlined,
              selectedIcon: Icons.home_rounded,
              label: 'Home',
            ),
            (
              icon: Icons.local_shipping_outlined,
              selectedIcon: Icons.local_shipping_rounded,
              label: 'Deliveries',
            ),
            (
              icon: Icons.account_balance_wallet_outlined,
              selectedIcon: Icons.account_balance_wallet_rounded,
              label: 'Wallet',
            ),
            (
              icon: Icons.person_outline,
              selectedIcon: Icons.person_rounded,
              label: 'Profile',
            ),
          ]
        : const [
            (
              icon: Icons.radar_outlined,
              selectedIcon: Icons.radar_rounded,
              label: 'Radar',
            ),
            (
              icon: Icons.directions_bike_outlined,
              selectedIcon: Icons.directions_bike_rounded,
              label: 'Active Job',
            ),
            (
              icon: Icons.payments_outlined,
              selectedIcon: Icons.payments_rounded,
              label: 'Earnings',
            ),
            (
              icon: Icons.person_outline,
              selectedIcon: Icons.person_rounded,
              label: 'Profile',
            ),
          ];

    final navBarBg = p.navSurface;
    final navBorder = p.border;
    final indicatorTint = p.brandPrimary.withValues(alpha: isDark ? 0.2 : 0.14);

    return Scaffold(
      appBar: AppBar(
        title: const SwiftRouteWordmark(),
        backgroundColor: p.heroStart,
        foregroundColor: Colors.white,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: Colors.white.withValues(alpha: 0.08)),
        ),
        actions: [
          IconButton(
            tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
            onPressed: () {
              ref.read(themeModeProvider.notifier).state =
                  isDark ? ThemeMode.light : ThemeMode.dark;
            },
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, animation) =>
                  RotationTransition(turns: animation, child: FadeTransition(opacity: animation, child: child)),
              child: Icon(
                isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                key: ValueKey(isDark),
                color: isDark ? AppTheme.accentOrangeLight : AppTheme.skyAccent,
                size: 20,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 14.0),
            child: InkWell(
              onTap: () => SupportChatSheet.show(context),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.support_agent_rounded, size: 16, color: AppTheme.skyAccent),
                    SizedBox(width: 6),
                    Text(
                      'Support',
                      style: TextStyle(fontWeight: FontWeight.w700, color: Colors.white, fontSize: 12),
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
          Expanded(
            child: useRail
                ? Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: navBarBg,
                          border: Border(right: BorderSide(color: navBorder, width: 1)),
                        ),
                        child: NavigationRail(
                          selectedIndex: currentIndex,
                          onDestinationSelected: onDestinationSelected,
                          extended: width >= 1024,
                          minWidth: 78,
                          minExtendedWidth: 212,
                          backgroundColor: navBarBg,
                          indicatorColor: indicatorTint,
                          labelType: width >= 1024 ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                          destinations: destinations
                              .map(
                                (d) => NavigationRailDestination(
                                  icon: Icon(d.icon, color: unselectedIconColor),
                                  selectedIcon: Icon(d.selectedIcon, color: selectedIconColor),
                                  label: Text(d.label),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                      Expanded(child: navigationShell),
                    ],
                  )
                : navigationShell,
          ),
        ],
      ),
      bottomNavigationBar: useRail
          ? null
          : Container(
              decoration: BoxDecoration(
                color: navBarBg,
                border: Border(top: BorderSide(color: navBorder, width: 1)),
              ),
              child: NavigationBar(
                backgroundColor: navBarBg,
                elevation: 0,
                indicatorColor: indicatorTint,
                selectedIndex: currentIndex,
                onDestinationSelected: onDestinationSelected,
                destinations: destinations
                    .map(
                      (d) => NavigationDestination(
                        icon: Icon(d.icon, color: unselectedIconColor),
                        selectedIcon: Icon(d.selectedIcon, color: selectedIconColor),
                        label: d.label,
                      ),
                    )
                    .toList(),
              ),
            ),
    );
  }
}
