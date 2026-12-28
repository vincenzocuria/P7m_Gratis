// Vista leggibile della fattura elettronica e delle notifiche SdI.
// Rendering nativo Flutter con le stesse sezioni del foglio di stile
// ufficiale AdE (fattura ordinaria e semplificata), tutto offline.
import 'package:flutter/material.dart';

import 'package:flutter/services.dart';

import 'app_theme.dart';
import 'core/fatturapa.dart';

typedef AllegatoAction = void Function(Allegato allegato);

class FatturaView extends StatefulWidget {
  const FatturaView({
    super.key,
    required this.fattura,
    this.onExportPdf,
    this.onOpenAllegato,
    this.onSaveAllegato,
    this.onShowXml,
    this.signed = false,
  });

  final FatturaElettronica fattura;

  /// Esporta la fattura leggibile in PDF (true = condividi).
  final void Function(bool share)? onExportPdf;
  final AllegatoAction? onOpenAllegato;
  final AllegatoAction? onSaveAllegato;
  final VoidCallback? onShowXml;

  /// True quando la fattura arriva da un P7M firmato.
  final bool signed;

  @override
  State<FatturaView> createState() => _FatturaViewState();
}

class _FatturaViewState extends State<FatturaView>
    with AutomaticKeepAliveClientMixin {
  int index = 0;

  // Passando alla scheda Firme e tornando resta il documento del lotto scelto.
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final f = widget.fattura;
    final corpo = f.corpi[index.clamp(0, f.corpi.length - 1)];
    final theme = Theme.of(context);
    return ListView(
      key: const Key('fattura'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        if (f.lotto) _lotto(f, theme),
        _Riassunto(corpo: corpo, fattura: f),
        const SizedBox(height: 8),
        if (widget.onExportPdf != null)
          // Stessa altezza anche quando solo uno dei due testi va a capo.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(padding: paddingPulsante),
                    onPressed: () => widget.onExportPdf!(false),
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: const Text('Salva PDF'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(padding: paddingPulsante),
                    onPressed: () => widget.onExportPdf!(true),
                    icon: const Icon(Icons.share_outlined),
                    label: const Text('Condividi PDF'),
                  ),
                ),
              ],
            ),
          ),
        _SoggettoCard(
          titolo: 'Cedente / prestatore',
          sottotitolo: 'Chi emette la fattura',
          icon: Icons.storefront_outlined,
          soggetto: f.cedente,
        ),
        _SoggettoCard(
          titolo: 'Cessionario / committente',
          sottotitolo: 'Cliente',
          icon: Icons.person_outline,
          soggetto: f.cessionario,
          extra: [
            if (f.codiceDestinatario != null &&
                f.codiceDestinatario != '0000000')
              ('Codice destinatario', f.codiceDestinatario!),
            if (f.pecDestinatario != null) ('PEC', f.pecDestinatario!),
          ],
        ),
        if (!f.terzo.isEmpty)
          _SoggettoCard(
            titolo: f.soggettoEmittente == 'TZ'
                ? 'Terzo che emette per conto del cedente'
                : 'Intermediario',
            icon: Icons.badge_outlined,
            soggetto: f.terzo,
          ),
        if (corpo.causali.isNotEmpty)
          _Sezione(
            titolo: 'Causale',
            icon: Icons.notes_outlined,
            children: [SelectableText(corpo.causali.join(' '))],
          ),
        _righe(corpo, theme),
        _riepilogo(corpo, theme),
        if (_altriDati(corpo).isNotEmpty)
          _Sezione(
            titolo: 'Altri dati',
            icon: Icons.info_outline,
            children: [
              for (final (label, value) in _altriDati(corpo))
                _Campo(label, value),
            ],
          ),
        for (final p in corpo.pagamenti) _pagamento(p, corpo, theme),
        if (corpo.allegati.isNotEmpty) _allegati(corpo, theme),
        _Sezione(
          titolo: 'Trasmissione',
          icon: Icons.outbox_outlined,
          children: [
            _Campo(
              'Formato',
              [
                describe(formatiTrasmissione, f.formato ?? f.versione),
                if (f.versione.isNotEmpty && f.versione != f.formato)
                  'versione ${f.versione}',
              ].join(' – '),
            ),
            if (f.idTrasmittente != null)
              _Campo('Trasmittente', f.idTrasmittente!),
            if (f.progressivo != null)
              _Campo('Progressivo invio', f.progressivo!),
            _Campo(
              'Firma',
              widget.signed
                  ? 'File firmato P7M (CAdES): dettagli nella scheda Firme'
                  : f.firmaXades
                  ? 'Firma XAdES nel file XML: non verificata da questa app'
                  : (f.formato ?? f.versione).toUpperCase().startsWith('FPA')
                  ? 'File XML senza firma: le fatture verso la PA sono firmate, questa è probabilmente una copia'
                  : 'File XML non firmato (normale per le fatture tra privati)',
            ),
          ],
        ),
        if (widget.onShowXml != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: widget.onShowXml,
              icon: const Icon(Icons.code),
              label: const Text('Mostra XML originale'),
            ),
          ),
      ],
    );
  }

  Widget _lotto(FatturaElettronica f, ThemeData theme) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Lotto di ${f.corpi.length} documenti',
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (i, c) in f.corpi.indexed)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text('${i + 1} · n. ${c.numero ?? '?'}'),
                    selected: i == index,
                    onSelected: (_) => setState(() => index = i),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _righe(CorpoFattura c, ThemeData theme) => _Sezione(
    titolo: c.semplificata
        ? 'Beni e servizi (importi IVA inclusa)'
        : 'Righe (${c.righe.length})',
    icon: Icons.list_alt_outlined,
    children: [
      if (c.righe.isEmpty) const Text('Nessuna riga di dettaglio'),
      for (final (i, r) in c.righe.indexed) ...[
        if (i > 0) const Divider(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    r.descrizione ?? '(senza descrizione)',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (r.quantita != null)
                        '${formatQuantita(r.quantita)}${r.unitaMisura == null ? '' : ' ${r.unitaMisura}'}'
                            '${r.prezzoUnitario == null ? '' : ' × ${formatMoney(r.prezzoUnitario, c.valuta)}'}',
                      if (r.quantita == null && r.prezzoUnitario != null && !c.semplificata)
                        formatMoney(r.prezzoUnitario, c.valuta),
                      if (r.ivaTesto(c.valuta).isNotEmpty)
                        'IVA ${r.ivaTesto(c.valuta)}',
                      if (r.tipoCessione != null)
                        describe(tipiCessionePrestazione, r.tipoCessione),
                      if (r.ritenuta) 'soggetta a ritenuta',
                    ].join(' · '),
                    style: theme.textTheme.bodySmall,
                  ),
                  for (final extra in [
                    if (r.codiciArticolo.isNotEmpty)
                      'Codice: ${r.codiciArticolo.join(', ')}',
                    if (r.periodo != null) 'Periodo ${r.periodo}',
                    ...r.sconti,
                    ...r.altriDati,
                  ])
                    Text(extra, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatMoney(r.prezzoTotale, c.valuta),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    ],
  );

  Widget _riepilogo(CorpoFattura c, ThemeData theme) => _Sezione(
    titolo: 'Riepilogo IVA',
    icon: Icons.percent,
    children: [
      for (final r in c.riepilogo)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      r.natura != null &&
                              (Importo.tryParse(r.aliquota)?.isZero ?? true)
                          ? describe(nature, r.natura)
                          : r.aliquota == null
                          ? 'IVA (aliquota non indicata in fattura)'
                          : 'Aliquota ${formatAliquota(r.aliquota)}',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
              Text(
                'Imponibile ${formatMoney(r.imponibile, c.valuta)} · IVA ${formatMoney(r.imposta, c.valuta)}',
                style: theme.textTheme.bodySmall,
              ),
              for (final extra in [
                if (r.esigibilita != null && r.esigibilita != 'I')
                  esigibilitaIva[r.esigibilita] ?? r.esigibilita!,
                if (r.riferimentoNormativo != null) r.riferimentoNormativo!,
                if (r.speseAccessorie != null)
                  'Spese accessorie ${formatMoney(r.speseAccessorie, c.valuta)}',
              ])
                Text(extra, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      const Divider(),
      _Totale('Totale imponibile', c.totaleImponibile.format(), c.valuta),
      _Totale('Totale IVA', c.totaleImposta.format(), c.valuta),
      if (c.totale != null)
        _Totale(
          c.totaleCalcolato ? 'Totale (calcolato)' : 'Totale documento',
          c.totale!.format(),
          c.valuta,
          bold: true,
        ),
    ],
  );

  List<(String, String)> _altriDati(CorpoFattura c) => [
    if (c.fatturaRettificata != null) ('Rettifica', c.fatturaRettificata!),
    for (final r in c.ritenute) ('Ritenuta', r),
    for (final r in c.casse) ('Cassa previdenziale', r),
    for (final b in c.bollo) ('Bollo', b),
    for (final s in c.scontiDocumento) ('Sconto/maggiorazione', s),
    if (c.arrotondamento != null)
      ('Arrotondamento', formatMoney(c.arrotondamento, c.valuta)),
    if (c.art73 == 'SI') ('Art. 73', 'Documento emesso secondo l’art. 73'),
    for (final r in c.riferimenti) (r.tipo, r.testo),
    for (final d in c.ddt) ('Documento di trasporto', d),
    for (final t in c.trasporto) ('Trasporto', t),
  ];

  Widget _pagamento(Pagamento p, CorpoFattura c, ThemeData theme) => _Sezione(
    titolo: 'Pagamento',
    icon: Icons.payments_outlined,
    children: [
      if (p.condizioni != null)
        Text(
          condizioniPagamento[p.condizioni] ?? p.condizioni!,
          style: theme.textTheme.bodySmall,
        ),
      for (final d in p.dettagli) ...[
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                modalitaPagamento[d.modalita] ?? d.modalita ?? 'Pagamento',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (d.importo != null)
              Text(
                formatMoney(d.importo, c.valuta),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        if (d.scadenza != null) _Campo('Scadenza', formatData(d.scadenza)),
        if (d.scadenza == null && d.giorni != null)
          _Campo('Termini', '${d.giorni} giorni'),
        if (d.iban != null)
          Row(
            children: [
              Expanded(child: _Campo('IBAN', formatIban(d.iban!))),
              IconButton(
                tooltip: 'Copia IBAN',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.copy, size: 18),
                onPressed: () {
                  Clipboard.setData(
                    ClipboardData(text: d.iban!.replaceAll(' ', '')),
                  );
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    const SnackBar(content: Text('IBAN copiato')),
                  );
                },
              ),
            ],
          ),
        if (d.istituto != null) _Campo('Banca', d.istituto!),
        if (d.beneficiario != null) _Campo('Beneficiario', d.beneficiario!),
        if (d.bic != null) _Campo('BIC', d.bic!),
        if (d.codicePagamento != null)
          _Campo('Codice pagamento', d.codicePagamento!),
      ],
    ],
  );

  Widget _allegati(CorpoFattura c, ThemeData theme) => _Sezione(
    titolo: 'Allegati (${c.allegati.length})',
    icon: Icons.attach_file,
    children: [
      for (final a in c.allegati)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            a.isPdf
                ? Icons.picture_as_pdf_outlined
                : a.isImage
                ? Icons.image_outlined
                : Icons.insert_drive_file_outlined,
          ),
          title: Text(a.nomeFile, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            [
              if (a.descrizione != null) a.descrizione!,
              _size(a.bytes.length),
              if (a.compressione != null) 'compresso ${a.compressione}',
            ].join(' · '),
          ),
          onTap: a.bytes.isEmpty || widget.onOpenAllegato == null
              ? null
              : () => widget.onOpenAllegato!(a),
          trailing: IconButton(
            tooltip: 'Salva allegato',
            icon: const Icon(Icons.save_alt),
            onPressed: a.bytes.isEmpty || widget.onSaveAllegato == null
                ? null
                : () => widget.onSaveAllegato!(a),
          ),
        ),
    ],
  );
}

String _size(int bytes) {
  if (bytes == 0) return 'vuoto o non leggibile';
  if (bytes < 1024) return '$bytes byte';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',')} MB';
}

class _Riassunto extends StatelessWidget {
  const _Riassunto({required this.corpo, required this.fattura});
  final CorpoFattura corpo;
  final FatturaElettronica fattura;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final totale = corpo.totale;
    final daPagare = corpo.daPagare;
    final scadenze = corpo.pagamenti
        .expand((p) => p.dettagli)
        .map((d) => d.scadenza)
        .whereType<String>()
        .toList()
      // Date ISO: in ordine alfabetico sono anche in ordine di tempo.
      ..sort();
    return Card(
      color: corpo.notaCredito ? scheme.tertiaryContainer : scheme.primaryContainer,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${corpo.tipoDocumento ?? ''}  ${corpo.tipoDescrizione}'.trim(),
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 4),
            Text(
              [
                if (corpo.numero != null) 'N. ${corpo.numero}',
                if (corpo.data != null) 'del ${formatData(corpo.data)}',
              ].join(' '),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              fattura.cedente.denominazione ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            if (totale != null)
              _ImportoInVista(
                corpo.totaleCalcolato ? 'Totale (calcolato)' : 'Totale documento',
                '${totale.format()} ${corpo.valuta == 'EUR' ? '€' : corpo.valuta}',
                theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            if (daPagare != null && totale != null && daPagare != totale)
              _ImportoInVista(
                'Netto da pagare',
                '${daPagare.format()} ${corpo.valuta == 'EUR' ? '€' : corpo.valuta}',
                theme.textTheme.titleMedium,
              ),
            if (scadenze.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  scadenze.length == 1
                      ? 'Scadenza ${formatData(scadenze.single)}'
                      : '${scadenze.length} scadenze, la prima il ${formatData(scadenze.first)}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Etichetta a sinistra e importo a destra; con i caratteri grandi l'importo
/// va a capo intero, senza spezzare le parole dell'etichetta.
class _ImportoInVista extends StatelessWidget {
  const _ImportoInVista(this.label, this.value, this.style);
  final String label, value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: style)),
      ],
    ),
  );
}

class _SoggettoCard extends StatelessWidget {
  const _SoggettoCard({
    required this.titolo,
    required this.icon,
    required this.soggetto,
    this.sottotitolo,
    this.extra = const [],
  });
  final String titolo;
  final String? sottotitolo;
  final IconData icon;
  final Soggetto soggetto;
  final List<(String, String)> extra;

  @override
  Widget build(BuildContext context) {
    final s = soggetto;
    final theme = Theme.of(context);
    return _Sezione(
      titolo: titolo,
      icon: icon,
      children: [
        SelectableText(
          s.denominazione ?? '(nome non indicato)',
          style: theme.textTheme.titleSmall,
        ),
        if (s.partitaIva != null) _Campo('P.IVA', s.partitaIva!),
        if (s.codiceFiscale != null) _Campo('Cod. fiscale', s.codiceFiscale!),
        if (s.indirizzo != null) _Campo('Sede', s.indirizzo!),
        if (s.regimeFiscale != null)
          _Campo('Regime', regimiFiscali[s.regimeFiscale] ?? s.regimeFiscale!),
        if (s.rea != null) _Campo('REA', s.rea!),
        if (s.email != null) _Campo('Email', s.email!),
        if (s.telefono != null) _Campo('Telefono', s.telefono!),
        if (s.riferimentoAmministrazione != null)
          _Campo('Rif. amministrazione', s.riferimentoAmministrazione!),
        for (final a in s.altriDati) Text(a, style: theme.textTheme.bodySmall),
        for (final (label, value) in extra) _Campo(label, value),
      ],
    );
  }
}

class _Sezione extends StatelessWidget {
  const _Sezione({
    required this.titolo,
    required this.icon,
    required this.children,
  });
  final String titolo;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    titolo,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _Campo extends StatelessWidget {
  const _Campo(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: SelectableText.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            TextSpan(text: value, style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}

class _Totale extends StatelessWidget {
  const _Totale(this.label, this.value, this.valuta, {this.bold = false});
  final String label, value, valuta;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = bold
        ? Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          )
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text('$value ${valuta == 'EUR' ? '€' : valuta}', style: style),
        ],
      ),
    );
  }
}

/// Spiegazione in italiano semplice di una notifica dello SdI.
class NotificaView extends StatelessWidget {
  const NotificaView({super.key, required this.notifica, this.onShowXml});
  final NotificaSdi notifica;
  final VoidCallback? onShowXml;

  @override
  Widget build(BuildContext context) {
    final n = notifica;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final good = n.buonEsito;
    final color = good == true
        ? theme.status.success
        : good == false
        ? scheme.error
        : scheme.primary;
    final esito = n.esito == null ? null : esitiCommittente[n.esito] ?? n.esito;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      good == true
                          ? Icons.check_circle
                          : good == false
                          ? Icons.cancel
                          : Icons.info,
                      color: color,
                      size: 32,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '${n.tipo.titolo} (${n.tipo.sigla})',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (esito != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Esito: $esito',
                      style: theme.textTheme.titleSmall?.copyWith(color: color),
                    ),
                  ),
                Text(n.tipo.spiegazione),
                if (n.scarto != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Motivo: ${scartiEsito[n.scarto] ?? n.scarto}',
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (n.errori.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Errori da correggere (${n.errori.length})',
            style: theme.textTheme.titleSmall,
          ),
          for (final e in n.errori)
            Card(
              margin: const EdgeInsets.only(top: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Codice ${e.codice}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.error,
                      ),
                    ),
                    if (e.spiegazione != null) ...[
                      const SizedBox(height: 4),
                      Text(e.spiegazione!),
                    ],
                    const SizedBox(height: 4),
                    SelectableText(
                      'Testo SdI: ${e.descrizione}',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (e.suggerimento != null)
                      SelectableText(
                        'Suggerimento: ${e.suggerimento}',
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ),
        ],
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (n.nomeFile != null) _Campo('File fattura', n.nomeFile!),
                if (n.identificativoSdi != null)
                  _Campo('Identificativo SdI', n.identificativoSdi!),
                if (n.riferimentoFattura != null)
                  _Campo('Fattura', n.riferimentoFattura!),
                if (n.ricezione != null)
                  _Campo('Ricevuta dallo SdI', formatData(n.ricezione)),
                if (n.consegna != null)
                  _Campo('Consegnata', formatData(n.consegna)),
                if (n.destinatario != null)
                  _Campo('Destinatario', n.destinatario!),
                if (n.codiceDestinatario != null)
                  _Campo('Codice destinatario', n.codiceDestinatario!),
                if (n.descrizione != null) _Campo('Descrizione', n.descrizione!),
                if (n.note != null) _Campo('Note', n.note!),
                if (n.messageId != null) _Campo('Message ID', n.messageId!),
                if (n.hash != null) _Campo('Impronta del file', n.hash!),
                _Campo(
                  'Firma',
                  n.firmata
                      ? 'Firmata dallo SdI (XAdES, non verificata da questa app)'
                      : 'Non firmata',
                ),
              ],
            ),
          ),
        ),
        if (onShowXml != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onShowXml,
              icon: const Icon(Icons.code),
              label: const Text('Mostra XML originale'),
            ),
          ),
      ],
    );
  }
}

/// Testo XML grezzo, selezionabile.
class XmlSourcePage extends StatelessWidget {
  const XmlSourcePage({super.key, required this.name, required this.text});
  final String name, text;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis)),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: SelectableText(
        text,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
      ),
    ),
  );
}
