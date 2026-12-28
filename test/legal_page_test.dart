import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripply/l10n/tripply_strings.dart';
import 'package:tripply/legal/legal_links.dart';
import 'package:tripply/legal/legal_page.dart';

void main() {
  setUp(() {
    TripplyLanguages.resolve([const Locale('es')], TripplyLanguages.supported);
  });

  test('Legal links use the public site and the right language', () {
    expect(
      LegalLinks.privacyUrl(const Locale('es')),
      'https://pedrojoseg1.github.io/Tripply/legal/privacidad.html',
    );
    expect(
      LegalLinks.privacyUrl(const Locale('en')),
      'https://pedrojoseg1.github.io/Tripply/legal/privacy.html',
    );
    expect(
      LegalLinks.termsUrl(const Locale('es')),
      'https://pedrojoseg1.github.io/Tripply/legal/terminos.html',
    );
    expect(
      LegalLinks.termsUrl(const Locale('en')),
      'https://pedrojoseg1.github.io/Tripply/legal/terms.html',
    );
    expect(
      LegalLinks.legalNoticeUrl(const Locale('es')),
      'https://pedrojoseg1.github.io/Tripply/legal/aviso-legal.html',
    );
    expect(
      LegalLinks.legalNoticeUrl(const Locale('pt')),
      'https://pedrojoseg1.github.io/Tripply/legal/legal-notice.html',
    );
    expect(LegalLinks.contactEmail, 'pibardoslabs@gmail.com');
    expect(LegalLinks.contactUri.toString(), 'mailto:pibardoslabs@gmail.com');
  });

  testWidgets('Legal page shows studio information and opens legal links', (
    tester,
  ) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        supportedLocales: TripplyLanguages.supported,
        localeListResolutionCallback: TripplyLanguages.resolve,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: LegalPage(
          openExternal: (uri) async {
            opened.add(uri);
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Legal y privacidad'), findsOneWidget);
    expect(find.text('Sobre Tripply'), findsOneWidget);
    expect(find.text('Sobre Pibardos Labs'), findsOneWidget);

    final scrollable = find.byType(Scrollable).first;
    final privacyTile = find.byKey(const ValueKey('legal-privacy'));
    await tester.scrollUntilVisible(privacyTile, 150, scrollable: scrollable);
    await tester.ensureVisible(privacyTile);
    await tester.pumpAndSettle();
    await tester.tap(privacyTile);
    await tester.pumpAndSettle();
    expect(opened.last.toString(), LegalLinks.privacyUrl(const Locale('es')));

    final emailTile = find.byKey(const ValueKey('legal-email'));
    await tester.scrollUntilVisible(emailTile, 150, scrollable: scrollable);
    await tester.ensureVisible(emailTile);
    await tester.pumpAndSettle();
    expect(find.text('pibardoslabs@gmail.com'), findsOneWidget);
    await tester.tap(emailTile);
    await tester.pumpAndSettle();
    expect(opened.last.scheme, 'mailto');
    expect(opened.last.path, 'pibardoslabs@gmail.com');
  });
}
