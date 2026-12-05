// Correzioni 1.4.4: IVA nelle semplificate (TD07), testo per p7m danneggiati.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:p7m_gratis/core/fatturapa.dart';
import 'package:p7m_gratis/core/p7m.dart';

Uint8List fx(String name) => File('test/fixtures/fatturapa/$name').readAsBytesSync();

void main() {
  test('semplificata: la riga mostra imposta o aliquota, mai «IVA» vuoto', () {
    final f = parseXmlContent(fx('IT01234567890_S0001.xml')).fattura!;
    for (final r in f.corpi.single.righe) {
      expect(r.ivaTesto(), isNotEmpty, reason: r.descrizione);
    }
  });

  test('p7m finto o danneggiato: messaggio dedicato, non «non supportato»', () {
    expect(
      () => decodeDocument((Uint8List.fromList('questo non e un file firmato'.codeUnits), 'finto.p7m')),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          allOf(contains('danneggiato'), isNot(contains('non supportato'))),
        ),
      ),
    );
  });
}
