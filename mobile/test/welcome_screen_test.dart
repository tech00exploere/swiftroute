import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftroute/features/auth/welcome_screen.dart';

void main() {
  testWidgets('WelcomeScreen renders value proposition, options and quick demo login', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: WelcomeScreen(),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 500));

    // Verify hero title and value proposition
    expect(find.text('SwiftRoute'), findsOneWidget);
    expect(find.text('Fast, verified hyperlocal deliveries across your city.'), findsOneWidget);

    // Verify Option 1 (Log In) and Option 2 (Create New Account)
    expect(find.text('Log In to SwiftRoute'), findsOneWidget);
    expect(find.text('Create New Account'), findsOneWidget);

    // Verify Quick Demo Login pill buttons
    final demoCustomerBtn = find.byKey(const Key('quick_demo_customer_btn'));
    expect(demoCustomerBtn, findsOneWidget);
  });
}
