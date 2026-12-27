// Copia leggibile della fattura in PDF (copia di cortesia), generata offline.
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'core/fatturapa.dart';

/// Carica i font Roboto inclusi nell'app (servono per €, accenti e grassetto).
Future<Uint8List> buildFatturaPdf(
  FatturaElettronica fattura, {
  String? nomeFile,
  bool firmata = false,
}) async {
  final regular = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
  final bold = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');
  return fatturaPdf(
    fattura,
    regular: pw.Font.ttf(regular),
    bold: pw.Font.ttf(bold),
    nomeFile: nomeFile,
    firmata: firmata,
  );
}

/// Nome del PDF: "Fattura_123_2014-12-18.pdf" (lotto: "Lotto_..._3_documenti").
String fatturaPdfName(FatturaElettronica f, String sourceName) {
  String clean(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-');
  if (f.lotto) {
    final base = sourceName
        .split(RegExp(r'[/\\]'))
        .last
        .replaceAll(RegExp(r'(\.xml)?(\.p7m)*$', caseSensitive: false), '');
    return 'Lotto_${clean(base)}_${f.corpi.length}_documenti.pdf';
  }
  final c = f.corpi.first;
  final tipo = c.notaCredito ? 'Nota_di_credito' : 'Fattura';
  return '${tipo}_${clean(c.numero ?? 'senza_numero')}_${c.data ?? ''}.pdf'
      .replaceAll('_.pdf', '.pdf');
}

Future<Uint8List> fatturaPdf(
  FatturaElettronica f, {
  required pw.Font regular,
  required pw.Font bold,
  String? nomeFile,
  bool firmata = false,
}) async {
  final doc = pw.Document(
    title: f.corpi.first.titolo,
    author: f.cedente.denominazione,
    creator: 'P7M Viewer',
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );
  const accent = PdfColor.fromInt(0xff14635c);
  const light = PdfColor.fromInt(0xffe6f2f0);
  const grey = PdfColor.fromInt(0xff666666);
  final small = pw.TextStyle(fontSize: 8, color: grey);
  final normal = const pw.TextStyle(fontSize: 9);
  final strong = pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold);

  pw.Widget soggetto(String titolo, Soggetto s, [List<String> extra = const []]) =>
      pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: light, width: 1),
          borderRadius: pw.BorderRadius.circular(4),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(titolo, style: small),
            pw.SizedBox(height: 2),
            pw.Text(s.denominazione ?? '', style: strong),
            if (s.partitaIva != null) pw.Text('P.IVA ${s.partitaIva}', style: normal),
            if (s.codiceFiscale != null)
              pw.Text('Cod. fiscale ${s.codiceFiscale}', style: normal),
            if (s.indirizzo != null) pw.Text(s.indirizzo!, style: normal),
            if (s.regimeFiscale != null)
              pw.Text(
                'Regime: ${regimiFiscali[s.regimeFiscale] ?? s.regimeFiscale}',
                style: small,
              ),
            if (s.rea != null) pw.Text('REA ${s.rea}', style: small),
            if (s.email != null) pw.Text(s.email!, style: small),
            for (final e in [...s.altriDati, ...extra]) pw.Text(e, style: small),
          ],
        ),
      );

  pw.Widget sezione(String titolo) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 12, bottom: 4),
    child: pw.Text(
      titolo.toUpperCase(),
      style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: accent),
    ),
  );

  for (final (i, c) in f.corpi.indexed) {
    final valuta = c.valuta;
    String money(String? v) => formatMoney(v, valuta);
    final altri = <String>[
      if (c.fatturaRettificata != null) c.fatturaRettificata!,
      for (final r in c.ritenute) 'Ritenuta: $r',
      for (final r in c.casse) 'Cassa previdenziale: $r',
      ...c.bollo,
      for (final s in c.scontiDocumento) 'Sconto/maggiorazione: $s',
      if (c.arrotondamento != null) 'Arrotondamento: ${money(c.arrotondamento)}',
      for (final r in c.riferimenti) '${r.tipo}: ${r.testo}',
      ...c.ddt,
      ...c.trasporto,
    ];
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 40),
        footer: (context) => pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(
              child: pw.Text(
                'Copia di cortesia generata da P7M Viewer${nomeFile == null ? '' : ' dal file $nomeFile'}. '
                'Il documento fiscalmente valido è il file XML trasmesso tramite SdI.',
                style: small,
              ),
            ),
            pw.SizedBox(width: 12),
            pw.Text('Pag. ${context.pageNumber}/${context.pagesCount}', style: small),
          ],
        ),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            color: accent,
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        '${c.tipoDocumento ?? ''} ${c.tipoDescrizione}'.trim(),
                        style: const pw.TextStyle(color: PdfColors.white, fontSize: 9),
                      ),
                      pw.Text(
                        [
                          if (c.numero != null) 'N. ${c.numero}',
                          if (c.data != null) 'del ${formatData(c.data)}',
                        ].join(' '),
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                if (f.lotto)
                  pw.Text(
                    'Documento ${i + 1} di ${f.corpi.length}',
                    style: const pw.TextStyle(color: PdfColors.white, fontSize: 9),
                  ),
              ],
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(child: soggetto('CEDENTE / PRESTATORE', f.cedente)),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: soggetto('CESSIONARIO / COMMITTENTE', f.cessionario, [
                  if (f.codiceDestinatario != null && f.codiceDestinatario != '0000000')
                    'Codice destinatario ${f.codiceDestinatario}',
                  if (f.pecDestinatario != null) 'PEC ${f.pecDestinatario}',
                ]),
              ),
            ],
          ),
          if (!f.terzo.isEmpty) ...[
            pw.SizedBox(height: 6),
            soggetto('TERZO INTERMEDIARIO / SOGGETTO EMITTENTE', f.terzo),
          ],
          if (c.causali.isNotEmpty) ...[
            sezione('Causale'),
            pw.Text(c.causali.join(' '), style: normal),
          ],
          sezione(c.semplificata ? 'Beni e servizi (importi IVA inclusa)' : 'Dettaglio'),
          pw.TableHelper.fromTextArray(
            border: null,
            headerDecoration: const pw.BoxDecoration(color: light),
            headerStyle: strong,
            cellStyle: normal,
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
            columnWidths: c.semplificata
                ? {0: const pw.FlexColumnWidth(6), 1: const pw.FlexColumnWidth(1.2), 2: const pw.FlexColumnWidth(1.8)}
                : {
                    0: const pw.FlexColumnWidth(5),
                    1: const pw.FlexColumnWidth(1.3),
                    2: const pw.FlexColumnWidth(1.6),
                    3: const pw.FlexColumnWidth(1),
                    4: const pw.FlexColumnWidth(1.7),
                  },
            cellAlignments: c.semplificata
                ? {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight}
                : {
                    1: pw.Alignment.centerRight,
                    2: pw.Alignment.centerRight,
                    3: pw.Alignment.centerRight,
                    4: pw.Alignment.centerRight,
                  },
            headers: c.semplificata
                ? ['Descrizione', 'IVA', 'Importo']
                : ['Descrizione', 'Quantità', 'Prezzo', 'IVA', 'Totale'],
            data: [
              for (final r in c.righe)
                c.semplificata
                    ? [r.descrizione ?? '', r.ivaTesto(c.valuta), money(r.prezzoTotale)]
                    : [
                        [
                          r.descrizione ?? '',
                          if (r.codiciArticolo.isNotEmpty) 'Cod. ${r.codiciArticolo.join(', ')}',
                          if (r.periodo != null) 'Periodo ${r.periodo}',
                          ...r.sconti,
                        ].join('\n'),
                        r.quantita == null
                            ? ''
                            : '${formatQuantita(r.quantita)}${r.unitaMisura == null ? '' : ' ${r.unitaMisura}'}',
                        money(r.prezzoUnitario),
                        r.iva,
                        money(r.prezzoTotale),
                      ],
            ],
          ),
          sezione('Riepilogo IVA'),
          pw.TableHelper.fromTextArray(
            border: null,
            headerDecoration: const pw.BoxDecoration(color: light),
            headerStyle: strong,
            cellStyle: normal,
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
            cellAlignments: {
              1: pw.Alignment.centerRight,
              2: pw.Alignment.centerRight,
            },
            columnWidths: {
              0: const pw.FlexColumnWidth(5),
              1: const pw.FlexColumnWidth(1.6),
              2: const pw.FlexColumnWidth(1.6),
            },
            headers: ['Aliquota o natura', 'Imponibile', 'Imposta'],
            data: [
              for (final r in c.riepilogo)
                [
                  [
                    r.natura != null && (Importo.tryParse(r.aliquota)?.isZero ?? true)
                        ? describe(nature, r.natura)
                        : r.aliquota == null
                        ? 'Aliquota non indicata'
                        : formatAliquota(r.aliquota),
                    if (r.esigibilita != null && r.esigibilita != 'I')
                      esigibilitaIva[r.esigibilita] ?? r.esigibilita!,
                    if (r.riferimentoNormativo != null) r.riferimentoNormativo!,
                  ].join('\n'),
                  money(r.imponibile),
                  money(r.imposta),
                ],
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.SizedBox(
              width: 240,
              child: pw.Column(
                children: [
                  for (final (label, value, isBold) in [
                    ('Totale imponibile', c.totaleImponibile.toPlain(), false),
                    ('Totale IVA', c.totaleImposta.toPlain(), false),
                    if (c.totale != null)
                      (
                        c.totaleCalcolato ? 'Totale (calcolato)' : 'Totale documento',
                        c.totale!.toPlain(),
                        true,
                      ),
                    if (c.daPagare != null && c.totale != null && c.daPagare != c.totale)
                      ('Netto da pagare', c.daPagare!.toPlain(), true),
                  ])
                    pw.Row(
                      children: [
                        pw.Expanded(child: pw.Text(label, style: isBold ? strong : normal)),
                        pw.Text(money(value), style: isBold ? strong : normal),
                      ],
                    ),
                ],
              ),
            ),
          ),
          if (altri.isNotEmpty) ...[
            sezione('Altri dati'),
            for (final a in altri) pw.Text(a, style: normal),
          ],
          for (final p in c.pagamenti) ...[
            sezione('Pagamento'),
            if (p.condizioni != null)
              pw.Text(condizioniPagamento[p.condizioni] ?? p.condizioni!, style: small),
            for (final d in p.dettagli)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 3),
                child: pw.Text(
                  [
                    modalitaPagamento[d.modalita] ?? d.modalita ?? '',
                    if (d.importo != null) money(d.importo),
                    if (d.scadenza != null) 'scadenza ${formatData(d.scadenza)}',
                    if (d.iban != null) 'IBAN ${formatIban(d.iban!)}',
                    if (d.istituto != null) d.istituto!,
                    if (d.beneficiario != null) 'beneficiario ${d.beneficiario}',
                  ].join(' – '),
                  style: normal,
                ),
              ),
          ],
          if (c.allegati.isNotEmpty) ...[
            sezione('Allegati nel file XML'),
            for (final a in c.allegati)
              pw.Text(
                '${a.nomeFile}${a.descrizione == null ? '' : ' – ${a.descrizione}'}',
                style: normal,
              ),
          ],
          sezione('Trasmissione'),
          pw.Text(
            [
              describe(formatiTrasmissione, f.formato ?? f.versione),
              if (f.progressivo != null) 'progressivo ${f.progressivo}',
              if (f.idTrasmittente != null) 'trasmittente ${f.idTrasmittente}',
              if (firmata) 'file firmato digitalmente (P7M)',
            ].join(' – '),
            style: small,
          ),
        ],
      ),
    );
  }
  return doc.save();
}
