import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'piattaforma.dart';

/// Un'altra app dello stesso sviluppatore, nel foglio «Altre app».
class AltraApp {
  const AltraApp(this.pacchetto, this.nome, this.descrizione, this.icona);
  final String pacchetto;
  final String nome;
  final String descrizione;
  final IconData icona;
}

/// Elenco incluso nell'app (niente download). Solo app per adulti.
const altreApp = <AltraApp>[
  AltraApp('app.vcuria.apripec', 'ApriPEC', 'Apri PEC, ricevute, postacert.eml e daticert.xml. Offline, senza account.', Icons.mark_email_read_outlined),
  AltraApp('app.vcuria.contagiorni', 'Contagiorni', 'Giorni e ore tra date, giorni lavorativi italiani e scadenze.', Icons.date_range_outlined),
  AltraApp('it.spesia.calc', 'ScontIA Calc', 'IVA, sconti, preventivi e calcolatrice. Offline, senza account.', Icons.calculate_outlined),
  AltraApp('it.soldia.app', 'soldIA', 'Gestione spese e budget mensile offline, senza banca.', Icons.account_balance_wallet_outlined),
  AltraApp('com.vcuria.energia', 'EnergIA', 'Scansiona bollette luce e gas, confronta tariffe e crea preventivi PDF.', Icons.bolt_outlined),
  AltraApp('com.spesa.grocerytracker', 'SpesIA', 'Liste della spesa, storico acquisti e prezzi sul tuo dispositivo.', Icons.shopping_cart_outlined),
  AltraApp('app.vcuria.textia', 'TextIA', 'Editor di testo offline per codice, Markdown e configurazioni.', Icons.edit_note_outlined),
  AltraApp('app.vcuria.categia', 'CategIA', 'Trova i gruppi di parole con un legame nascosto. Un livello al giorno.', Icons.grid_view_outlined),
];

/// Le app da mostrare: su iPhone solo quelle già su App Store.
List<AltraApp> get altreAppVisibili => [
  for (final a in altreApp)
    if (!suApple || idAppStore.containsKey(a.pacchetto)) a,
];

/// C'è almeno un'altra app da mostrare? Se no, la voce «Altre app» non si mette.
bool get altreAppDisponibili => altreAppVisibili.isNotEmpty;

Future<void> mostraAltreApp(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => const _FoglioAltreApp(),
);

Future<void> _apriSuPlay(BuildContext context, String pacchetto) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  for (final indirizzo in [
    if (suApple)
      'https://apps.apple.com/app/id${idAppStore[pacchetto]}'
    else ...[
      'market://details?id=$pacchetto',
      'https://play.google.com/store/apps/details?id=$pacchetto',
    ],
  ]) {
    try {
      if (await launchUrl(Uri.parse(indirizzo), mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Prova l'indirizzo successivo.
    }
  }
  messenger?.showSnackBar(
    SnackBar(content: Text('$nomeNegozio non è disponibile ora. Riprova più tardi.')),
  );
}

class _FoglioAltreApp extends  StatelessWidget {
  const _FoglioAltreApp();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListView(
      key: const Key('foglio_altre_app'),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Text('Altre app', style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          'Altre app dello stesso sviluppatore su $nomeNegozio.',
          style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        for (final app in altreAppVisibili)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundColor: scheme.primaryContainer,
              foregroundColor: scheme.onPrimaryContainer,
              child: Icon(app.icona),
            ),
            title: Text(app.nome),
            subtitle: Text(app.descrizione),
            trailing: const Icon(Icons.open_in_new, size: 20),
            onTap: () async {
              await _apriSuPlay(context, app.pacchetto);
            },
          ),
      ],
    );
  }
}