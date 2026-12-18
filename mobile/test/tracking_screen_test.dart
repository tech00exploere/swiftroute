import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftroute/features/customer_flow/tracking_screen.dart';

void main() {
  testWidgets('TrackingScreen renders live searching state with zero hardcoded mock defaults', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: TrackingScreen(orderId: '650123456789012345678901'),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Searching for Nearby Partner'), findsOneWidget);
    expect(find.text('Rajesh Kumar'), findsNothing);
    expect(find.text('4892'), findsNothing);
    expect(find.byKey(const Key('simulate_next_stage_btn')), findsNothing);
  });
}
