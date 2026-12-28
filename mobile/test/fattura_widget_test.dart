// Prove "da utente" della vista fattura: apertura dall'esterno (Apri con /
// Condividi), lettura, allegati, PDF leggibile, notifiche, salvataggio.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:p7m_gratis/core/fatturapa.dart';
import 'package:p7m_gratis/fattura_view.dart';
import 'package:p7m_gratis/main.dart';

Uint8List fx(String name) =>
    File('test/fixtures/fatturapa/$name').readAsBytesSync();

/// Simula un file aperto da Gmail/WhatsApp tramite il canale nativo.
Future<void> openFromOutside(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'app.vcuria.p7m/files',
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('openFile', {'bytes': fx(name), 'name': name}),
      ),
      (_) {},
    );
    // decodeDocument e parseXmlContent girano in isolate (compute).
    for (var i = 0; i < 60; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump();
      if (find.byType(FatturaView).evaluate().isNotEmpty ||
          find.byType(NotificaView).evaluate().isNotEmpty) {
        break;
      }
    }
  });
  await tester.pump();
}

Future<void> bigScreen(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('Fattura .xml.p7m da WhatsApp: vista leggibile e scheda Firme', (
    tester,
  ) async {
    await bigScreen(tester);
    await tester.pumpWidget(const P7mApp());
    await openFromOutside(tester, 'IT01234567890_A1B2C.xml.p7m');
    expect(find.text('Fattura elettronica firmata (P7M)'), findsOneWidget);
    expect(find.text('N. 2026/0147 del 14/10/2026'), findsOneWidget);
    expect(find.text('3.782,00 €'), findsWidgets);
    expect(find.text('Firme'), findsOneWidget);
    expect(find.text('Cedente / prestatore'), findsOneWidget);
    // Scorre come farebbe l'utente fino ad allegati e pagamento.
    await tester.scrollUntilVisible(find.text('Allegati (2)'), 300,
        scrollable: find.descendant(of: find.byKey(const Key('fattura')), matching: find.byType(Scrollable)).first);
    expect(find.text('Fattura_2026-0147.pdf'), findsOneWidget);
    expect(find.text('Foto_montaggio.png'), findsOneWidget);
    expect(find.textContaining('IT60 X054'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Salva: originale firmato per primo, poi XML e PDF leggibile', (
    tester,
  ) async {
    await bigScreen(tester);
    await tester.pumpWidget(const P7mApp());
    await openFromOutside(tester, 'IT01234567890_A1B2C.xml.p7m');
    await tester.tap(find.byTooltip('Salva'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    final labels = tester
        .widgetList<Text>(find.descendant(
          of: find.byType(SaveOptionsSheet),
          matching: find.byType(Text),
        ))
        .map((t) => t.data)
        .toList();
    expect(labels.indexOf('Salva .p7m originale (firmato)'), 0);
    expect(labels, contains('Salva solo il file estratto (.xml)'));
    expect(labels, contains('Salva fattura leggibile (PDF)'));
    expect(labels.where((l) => l?.contains('password') ?? false), isEmpty);
    await tester.tap(find.text('Annulla'));
    await tester.pumpAndSettle();
  });

  testWidgets('Fattura .xml semplice: niente scheda Firme, XML o PDF', (
    tester,
  ) async {
    await bigScreen(tester);
    await tester.pumpWidget(const P7mApp());
    await openFromOutside(tester, 'IT01234567890_PRC58.xml');
    expect(find.text('Fattura elettronica XML'), findsOneWidget);
    expect(find.text('Firme'), findsNothing);
    expect(find.text('Netto da pagare'), findsOneWidget);
    expect(find.text('2.137,60 €'), findsOneWidget);
    await tester.tap(find.byTooltip('Condividi'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(find.text('Condividi file XML originale'), findsOneWidget);
    expect(find.text('Condividi fattura leggibile (PDF)'), findsOneWidget);
    expect(find.textContaining('.p7m'), findsNothing);
    await tester.tap(find.text('Annulla'));
    await tester.pumpAndSettle();
  });

  testWidgets('Lotto: si passa dalla prima alla seconda fattura', (tester) async {
    await bigScreen(tester);
    await tester.pumpWidget(const P7mApp());
    await openFromOutside(tester, 'IT01234567890_FPR03.xml');
    expect(find.text('Lotto di 2 documenti'), findsOneWidget);
    expect(find.text('N. 123 del 18/12/2014'), findsOneWidget);
    await tester.tap(find.text('2 · n. 456'));
    await tester.pumpAndSettle();
    expect(find.textContaining('N. 456'), findsOneWidget);
    expect(find.text('2.440,00 €'), findsWidgets);
  });

  testWidgets('Notifica di scarto: errori spiegati in italiano semplice', (
    tester,
  ) async {
    await bigScreen(tester);
    await tester.pumpWidget(const P7mApp());
    await openFromOutside(tester, 'IT01234567890_A1B2C_NS_001.xml');
    expect(find.text('Notifica SdI'), findsOneWidget);
    expect(find.text('Notifica di scarto (NS)'), findsOneWidget);
    expect(find.textContaining('entro 5 giorni'), findsOneWidget);
    expect(find.text('Codice 00305'), findsOneWidget);
    expect(find.textContaining('quasi sempre è digitata male'), findsOneWidget);
    expect(find.byIcon(Icons.cancel), findsOneWidget);
  });

  testWidgets('Ricevuta di consegna: esito positivo', (tester) async {
    await bigScreen(tester);
    await tester.pumpWidget(const P7mApp());
    await openFromOutside(tester, 'IT01234567890_11111_RC_001.xml');
    expect(find.text('Ricevuta di consegna (RC)'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    await tester.tap(find.text('Mostra XML originale'));
    await tester.pumpAndSettle();
    expect(find.byType(XmlSourcePage), findsOneWidget);
  });

  testWidgets('Fattura XML rotta: messaggio chiaro e testo visibile', (tester) async {
    await bigScreen(tester);
    await tester.pumpWidget(const P7mApp());
    await tester.runAsync(() async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'app.vcuria.p7m/files',
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('openFile', {
            'bytes': fx('IT01234567890_ROTTA.xml'),
            'name': 'IT01234567890_ROTTA.xml',
          }),
        ),
        (_) {},
      );
      for (var i = 0; i < 40; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pump();
    expect(find.textContaining('l’XML non è valido o è incompleto'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Vista fattura su schermo piccolo 320x480 senza overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final f = parseXmlContent(fx('IT01234567890_A1B2C.xml')).fattura!;
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: FatturaView(fattura: f, onExportPdf: (_) {}))),
    );
    for (var i = 0; i < 12; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });

  for (final (larghezza, scala) in [(360.0, 1.0), (360.0, 1.3), (320.0, 2.0)]) {
    testWidgets('Salva e Condividi PDF alti uguali: $larghezza x$scala', (tester) async {
      tester.view.physicalSize = Size(larghezza, 740);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scala;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FatturaView(
              fattura: parseXmlContent(fx('IT01234567890_A1B2C.xml')).fattura!,
              onExportPdf: (_) {},
            ),
          ),
        ),
      );
      Finder pulsante(String testo) =>
          find.ancestor(of: find.text(testo), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
      await tester.scrollUntilVisible(find.text('Condividi PDF'), 200,
          scrollable: find.byType(Scrollable).first);
      final salva = tester.getRect(find.descendant(of: pulsante('Salva PDF'), matching: find.byType(Material)));
      final condividi = tester.getRect(find.descendant(of: pulsante('Condividi PDF'), matching: find.byType(Material)));
      expect(salva.height, condividi.height);
      final testo = tester.getRect(find.text('Condividi PDF'));
      expect(testo.top - condividi.top, greaterThanOrEqualTo(8));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Allegati: tocco apre, tasto salva; PDF leggibile dai pulsanti', (
    tester,
  ) async {
    final f = parseXmlContent(fx('IT01234567890_A1B2C.xml')).fattura!;
    final opened = <String>[];
    final saved = <String>[];
    final exports = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FatturaView(
            fattura: f,
            onExportPdf: exports.add,
            onOpenAllegato: (a) => opened.add(a.nomeFile),
            onSaveAllegato: (a) => saved.add(a.nomeFile),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Salva PDF'));
    await tester.tap(find.text('Condividi PDF'));
    expect(exports, [false, true]);
    await tester.scrollUntilVisible(find.text('Foto_montaggio.png'), 300, scrollable: find.descendant(of: find.byKey(const Key('fattura')), matching: find.byType(Scrollable)).first);
    await tester.ensureVisible(find.text('Fattura_2026-0147.pdf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fattura_2026-0147.pdf'));
    await tester.ensureVisible(find.byTooltip('Salva allegato').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Salva allegato').last);
    expect(opened, ['Fattura_2026-0147.pdf']);
    expect(saved, ['Foto_montaggio.png']);
  });
}
