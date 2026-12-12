import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:p7m_gratis/altre_app.dart';
import 'package:p7m_gratis/app_theme.dart';
import 'package:p7m_gratis/main.dart';
import 'package:p7m_gratis/piattaforma.dart';

void main() {
  tearDown(() {
    AppSettings.instance.value = AppThemeChoice.sistema;
    AppSettings.instance.accentIndex.value = 0;
  });

  test('Tutti i sei colori d’accento sono disponibili', () {
    expect(AppThemes.accents.map((a) => a.name).toList(), [
      'Verde',
      'Blu',
      'Viola',
      'Mattone',
      'Ambra',
      'Grafite',
    ]);
  });

  testWidgets('Impostazioni: colori liberi, senza Pro né lucchetti', (tester) async {
    await tester.pumpWidget(const P7mApp());
    await tester.tap(find.byTooltip('Impostazioni'));
    await tester.pumpAndSettle();

    expect(find.text('Colore dell’app'), findsOneWidget);
    expect(find.text('Scegli il colore d’accento dell’app.'), findsOneWidget);
    expect(find.text('Pro'), findsNothing);
    expect(find.byKey(const Key('scopri_pro')), findsNothing);
    expect(find.byIcon(Icons.lock_outline), findsNothing);
    expect(find.byIcon(Icons.workspace_premium_outlined), findsNothing);

    for (var i = 0; i < AppThemes.accents.length; i++) {
      expect(find.byKey(Key('accento_$i')), findsOneWidget);
      await tester.tap(find.byKey(Key('accento_$i')));
      await tester.pumpAndSettle();
      expect(AppSettings.instance.accentIndex.value, i);
      expect(find.text('P7M Viewer Pro'), findsNothing);
      expect(find.textContaining('Sblocca Pro'), findsNothing);
    }
  });

  test('Vetrina Altre app: sottotitoli e link senza Google Play su iOS', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    expect(suApple, isTrue);
    expect(nomeNegozio, 'App Store');
    expect(sottotitoloAltreApp, 'Scopri le altre nostre app su vcuria.app.');
    expect(sottotitoloAltreApp.toLowerCase(), isNot(contains('google play')));
    expect(altreAppDisponibili, isTrue);
    expect(altreAppVisibili, isNotEmpty);
    for (final app in altreAppVisibili) {
      expect(app.sito.toLowerCase(), isNot(contains('play.google.com')));
      expect(app.sito, startsWith('https://vcuria.app'));
    }
  });

  test('Vetrina Altre app: su Android resta il sottotitolo naturale', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    expect(suApple, isFalse);
    expect(nomeNegozio, 'Google Play');
    expect(sottotitoloAltreApp, 'Le altre nostre app, gratuite e senza pubblicità.');
  });

  testWidgets('Foglio Altre app non cita Google Play su iOS', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => mostraAltreApp(context),
              child: const Text('Apri vetrina'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Apri vetrina'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('foglio_altre_app')), findsOneWidget);
    expect(find.text('Scopri le altre nostre app su vcuria.app.'), findsOneWidget);
    expect(find.textContaining('Google Play'), findsNothing);
  });
}
