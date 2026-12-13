import 'package:flutter_test/flutter_test.dart';
import 'package:swiftroute/main.dart';

void main() {
  testWidgets('SwiftRoute app smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const SwiftRouteApp());
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SwiftRouteApp), findsOneWidget);
  });
}
