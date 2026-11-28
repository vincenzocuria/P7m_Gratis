// PDF leggibile della fattura: si apre, ha il testo giusto, una pagina per
// documento del lotto, e caratteri italiani ed euro corretti.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';
import 'package:p7m_gratis/core/fatturapa.dart';
import 'package:p7m_gratis/fattura_pdf.dart';

Uint8List fx(String name) =>
    File('test/fixtures/fatturapa/$name').readAsBytesSync();

Future<Uint8List> render(String name) {
  final f = parseXmlContent(fx(name)).fattura!;
  return fatturaPdf(
    f,
    regular: pw.Font.ttf(
      File('assets/fonts/Roboto-Regular.ttf').readAsBytesSync().buffer.asByteData(),
    ),
    bold: pw.Font.ttf(
      File('assets/fonts/Roboto-Bold.ttf').readAsBytesSync().buffer.asByteData(),
    ),
    nomeFile: name,
  );
}

Future<String> pdfText(Uint8List bytes) async {
  final doc = await PdfDocument.openData(bytes);
  try {
    final buffer = StringBuffer();
    for (final page in doc.pages) {
      buffer.writeln((await page.loadText())?.fullText ?? '');
    }
    return buffer.toString();
  } finally {
    await doc.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Fattura arredi: PDF valido con cedente, totale, IBAN e allegati', () async {
    final bytes = await render('IT01234567890_A1B2C.xml');
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    final text = await pdfText(bytes);
    expect(text, contains('Officine Lombarde Arredi S.r.l.'));
    expect(text, contains('2026/0147'));
    expect(text, contains('3.782,00 €'));
    expect(text, contains('IT60 X054 2811 1010 0000 0123 456'));
    expect(text, contains('Fattura_2026-0147.pdf'));
    expect(text, contains('Copia di cortesia'));
  });

  test('Accenti in Latin-1 resi correttamente', () async {
    final text = await pdfText(await render('IT01234567890_RF21A.xml'));
    expect(text, contains('Città Aperta'));
    expect(text, contains('N2.2'));
  });

  test('Lotto: un documento per pagina', () async {
    final bytes = await render('IT01234567890_FPA03.xml');
    final doc = await PdfDocument.openData(bytes);
    expect(doc.pages.length, 2);
    await doc.dispose();
  });

  test('Semplificata e parcella con ritenuta', () async {
    expect(await pdfText(await render('IT01234567890_S0001.xml')), contains('78,20 €'));
    final parcella = await pdfText(await render('IT01234567890_PRC58.xml'));
    expect(parcella, contains('Netto da pagare'));
    expect(parcella, contains('2.137,60 €'));
  });

  test('Nome del PDF', () {
    final f = parseXmlContent(fx('IT01234567890_A1B2C.xml')).fattura!;
    expect(fatturaPdfName(f, 'IT01234567890_A1B2C.xml.p7m'),
        'Fattura_2026-0147_2026-10-14.pdf');
    final lotto = parseXmlContent(fx('IT01234567890_FPA03.xml')).fattura!;
    expect(fatturaPdfName(lotto, 'IT01234567890_FPA03.xml.p7m'),
        'Lotto_IT01234567890_FPA03_2_documenti.pdf');
    final nc = parseXmlContent(fx('IT01234567890_NC012.xml')).fattura!;
    expect(fatturaPdfName(nc, 'x.xml'), 'Nota_di_credito_NC-12_2026-11-05.pdf');
  });
}
