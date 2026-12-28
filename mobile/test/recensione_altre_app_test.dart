import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:p7m_gratis/altre_app.dart';
import 'package:p7m_gratis/core/p7m.dart';
import 'package:p7m_gratis/main.dart';
import 'package:p7m_gratis/piattaforma.dart';
import 'package:p7m_gratis/supported_formats.dart';
import 'package:p7m_gratis/uso.dart';

const canale = MethodChannel('dev.britannio.in_app_review');
const percorsi = MethodChannel('plugins.flutter.io/path_provider');

void main() {
  final uso = UsoApp.instance;
  final chiamate = <String>[];
  late Directory cartella;

  setUp(() {
    uso.azzera();
    chiamate.clear();
    cartella = Directory.systemTemp.createTempSync('uso');
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(canale, (call) async {
      chiamate.add(call.method);
      return call.method == 'isAvailable' ? true : null;
    });
    m.setMockMethodCallHandler(percorsi, (_) async => cartella.path);
  });
  tearDown(() {
    uso.azzera();
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(canale, null);
    m.setMockMethodCallHandler(percorsi, null);
    cartella.deleteSync(recursive: true);
  });

  // showDocument fuori da runAsync: il timer usa così il tempo finto di pump.
  final documento = decodeDocument((
    File('test/fixtures/valid.p7m').readAsBytesSync(),
    'prova.p7m',
  ));
  Future<void> apri(WidgetTester tester) async {
    (tester.state(find.byType(Home)) as dynamic).showDocument(documento);
    await tester.pump();
  }

  int richieste() => chiamate.where((c) => c == 'requestReview').length;

  Future<void> passa(WidgetTester tester, Duration tempo, {bool Function()? finche}) async {
    await tester.pump(tempo);
    // Le scritture su disco finiscono nel tempo reale: su un computer lento
    // possono volerci più di pochi istanti, quindi si aspetta l'esito atteso.
    for (var i = 0; i < 8 || (finche != null && !finche() && i < 500); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
  }

  void inPrimoPiano(WidgetTester tester) =>
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

  testWidgets('Recensione: dal terzo documento, dopo la lettura, una volta sola', (tester) async {
    inPrimoPiano(tester);
    await tester.pumpWidget(const P7mApp());
    for (var i = 0; i < 2; i++) {
      await apri(tester);
      await passa(tester, const Duration(seconds: 31));
    }
    expect(richieste(), 0);
    await apri(tester);
    await passa(tester, const Duration(seconds: 20));
    expect(richieste(), 0, reason: 'troppo presto');
    await passa(tester, const Duration(seconds: 11), finche: () => richieste() > 0);
    expect(richieste(), 1);
    await apri(tester);
    await passa(tester, const Duration(seconds: 31));
    expect(richieste(), 1, reason: 'non si insiste');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Recensione: non mentre si salva o si tocca, poi in un momento tranquillo', (tester) async {
    inPrimoPiano(tester);
    uso.documentiAperti = 5;
    await tester.pumpWidget(const P7mApp());
    await apri(tester);
    await passa(tester, const Duration(seconds: 28));
    await tester.tap(find.byTooltip('Salva'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SaveOptionsSheet), findsOneWidget);
    await passa(tester, const Duration(seconds: 30));
    expect(richieste(), 0, reason: 'foglio Salva aperto');
    await tester.tap(find.text('Annulla'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SaveOptionsSheet), findsNothing);
    await passa(tester, const Duration(seconds: 5));
    expect(richieste(), 0, reason: 'appena toccato lo schermo');
    await passa(tester, const Duration(seconds: 16), finche: () => richieste() > 0);
    expect(richieste(), 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Recensione: mai se si inizia a salvare mentre lo store risponde', (tester) async {
    inPrimoPiano(tester);
    uso.documentiAperti = 5;
    await uso.chiediRecensione(momentoAdatto: () => false);
    expect(richieste(), 0);
    expect(uso.ultimaRichiesta, isNull);
  });

  testWidgets('Recensione: mai da un’altra pagina o con un documento non aperto', (tester) async {
    inPrimoPiano(tester);
    uso.documentiAperti = 5;
    await tester.pumpWidget(const P7mApp());
    await apri(tester);
    await tester.tap(find.byTooltip('Impostazioni'));
    await tester.pump();
    await passa(tester, const Duration(seconds: 31));
    expect(richieste(), 0);
    await tester.tap(find.byType(BackButton));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(BackButton), findsNothing);
    final aperti = uso.documentiAperti;
    final dynamic home = tester.state(find.byType(Home));
    await tester.runAsync(
      () => home.receive({
        'bytes': Uint8List.fromList('ciao'.codeUnits),
        'name': 'nota.txt',
      }) as Future<void>,
    );
    await tester.pump();
    await passa(tester, const Duration(seconds: 31));
    expect(uso.documentiAperti, aperti);
    expect(richieste(), 0);
    await tester.pumpWidget(const SizedBox());
  });

  test('Attesa di 120 giorni e valori salvati senza dati dei documenti', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    uso.documentiAperti = 9;
    final adesso = DateTime(2027, 6, 1);
    uso.ultimaRichiesta = adesso.subtract(const Duration(days: 119));
    expect(uso.puoChiedereRecensione(adesso), isFalse);
    uso.ultimaRichiesta = adesso.subtract(const Duration(days: 120));
    expect(uso.puoChiedereRecensione(adesso), isTrue);
    await uso.nascondiSuggerimento();
    final testo = File('${cartella.path}/uso.json').readAsStringSync();
    expect(testo, contains('"aperti":9'));
    uso.azzera();
    await uso.load();
    expect(uso.documentiAperti, 9);
    expect(uso.suggerimentoNascosto, isTrue);
    File('${cartella.path}/uso.json').writeAsStringSync('rotto');
    uso.azzera();
    await uso.load();
    expect(uso.documentiAperti, 0);
  });

  testWidgets('Home: ApriPEC si nasconde e non compare sopra un documento', (tester) async {
    await tester.pumpWidget(const P7mApp());
    expect(find.byKey(const Key('suggerimento_apripec')), findsOneWidget);
    await apri(tester);
    expect(find.byKey(const Key('suggerimento_apripec')), findsNothing);
    expect(find.byKey(const Key('altre_app_home')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const P7mApp());
    await tester.ensureVisible(find.byTooltip('Nascondi suggerimento'));
    await tester.tap(find.byTooltip('Nascondi suggerimento'));
    await tester.pump();
    expect(find.byKey(const Key('suggerimento_apripec')), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('altre_app_home')));
    await tester.tap(find.byKey(const Key('altre_app_home')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('foglio_altre_app')), findsOneWidget);
    expect(altreAppVisibili.first, apriPec);
  });

  testWidgets('File email: si propone ApriPEC solo per .eml e .msg', (tester) async {
    late BuildContext contesto;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            contesto = c;
            return const Scaffold();
          },
        ),
      ),
    );
    for (final (nome, atteso) in [
      ('postacert.EML', findsOneWidget),
      ('mail.msg', findsOneWidget),
      ('foto.jpg', findsNothing),
      (null, findsNothing),
    ]) {
      showOpenErrorDialog(contesto, unsupportedFileMessage, fileName: nome);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('errore_apripec')), atteso, reason: nome);
      await tester.tap(find.text('Ho capito'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('iPhone: solo app presenti su App Store, niente ApriPEC', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      expect(altreAppVisibili, isNotEmpty);
      expect(altreAppVisibili.every((a) => idAppStore.containsKey(a.pacchetto)), isTrue);
      expect(apriPecDisponibile, isFalse);
      expect(indirizziRecensione.single, contains('id6846017585'));
      await tester.pumpWidget(const P7mApp());
      expect(find.byKey(const Key('suggerimento_apripec')), findsNothing);
      expect(find.textContaining('ApriPEC'), findsNothing);
      expect(find.byKey(const Key('altre_app_home')), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
