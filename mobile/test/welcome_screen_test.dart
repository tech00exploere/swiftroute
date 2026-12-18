import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftroute/features/auth/welcome_screen.dart';

void main() {
  testWidgets('WelcomeScreen renders value proposition and auth actions without demo shortcuts', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: WelcomeScreen(),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('SwiftRoute'), findsWidgets);
    expect(find.text('Log In to SwiftRoute'), findsOneWidget);
    expect(find.text('Create New Account'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    // Demo shortcuts must not exist in production UI
    expect(find.byKey(const Key('quick_demo_customer_btn')), findsNothing);
    expect(find.byKey(const Key('quick_demo_courier_btn')), findsNothing);
  });
}
