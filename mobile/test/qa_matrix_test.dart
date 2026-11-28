// Matrice di prove "da utente": temi chiaro/scuro, carattere grande,
// schermo piccolo, orizzontale e tablet su home, fattura, notifiche SdI, guida,
// privacy e informazioni. Ogni scenario scorre tutta la pagina e deve chiudersi
// senza overflow né eccezioni. Con P7M_QA=<cartella> salva anche gli screenshot
// (con font veri):  $env:P7M_QA='C:\percorso'; flutter test test/qa_matrix_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:p7m_gratis/fattura_view.dart';
import 'package:p7m_gratis/main.dart';

final qaOutput = Platform.environment['P7M_QA'];

Future<void> loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    loader.addFont(
      Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
    );
  }
  await loader.load();
}

class Device {
  const Device(this.name, this.width, this.height, [this.dpr = 2.0]);
  final String name;
  final double width;
  final double height;
  final double dpr;
}

const devices = [
  Device('telefono', 411, 891, 2.625),
  Device('piccolo', 320, 480, 1.5),
  Device('orizzontale', 891, 411, 2.625),
  Device('tablet', 800, 1280, 2),
];

Future<void> open(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'app.vcuria.p7m/files',
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('openFile', {
          'bytes': File('test/fixtures/fatturapa/$name').readAsBytesSync(),
          'name': name,
        }),
      ),
      (_) {},
    );
    for (var i = 0; i < 80; i++) {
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

final reported = <String>[];

/// Fallisce mostrando anche il widget che ha causato l'errore (overflow compreso).
void expectClean(WidgetTester tester) {
  final thrown = tester.takeException();
  if (thrown == null) return;
  final text = reported.join('\n---\n');
  reported.clear();
  fail('$thrown\n${text.length > 1500 ? text.substring(0, 1500) : text}');
}

Future<void> scrollAll(WidgetTester tester) async {
  final lists = find.byType(Scrollable);
  if (lists.evaluate().isEmpty) return;
  final target = lists.first;
  for (var i = 0; i < 40; i++) {
    await tester.drag(target, const Offset(0, -240), warnIfMissed: false);
    await tester.pump();
    expectClean(tester);
  }
}

void main() {
  final key = GlobalKey();
  var fontsLoaded = false;

  Future<void> setup(
    WidgetTester tester,
    Device d,
    Brightness brightness,
    double scale,
  ) async {
    if (qaOutput != null && !fontsLoaded) {
      final fonts =
          '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
      await tester.runAsync(() async {
        await loadFont('Roboto', [
          'assets/fonts/Roboto-Regular.ttf',
          'assets/fonts/Roboto-Bold.ttf',
          '$fonts/roboto-medium.ttf',
        ]);
        await loadFont('MaterialIcons', ['$fonts/materialicons-regular.otf']);
      });
      fontsLoaded = true;
    }
    reported.clear();
    final previousHandler = FlutterError.onError;
    FlutterError.onError = (details) {
      reported.add(details.toString());
      previousHandler?.call(details);
    };
    addTearDown(() => FlutterError.onError = previousHandler);
    tester.view.physicalSize = Size(d.width * d.dpr, d.height * d.dpr);
    tester.view.devicePixelRatio = d.dpr;
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearAllTestValues();
    });
    rootBundle.clear(); // la cache dell'informativa è legata al test precedente
    await tester.pumpWidget(RepaintBoundary(key: key, child: const P7mApp()));
    await tester.pumpAndSettle();
  }

  Future<void> shot(WidgetTester tester, String file) async {
    if (qaOutput == null) return;
    // Ombre vere delle card (nei test sono sostituite da un bordo nero).
    debugDisableShadows = false;
    (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).markNeedsPaint();
    await tester.pump();
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(
        pixelRatio: tester.view.devicePixelRatio,
      );
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$qaOutput/$file.png').writeAsBytesSync(
        data!.buffer.asUint8List(),
      );
    });
    debugDisableShadows = true;
  }

  const scenarios = <String, String>{
    'fattura': 'IT01234567890_A1B2C.xml.p7m',
    'fattura_semplificata': 'IT01234567890_S0001.xml',
    'notifica_scarto': 'IT01234567890_11111_NS_001.xml',
    'notifica_consegna': 'IT01234567890_11111_RC_001.xml',
    'notifica_decorrenza': 'IT01234567890_11111_DT_001.xml',
  };

  for (final dark in [false, true]) {
    for (final scale in [1.0, 2.0]) {
      for (final d in devices) {
        final tag = '${dark ? 'scuro' : 'chiaro'}_x$scale'.replaceAll('.', '_');
        for (final e in scenarios.entries) {
          testWidgets('${e.key} · $tag · ${d.name}', (tester) async {
            await setup(
              tester,
              d,
              dark ? Brightness.dark : Brightness.light,
              scale,
            );
            await open(tester, e.value);
            final materialApp = tester.widget<MaterialApp>(
              find.byType(MaterialApp),
            );
            expect(materialApp.themeMode, ThemeMode.system);
            final context = tester.element(find.byType(Scaffold).first);
            expect(
              Theme.of(context).brightness,
              dark ? Brightness.dark : Brightness.light,
            );
            await shot(tester, '${e.key}_${tag}_${d.name}');
            await scrollAll(tester);
            expectClean(tester);
          });
        }
        testWidgets('home, guida, privacy, informazioni · $tag · ${d.name}', (
          tester,
        ) async {
          await setup(
            tester,
            d,
            dark ? Brightness.dark : Brightness.light,
            scale,
          );
          await shot(tester, 'home_${tag}_${d.name}');
          await scrollAll(tester);
          await tester.tap(find.byTooltip('Informazioni e sviluppatore'));
          await tester.pumpAndSettle();
          await shot(tester, 'info_${tag}_${d.name}');
          await scrollAll(tester);
          expectClean(tester);
          await tester.ensureVisible(find.text('Come funziona'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Come funziona'));
          await tester.pumpAndSettle();
          await shot(tester, 'guida_${tag}_${d.name}');
          await tester.scrollUntilVisible(
            find.textContaining('Da Informazioni'),
            300,
            maxScrolls: 200,
          );
          expectClean(tester);
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Privacy'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Privacy'));
          for (var i = 0; i < 60; i++) {
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
            await tester.pump();
            if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
          }
          await tester.pump(const Duration(seconds: 1));
          await shot(tester, 'privacy_${tag}_${d.name}');
          expect(
            find.textContaining('Multimedia Services di Amato Helena', findRichText: true),
            findsWidgets,
          );
          await scrollAll(tester);
          expectClean(tester);
        });
      }
    }
  }
}