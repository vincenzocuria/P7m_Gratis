// Screenshot store 1080x1920 della vista fattura, con font veri (Roboto e
// Material Icons). Si generano solo con P7M_SHOTS=<cartella>:
//   $env:P7M_SHOTS='C:\percorso'; flutter test test/screenshots_fattura_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:p7m_gratis/fattura_view.dart';
import 'package:p7m_gratis/main.dart';

Future<void> loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    final bytes = File(path).readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

void main() {
  final output = Platform.environment['P7M_SHOTS'];
  final skip = output == null || output.isEmpty;

  testWidgets('Screenshot vista fattura', (tester) async {
    final flutterRoot = Platform.environment['FLUTTER_ROOT']!;
    final fonts = '$flutterRoot/bin/cache/artifacts/material_fonts';
    await tester.runAsync(() async {
      await loadFont('Roboto', [
        'assets/fonts/Roboto-Regular.ttf',
        'assets/fonts/Roboto-Bold.ttf',
        '$fonts/roboto-medium.ttf',
      ]);
      await loadFont('MaterialIcons', ['$fonts/materialicons-regular.otf']);
    });
    // Ombre vere delle card (nei test sono sostituite da un bordo nero).
    debugDisableShadows = false;
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: const P7mApp()));
    const name = 'IT01234567890_A1B2C.xml.p7m';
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
        if (find.byType(FatturaView).evaluate().isNotEmpty) break;
      }
    });
    await tester.pumpAndSettle();

    Future<void> shot(String file) async {
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2.625);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$output/$file').writeAsBytesSync(data!.buffer.asUint8List());
        expect(image.width, 1080);
        expect(image.height, 1920);
      });
    }

    await shot('fattura_1_riepilogo_1080x1920.png');
    final list = find.descendant(of: find.byKey(const PageStorageKey('fattura')), matching: find.byType(Scrollable)).first;
    Future<void> toTop(String text) async {
      await tester.scrollUntilVisible(find.text(text), 200, scrollable: list);
      final y = tester.getTopLeft(find.text(text)).dy;
      await tester.drag(list, Offset(0, -(y - 232)));
    }

    await toTop('Righe (5)');
    await tester.pumpAndSettle();
    await shot('fattura_2_righe_iva_1080x1920.png');
    await toTop('Riepilogo IVA');
    await tester.pumpAndSettle();
    await shot('fattura_3_riepilogo_pagamento_1080x1920.png');
    await toTop('Allegati (2)');
    await tester.pumpAndSettle();
    await shot('fattura_4_allegati_1080x1920.png');
    debugDisableShadows = true;
  }, skip: skip);
}
