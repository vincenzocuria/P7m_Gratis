import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:path_provider/path_provider.dart';

/// Quanto è stata usata l'app, in un file privato sul dispositivo: solo un
/// conteggio e due scelte, mai nomi o contenuti dei documenti.
class UsoApp extends ChangeNotifier {
  UsoApp._();
  static final UsoApp instance = UsoApp._();

  /// Documenti aperti senza errori prima di chiedere una recensione.
  static const documentiMinimi = 3;

  /// Attesa minima fra due richieste.
  static const intervallo = Duration(days: 120);

  int documentiAperti = 0;
  DateTime? ultimaRichiesta;
  bool suggerimentoNascosto = false;

  static Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/uso.json');

  Future<void> load() async {
    try {
      final file = await _file();
      if (!file.existsSync()) return;
      final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final aperti = data['aperti'];
      if (aperti is int && aperti >= 0) documentiAperti = aperti;
      final richiesta = data['richiesta'];
      if (richiesta is int) {
        ultimaRichiesta = DateTime.fromMillisecondsSinceEpoch(richiesta);
      }
      suggerimentoNascosto = data['nascosto'] == true;
    } catch (_) {
      // File assente o illeggibile: si riparte da zero.
    }
  }

  Future<void> _save() async {
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'aperti': documentiAperti,
          'richiesta': ultimaRichiesta?.millisecondsSinceEpoch,
          'nascosto': suggerimentoNascosto,
        }),
      );
    } catch (_) {
      // I valori restano validi per questa sessione.
    }
  }

  Future<void> documentoAperto() {
    documentiAperti++;
    return _save();
  }

  Future<void> nascondiSuggerimento() {
    suggerimentoNascosto = true;
    notifyListeners();
    return _save();
  }

  bool puoChiedereRecensione([DateTime? adesso]) {
    if (documentiAperti < documentiMinimi) return false;
    final ultima = ultimaRichiesta;
    return ultima == null ||
        (adesso ?? DateTime.now()).difference(ultima).abs() >= intervallo;
  }

  /// Mostra la finestra ufficiale dello store, che decide da sola se comparire.
  /// Nessuna domanda prima e nessun filtro sul voto: lo vietano Google e Apple.
  /// [momentoAdatto] si ricontrolla subito prima: mentre lo store risponde si
  /// può avere già toccato Salva.
  Future<void> chiediRecensione({bool Function()? momentoAdatto}) async {
    if (!puoChiedereRecensione()) return;
    try {
      final store = InAppReview.instance;
      if (!await store.isAvailable()) return;
      if (!puoChiedereRecensione() || momentoAdatto?.call() == false) return;
      // Segnata prima della chiamata: un errore non deve ripetere la richiesta.
      ultimaRichiesta = DateTime.now();
      final salvataggio = _save();
      await store.requestReview();
      await salvataggio;
    } catch (_) {
      // Store assente o non raggiungibile: l'app continua senza avvisi.
    }
  }

  @visibleForTesting
  void azzera() {
    documentiAperti = 0;
    ultimaRichiesta = null;
    suggerimentoNascosto = false;
  }
}
