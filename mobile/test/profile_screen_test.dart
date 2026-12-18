import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftroute/features/customer_flow/profile_screen.dart';

void main() {
  testWidgets('CustomerProfileScreen renders live profile shell and opens logout dialog', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: CustomerProfileScreen()),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 300));

    // Must not render hardcoded demo user names
    expect(find.text('Priyanshu Sharma'), findsNothing);
    expect(find.text('Rajesh Kumar'), findsNothing);

    expect(find.text('Total Trips'), findsOneWidget);
    expect(find.text('Coins'), findsOneWidget);
    expect(find.text('Wallet'), findsOneWidget);
    expect(find.text('Saved Addresses'), findsOneWidget);

    final logoutBtn = find.byKey(const Key('logout_button'));
    expect(logoutBtn, findsOneWidget);
    await tester.ensureVisible(logoutBtn);
    await tester.pumpAndSettle();

    await tester.tap(logoutBtn, warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.text('Are you sure you want to log out of SwiftRoute?'), findsOneWidget);
  });
}
