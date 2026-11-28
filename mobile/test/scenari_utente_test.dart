// Scenari "da utente": file come arrivano da WhatsApp, Gmail o dal file
// manager, e le scelte offerte da Salva / Condividi.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:p7m_gratis/core/p7m.dart';
import 'package:p7m_gratis/main.dart';
import 'package:p7m_gratis/pdf_export.dart';

Uint8List fixture(String name) =>
    File('test/fixtures/scenari/$name').readAsBytesSync();

Future<void> showSheet(WidgetTester tester, Widget sheet) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showModalBottomSheet<SaveChoice>(
            context: context,
            isScrollControlled: true,
            builder: (_) => sheet,
          ),
          child: const Text('Apri'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Apri'));
  await tester.pumpAndSettle();
}

void main() {
  group('Apertura file come da utente', () {
    test('P7M con PDF da WhatsApp: PDF estratto, firma integra', () {
      final doc = decodeDocument((
        fixture('contratto.pdf.p7m'),
        'contratto.pdf.p7m',
      ));
      expect(doc.name, 'contratto.pdf');
      expect(isPdf(doc.bytes), isTrue);
      expect(doc.isPlainPdf, isFalse);
      expect(doc.signers.single.integrity, isTrue);
      expect(doc.signers.single.name, contains('Mario Rossi'));
      expect(doc.pdfSignaturesUncertain, isFalse);
    });
    test('P7M in Base64 (Gmail/PEC)', () {
      final doc = decodeDocument((
        fixture('contratto_base64.pdf.p7m'),
        'contratto_base64.pdf.p7m',
      ));
      expect(isPdf(doc.bytes), isTrue);
      expect(doc.signers.single.integrity, isTrue);
    });
    test('Doppia busta .p7m.p7m: due firme, nome pulito', () {
      final doc = decodeDocument((
        fixture('contratto_doppia.pdf.p7m.p7m'),
        'contratto_doppia.pdf.p7m.p7m',
      ));
      expect(doc.name, 'contratto_doppia.pdf');
      expect(doc.signers, hasLength(2));
      expect(doc.signers.every((s) => s.integrity == true), isTrue);
    });
    test('Fattura elettronica XML firmata', () {
      final doc = decodeDocument((
        fixture('IT01234567890_00001.xml.p7m'),
        'IT01234567890_00001.xml.p7m',
      ));
      expect(doc.name, 'IT01234567890_00001.xml');
      expect(String.fromCharCodes(doc.bytes), contains('FatturaElettronica'));
      expect(doc.signers.single.integrity, isTrue);
    });
    test('Immagine e Word firmati', () {
      final image = decodeDocument((fixture('foto.jpg.p7m'), 'foto.jpg.p7m'));
      expect(image.name, 'foto.jpg');
      expect(image.bytes.sublist(0, 3), [255, 216, 255]);
      final word = decodeDocument((
        fixture('lettera.docx.p7m'),
        'lettera.docx.p7m',
      ));
      expect(word.name, 'lettera.docx');
      expect(word.signers.single.integrity, isTrue);
    });
    test('Nome con spazi, parentesi e accenti', () {
      const name = 'Verbale assemblea 12-11 (copia) àè.pdf.p7m';
      final doc = decodeDocument((fixture('contratto.pdf.p7m'), name));
      expect(doc.name, 'Verbale assemblea 12-11 (copia) àè.pdf');
      expect(doc.originalName, name);
      expect(originalSaveName(doc.originalName!), name);
    });
    test('P7M ricevuto senza estensione: si salva come .p7m', () {
      final doc = decodeDocument((fixture('contratto.pdf.p7m'), 'DOC-WA0003'));
      expect(doc.name, 'DOC-WA0003.pdf');
      expect(originalSaveName(doc.originalName!), 'DOC-WA0003.p7m');
    });
    test('File corrotto o finto: errore, nessun crash', () {
      expect(
        () => decodeDocument((fixture('corrotto.pdf.p7m'), 'corrotto.pdf.p7m')),
        throwsA(anything),
      );
      expect(
        () => decodeDocument((fixture('finto.p7m'), 'finto.p7m')),
        throwsA(anything),
      );
    });
    test('P7M grande (400 pagine)', () {
      final doc = decodeDocument((fixture('grande.pdf.p7m'), 'grande.pdf.p7m'));
      expect(isPdf(doc.bytes), isTrue);
      expect(doc.signers.single.integrity, isTrue);
    });
  });

  group('Cifratura reale, non euristica', () {
    test('La parola /Encrypt nel testo non rende il PDF cifrato', () {
      final bytes = fixture('parola_encrypt_nel_testo.pdf');
      expect(String.fromCharCodes(bytes), contains('/Encrypt'));
      expect(hasPdfEncryption(bytes), isFalse);
      expect(
        decodeDocument((bytes, 'manuale.pdf')).pdfSignaturesUncertain,
        isFalse,
      );
    });
    test('Solo restrizioni: cifrato ma senza password di apertura', () {
      expect(hasPdfEncryption(fixture('solo_restrizioni_aes-256.pdf')), isTrue);
    });
  });

  group('Motore PDF nativo: password solo se serve davvero', () {
    setUpAll(() async {
      await pdfrxInitialize();
    });
    for (final name in [
      'solo_restrizioni_aes-256.pdf',
      'solo_restrizioni_rc4-128.pdf',
      'parola_encrypt_nel_testo.pdf',
    ]) {
      test('$name si apre senza password', () async {
        expect(await pdfRequiresPassword(fixture(name)), isFalse);
      });
    }
    test('PDF con password di apertura la richiede', () async {
      final bytes = File('test/fixtures/encrypted_aes-256.pdf')
          .readAsBytesSync();
      expect(await pdfRequiresPassword(bytes), isTrue);
    });
    test('P7M con PDF solo restrizioni: nessuna richiesta password', () async {
      final doc = decodeDocument((
        fixture('solo_restrizioni_aes-256.pdf.p7m'),
        'atto.pdf.p7m',
      ));
      expect(doc.pdfSignaturesUncertain, isTrue);
      expect(await pdfRequiresPassword(doc.bytes), isFalse);
    });
    test('P7M con PDF protetto da password: richiesta corretta', () async {
      final doc = decodeDocument((
        fixture('con_password.pdf.p7m'),
        'riservato.pdf.p7m',
      ));
      expect(await pdfRequiresPassword(doc.bytes), isTrue);
      final copy = await pdfWithoutPassword(
        doc.bytes,
        passwordProvider: () => 'utente123',
      );
      expect(await pdfRequiresPassword(copy), isFalse);
    });
    test('PDF danneggiato: nessuna opzione password', () async {
      expect(
        await pdfRequiresPassword(
          Uint8List.fromList('%PDF-1.7 rotto'.codeUnits),
        ),
        isFalse,
      );
    });
  });

  group('Foglio Salva / Condividi', () {
    testWidgets('P7M: originale firmato per primo, poi solo il PDF', (
      tester,
    ) async {
      await showSheet(
        tester,
        const SaveOptionsSheet(
          offerOriginal: true,
          originalExtension: 'p7m',
          documentExtension: 'pdf',
        ),
      );
      expect(find.text('Salva .p7m originale (firmato)'), findsOneWidget);
      expect(find.text('Salva solo il file estratto (.pdf)'), findsOneWidget);
      expect(find.textContaining('password'), findsNothing);
      final original = tester.getTopLeft(
        find.text('Salva .p7m originale (firmato)'),
      );
      final extracted = tester.getTopLeft(
        find.text('Salva solo il file estratto (.pdf)'),
      );
      expect(original.dy, lessThan(extracted.dy));
      await tester.tap(find.text('Salva .p7m originale (firmato)'));
      await tester.pumpAndSettle();
    });
    testWidgets('Condividi usa il verbo giusto', (tester) async {
      await showSheet(
        tester,
        const SaveOptionsSheet(
          share: true,
          offerOriginal: true,
          originalExtension: 'p7m',
          documentExtension: 'xml',
        ),
      );
      expect(find.text('Condividi .p7m originale (firmato)'), findsOneWidget);
      expect(
        find.text('Condividi solo il file estratto (.xml)'),
        findsOneWidget,
      );
      expect(find.textContaining('Salva'), findsNothing);
    });
    testWidgets('P7M con PDF che ha davvero una password: tre scelte', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await showSheet(
        tester,
        const SaveOptionsSheet(
          offerOriginal: true,
          offerRemovePassword: true,
          originalExtension: 'p7m',
          documentExtension: 'pdf',
        ),
      );
      expect(find.text('Salva .p7m originale (firmato)'), findsOneWidget);
      expect(find.text('Salva PDF senza password'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
    test('Nomi per il salvataggio dell’originale', () {
      expect(signedExtension('a.pdf.p7m'), 'p7m');
      expect(signedExtension('a.pdf.P7M'), 'p7m');
      expect(signedExtension('firma.p7s'), 'p7s');
      expect(signedExtension('documento'), 'p7m');
      expect(originalSaveName('a.pdf.P7M'), 'a.pdf.P7M');
      expect(originalSaveName(''), 'documento.p7m');
      expect(originalSaveName('allegato.pdf'), 'allegato.pdf.p7m');
      expect(fileExtension('fattura.XML'), 'xml');
      expect(fileExtension('senza'), isNull);
    });
  });
}
