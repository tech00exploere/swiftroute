import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swiftroute/features/customer_flow/tracking_screen.dart';

void main() {
  testWidgets('TrackingScreen renders 4-stage stepper and advances stage', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: TrackingScreen(orderId: '650123456789'),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 500));

    // Verify initial stage 'Courier Assigned'
    expect(find.text('Courier Assigned'), findsOneWidget);
    expect(find.text('Rajesh Kumar'), findsOneWidget);
    expect(find.text('4892'), findsOneWidget);

    // Tap 'Simulate Next Stage' key button with warnIfMissed false
    final simulatePill = find.byKey(const Key('simulate_next_stage_btn'));
    expect(simulatePill, findsOneWidget);
    await tester.tap(simulatePill, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 500));

    // Stage advances to 'Picked Up (In Transit)'
    expect(find.text('Picked Up (In Transit)'), findsOneWidget);
  });
}
