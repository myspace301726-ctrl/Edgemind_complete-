
import 'package:flutter_test/flutter_test.dart';

import 'package:final_edge_mind/main.dart';

void main() {
  testWidgets('EdgeMind app smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const FinalEdgeMindApp());
    // The app renders the splash screen which contains 'EdgeMind'
    expect(find.text('EdgeMind'), findsOneWidget);
  });
}
