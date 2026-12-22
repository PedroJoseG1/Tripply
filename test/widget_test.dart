import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/main.dart';

void main() {
  testWidgets('Tripply shows its home screen', (WidgetTester tester) async {
    await tester.pumpWidget(const TripplyApp());

    expect(find.text('Tripply'), findsOneWidget);
    expect(find.text('Tus recuerdos de viaje'), findsOneWidget);
  });
}
