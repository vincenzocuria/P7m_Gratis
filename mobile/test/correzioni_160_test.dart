// Difetti corretti nella 1.6.0, uno per prova.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:p7m_gratis/core/fatturapa.dart';
import 'package:p7m_gratis/core/p7m.dart' hide same;
import 'package:p7m_gratis/fattura_view.dart';
import 'package:p7m_gratis/main.dart';
import 'package:p7m_gratis/settings.dart';
import 'package:p7m_gratis/supported_formats.dart';

P7mDocument leggi(String path) => decodeDocument((
  File('test/fixtures/$path').readAsBytesSync(),
  path.split('/').last,
));

void main() {
  Future<void> attendi(WidgetTester tester, bool Function() pronto) async {
    for (var i = 0; i < 100 && !pronto(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(pronto(), isTrue);
  }

  test('Firmatario: il nome, non tutti i campi del certificato', () {
    final s = leggi('fatturapa/IT01234567890_A1B2C.xml.p7m').signers.single;
    expect(s.name, 'LAURA FERRETTI');
    final dati = signerSubject(s)!;
    expect(dati.organization, 'Officine Lombarde Arredi S.r.l.');
    expect(dati.identifier, 'FRRLRA80A41F205X');
    // Senza organizzazione non si ripete nulla.
    final semplice = leggi('scenari/contratto.pdf.p7m').signers.single;
    expect(semplice.name, 'Mario Rossi');
    expect(signerSubject(semplice)!.organization, isNull);
  });

  test('Testi dei gestionali Windows: euro, apici e accenti leggibili', () {
    final bytes = Uint8List.fromList([
      ...'Totale 5 '.codeUnits, 0x80, ...' l'.codeUnits, 0x92, 0xe8, //
    ]);
    expect(previewText(bytes), 'Totale 5 € l’è');
  });

  test('Testo lungo accorciato senza rovinare gli accenti', () {
    final bytes = utf8.encode('a${'è' * 40}');
    expect(previewText(bytes, limit: 20), startsWith('a${'è' * 19}\n'));
    expect(previewText(bytes, limit: 20), contains('Anteprima interrotta'));
  });

  test('Date della marca temporale in formato italiano', () {
    expect(formatDateTime(DateTime(2024, 3, 7, 9, 5)), '07/03/2024 09:05');
  });

  test('Errori di lettura: non si parla di formato non supportato', () {
    const testo =
        'Impossibile leggere il documento: non è più disponibile. Riaprilo dall’app da cui arriva.';
    for (final e in [
      const FormatException(testo),
      PlatformException(code: 'READ', message: testo),
    ]) {
      expect(openErrorMessage(e), testo);
    }
    expect(openErrorTitle(testo), 'Impossibile aprire il file');
    final grande = openErrorMessage(
      PlatformException(code: 'READ', message: 'Limite di 50 MB superato'),
    );
    expect(openErrorTitle(grande), 'File troppo grande');
  });

  testWidgets('Un file aperto da un’altra app chiude Impostazioni e finestre', (tester) async {
    await tester.pumpWidget(const P7mApp());
    await tester.tap(find.byTooltip('Impostazioni'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    final dynamic home = tester.state(find.byType(Home, skipOffstage: false));
    await tester.runAsync(
      () => home.receive({
        'bytes': File('test/fixtures/fatturapa/IT01234567890_FPR01.xml').readAsBytesSync(),
        'name': 'IT01234567890_FPR01.xml',
      }) as Future<void>,
    );
    await attendi(tester, () => find.byType(FatturaView).evaluate().isNotEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SettingsPage), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Passando a Firme e tornando il documento resta dov’era', (tester) async {
    await tester.pumpWidget(const P7mApp());
    (tester.state(find.byType(Home)) as dynamic).showDocument(
      leggi('fatturapa/IT01234567890_A1B2C.xml.p7m'),
    );
    await attendi(tester, () => find.byType(FatturaView).evaluate().isNotEmpty);
    final prima = tester.state(find.byType(FatturaView));
    await tester.tap(find.text('Firme'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('LAURA FERRETTI'), findsOneWidget);
    await tester.tap(find.text('Documento'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.state(find.byType(FatturaView)), same(prima));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Una nuova fattura si apre dall’inizio', (tester) async {
    await tester.pumpWidget(const P7mApp());
    final dynamic home = tester.state(find.byType(Home));
    home.showDocument(leggi('fatturapa/IT01234567890_FPR01.xml'));
    await attendi(tester, () => find.byKey(const Key('fattura')).evaluate().isNotEmpty);
    await tester.drag(find.byKey(const Key('fattura')), const Offset(0, -400));
    await tester.pumpAndSettle();
    home.showDocument(leggi('fatturapa/IT01234567890_FPR02.xml'));
    await tester.pump();
    await attendi(tester, () => find.byKey(const Key('fattura')).evaluate().isNotEmpty);
    final lista = find.descendant(
      of: find.byKey(const Key('fattura')),
      matching: find.byType(Scrollable),
    );
    expect(tester.state<ScrollableState>(lista.first).position.pixels, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Durante la scelta di un file resta il documento di prima', (tester) async {
    await tester.pumpWidget(const P7mApp());
    final dynamic home = tester.state(find.byType(Home));
    home.showDocument(leggi('fatturapa/IT01234567890_FPR01.xml'));
    await attendi(tester, () => find.byType(FatturaView).evaluate().isNotEmpty);
    final prima = tester.state(find.byType(FatturaView));
    home.setState(() => home.choosing = true);
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(tester.state(find.byType(FatturaView)), same(prima));
    home.setState(() => home.choosing = false);
    await tester.pump();
    expect(tester.state(find.byType(FatturaView)), same(prima));
    await tester.pumpWidget(const SizedBox());
  });
}
