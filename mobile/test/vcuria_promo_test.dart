// Suggerimenti verso le altre app (PDF Facile) e sezione "Altre app":
// statici, chiudibili, con frequenza limitata e "Non mostrare più".
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:p7m_gratis/main.dart';
import 'package:p7m_gratis/settings.dart';
import 'package:p7m_gratis/vcuria_apps/vcuria_apps.dart';

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('it', 'IT'),
  supportedLocales: const [Locale('it', 'IT')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: Scaffold(body: child),
);

void main() {
  setUp(VcuriaPromo.instance.debugReset);

  testWidgets('il suggerimento PDF compare al 1°, 6° e 11° PDF aperto', (
    tester,
  ) async {
    final shown = <int>[];
    for (var i = 1; i <= 11; i++) {
      await tester.pumpWidget(_app(PdfToolsHint(key: ValueKey(i))));
      if (find.byType(VcuriaPromoCard).evaluate().isNotEmpty &&
          find.textContaining('PDF Facile').evaluate().isNotEmpty) {
        shown.add(i);
      }
    }
    expect(shown, [1, 6, 11]);
  });

  testWidgets('chiudi e non mostrare più', (tester) async {
    await tester.pumpWidget(_app(const PdfToolsHint(key: ValueKey(1))));
    expect(find.textContaining('unire, dividere'), findsOneWidget);
    await tester.tap(find.byTooltip('Chiudi'));
    await tester.pump();
    expect(find.textContaining('unire, dividere'), findsNothing);

    VcuriaPromo.instance.debugReset();
    await tester.pumpWidget(_app(const PdfToolsHint(key: ValueKey(2))));
    await tester.tap(find.text('Non mostrare più'));
    await tester.pump();
    expect(find.textContaining('unire, dividere'), findsNothing);
    for (var i = 3; i < 20; i++) {
      await tester.pumpWidget(_app(PdfToolsHint(key: ValueKey(i))));
      expect(find.byType(VcuriaPromoCard), findsNothing);
    }
  });

  testWidgets('suggerimenti disattivati dalle Impostazioni', (tester) async {
    await VcuriaPromo.instance.setEnabled(false);
    await tester.pumpWidget(_app(const PdfToolsHint(key: ValueKey(1))));
    expect(find.byType(VcuriaPromoCard), findsNothing);
  });

  testWidgets('Impostazioni: Strumenti PDF, Altre app e interruttore', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('it', 'IT'),
        supportedLocales: const [Locale('it', 'IT')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const SettingsPage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Altre app'), 300);
    expect(find.text('Strumenti PDF'), findsOneWidget);
    expect(find.text('Unisci, dividi, comprimi e firma PDF'), findsOneWidget);
    for (final name in [
      'PDF Facile',
      'ApriPEC',
      'TextIA',
      'Calcolo Codice Fiscale e IBAN',
    ]) {
      await tester.scrollUntilVisible(find.text(name), 200);
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('P7M e Fatture XML Viewer'), findsNothing);
    final sw = find.byType(SwitchListTile);
    await tester.ensureVisible(sw);
    await tester.pumpAndSettle();
    await tester.tap(sw);
    await tester.pump();
    expect(VcuriaPromo.instance.enabled, isFalse);
    expect(tester.takeException(), isNull);
  });
}
