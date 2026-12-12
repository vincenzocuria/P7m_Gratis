import 'package:flutter/foundation.dart';

/// true su iPhone e iPad.
bool get suApple => defaultTargetPlatform == TargetPlatform.iOS;

/// Nome del negozio: mai «Google Play» su iPhone (Guideline 2.3.10).
String get nomeNegozio => suApple ? 'App Store' : 'Google Play';

/// Sottotitolo della vetrina «Altre app», diverso per piattaforma.
String get sottotitoloAltreApp => suApple
    ? 'Scopri le altre nostre app su vcuria.app.'
    : 'Le altre nostre app, gratuite e senza pubblicità.';

/// Numero App Store Connect (`https://apps.apple.com/app/id…`), chiave = package Android.
/// Se manca, su iPhone si apre il sito (mai Google Play).
const idAppStore = <String, String>{};
