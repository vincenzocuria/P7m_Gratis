// Lettura offline di fatture elettroniche FatturaPA (ordinaria FPA12/FPR12
// 1.2.x, compresa la 1.2.4 valida dall'11 gennaio 2027, e semplificata
// FSM10 1.0.x) e dei file messaggio dello SdI (RC, NS, MC, NE, DT, AT...).
//
// Il parser cerca gli elementi per nome locale, quindi accetta qualunque
// prefisso di namespace e ignora elementi sconosciuti di versioni future.
import 'dart:convert';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'fatturapa_codes.dart';

export 'fatturapa_codes.dart';

// ---------------------------------------------------------------------------
// Riconoscimento

/// Decodifica i byte di un XML rispettando BOM e dichiarazione di encoding.
String decodeXmlText(Uint8List bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xef &&
      bytes[1] == 0xbb &&
      bytes[2] == 0xbf) {
    return utf8.decode(bytes.sublist(3), allowMalformed: true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xff && bytes[1] == 0xfe) {
    return _utf16(bytes.sublist(2), littleEndian: true);
  }
  if (bytes.length >= 2 && bytes[0] == 0xfe && bytes[1] == 0xff) {
    return _utf16(bytes.sublist(2), littleEndian: false);
  }
  final head = latin1.decode(
    bytes.sublist(0, bytes.length < 200 ? bytes.length : 200),
  );
  final declared = RegExp(
    r'''encoding\s*=\s*["']([A-Za-z0-9._-]+)["']''',
  ).firstMatch(head)?.group(1)?.toLowerCase();
  if (declared != null &&
      (declared.contains('8859') ||
          declared.contains('1252') ||
          declared == 'latin1' ||
          declared == 'latin-1')) {
    return _windows1252(bytes);
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    // File dichiarato UTF-8 ma scritto in Latin-1: capita con gestionali vecchi.
    return _windows1252(bytes);
  }
}

/// Caratteri 0x80-0x9f di Windows-1252 (€, virgolette, lineette), che in
/// Latin-1 sono codici di controllo invisibili. 0 = non assegnato.
const _cp1252 = [
  0x20ac, 0, 0x201a, 0x0192, 0x201e, 0x2026, 0x2020, 0x2021, //
  0x02c6, 0x2030, 0x0160, 0x2039, 0x0152, 0, 0x017d, 0, //
  0, 0x2018, 0x2019, 0x201c, 0x201d, 0x2022, 0x2013, 0x2014, //
  0x02dc, 0x2122, 0x0161, 0x203a, 0x0153, 0, 0x017e, 0x0178, //
];

String _windows1252(Uint8List bytes) {
  final units = Uint16List(bytes.length);
  for (var i = 0; i < bytes.length; i++) {
    final b = bytes[i];
    final mapped = b >= 0x80 && b < 0xa0 ? _cp1252[b - 0x80] : b;
    units[i] = mapped == 0 ? b : mapped;
  }
  return String.fromCharCodes(units);
}

/// Testo da mostrare, al massimo [limit] caratteri. Si decodifica tutto il
/// file e si accorcia dopo: tagliare i byte può spezzare una lettera accentata.
String previewText(Uint8List bytes, {int limit = 500000}) {
  final text = decodeXmlText(bytes);
  return text.length > limit
      ? '${text.substring(0, limit)}\n\n[Anteprima interrotta: salva il file per vederlo tutto.]'
      : text;
}

String _utf16(Uint8List bytes, {required bool littleEndian}) {
  final units = <int>[];
  for (var i = 0; i + 1 < bytes.length; i += 2) {
    units.add(
      littleEndian
          ? bytes[i] | (bytes[i + 1] << 8)
          : (bytes[i] << 8) | bytes[i + 1],
    );
  }
  return String.fromCharCodes(units);
}

/// True quando i byte sembrano un documento XML (dopo BOM e spazi).
bool looksLikeXml(Uint8List bytes) {
  var i = 0;
  if (bytes.length >= 3 &&
      bytes[0] == 0xef &&
      bytes[1] == 0xbb &&
      bytes[2] == 0xbf) {
    i = 3;
  } else if (bytes.length >= 2 &&
      ((bytes[0] == 0xff && bytes[1] == 0xfe) ||
          (bytes[0] == 0xfe && bytes[1] == 0xff))) {
    return true;
  }
  while (i < bytes.length && i < 4096) {
    final c = bytes[i];
    if (c == 0x20 || c == 0x09 || c == 0x0a || c == 0x0d) {
      i++;
      continue;
    }
    return c == 0x3c; // '<'
  }
  return false;
}

enum XmlKind { fattura, fatturaSemplificata, notifica, altro }

/// Riconosce rapidamente il tipo di XML dalla radice, senza analisi completa.
XmlKind detectXmlKind(Uint8List bytes) {
  if (!looksLikeXml(bytes)) return XmlKind.altro;
  final head = decodeXmlText(
    bytes.length > 8192 ? bytes.sublist(0, 8192) : bytes,
  );
  final root = RegExp(
    r'<(?!\?|!)(?:[A-Za-z_][\w.-]*:)?([A-Za-z_][\w.-]*)',
  ).firstMatch(head)?.group(1);
  if (root == 'FatturaElettronica') return XmlKind.fattura;
  if (root == 'FatturaElettronicaSemplificata') {
    return XmlKind.fatturaSemplificata;
  }
  if (root != null && tipiNotifica.containsKey(root)) return XmlKind.notifica;
  return XmlKind.altro;
}

/// Contenuto strutturato di un XML aperto: fattura, notifica o nessuno dei due.
class XmlContent {
  final FatturaElettronica? fattura;
  final NotificaSdi? notifica;
  final String? error;
  const XmlContent({this.fattura, this.notifica, this.error});
  bool get recognised => fattura != null || notifica != null;
}

/// Analizza i byte di un XML (da usare con compute: nessuna dipendenza UI).
XmlContent parseXmlContent(Uint8List bytes) {
  final kind = detectXmlKind(bytes);
  if (kind == XmlKind.altro) return const XmlContent();
  try {
    final document = XmlDocument.parse(decodeXmlText(bytes));
    final root = document.rootElement;
    if (kind == XmlKind.notifica) {
      return XmlContent(notifica: NotificaSdi.parse(root));
    }
    return XmlContent(fattura: FatturaElettronica.parse(root));
  } catch (e) {
    return XmlContent(
      error: kind == XmlKind.notifica
          ? 'Il file sembra una notifica SdI ma non si riesce a leggerlo.'
          : 'Il file sembra una fattura elettronica ma l’XML non è valido o è incompleto.',
    );
  }
}

/// Nome file SdI: IT01234567890_00001.xml, IT..._FPA01.xml.p7m,
/// IT01234567890_11111_RC_001.xml.
final sdiFileName = RegExp(
  r'^[A-Z]{2}[A-Za-z0-9]{2,28}_[A-Za-z0-9]{1,5}(_(RC|NS|MC|NE|DT|AT|EC|SE|MT)_[A-Za-z0-9]{3})?\.(xml|zip)(\.p7m)?$',
  caseSensitive: false,
);

// ---------------------------------------------------------------------------
// Utilità XML

Iterable<XmlElement> _kids(XmlElement? e, String name) =>
    e == null ? const [] : e.childElements.where((c) => c.localName == name);

XmlElement? _kid(XmlElement? e, String name) {
  for (final c in _kids(e, name)) {
    return c;
  }
  return null;
}

/// Elemento seguendo un percorso "A/B/C" per nomi locali.
XmlElement? _at(XmlElement? e, String path) {
  var current = e;
  for (final part in path.split('/')) {
    current = _kid(current, part);
    if (current == null) return null;
  }
  return current;
}

String? _text(XmlElement? e, String path) {
  final node = path.isEmpty ? e : _at(e, path);
  if (node == null) return null;
  final value = node.innerText.trim();
  return value.isEmpty ? null : value;
}

List<String> _texts(XmlElement? e, String name) => _kids(
  e,
  name,
).map((c) => c.innerText.trim()).where((t) => t.isNotEmpty).toList();

// ---------------------------------------------------------------------------
// Importi in decimale esatto (niente double: 0,1 + 0,2 deve fare 0,30)

class Importo implements Comparable<Importo> {
  static final _scale = BigInt.from(100000000); // 8 decimali
  final BigInt _value;
  const Importo._(this._value);
  static final zero = Importo._(BigInt.zero);

  static Importo? tryParse(String? text) {
    if (text == null) return null;
    final match = RegExp(r'^\s*([+-]?)(\d*)(?:[.,](\d*))?\s*$').firstMatch(text);
    if (match == null || (match[2]!.isEmpty && (match[3] ?? '').isEmpty)) {
      return null;
    }
    final integer = BigInt.parse(match[2]!.isEmpty ? '0' : match[2]!);
    var fraction = (match[3] ?? '').padRight(8, '0');
    if (fraction.length > 8) fraction = fraction.substring(0, 8);
    var value = integer * _scale + BigInt.parse(fraction);
    if (match[1] == '-') value = -value;
    return Importo._(value);
  }

  Importo operator +(Importo other) => Importo._(_value + other._value);
  Importo operator -(Importo other) => Importo._(_value - other._value);
  bool get isZero => _value == BigInt.zero;
  bool get isNegative => _value.isNegative;

  @override
  int compareTo(Importo other) => _value.compareTo(other._value);
  @override
  bool operator ==(Object other) => other is Importo && other._value == _value;
  @override
  int get hashCode => _value.hashCode;

  /// Formato italiano: 1.234,56. [minDecimals] cifre minime, poi si tolgono
  /// gli zeri finali fino a [maxDecimals].
  String format({int minDecimals = 2, int maxDecimals = 8}) {
    final negative = _value.isNegative;
    final abs = _value.abs();
    final integer = abs ~/ _scale;
    var fraction = (abs % _scale).toString().padLeft(8, '0');
    fraction = fraction.substring(0, maxDecimals);
    while (fraction.length > minDecimals && fraction.endsWith('0')) {
      fraction = fraction.substring(0, fraction.length - 1);
    }
    final digits = integer.toString();
    final grouped = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) grouped.write('.');
      grouped.write(digits[i]);
    }
    return '${negative ? '-' : ''}$grouped${fraction.isEmpty ? '' : ',$fraction'}';
  }

  /// Forma del tracciato: "1234.56".
  String toPlain() => format(maxDecimals: 2).replaceAll('.', '').replaceAll(',', '.');

  @override
  String toString() => format();
}

/// "22.00" -> "22%", "4.50" -> "4,5%".
String formatAliquota(String? value) {
  final parsed = Importo.tryParse(value);
  if (parsed == null) return value ?? '';
  return '${parsed.format(minDecimals: 0, maxDecimals: 2)}%';
}

/// Importo con divisa: "1.234,56 €" oppure "1.234,56 USD".
String formatMoney(String? value, [String divisa = 'EUR']) {
  final parsed = Importo.tryParse(value);
  if (parsed == null) return value ?? '';
  final symbol = divisa == 'EUR' ? '€' : divisa;
  return '${parsed.format()} $symbol';
}

/// Quantità senza zeri inutili: "5.00000000" -> "5".
String formatQuantita(String? value) {
  final parsed = Importo.tryParse(value);
  if (parsed == null) return value ?? '';
  return parsed.format(minDecimals: 0);
}

/// "2014-12-18" -> "18/12/2014"; date e ore ISO -> "18/12/2014 12:00".
String formatData(String? value) {
  if (value == null) return '';
  final match = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?',
  ).firstMatch(value.trim());
  if (match == null) return value;
  final date = '${match[3]}/${match[2]}/${match[1]}';
  return match[4] == null ? date : '$date ${match[4]}:${match[5]}';
}

/// IBAN a gruppi di 4 caratteri per leggerlo meglio.
String formatIban(String iban) {
  final clean = iban.replaceAll(RegExp(r'\s'), '').toUpperCase();
  final parts = <String>[];
  for (var i = 0; i < clean.length; i += 4) {
    parts.add(clean.substring(i, i + 4 > clean.length ? clean.length : i + 4));
  }
  return parts.join(' ');
}

// ---------------------------------------------------------------------------
// Modello fattura

class Soggetto {
  final String? denominazione, partitaIva, codiceFiscale, regimeFiscale;
  final String? indirizzo, eori, telefono, email, rea, pec;
  final String? riferimentoAmministrazione;
  final List<String> altriDati;
  const Soggetto({
    this.denominazione,
    this.partitaIva,
    this.codiceFiscale,
    this.regimeFiscale,
    this.indirizzo,
    this.eori,
    this.telefono,
    this.email,
    this.rea,
    this.pec,
    this.riferimentoAmministrazione,
    this.altriDati = const [],
  });

  bool get isEmpty =>
      denominazione == null && partitaIva == null && codiceFiscale == null;

  static String? _nome(XmlElement? anagrafica) {
    if (anagrafica == null) return null;
    final denominazione = _text(anagrafica, 'Denominazione');
    if (denominazione != null) return denominazione;
    final parts = [
      _text(anagrafica, 'Titolo'),
      _text(anagrafica, 'Nome'),
      _text(anagrafica, 'Cognome'),
    ].whereType<String>();
    return parts.isEmpty ? null : parts.join(' ');
  }

  static String? _piva(XmlElement? idFiscale) {
    if (idFiscale == null) return null;
    final paese = _text(idFiscale, 'IdPaese') ?? '';
    final codice = _text(idFiscale, 'IdCodice') ?? '';
    final value = '$paese$codice';
    return value.isEmpty ? null : value;
  }

  static String? indirizzoDa(XmlElement? sede) {
    if (sede == null) return null;
    final via = [
      _text(sede, 'Indirizzo'),
      _text(sede, 'NumeroCivico'),
    ].whereType<String>().join(' ');
    final provincia = _text(sede, 'Provincia');
    final citta = [
      _text(sede, 'CAP'),
      _text(sede, 'Comune'),
      if (provincia != null) '($provincia)',
    ].whereType<String>().join(' ');
    final nazione = _text(sede, 'Nazione');
    final parts = [
      if (via.isNotEmpty) via,
      if (citta.isNotEmpty) citta,
      if (nazione != null && nazione != 'IT') nazione,
    ];
    return parts.isEmpty ? null : parts.join(' – ');
  }

  /// Blocco ordinario (CedentePrestatore, CessionarioCommittente, ecc.).
  factory Soggetto.ordinario(XmlElement? e) {
    if (e == null) return const Soggetto();
    final anagrafici = _kid(e, 'DatiAnagrafici') ?? e;
    final rea = _kid(e, 'IscrizioneREA');
    final contatti = _kid(e, 'Contatti');
    final altri = <String>[];
    final stabile = indirizzoDa(_kid(e, 'StabileOrganizzazione'));
    if (stabile != null) altri.add('Stabile organizzazione: $stabile');
    final rappresentante = _kid(e, 'RappresentanteFiscale');
    if (rappresentante != null) {
      final r = Soggetto.ordinario(rappresentante);
      altri.add(
        'Rappresentante fiscale: ${[r.denominazione, r.partitaIva].whereType<String>().join(' – ')}',
      );
    }
    return Soggetto(
      denominazione: _nome(_kid(anagrafici, 'Anagrafica')),
      partitaIva: _piva(_kid(anagrafici, 'IdFiscaleIVA')),
      codiceFiscale: _text(anagrafici, 'CodiceFiscale'),
      regimeFiscale: _text(anagrafici, 'RegimeFiscale'),
      eori: _text(anagrafici, 'Anagrafica/CodEORI'),
      indirizzo: indirizzoDa(_kid(e, 'Sede')),
      telefono: _text(contatti, 'Telefono'),
      email: _text(contatti, 'Email'),
      rea: rea == null
          ? null
          : [
              _text(rea, 'Ufficio'),
              _text(rea, 'NumeroREA'),
            ].whereType<String>().join(' '),
      riferimentoAmministrazione: _text(e, 'RiferimentoAmministrazione'),
      altriDati: altri,
    );
  }

  /// Cedente della fattura semplificata: campi direttamente nel blocco.
  factory Soggetto.semplificatoCedente(XmlElement? e) {
    if (e == null) return const Soggetto();
    return Soggetto(
      denominazione: _nome(e),
      partitaIva: _piva(_kid(e, 'IdFiscaleIVA')),
      codiceFiscale: _text(e, 'CodiceFiscale'),
      regimeFiscale: _text(e, 'RegimeFiscale'),
      indirizzo: indirizzoDa(_kid(e, 'Sede')),
    );
  }

  /// Cessionario della fattura semplificata.
  factory Soggetto.semplificatoCessionario(XmlElement? e) {
    if (e == null) return const Soggetto();
    final id = _kid(e, 'IdentificativiFiscali');
    final altri = _kid(e, 'AltriDatiIdentificativi');
    return Soggetto(
      denominazione: _nome(altri),
      partitaIva: _piva(_kid(id, 'IdFiscaleIVA')),
      codiceFiscale: _text(id, 'CodiceFiscale'),
      indirizzo: indirizzoDa(_kid(altri, 'Sede')),
    );
  }
}

class RigaFattura {
  final String? numero, descrizione, quantita, unitaMisura, prezzoUnitario;
  final String? prezzoTotale, aliquotaIva, natura, periodo, tipoCessione;
  /// Solo fattura semplificata: imposta indicata sulla riga.
  final String? impostaIva;
  final bool ritenuta;
  final List<String> codiciArticolo, sconti, altriDati;
  const RigaFattura({
    this.numero,
    this.descrizione,
    this.quantita,
    this.unitaMisura,
    this.prezzoUnitario,
    this.prezzoTotale,
    this.aliquotaIva,
    this.natura,
    this.periodo,
    this.tipoCessione,
    this.impostaIva,
    this.ritenuta = false,
    this.codiciArticolo = const [],
    this.sconti = const [],
    this.altriDati = const [],
  });

  /// "22%" oppure "N4" (con natura quando l'aliquota è zero).
  String get iva {
    final aliquota = Importo.tryParse(aliquotaIva);
    if (natura != null && (aliquota == null || aliquota.isZero)) {
      return natura!;
    }
    return formatAliquota(aliquotaIva);
  }

  /// Testo IVA della riga senza etichetta: "22%", "N4", "10% (6,00 €)",
  /// "6,00 €" (semplificata con sola imposta) o vuoto se assente.
  String ivaTesto([String divisa = 'EUR']) {
    final base = iva;
    final imposta = impostaIva == null ? null : formatMoney(impostaIva, divisa);
    if (imposta == null) return base;
    return base.isEmpty ? imposta : '$base ($imposta)';
  }
}

class RiepilogoIva {
  final String? aliquota, natura, imponibile, imposta, esigibilita;
  final String? riferimentoNormativo, speseAccessorie, arrotondamento;
  const RiepilogoIva({
    this.aliquota,
    this.natura,
    this.imponibile,
    this.imposta,
    this.esigibilita,
    this.riferimentoNormativo,
    this.speseAccessorie,
    this.arrotondamento,
  });
}

class Scadenza {
  final String? modalita, scadenza, importo, iban, istituto, beneficiario;
  final String? abi, cab, bic, codicePagamento, giorni, dataRiferimento;
  const Scadenza({
    this.modalita,
    this.scadenza,
    this.importo,
    this.iban,
    this.istituto,
    this.beneficiario,
    this.abi,
    this.cab,
    this.bic,
    this.codicePagamento,
    this.giorni,
    this.dataRiferimento,
  });
}

class Pagamento {
  final String? condizioni;
  final List<Scadenza> dettagli;
  const Pagamento(this.condizioni, this.dettagli);
}

class Allegato {
  final String nome;
  final String? formato, descrizione, compressione;
  final Uint8List bytes;
  const Allegato({
    required this.nome,
    required this.bytes,
    this.formato,
    this.descrizione,
    this.compressione,
  });

  /// Nome con estensione: se manca la deduce da formato o contenuto.
  String get nomeFile {
    final clean = nome
        .split(RegExp(r'[/\\]'))
        .last
        .replaceAll(RegExp(r'[\x00-\x1f:*?"<>|]'), '_')
        .trim();
    final base = clean.isEmpty ? 'allegato' : clean;
    if (RegExp(r'\.[A-Za-z0-9]{2,5}$').hasMatch(base)) return base;
    final ext = estensione;
    return ext == null ? base : '$base.$ext';
  }

  /// Estensione dedotta dal contenuto (più affidabile del campo Formato).
  String? get estensione {
    final b = bytes;
    bool starts(List<int> magic) =>
        b.length >= magic.length &&
        List.generate(magic.length, (i) => b[i] == magic[i]).every((x) => x);
    if (starts([0x25, 0x50, 0x44, 0x46])) return 'pdf';
    if (starts([0xff, 0xd8, 0xff])) return 'jpg';
    if (starts([0x89, 0x50, 0x4e, 0x47])) return 'png';
    if (starts([0x47, 0x49, 0x46, 0x38])) return 'gif';
    if (starts([0x50, 0x4b, 0x03, 0x04])) {
      final f = (formato ?? '').toLowerCase();
      return ['docx', 'xlsx', 'odt', 'ods', 'pptx'].contains(f) ? f : 'zip';
    }
    if (b.isNotEmpty && b.first == 0x30) return 'p7m';
    if (looksLikeXml(b)) return 'xml';
    final f = (formato ?? '').toLowerCase().replaceAll('.', '');
    if (RegExp(r'^[a-z0-9]{2,5}$').hasMatch(f)) return f;
    return null;
  }

  bool get isPdf => estensione == 'pdf';
  bool get isImage => ['jpg', 'png', 'gif'].contains(estensione);
}

class Riferimento {
  final String tipo;
  final String? id, data, cig, cup, righe;
  const Riferimento(this.tipo, {this.id, this.data, this.cig, this.cup, this.righe});
  String get testo => [
    if (id != null) 'n. $id',
    if (data != null) 'del ${formatData(data)}',
    if (cig != null) 'CIG $cig',
    if (cup != null) 'CUP $cup',
    if (righe != null) '(righe $righe)',
  ].join(' ');
}

class CorpoFattura {
  final String? tipoDocumento, divisa, data, numero, importoTotale;
  final String? arrotondamento, art73;
  final List<String> causali;
  final List<String> bollo, ritenute, casse, scontiDocumento;
  final List<Riferimento> riferimenti;
  final List<String> ddt, trasporto;
  final List<RigaFattura> righe;
  final List<RiepilogoIva> riepilogo;
  final List<Pagamento> pagamenti;
  final List<Allegato> allegati;
  final String? fatturaRettificata;
  final bool semplificata;

  const CorpoFattura({
    this.tipoDocumento,
    this.divisa,
    this.data,
    this.numero,
    this.importoTotale,
    this.arrotondamento,
    this.art73,
    this.causali = const [],
    this.bollo = const [],
    this.ritenute = const [],
    this.casse = const [],
    this.scontiDocumento = const [],
    this.riferimenti = const [],
    this.ddt = const [],
    this.trasporto = const [],
    this.righe = const [],
    this.riepilogo = const [],
    this.pagamenti = const [],
    this.allegati = const [],
    this.fatturaRettificata,
    this.semplificata = false,
  });

  String get valuta => divisa ?? 'EUR';

  String get tipoDescrizione {
    final code = tipoDocumento ?? '';
    final text = tipiDocumento[code];
    if (code.isEmpty) return 'Documento';
    return text ?? '$code (tipo non noto)';
  }

  bool get notaCredito => tipiNotaCredito.contains(tipoDocumento);

  /// Totale imponibile e IVA dal riepilogo.
  Importo get totaleImponibile => riepilogo.fold(
    Importo.zero,
    (sum, r) => sum + (Importo.tryParse(r.imponibile) ?? Importo.zero),
  );
  Importo get totaleImposta => riepilogo.fold(
    Importo.zero,
    (sum, r) => sum + (Importo.tryParse(r.imposta) ?? Importo.zero),
  );

  /// Totale documento: quello dichiarato o, se manca, imponibile + IVA
  /// (+ arrotondamento). Nella semplificata somma gli importi delle righe.
  Importo? get totale {
    final declared = Importo.tryParse(importoTotale);
    if (declared != null) return declared;
    if (semplificata) {
      if (righe.isEmpty) return null;
      return righe.fold<Importo>(
        Importo.zero,
        (sum, r) => sum + (Importo.tryParse(r.prezzoTotale) ?? Importo.zero),
      );
    }
    if (riepilogo.isEmpty) return null;
    return totaleImponibile +
        totaleImposta +
        (Importo.tryParse(arrotondamento) ?? Importo.zero);
  }

  bool get totaleCalcolato =>
      Importo.tryParse(importoTotale) == null && totale != null;

  /// Somma delle rate di pagamento (netto a pagare quando c'è ritenuta).
  Importo? get daPagare {
    final values = pagamenti
        .expand((p) => p.dettagli)
        .map((d) => Importo.tryParse(d.importo))
        .whereType<Importo>()
        .toList();
    if (values.isEmpty) return null;
    return values.fold<Importo>(Importo.zero, (a, b) => a + b);
  }

  String get titolo {
    final parts = [
      tipoDescrizione,
      if (numero != null) 'n. $numero',
      if (data != null) 'del ${formatData(data)}',
    ];
    return parts.join(' ');
  }
}

class FatturaElettronica {
  final String versione;
  final bool semplificata;
  final String? formato, progressivo, codiceDestinatario, pecDestinatario;
  final String? idTrasmittente;
  final Soggetto cedente, cessionario, terzo;
  final String? soggettoEmittente;
  final List<CorpoFattura> corpi;
  final bool firmaXades;

  const FatturaElettronica({
    required this.versione,
    required this.semplificata,
    required this.cedente,
    required this.cessionario,
    required this.corpi,
    this.terzo = const Soggetto(),
    this.formato,
    this.progressivo,
    this.codiceDestinatario,
    this.pecDestinatario,
    this.idTrasmittente,
    this.soggettoEmittente,
    this.firmaXades = false,
  });

  bool get versoPa => (formato ?? versione).toUpperCase() == 'FPA12';
  bool get lotto => corpi.length > 1;
  int get numeroAllegati => corpi.fold(0, (n, c) => n + c.allegati.length);

  factory FatturaElettronica.parse(XmlElement root) {
    final semplificata = root.localName == 'FatturaElettronicaSemplificata';
    final header = _kid(root, 'FatturaElettronicaHeader');
    if (header == null) {
      throw const FormatException('FatturaElettronicaHeader mancante');
    }
    final trasmissione = _kid(header, 'DatiTrasmissione');
    final trasmittente = _kid(trasmissione, 'IdTrasmittente');
    final bodies = _kids(root, 'FatturaElettronicaBody').toList();
    if (bodies.isEmpty) {
      throw const FormatException('FatturaElettronicaBody mancante');
    }
    return FatturaElettronica(
      versione: root.getAttribute('versione') ?? '',
      semplificata: semplificata,
      formato: _text(trasmissione, 'FormatoTrasmissione'),
      progressivo: _text(trasmissione, 'ProgressivoInvio'),
      codiceDestinatario: _text(trasmissione, 'CodiceDestinatario'),
      pecDestinatario: _text(trasmissione, 'PECDestinatario'),
      idTrasmittente: trasmittente == null
          ? null
          : '${_text(trasmittente, 'IdPaese') ?? ''}${_text(trasmittente, 'IdCodice') ?? ''}',
      cedente: semplificata
          ? Soggetto.semplificatoCedente(_kid(header, 'CedentePrestatore'))
          : Soggetto.ordinario(_kid(header, 'CedentePrestatore')),
      cessionario: semplificata
          ? Soggetto.semplificatoCessionario(
              _kid(header, 'CessionarioCommittente'),
            )
          : Soggetto.ordinario(_kid(header, 'CessionarioCommittente')),
      terzo: Soggetto.ordinario(
        _kid(header, 'TerzoIntermediarioOSoggettoEmittente'),
      ),
      soggettoEmittente: _text(header, 'SoggettoEmittente'),
      corpi: [
        for (final body in bodies)
          semplificata ? _corpoSemplificato(body) : _corpoOrdinario(body),
      ],
      firmaXades: _kids(root, 'Signature').isNotEmpty,
    );
  }
}

List<Riferimento> _riferimenti(XmlElement? generali) {
  const blocchi = {
    'DatiOrdineAcquisto': 'Ordine d’acquisto',
    'DatiContratto': 'Contratto',
    'DatiConvenzione': 'Convenzione',
    'DatiRicezione': 'Ricezione',
    'DatiFattureCollegate': 'Fattura collegata',
  };
  return [
    for (final entry in blocchi.entries)
      for (final e in _kids(generali, entry.key))
        Riferimento(
          entry.value,
          id: _text(e, 'IdDocumento'),
          data: _text(e, 'Data'),
          cig: _text(e, 'CodiceCIG'),
          cup: _text(e, 'CodiceCUP'),
          righe: _texts(e, 'RiferimentoNumeroLinea').join(', ').nullIfEmpty,
        ),
  ];
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}

String _sconto(XmlElement e, String divisa) {
  final tipo = _text(e, 'Tipo') == 'MG' ? 'Maggiorazione' : 'Sconto';
  final percentuale = _text(e, 'Percentuale');
  final importo = _text(e, 'Importo');
  return [
    tipo,
    if (percentuale != null) formatAliquota(percentuale),
    if (importo != null) formatMoney(importo, divisa),
  ].join(' ');
}

List<Allegato> _allegati(XmlElement body) => [
  for (final a in _kids(body, 'Allegati'))
    Allegato(
      nome: _text(a, 'NomeAttachment') ?? 'allegato',
      formato: _text(a, 'FormatoAttachment'),
      descrizione: _text(a, 'DescrizioneAttachment'),
      compressione: _text(a, 'AlgoritmoCompressione'),
      bytes: _base64(_text(a, 'Attachment')),
    ),
];

Uint8List _base64(String? text) {
  if (text == null) return Uint8List(0);
  try {
    return base64.decode(base64.normalize(text.replaceAll(RegExp(r'\s'), '')));
  } catch (_) {
    return Uint8List(0);
  }
}

CorpoFattura _corpoOrdinario(XmlElement body) {
  final generali = _kid(body, 'DatiGenerali');
  final documento = _kid(generali, 'DatiGeneraliDocumento');
  final divisa = _text(documento, 'Divisa') ?? 'EUR';
  final beni = _kid(body, 'DatiBeniServizi');
  final bollo = _kid(documento, 'DatiBollo');
  final trasporto = _kid(generali, 'DatiTrasporto');
  return CorpoFattura(
    tipoDocumento: _text(documento, 'TipoDocumento'),
    divisa: divisa,
    data: _text(documento, 'Data'),
    numero: _text(documento, 'Numero'),
    importoTotale: _text(documento, 'ImportoTotaleDocumento'),
    arrotondamento: _text(documento, 'Arrotondamento'),
    art73: _text(documento, 'Art73'),
    causali: _texts(documento, 'Causale'),
    bollo: bollo == null
        ? const []
        : [
            'Bollo virtuale${_text(bollo, 'ImportoBollo') == null ? '' : ': ${formatMoney(_text(bollo, 'ImportoBollo'), divisa)}'}',
          ],
    ritenute: [
      for (final r in _kids(documento, 'DatiRitenuta'))
        [
          describe(tipiRitenuta, _text(r, 'TipoRitenuta')),
          if (_text(r, 'AliquotaRitenuta') != null)
            formatAliquota(_text(r, 'AliquotaRitenuta')),
          formatMoney(_text(r, 'ImportoRitenuta'), divisa),
          if (_text(r, 'CausalePagamento') != null)
            'causale ${_text(r, 'CausalePagamento')}',
        ].join(' – '),
    ],
    casse: [
      for (final c in _kids(documento, 'DatiCassaPrevidenziale'))
        [
          describe(tipiCassa, _text(c, 'TipoCassa')),
          if (_text(c, 'AlCassa') != null) formatAliquota(_text(c, 'AlCassa')),
          formatMoney(_text(c, 'ImportoContributoCassa'), divisa),
          if (_text(c, 'AliquotaIVA') != null)
            'IVA ${_text(c, 'Natura') ?? formatAliquota(_text(c, 'AliquotaIVA'))}',
          if (_text(c, 'Ritenuta') == 'SI') 'soggetta a ritenuta',
        ].join(' – '),
    ],
    scontiDocumento: [
      for (final s in _kids(documento, 'ScontoMaggiorazione')) _sconto(s, divisa),
    ],
    riferimenti: _riferimenti(generali),
    ddt: [
      for (final d in _kids(generali, 'DatiDDT'))
        'DDT n. ${_text(d, 'NumeroDDT') ?? '?'} del ${formatData(_text(d, 'DataDDT'))}',
    ],
    trasporto: trasporto == null
        ? const []
        : [
            if (_text(trasporto, 'DatiAnagraficiVettore/Anagrafica/Denominazione') != null)
              'Vettore: ${_text(trasporto, 'DatiAnagraficiVettore/Anagrafica/Denominazione')}',
            if (_text(trasporto, 'MezzoTrasporto') != null)
              'Mezzo: ${_text(trasporto, 'MezzoTrasporto')}',
            if (_text(trasporto, 'CausaleTrasporto') != null)
              'Causale: ${_text(trasporto, 'CausaleTrasporto')}',
            if (_text(trasporto, 'NumeroColli') != null)
              'Colli: ${_text(trasporto, 'NumeroColli')}',
            if (_text(trasporto, 'DataOraConsegna') != null)
              'Consegna: ${formatData(_text(trasporto, 'DataOraConsegna'))}',
          ],
    righe: [
      for (final l in _kids(beni, 'DettaglioLinee'))
        RigaFattura(
          numero: _text(l, 'NumeroLinea'),
          descrizione: _text(l, 'Descrizione'),
          quantita: _text(l, 'Quantita'),
          unitaMisura: _text(l, 'UnitaMisura'),
          prezzoUnitario: _text(l, 'PrezzoUnitario'),
          prezzoTotale: _text(l, 'PrezzoTotale'),
          aliquotaIva: _text(l, 'AliquotaIVA'),
          natura: _text(l, 'Natura'),
          ritenuta: _text(l, 'Ritenuta') == 'SI',
          tipoCessione: _text(l, 'TipoCessionePrestazione'),
          periodo: _text(l, 'DataInizioPeriodo') == null
              ? null
              : 'dal ${formatData(_text(l, 'DataInizioPeriodo'))} al ${formatData(_text(l, 'DataFinePeriodo'))}',
          codiciArticolo: [
            for (final c in _kids(l, 'CodiceArticolo'))
              '${_text(c, 'CodiceTipo') ?? ''} ${_text(c, 'CodiceValore') ?? ''}'.trim(),
          ],
          sconti: [for (final s in _kids(l, 'ScontoMaggiorazione')) _sconto(s, divisa)],
          altriDati: [
            for (final a in _kids(l, 'AltriDatiGestionali'))
              [
                _text(a, 'TipoDato'),
                _text(a, 'RiferimentoTesto'),
                if (_text(a, 'RiferimentoNumero') != null)
                  formatQuantita(_text(a, 'RiferimentoNumero')),
                if (_text(a, 'RiferimentoData') != null)
                  formatData(_text(a, 'RiferimentoData')),
              ].whereType<String>().join(' '),
          ],
        ),
    ],
    riepilogo: [
      for (final r in _kids(beni, 'DatiRiepilogo'))
        RiepilogoIva(
          aliquota: _text(r, 'AliquotaIVA'),
          natura: _text(r, 'Natura'),
          imponibile: _text(r, 'ImponibileImporto'),
          imposta: _text(r, 'Imposta'),
          esigibilita: _text(r, 'EsigibilitaIVA'),
          riferimentoNormativo: _text(r, 'RiferimentoNormativo'),
          speseAccessorie: _text(r, 'SpeseAccessorie'),
          arrotondamento: _text(r, 'Arrotondamento'),
        ),
    ],
    pagamenti: [
      for (final p in _kids(body, 'DatiPagamento'))
        Pagamento(_text(p, 'CondizioniPagamento'), [
          for (final d in _kids(p, 'DettaglioPagamento'))
            Scadenza(
              modalita: _text(d, 'ModalitaPagamento'),
              scadenza: _text(d, 'DataScadenzaPagamento'),
              importo: _text(d, 'ImportoPagamento'),
              iban: _text(d, 'IBAN'),
              istituto: _text(d, 'IstitutoFinanziario'),
              beneficiario: _text(d, 'Beneficiario'),
              abi: _text(d, 'ABI'),
              cab: _text(d, 'CAB'),
              bic: _text(d, 'BIC'),
              codicePagamento: _text(d, 'CodicePagamento'),
              giorni: _text(d, 'GiorniTerminiPagamento'),
              dataRiferimento: _text(d, 'DataRiferimentoTerminiPagamento'),
            ),
        ]),
    ],
    allegati: _allegati(body),
  );
}

CorpoFattura _corpoSemplificato(XmlElement body) {
  final generali = _kid(body, 'DatiGenerali');
  final documento = _kid(generali, 'DatiGeneraliDocumento');
  final divisa = _text(documento, 'Divisa') ?? 'EUR';
  final rettificata = _kid(generali, 'DatiFatturaRettificata');
  final righe = <RigaFattura>[];
  final riepilogo = <String, (Importo, Importo, String?, String?)>{};
  var index = 0;
  for (final b in _kids(body, 'DatiBeniServizi')) {
    index++;
    final aliquota = _text(b, 'DatiIVA/Aliquota');
    final imposta = _text(b, 'DatiIVA/Imposta');
    final natura = _text(b, 'Natura');
    righe.add(
      RigaFattura(
        numero: '$index',
        descrizione: _text(b, 'Descrizione'),
        prezzoTotale: _text(b, 'Importo'),
        aliquotaIva: aliquota,
        natura: natura,
        impostaIva: imposta,
      ),
    );
    // Nella semplificata l'importo è comprensivo di IVA.
    final key = natura ?? aliquota ?? '';
    final totale = Importo.tryParse(_text(b, 'Importo')) ?? Importo.zero;
    final iva = Importo.tryParse(imposta) ?? Importo.zero;
    final previous = riepilogo[key];
    riepilogo[key] = (
      (previous?.$1 ?? Importo.zero) + totale - iva,
      (previous?.$2 ?? Importo.zero) + iva,
      aliquota,
      natura,
    );
  }
  return CorpoFattura(
    semplificata: true,
    tipoDocumento: _text(documento, 'TipoDocumento'),
    divisa: divisa,
    data: _text(documento, 'Data'),
    numero: _text(documento, 'Numero'),
    bollo: _text(documento, 'BolloVirtuale') == 'SI'
        ? const ['Bollo virtuale']
        : const [],
    fatturaRettificata: rettificata == null
        ? null
        : 'Rettifica la fattura n. ${_text(rettificata, 'NumeroFR') ?? '?'} del ${formatData(_text(rettificata, 'DataFR'))}'
              '${_text(rettificata, 'ElementiRettificati') == null ? '' : ': ${_text(rettificata, 'ElementiRettificati')}'}',
    righe: righe,
    riepilogo: [
      for (final r in riepilogo.values)
        RiepilogoIva(
          aliquota: r.$3,
          natura: r.$4,
          imponibile: r.$1.toPlain(),
          imposta: r.$2.toPlain(),
        ),
    ],
    allegati: _allegati(body),
  );
}

// ---------------------------------------------------------------------------
// Notifiche SdI

class ErroreSdi {
  final String codice, descrizione;
  final String? suggerimento;
  const ErroreSdi(this.codice, this.descrizione, this.suggerimento);
  String? get spiegazione => erroriScarto[codice];
}

class NotificaSdi {
  final String radice;
  final TipoNotifica tipo;
  final String? identificativoSdi, nomeFile, ricezione, consegna;
  final String? destinatario, messageId, note, descrizione, hash;
  final String? esito, scarto, riferimentoFattura, codiceDestinatario;
  final List<ErroreSdi> errori;
  final bool firmata;

  const NotificaSdi({
    required this.radice,
    required this.tipo,
    this.identificativoSdi,
    this.nomeFile,
    this.ricezione,
    this.consegna,
    this.destinatario,
    this.messageId,
    this.note,
    this.descrizione,
    this.hash,
    this.esito,
    this.scarto,
    this.riferimentoFattura,
    this.codiceDestinatario,
    this.errori = const [],
    this.firmata = false,
  });

  /// Esito sintetico per il colore: true buono, false negativo, null neutro.
  bool? get buonEsito {
    if (esito == 'EC01') return true;
    if (esito == 'EC02') return false;
    if (tipo.positivo) return true;
    if (tipo.negativo == true) return false;
    return null;
  }

  factory NotificaSdi.parse(XmlElement root) {
    final tipo = tipiNotifica[root.localName];
    if (tipo == null) throw FormatException('Notifica ${root.localName} sconosciuta');
    final esitoBlock = _kid(root, 'EsitoCommittente') ?? root;
    final riferimento = _kid(esitoBlock, 'RiferimentoFattura');
    final destinatario = _kid(root, 'Destinatario');
    return NotificaSdi(
      radice: root.localName,
      tipo: tipo,
      identificativoSdi: _text(root, 'IdentificativoSdI'),
      nomeFile: _text(root, 'NomeFile'),
      ricezione: _text(root, 'DataOraRicezione'),
      consegna: _text(root, 'DataOraConsegna'),
      destinatario: destinatario == null
          ? null
          : [
              _text(destinatario, 'Descrizione'),
              if (_text(destinatario, 'Codice') != null)
                '(codice ${_text(destinatario, 'Codice')})',
            ].whereType<String>().join(' '),
      codiceDestinatario: _text(root, 'CodiceDestinatario'),
      messageId: _text(root, 'MessageId'),
      note: _text(root, 'Note'),
      descrizione: _text(esitoBlock, 'Descrizione') ?? _text(root, 'Descrizione'),
      hash: _text(root, 'HashFileOriginale'),
      esito: _text(esitoBlock, 'Esito'),
      scarto: _text(root, 'Scarto'),
      riferimentoFattura: riferimento == null
          ? null
          : [
              if (_text(riferimento, 'NumeroFattura') != null)
                'n. ${_text(riferimento, 'NumeroFattura')}',
              if (_text(riferimento, 'AnnoFattura') != null)
                'anno ${_text(riferimento, 'AnnoFattura')}',
              if (_text(riferimento, 'PosizioneFattura') != null)
                '(posizione ${_text(riferimento, 'PosizioneFattura')} nel lotto)',
            ].join(' '),
      errori: [
        for (final e in _kids(_kid(root, 'ListaErrori'), 'Errore'))
          ErroreSdi(
            _text(e, 'Codice') ?? '',
            _text(e, 'Descrizione') ?? '',
            _text(e, 'Suggerimento'),
          ),
      ],
      firmata: _kids(root, 'Signature').isNotEmpty,
    );
  }
}
