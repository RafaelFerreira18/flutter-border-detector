import 'package:flutter_test/flutter_test.dart';
import 'package:borda_flutter/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const DetectorDeBordasApp());
    expect(find.text('Detector de Bordas'), findsOneWidget);
  });
}
