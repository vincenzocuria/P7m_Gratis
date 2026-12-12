// Matrice di prove "da utente" per i quattro temi (Chiaro, Scuro, Tenue,
// Sistema), con carattere normale e 2x, su telefono, schermo piccolo,
// orizzontale e tablet. Ogni schermata viene scorsa tutta: niente overflow,
// niente eccezioni e contrasto WCAG verificato su ogni testo e icona visibile
// (testo >= 4,5:1, testo grande e icone >= 3:1).
// Con P7M_QA=<cartella> salva anche gli screenshot con i font veri:
//   $env:P7M_QA='C:\percorso'; flutter test test/theme_qa_test.dart
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:p7m_gratis/app_theme.dart';
import 'package:p7m_gratis/core/certificate_service.dart';
import 'package:p7m_gratis/core/p7m.dart';
import 'package:p7m_gratis/core/revocation.dart';
import 'package:p7m_gratis/fattura_view.dart';
import 'package:p7m_gratis/main.dart';
import 'package:p7m_gratis/supported_formats.dart';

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
  const Device(this.name, this.width, this.height, this.dpr);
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

/// Temi provati; "sistema" con il telefono in modalità scura.
const themes = <String, (AppThemeChoice, Brightness)>{
  'chiaro': (AppThemeChoice.chiaro, Brightness.light),
  'scuro': (AppThemeChoice.scuro, Brightness.light),
  'tenue': (AppThemeChoice.tenue, Brightness.light),
  'sistema-scuro': (AppThemeChoice.sistema, Brightness.dark),
};

// ---------------------------------------------------------------- contrasto

double _lin(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
double luminance(Color c) =>
    0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b);
double contrast(Color a, Color b) {
  final la = luminance(a), lb = luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

Color over(Color top, Color bottom) => Color.alphaBlend(top, bottom);

/// Colore di sfondo effettivo dietro un elemento, risalendo l'albero.
Color backgroundOf(Element element, ThemeData theme) {
  final layers = <Color>[];
  element.visitAncestorElements((ancestor) {
    final w = ancestor.widget;
    Color? c;
    if (w is Material && w.type != MaterialType.transparency) {
      c = w.color ?? (w.type == MaterialType.canvas ? theme.canvasColor : null);
    } else if (w is ColoredBox) {
      c = w.color;
    } else if (w is DecoratedBox && w.decoration is BoxDecoration) {
      c = (w.decoration as BoxDecoration).color;
    } else if (w is Ink && w.decoration is BoxDecoration) {
      c = (w.decoration as BoxDecoration?)?.color;
    }
    if (c != null && c.a > 0) {
      layers.add(c);
      if (c.a >= 1) return false;
    }
    return true;
  });
  var bg = theme.colorScheme.surface;
  for (final c in layers.reversed) {
    bg = over(c, bg);
  }
  return bg;
}

/// Controlla ogni testo e icona visibile; restituisce i problemi trovati.
List<String> auditContrast(WidgetTester tester) {
  final problems = <String>[];
  final theme = Theme.of(tester.element(find.byType(Scaffold).last));
  void check(Element e, String text, TextStyle? style) {
    final fg = style?.color;
    if (fg == null || text.trim().isEmpty) return;
    // Testi disabilitati (WCAG li esclude): opacità ridotta di Material.
    if (fg.a < 0.6) return;
    final bg = backgroundOf(e, theme);
    final ratio = contrast(over(fg, bg), bg);
    final icon = (style?.fontFamily ?? '').contains('MaterialIcons');
    final size = style?.fontSize ?? 14;
    final bold = (style?.fontWeight?.value ?? 400) >= 700;
    final large = size >= 24 || (size >= 18.66 && bold);
    final needed = icon || large ? 3.0 : 4.5;
    if (ratio < needed) {
      problems.add(
        '${icon ? 'icona' : '"${text.length > 40 ? '${text.substring(0, 40)}…' : text}"'} '
        '${ratio.toStringAsFixed(2)}:1 < $needed (testo ${fg.toARGB32().toRadixString(16)} su ${bg.toARGB32().toRadixString(16)})',
      );
    }
  }

  for (final e in find.byType(RichText).evaluate()) {
    final render = e.renderObject;
    if (render is! RenderParagraph || !render.attached) continue;
    final root = render.text;
    void visit(InlineSpan span, TextStyle? inherited) {
      final style = inherited?.merge(span.style) ?? span.style;
      if (span is TextSpan) {
        if (span.text != null) check(e, span.text!, style);
        for (final child in span.children ?? const <InlineSpan>[]) {
          visit(child, style);
        }
      }
    }

    visit(root, null);
  }
  for (final e in find.byType(EditableText).evaluate()) {
    final w = e.widget as EditableText;
    check(e, w.controller.text, w.style);
  }
  return problems.toSet().toList();
}

void expectReadable(WidgetTester tester, String where) {
  final problems = auditContrast(tester);
  expect(
    problems,
    isEmpty,
    reason: 'Contrasto insufficiente in $where:\n${problems.join('\n')}',
  );
}

// ---------------------------------------------------------------- azioni

Future<void> openFile(WidgetTester tester, String path) async {
  final name = path.split('/').last;
  await tester.runAsync(() async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'app.vcuria.p7m/files',
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('openFile', {
          'bytes': File('test/fixtures/$path').readAsBytesSync(),
          'name': name,
        }),
      ),
      (_) {},
    );
    for (var i = 0; i < 100; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump();
      if (find.byType(TabBar).evaluate().isNotEmpty ||
          find.byType(FatturaView).evaluate().isNotEmpty ||
          find.byType(NotificaView).evaluate().isNotEmpty) {
        break;
      }
    }
  });
  await tester.pump();
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
        find.byType(LinearProgressIndicator).evaluate().isEmpty) {
      break;
    }
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> scrollAll(WidgetTester tester, String where) async {
  final lists = find.byType(Scrollable);
  if (lists.evaluate().isEmpty) return;
  final target = lists.last;
  for (var i = 0; i < 30; i++) {
    await tester.drag(target, const Offset(0, -260), warnIfMissed: false);
    await tester.pump();
    expect(tester.takeException(), isNull, reason: where);
    if (i % 3 == 0) expectReadable(tester, '$where (scorrendo)');
  }
  expectReadable(tester, '$where (in fondo)');
}

void main() {
  final key = GlobalKey();
  var fontsLoaded = false;

  tearDown(() {
    AppSettings.instance.value = AppThemeChoice.sistema;
    CertificateService.debugRevocation = null;
  });

  Future<void> setup(
    WidgetTester tester,
    Device d,
    (AppThemeChoice, Brightness) theme,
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
    tester.view.physicalSize = Size(d.width * d.dpr, d.height * d.dpr);
    tester.view.devicePixelRatio = d.dpr;
    tester.platformDispatcher.platformBrightnessTestValue = theme.$2;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearAllTestValues();
    });
    AppSettings.instance.value = theme.$1;
    rootBundle.clear();
    await tester.pumpWidget(RepaintBoundary(key: key, child: const P7mApp()));
    await tester.pumpAndSettle();
  }

  Future<void> shot(WidgetTester tester, String file) async {
    if (qaOutput == null) return;
    // Le immagini (logo) si decodificano in modo asincrono: le attendo.
    for (final element in find.byType(Image).evaluate()) {
      final image = element.widget as Image;
      await tester.runAsync(() => precacheImage(image.image, element));
    }
    await tester.pump();
    debugDisableShadows = false;
    // Ridipingo tutto (anche i livelli già in cache) con le ombre vere.
    void repaint(RenderObject r) {
      r.markNeedsPaint();
      r.visitChildren(repaint);
    }

    tester.binding.renderViews.forEach(repaint);
    await tester.pump();
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(
        pixelRatio: tester.view.devicePixelRatio,
      );
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$qaOutput/$file.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
    debugDisableShadows = true;
  }

  Future<void> reveal(WidgetTester tester, Finder f) async {
    // Le liste sono pigre: se l'elemento non è ancora costruito, scorro
    // le liste verticali visibili (prima in su, poi in giù) finché compare.
    for (final delta in [-200.0, 200.0]) {
      if (f.evaluate().isNotEmpty) break;
      final lists = find
          .byWidgetPredicate(
            (w) => w is Scrollable && (w.axisDirection == AxisDirection.down),
          )
          .hitTestable();
      for (final list in lists.evaluate().toList()) {
        for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
          final position = (list as StatefulElement).state as ScrollableState;
          final before = position.position.pixels;
          await tester.drag(
            find.byElementPredicate((e) => e == list),
            Offset(0, -delta),
          );
          await tester.pumpAndSettle();
          if (position.position.pixels == before) break;
        }
        if (f.evaluate().isNotEmpty) break;
      }
    }
  }

  Future<void> tapVisible(WidgetTester tester, Finder f) async {
    await reveal(tester, f);
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
  }

  for (final t in themes.entries) {
    for (final scale in [1.0, 2.0]) {
      for (final d in devices) {
        final tag = '${t.key}_x${scale.toInt()}_${d.name}';
        void scenario(String name, Future<void> Function(WidgetTester) body) {
          testWidgets('$name · $tag', (tester) async {
            await setup(tester, d, t.value, scale);
            final context = tester.element(find.byType(Scaffold).first);
            final dark =
                t.value.$1 == AppThemeChoice.scuro ||
                (t.value.$1 == AppThemeChoice.sistema &&
                    t.value.$2 == Brightness.dark);
            expect(
              Theme.of(context).brightness,
              dark ? Brightness.dark : Brightness.light,
            );
            await body(tester);
            expect(tester.takeException(), isNull);
          });
        }

        scenario('home e impostazioni', (tester) async {
          expectReadable(tester, 'home');
          await shot(tester, 'home_$tag');
          await tester.tap(find.byTooltip('Impostazioni'));
          await tester.pumpAndSettle();
          expectReadable(tester, 'impostazioni');
          expect(find.textContaining('Versione 1.5.1 (23)'), findsOneWidget);
          expect(find.textContaining('Pubblicata da'), findsNothing);
          await reveal(tester, find.text('Tema'));
          await tester.pumpAndSettle();
          final heights = [
            for (final choice in AppThemeChoice.values)
              tester
                  .getSize(find.bySemanticsLabel('Tema ${choice.label}'))
                  .height,
          ];
          expect(
            heights.every((h) => (h - heights.first).abs() < 1),
            isTrue,
            reason: 'schede tema disallineate: $heights',
          );
          await shot(tester, 'impostazioni_$tag');
          await scrollAll(tester, 'impostazioni');
          await shot(tester, 'impostazioni_fondo_$tag');
          await tapVisible(tester, find.text('Come funziona'));
          await tester.pumpAndSettle();
          expectReadable(tester, 'guida');
          await shot(tester, 'guida_$tag');
          await scrollAll(tester, 'guida');
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
          await tapVisible(tester, find.text('Informativa privacy'));
          await settle(tester);
          expect(
            find.textContaining(
              'Multimedia Services di Amato Helena',
              findRichText: true,
            ),
            findsWidgets,
          );
          await shot(tester, 'privacy_$tag');
          await scrollAll(tester, 'privacy');
        });

        scenario('scelta del tema', (tester) async {
          await tester.tap(find.byTooltip('Impostazioni'));
          await tester.pumpAndSettle();
          for (final choice in AppThemeChoice.values) {
            await tapVisible(
              tester,
              find.bySemanticsLabel('Tema ${choice.label}'),
            );
            await tester.pumpAndSettle();
            expect(AppSettings.instance.value, choice);
            expectReadable(tester, 'impostazioni con tema ${choice.label}');
          }
        });

        scenario('file non supportato', (tester) async {
          expect(find.textContaining('Formati: .p7m'), findsOneWidget);
          expectReadable(tester, 'home con formati');
          final dynamic state = tester.state(find.byType(Home));
          await tester.runAsync(() async {
            await state.receive({
              'bytes': Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]),
              'name': 'foto.jpg',
            });
          });
          await tester.pumpAndSettle();
          expect(find.text('File non supportato'), findsWidgets);
          expect(find.textContaining(supportedFormatsList), findsWidgets);
          expectReadable(tester, 'file non supportato');
          await shot(tester, 'non_supportato_$tag');
          await tester.tap(find.text('Ho capito'));
          await tester.pumpAndSettle();
          expect(find.textContaining('non è supportato'), findsWidgets);
        });

        scenario('fattura e firme', (tester) async {
          await openFile(tester, 'fatturapa/IT01234567890_A1B2C.xml.p7m');
          await settle(tester);
          expectReadable(tester, 'fattura');
          await shot(tester, 'fattura_$tag');
          await scrollAll(tester, 'fattura');
          await tester.tap(find.text('Firme'));
          await settle(tester);
          expectReadable(tester, 'firme fattura');
          await shot(tester, 'fattura_firme_$tag');
          await tester.tap(find.byTooltip('Salva'));
          await tester.pumpAndSettle();
          expectReadable(tester, 'foglio salva');
          await shot(tester, 'salva_$tag');
        });

        scenario('ricevute SdI', (tester) async {
          await openFile(tester, 'fatturapa/IT01234567890_11111_NS_001.xml');
          await settle(tester);
          expectReadable(tester, 'notifica di scarto');
          await shot(tester, 'notifica_scarto_$tag');
          await scrollAll(tester, 'notifica di scarto');
          await openFile(tester, 'fatturapa/IT01234567890_11111_RC_001.xml');
          await settle(tester);
          expectReadable(tester, 'ricevuta di consegna');
          await shot(tester, 'notifica_consegna_$tag');
        });

        scenario('controllo revoca online', (tester) async {
          CertificateService.debugRevocation = (signer, current) async {
            await Future<void>.delayed(const Duration(milliseconds: 20));
            return current.withRevocation(
              RevocationStatus.unknown,
              'Revoca non accertata: rete non disponibile o emittente non raggiungibile',
            );
          };
          await openFile(tester, 'scenari/lettera.docx.p7m');
          await settle(tester);
          expectReadable(tester, 'documento firmato');
          await shot(tester, 'documento_$tag');
          await tester.tap(find.text('Firme'));
          await settle(tester);
          final button = find.text('Controlla revoca online');
          await tapVisible(tester, button);
          await tester.pumpAndSettle();
          expect(find.text('Controllo revoca online'), findsOneWidget);
          expectReadable(tester, 'conferma revoca');
          await shot(tester, 'revoca_conferma_$tag');
          await tester.tap(find.text('Controlla online'));
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 200)),
          );
          await tester.pumpAndSettle();
          // L'esito ora compare in una finestra ben visibile.
          expect(find.text('Revoca non accertata'), findsOneWidget);
          expectReadable(tester, 'esito revoca');
          await shot(tester, 'revoca_esito_$tag');
          await tester.tap(find.text('Chiudi'));
          await tester.pumpAndSettle();
          await reveal(tester, find.textContaining('rete non disponibile'));
          expect(find.textContaining('rete non disponibile'), findsWidgets);
          expectReadable(tester, 'firme dopo il controllo');
          await shot(tester, 'firme_$tag');
          await scrollAll(tester, 'firme');
        });
      }
    }
  }

  testWidgets(
    'Il controllo di contrasto trova bianco su bianco e scuro su scuro',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.light,
          home: Scaffold(
            body: Column(
              children: [
                const Text('Leggibile'),
                Container(
                  color: const Color(0xfffafafa),
                  child: const Text(
                    'Invisibile',
                    style: TextStyle(color: Color(0xffffffff)),
                  ),
                ),
                Card(
                  color: const Color(0xff202020),
                  child: const Icon(Icons.info, color: Color(0xff303030)),
                ),
              ],
            ),
          ),
        ),
      );
      final problems = auditContrast(tester);
      expect(problems.length, 2, reason: problems.join('\n'));
      expect(problems.first, contains('Invisibile'));
      expect(problems.last, contains('icona'));
    },
  );
  test('Coppie di colori dei temi: contrasto WCAG', () {
    final failures = <String>[];
    for (final (name, theme) in [
      ('chiaro', AppThemes.light),
      ('scuro', AppThemes.dark),
      ('tenue', AppThemes.tenue),
    ]) {
      final s = theme.colorScheme;
      final st = theme.status;
      final pairs = <String, (Color, Color, double)>{
        'onSurface/surface': (s.onSurface, s.surface, 4.5),
        'onSurfaceVariant/surface': (s.onSurfaceVariant, s.surface, 4.5),
        'onSurface/card': (s.onSurface, s.surfaceContainerLow, 4.5),
        'onSurfaceVariant/card': (
          s.onSurfaceVariant,
          s.surfaceContainerLow,
          4.5,
        ),
        'onSurfaceVariant/dialog': (
          s.onSurfaceVariant,
          s.surfaceContainerHigh,
          4.5,
        ),
        'onSurface/highest': (s.onSurface, s.surfaceContainerHighest, 4.5),
        'primary/surface': (s.primary, s.surface, 4.5),
        'primary/card': (s.primary, s.surfaceContainerLow, 4.5),
        'onPrimary/primary': (s.onPrimary, s.primary, 4.5),
        'onPrimaryContainer/primaryContainer': (
          s.onPrimaryContainer,
          s.primaryContainer,
          4.5,
        ),
        'onSecondaryContainer/secondaryContainer': (
          s.onSecondaryContainer,
          s.secondaryContainer,
          4.5,
        ),
        'onTertiaryContainer/tertiaryContainer': (
          s.onTertiaryContainer,
          s.tertiaryContainer,
          4.5,
        ),
        'error/surface': (s.error, s.surface, 4.5),
        'error/card': (s.error, s.surfaceContainerLow, 4.5),
        'onError/error': (s.onError, s.error, 4.5),
        'onInverseSurface/inverseSurface': (
          s.onInverseSurface,
          s.inverseSurface,
          4.5,
        ),
        'success/surface': (st.success, s.surface, 4.5),
        'success/card': (st.success, s.surfaceContainerLow, 4.5),
        'onSuccessContainer/successContainer': (
          st.onSuccessContainer,
          st.successContainer,
          4.5,
        ),
        'outline/surface (bordi)': (s.outline, s.surface, 3.0),
      };
      for (final p in pairs.entries) {
        final ratio = contrast(p.value.$1, p.value.$2);
        if (ratio < p.value.$3) {
          failures.add('$name ${p.key}: ${ratio.toStringAsFixed(2)}');
        }
      }
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });

  test('Nessun colore fisso nel codice dell’interfaccia', () {
    final offenders = <String>[];
    for (final f in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      final path = f.path.replaceAll('\\', '/');
      // Il PDF di cortesia è carta bianca stampabile; i temi definiscono i colori.
      if (path.endsWith('app_theme.dart') || path.endsWith('fattura_pdf.dart')) {
        continue;
      }
      if (!path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (RegExp(r'Colors\.(?!transparent)|Color\(0x').hasMatch(lines[i])) {
          offenders.add('$path:${i + 1}: ${lines[i].trim()}');
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('Stub di revoca non usato fuori dai test', () {
    expect(CertificateService.debugRevocation, isNull);
    expect(SignerResult, isNotNull);
  });
}
