import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftroute/features/customer_flow/deliveries_screen.dart';

void main() {
  testWidgets('DeliveriesScreen renders filter tabs and empty state without mock orders', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: DeliveriesScreen()),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('My Deliveries'), findsOneWidget);
    expect(find.textContaining('All ('), findsOneWidget);
    expect(find.textContaining('Active ('), findsOneWidget);
    expect(find.textContaining('Completed ('), findsOneWidget);
    expect(find.text('#65012345'), findsNothing);
  });
}
