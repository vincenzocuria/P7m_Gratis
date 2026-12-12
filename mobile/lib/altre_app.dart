import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'piattaforma.dart';

/// Un'altra app dello stesso sviluppatore, nella vetrina «Altre app».
class AltraApp {
  const AltraApp(
    this.pacchetto,
    this.nome,
    this.descrizione,
    this.icona, {
    this.sito = 'https://vcuria.app',
  });

  final String pacchetto;
  final String nome;
  final String descrizione;
  final IconData icona;

  /// Pagina su vcuria.app (usata su iPhone se non c’è ancora l’ID App Store).
  final String sito;
}

/// Elenco incluso nell'app (niente download). Solo app per adulti.
const altreApp = <AltraApp>[
  AltraApp(
    'app.vcuria.apripec',
    'ApriPEC',
    'Legge i messaggi PEC .eml con allegati e ricevute.',
    Icons.mark_email_read_outlined,
  ),
  AltraApp(
    'app.vcuria.contagiorni',
    'Contagiorni',
    'Giorni tra due date, giorni lavorativi e scadenze, offline.',
    Icons.date_range_outlined,
  ),
  AltraApp(
    'it.spesia.calc',
    'ScontIA Calc',
    'IVA, sconti e preventivi: tutto offline, senza account.',
    Icons.calculate_outlined,
  ),
  AltraApp(
    'it.soldia.app',
    'soldIA',
    'Spese e budget mensile sul telefono, senza collegare la banca.',
    Icons.account_balance_wallet_outlined,
  ),
  AltraApp(
    'com.vcuria.energia',
    'EnergIA',
    'Scansiona bollette luce e gas e confronta le tariffe.',
    Icons.bolt_outlined,
  ),
  AltraApp(
    'com.spesa.grocerytracker',
    'SpesIA',
    'Liste della spesa e storico prezzi, sul tuo dispositivo.',
    Icons.shopping_cart_outlined,
  ),
  AltraApp(
    'app.vcuria.textia',
    'TextIA',
    'Editor di testo offline; apre anche ZIP e RAR.',
    Icons.edit_note_outlined,
  ),
  AltraApp(
    'app.vcuria.categia',
    'CategIA',
    'Trova i gruppi di parole con un legame nascosto. Un livello al giorno.',
    Icons.grid_view_outlined,
  ),
];

/// Tutte le app della vetrina (su iPhone si apre App Store o vcuria.app, mai Google Play).
List<AltraApp> get altreAppVisibili => List<AltraApp>.unmodifiable(altreApp);

/// C'è almeno un'altra app da mostrare? Se no, la voce «Altre app» non si mette.
bool get altreAppDisponibili => altreAppVisibili.isNotEmpty;

Future<void> mostraAltreApp(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => const _FoglioAltreApp(),
);

/// Apre la scheda dell'app: Play su Android; App Store o vcuria.app su iPhone.
Future<void> apriSchedaAltraApp(BuildContext context, AltraApp app) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final idIos = idAppStore[app.pacchetto];
  final indirizzi = <String>[
    if (suApple) ...[
      if (idIos != null) 'https://apps.apple.com/app/id$idIos',
      app.sito,
    ] else ...[
      'market://details?id=${app.pacchetto}',
      'https://play.google.com/store/apps/details?id=${app.pacchetto}',
    ],
  ];
  for (final indirizzo in indirizzi) {
    try {
      if (await launchUrl(Uri.parse(indirizzo), mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      // Prova l'indirizzo successivo.
    }
  }
  messenger?.showSnackBar(
    const SnackBar(content: Text('Impossibile aprire il link. Riprova più tardi.')),
  );
}

class _FoglioAltreApp extends StatelessWidget {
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
          sottotitoloAltreApp,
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
            onTap: () => apriSchedaAltraApp(context, app),
          ),
      ],
    );
  }
}
