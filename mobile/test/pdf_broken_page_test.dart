import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:p7m_gratis/pdf_export.dart';
import 'package:p7m_gratis/pdf_preview.dart';
import 'package:pdfrx/pdfrx.dart';

/// Un PDF che si apre ma con la seconda pagina illeggibile (oggetto mancante).
/// Con pdfrx 2.6.5 l'app moriva: la memoria del file veniva liberata due volte.
Uint8List pdfWithBrokenPage() {
  final out = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  void object(String body) {
    offsets.add(out.length);
    out.write('${offsets.length} 0 obj\n$body\nendobj\n');
  }

  object('<< /Type /Catalog /Pages 2 0 R >>');
  object('<< /Type /Pages /Kids [3 0 R 9 0 R] /Count 2 >>');
  object('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] >>');
  final xref = out.length;
  out.write('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
  for (final offset in offsets) {
    out.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  out.write(
    'trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R >>\n'
    'startxref\n$xref\n%%EOF\n',
  );
  return Uint8List.fromList(latin1.encode(out.toString()));
}

void main() {
  setUpAll(() async => pdfrxInitialize());

  test('un PDF con una pagina illeggibile si apre senza chiudere l\'app', () async {
    for (var i = 0; i < 20; i++) {
      final document = await PdfDocument.openData(pdfWithBrokenPage());
      expect(document.pages, hasLength(2));
      await document.dispose();
      expect(await pdfRequiresPassword(pdfWithBrokenPage()), isFalse);
    }
    // La liberazione della memoria avviene in differita: lascia che finisca.
    await Future<void>.delayed(const Duration(milliseconds: 500));
  });

  testWidgets('l\'anteprima mostra la pagina buona', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PasswordPdfPreview(
            bytes: pdfWithBrokenPage(),
            name: 'pagina_rotta.pdf',
          ),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('Impossibile aprire'), findsNothing);
    expect(find.textContaining('non si è aperto'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
