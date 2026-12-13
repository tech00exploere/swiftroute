import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftroute/features/customer_flow/profile_screen.dart';

void main() {
  testWidgets('CustomerProfileScreen renders profile details and opens logout dialog', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: CustomerProfileScreen(),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 500));

    // Verify profile hero card rendering
    expect(find.text('Priyanshu Sharma'), findsOneWidget);
    expect(find.textContaining('98765 43210'), findsOneWidget);
    expect(find.text('Verified Member'), findsOneWidget);

    // Verify 3-column stats
    expect(find.text('Total Trips'), findsOneWidget);
    expect(find.text('Coins'), findsOneWidget);
    expect(find.text('Wallet'), findsOneWidget);

    // Verify grouped settings
    expect(find.text('Saved Addresses'), findsOneWidget);
    expect(find.text('Payment Methods & UPI'), findsOneWidget);

    // Ensure logout button is scrolled into view
    final logoutBtn = find.byKey(const Key('logout_button'));
    expect(logoutBtn, findsOneWidget);
    await tester.ensureVisible(logoutBtn);
    await tester.pumpAndSettle();

    // Tap Logout button
    await tester.tap(logoutBtn, warnIfMissed: false);
    await tester.pumpAndSettle();

    // Verify confirmation dialog opens
    expect(find.text('Are you sure you want to log out of SwiftRoute?'), findsOneWidget);

    // Tap confirm logout button
    final confirmBtn = find.byKey(const Key('confirm_logout_btn'));
    expect(confirmBtn, findsOneWidget);
    await tester.tap(confirmBtn);
    await tester.pumpAndSettle();

    expect(find.text('Logged out successfully.'), findsOneWidget);
  });
}
