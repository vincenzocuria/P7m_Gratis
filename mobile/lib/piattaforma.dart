import 'package:flutter/foundation.dart';

/// true su iPhone e iPad: lì acquisti e schede delle app passano dall'App Store.
bool get suApple => defaultTargetPlatform == TargetPlatform.iOS;

/// Il nome del negozio da scrivere nei testi (mai «Google Play» su iPhone).
String get nomeNegozio => suApple ? 'App Store' : 'Google Play';

/// Il numero di ogni app su App Store (`https://apps.apple.com/app/id<numero>`), per package
/// Android. Lo assegna App Store Connect alla creazione dell'app: finché un'app non è qui,
/// su iPhone non compare in «Altre app» (e se non ce n'è nessuna la voce non c'è).
const idAppStore = <String, String>{};
