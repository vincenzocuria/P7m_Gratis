// Salvataggio dall'inizio alla fine: pulsante, scelte, password, file scritto.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:p7m_gratis/core/p7m.dart';
import 'package:p7m_gratis/main.dart';
import 'package:p7m_gratis/pdf_export.dart';
import 'package:p7m_gratis/pdf_preview.dart';
import 'package:pdfrx/pdfrx.dart';

class SelettoreFinto extends FilePickerPlatform {
  bool restituisceCartella = false;
  Uint8List? bytes;
  String? nome;
  var chiamate = 0;
  var annulla = false;
  Object? errore;

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    Function(FilePickerStatus)? onFileSaving,
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    chiamate++;
    if (errore != null) throw errore!;
    if (annulla) return null;
    this.bytes = bytes;
    nome = fileName;
    return Uri.file(
      restituisceCartella ? '/cartella/Prova' : '/cartella/scelto da me.${fileName.split('.').last}',
    );
  }
}

void main() {
  const percorsi = MethodChannel('plugins.flutter.io/path_provider');
  late SelettoreFinto selettore;
  late Directory cartella;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await pdfrxInitialize();
  });
  setUp(() {
    FilePickerPlatform.instance = selettore = SelettoreFinto();
    cartella = Directory.systemTemp.createTempSync('salva');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(percorsi, (_) async => cartella.path);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(percorsi, null);
    cartella.deleteSync(recursive: true);
  });

  Uint8List file(String path) => File('test/fixtures/$path').readAsBytesSync();

  Future<void> attendi(WidgetTester tester, bool Function() pronto) async {
    for (var i = 0; i < 150 && !pronto(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(pronto(), isTrue);
    await tester.pump(const Duration(milliseconds: 400));
  }

  bool vede(Finder f) => f.evaluate().isNotEmpty;

  Future<void> apri(WidgetTester tester, String path) async {
    await tester.pumpWidget(const P7mApp());
    (tester.state(find.byType(Home)) as dynamic).showDocument(
      decodeDocument((file(path), path.split('/').last)),
    );
    await tester.pump();
  }

  Future<void> scegli(WidgetTester tester, String voce) async {
    await tester.tap(find.byTooltip('Salva'));
    await attendi(tester, () => vede(find.text(voce)));
    await tester.tap(find.text(voce));
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('P7M originale: identico, con il suo nome', (tester) async {
    await apri(tester, 'fatturapa/IT01234567890_A1B2C.xml.p7m');
    await scegli(tester, 'Salva .p7m originale (firmato)');
    await attendi(tester, () => selettore.nome != null);
    expect(selettore.nome, 'IT01234567890_A1B2C.xml.p7m');
    expect(selettore.bytes, file('fatturapa/IT01234567890_A1B2C.xml.p7m'));
    await attendi(tester, () => vede(find.textContaining('Documento salvato')));
    expect(find.text('Documento salvato: scelto da me.p7m'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Se torna la cartella, il messaggio non la spaccia per il file', (tester) async {
    selettore.restituisceCartella = true;
    await apri(tester, 'fatturapa/IT01234567890_FPR01.xml');
    await scegli(tester, 'Salva file XML originale');
    await attendi(tester, () => vede(find.textContaining('Documento salvato')));
    expect(find.text('Documento salvato'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('P7M: solo il file estratto', (tester) async {
    await apri(tester, 'fatturapa/IT01234567890_A1B2C.xml.p7m');
    await scegli(tester, 'Salva solo il file estratto (.xml)');
    await attendi(tester, () => selettore.nome != null);
    expect(selettore.nome, 'IT01234567890_A1B2C.xml');
    expect(String.fromCharCodes(selettore.bytes!.take(5)), '<?xml');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Fattura leggibile in PDF', (tester) async {
    await apri(tester, 'fatturapa/IT01234567890_FPR01.xml');
    await scegli(tester, 'Salva fattura leggibile (PDF)');
    await attendi(tester, () => selettore.nome != null);
    expect(selettore.nome, endsWith('.pdf'));
    expect(isPdf(selettore.bytes!), isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Annullare la scelta: nessun messaggio, si può riprovare', (tester) async {
    selettore.annulla = true;
    await apri(tester, 'fatturapa/IT01234567890_FPR01.xml');
    await scegli(tester, 'Salva file XML originale');
    await attendi(tester, () => selettore.chiamate == 1);
    expect(find.byType(SnackBar), findsNothing);
    selettore.annulla = false;
    await scegli(tester, 'Salva file XML originale');
    await attendi(tester, () => selettore.nome != null);
    expect(selettore.bytes, file('fatturapa/IT01234567890_FPR01.xml'));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Errore durante il salvataggio: lo si dice e si può riprovare', (tester) async {
    selettore.errore = PlatformException(code: 'SAVE');
    await apri(tester, 'fatturapa/IT01234567890_FPR01.xml');
    await scegli(tester, 'Salva file XML originale');
    await attendi(tester, () => vede(find.text('Esportazione non riuscita')));
    expect(
      tester.widget<IconButton>(
        find.ancestor(of: find.byIcon(Icons.save_alt), matching: find.byType(IconButton)).first,
      ).onPressed,
      isNotNull,
    );
    await tester.pumpWidget(const SizedBox());
  });

  for (final (path, password, nome) in [
    ('encrypted_aes-256.pdf', 'test-password', 'encrypted_aes-256_senza_password.pdf'),
    ('encrypted_aes-256.pdf.p7m', 'test-password', 'encrypted_aes-256_senza_password.pdf'),
  ]) {
    testWidgets('Senza password: $path', (tester) async {
      await apri(tester, path);
      // L'anteprima chiede la password: si annulla, la si darà al salvataggio.
      await attendi(tester, () => vede(find.byType(PdfPasswordDialog)));
      await tester.tap(find.text('Annulla'));
      await attendi(tester, () => !vede(find.byType(PdfPasswordDialog)));
      await scegli(tester, 'Salva PDF senza password');
      await attendi(tester, () => vede(find.byType(PdfExportConsentDialog)));
      expect(find.textContaining('non contiene firme valide'),
          path.endsWith('p7m') ? findsOneWidget : findsNothing);
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.tap(find.text('Continua'));
      await attendi(tester, () => vede(find.byType(PdfPasswordDialog)));
      await tester.enterText(find.byType(TextField), 'sbagliata');
      await tester.tap(find.text('Apri'));
      await attendi(tester, () => vede(find.text('Password errata. Riprova.')));
      await tester.enterText(find.byType(TextField), password);
      await tester.tap(find.text('Apri'));
      await attendi(tester, () => selettore.nome != null);
      expect(selettore.nome, nome);
      expect(await tester.runAsync(() => pdfRequiresPassword(selettore.bytes!)), isFalse);
      expect(hasPdfEncryption(selettore.bytes!), isFalse);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Senza password dopo averla già data: non la richiede', (tester) async {
    await apri(tester, 'encrypted_aes-256.pdf');
    await attendi(tester, () => vede(find.byType(PdfPasswordDialog)));
    await tester.enterText(find.byType(TextField), 'test-password');
    await tester.tap(find.text('Apri'));
    final dynamic home = tester.state(find.byType(Home));
    await attendi(tester, () => home.unlockedPassword != null);
    await scegli(tester, 'Salva PDF senza password');
    await attendi(tester, () => vede(find.byType(PdfExportConsentDialog)));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(find.text('Continua'));
    await attendi(tester, () => selettore.nome != null);
    expect(find.byType(PdfPasswordDialog), findsNothing);
    expect(await tester.runAsync(() => pdfRequiresPassword(selettore.bytes!)), isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Conferma senza password: leggibile su schermo piccolo a caratteri grandi', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      const MaterialApp(home: PdfExportConsentDialog(signed: true)),
    );
    expect(tester.takeException(), isNull);
  });
}
