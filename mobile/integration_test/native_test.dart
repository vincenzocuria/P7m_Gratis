import 'dart:convert';
import 'dart:io';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:p7m_gratis/help.dart';
import 'package:p7m_gratis/main.dart';
import 'package:pdfrx/pdfrx.dart';

import '../test/pdf_broken_page_test.dart' show pdfWithBrokenPage;
import 'fixtures.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Apertura, motore nativo, testo e PDF sul dispositivo', (
    tester,
  ) async {
    await tester.pumpWidget(const P7mApp());
    await tester.pumpAndSettle();
    if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
    await tester.pumpAndSettle();
    await binding.takeScreenshot('welcome');
    final dynamic state = tester.state(find.byType(Home));
    await state.receive({
      'bytes': base64Decode(textP7m),
      'name': 'documento.txt.p7m',
    });
    for (
      var i = 0;
      i < 100 && state.assessments.any((dynamic a) => a == null);
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.text('documento.txt'), findsOneWidget);
    expect(find.text('Documento di prova mobile'), findsOneWidget);
    expect(
      state.assessments.single.trusted,
      false,
      reason: 'Una radice sintetica incorporata non deve essere fidata; il bridge nativo deve rispondere',
    );
    await tester.tap(find.text('Firme'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    await binding.takeScreenshot('firme');
    final cancelledCheck = state.checkRevocation() as Future<void>;
    await tester.pumpAndSettle();
    expect(find.text('Controllo revoca online'), findsOneWidget);
    expect(state.checkingRevocation, false);
    await tester.tap(find.text('Annulla'));
    await tester.pumpAndSettle();
    await cancelledCheck;
    expect(state.checkingRevocation, false);
    await state.receive({
      'bytes': base64Decode(pdfP7m),
      'name': 'determina.pdf.p7m',
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text('Documento'));
    await tester.pumpAndSettle();
    expect(find.byType(PdfViewer), findsOneWidget);
    await tester.runAsync(() async {
      final pdf = await PdfDocument.openData(state.doc.bytes);
      expect(pdf.pages.length, 1);
      final rendered = await pdf.pages.first.render();
      expect(
        rendered,
        isNotNull,
        reason: 'Il motore nativo deve renderizzare la pagina',
      );
      rendered?.dispose();
      await pdf.dispose();
      await Future<void>.delayed(const Duration(seconds: 3));
    });
    await tester.pumpAndSettle();
    await binding.takeScreenshot('pdf');
    final pdfBytes = state.doc.bytes;
    await state.receive({'bytes': pdfBytes, 'name': 'documento.pdf'});
    await tester.pumpAndSettle();
    expect(state.doc.isPlainPdf, true);
    expect(find.text('PDF'), findsOneWidget);
    expect(find.text('Firme'), findsNothing);
    expect(find.text('Controlla revoca online'), findsNothing);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 3)),
    );
    await tester.pumpAndSettle();
    await binding.takeScreenshot('pdf-semplice');
    // Un PDF con una pagina illeggibile: fino alla 1.5.1 chiudeva l'app.
    await state.receive({
      'bytes': pdfWithBrokenPage(),
      'name': 'pagina_rotta.pdf',
    });
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 3)),
    );
    await tester.pumpAndSettle();
    expect(find.text('pagina_rotta.pdf'), findsOneWidget);
    expect(find.byType(PdfViewer), findsOneWidget);
    await binding.takeScreenshot('pdf-pagina-rotta');
    await tester.tap(find.byTooltip('Impostazioni'));
    await tester.pumpAndSettle();
    expect(find.text('Versione $appVersion'), findsOneWidget);
    // Let the platform compositor present the dialog before capturing its pixels.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 1)),
    );
    await tester.pumpAndSettle();
    await binding.takeScreenshot('impostazioni');
    await tester.scrollUntilVisible(
      find.text('Come funziona'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Come funziona'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Come funziona'));
    await tester.pumpAndSettle();
    expect(find.text('1. Apri un documento'), findsOneWidget);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 1)),
    );
    await tester.pumpAndSettle();
    await binding.takeScreenshot('guida');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Informativa privacy'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Informativa privacy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Informativa privacy'));
    await tester.pumpAndSettle();
    final privacy = tester
        .widget<SelectableText>(find.byType(SelectableText))
        .data!;
    expect(privacy, contains('support@vcuria.app'));
    expect(privacy, contains('24 ore'));
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(
      state.doc.isPlainPdf,
      true,
      reason: 'Consultare la guida non perde il documento',
    );
    unawaited(state.clearDocuments() as Future<void>);
    await tester.pumpAndSettle();
    for (var i = 0; i < 50 && state.busy; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.busy, false);
    expect(
      find.text('Documento chiuso e copie temporanee cancellate'),
      findsOneWidget,
    );
    expect(find.byType(PdfViewer), findsNothing);
    expect(find.text('Apri un documento'), findsOneWidget);
  });
}
