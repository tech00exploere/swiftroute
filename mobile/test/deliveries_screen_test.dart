import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftroute/features/customer_flow/deliveries_screen.dart';

void main() {
  testWidgets('DeliveriesScreen renders orders and filters by tab', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: DeliveriesScreen(),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 500));

    // Verify initial All tab shows Order ID and Track Live button
    expect(find.text('My Deliveries'), findsOneWidget);
    expect(find.text('#65012345'), findsOneWidget);
    expect(find.text('Track Live'), findsOneWidget);

    // Filter by 'Completed' tab
    final completedTab = find.textContaining('Completed');
    expect(completedTab, findsOneWidget);
    await tester.tap(completedTab);
    await tester.pump(const Duration(milliseconds: 500));

    // Completed tab shows Rebook buttons
    expect(find.text('Rebook'), findsWidgets);
    expect(find.text('Track Live'), findsNothing);
  });
}
