import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftroute/core/theme/app_theme.dart';
import 'package:swiftroute/features/auth/login_screen.dart';
import 'package:swiftroute/features/auth/starter_intro_screen.dart';
import 'package:swiftroute/features/auth/welcome_screen.dart';
import 'package:swiftroute/features/customer_flow/customer_screen.dart';
import 'package:swiftroute/features/customer_flow/deliveries_screen.dart';
import 'package:swiftroute/features/customer_flow/privacy_security_screen.dart';
import 'package:swiftroute/features/customer_flow/profile_screen.dart';
import 'package:swiftroute/features/support/support_screen.dart';
import 'package:swiftroute/features/wallet/wallet_screen.dart';

void main() {
  testWidgets('CustomerScreen renders cleanly without overflow on mobile (390x844)', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(body: CustomerScreen()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('2-Wheeler'), findsOneWidget);
    expect(find.text('Trucks & Tempo'), findsOneWidget);
    expect(find.text('Packers & Movers'), findsOneWidget);
    expect(find.text('Express Priority'), findsOneWidget);
    expect(find.text('Enter Locations to Calculate Fare'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CustomerScreen renders 4-column fleet grid without overflow on desktop (1280x800)', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(body: CustomerScreen()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('2-Wheeler'), findsOneWidget);
    expect(find.text('Express Priority'), findsOneWidget);
    expect(find.text('SwiftRoute Rewards Fleet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('DeliveriesScreen, WalletScreen, ProfileScreen, SupportScreen, and PrivacySecurityScreen render cleanly in dark mode on desktop', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    for (final screen in const <Widget>[
      DeliveriesScreen(),
      WalletScreen(),
      CustomerProfileScreen(),
      SupportScreen(),
      PrivacySecurityScreen(),
    ]) {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(body: screen),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('WelcomeScreen and LoginScreen render split-screen desktop (1280x800) and mobile (390x844) without overflow', (tester) async {
    addTearDown(tester.view.reset);

    for (final size in const [Size(1280, 800), Size(390, 844)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: theme,
              home: const WelcomeScreen(),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Log In to SwiftRoute'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: theme,
              home: const LoginScreen(),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Sign In to SwiftRoute'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('StarterIntroScreen renders full-screen intro without overflow on mobile and desktop', (tester) async {
    addTearDown(tester.view.reset);

    for (final size in const [Size(390, 844), Size(1280, 800)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const StarterIntroScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byKey(const Key('intro_skip_btn')), findsOneWidget);
      expect(find.byKey(const Key('intro_continue_btn')), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
