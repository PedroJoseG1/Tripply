import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/l10n/tripply_strings.dart';
import 'package:tripply/wrapped/wrapped_options_tip.dart';

void main() {
  setUp(() {
    TripplyLanguages.resolve([const Locale('es')], TripplyLanguages.supported);
  });

  testWidgets('Options tip shows playful help and dismisses with its button', (
    tester,
  ) async {
    var dismissed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Stack(
            children: [
              const Scaffold(body: SizedBox.expand()),
              Positioned.fill(
                child: WrappedOptionsTipOverlay(
                  targetRect: const Rect.fromLTWH(330, 30, 48, 48),
                  onDismiss: () => dismissed++,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('¿Indeciso? Este botón es tu mejor amigo'),
      findsOneWidget,
    );
    expect(find.textContaining('cambiar el título'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('wrapped-options-tip-dismiss')));
    await tester.pumpAndSettle();
    expect(dismissed, 1);
  });

  testWidgets('Options tip dismisses when tapping outside the card', (
    tester,
  ) async {
    var dismissed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Stack(
            children: [
              const Scaffold(body: SizedBox.expand()),
              Positioned.fill(
                child: WrappedOptionsTipOverlay(
                  targetRect: const Rect.fromLTWH(330, 30, 48, 48),
                  onDismiss: () => dismissed++,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(40, 500));
    await tester.pumpAndSettle();
    expect(dismissed, 1);
  });
}
