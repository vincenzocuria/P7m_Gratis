import 'package:flutter/foundation.dart';

/// true su iPhone e iPad.
bool get suApple => defaultTargetPlatform == TargetPlatform.iOS;

/// Nome del negozio: mai «Google Play» su iPhone (Guideline 2.3.10).
String get nomeNegozio => suApple ? 'App Store' : 'Google Play';

/// Sottotitolo della vetrina «Altre app».
const sottotitoloAltreApp = 'Le altre nostre app, senza pubblicità.';

/// Numero App Store (`https://apps.apple.com/app/id…`), chiave = package Android.
/// Solo app già pubblicate: su iPhone la vetrina mostra soltanto queste.
const idAppStore = <String, String>{
  'it.soldia.app': '6846012373',
  'app.vcuria.categia': '6845453879',
  'app.vcuria.svitati': '6847224327',
};

/// Pagina dello store dove scrivere una recensione di P7M Viewer.
List<String> get indirizziRecensione => suApple
    ? const ['https://apps.apple.com/app/id6846017585?action=write-review']
    : const [
        'market://details?id=app.vcuria.p7m_gratis',
        'https://play.google.com/store/apps/details?id=app.vcuria.p7m_gratis',
      ];
