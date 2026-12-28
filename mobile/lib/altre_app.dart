import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'piattaforma.dart';
import 'uso.dart';

/// Un'altra app dello stesso sviluppatore, nella vetrina «Altre app».
class AltraApp {
  const AltraApp(
    this.pacchetto,
    this.nome,
    this.descrizione,
    this.icona,
  );

  final String pacchetto;
  final String nome;
  final String descrizione;
  final IconData icona;
}

const apriPec = AltraApp(
  'app.vcuria.apripec',
  'ApriPEC',
  'Legge PEC, ricevute ed email .eml e .msg, con gli allegati.',
  Icons.mark_email_read_outlined,
);

/// Elenco incluso nell'app (niente download): prima le app per i documenti.
/// Solo app per adulti.
const altreApp = <AltraApp>[
  apriPec,
  AltraApp(
    'app.vcuria.pdffacile',
    'PDF Facile',
    'Unisce, divide, comprime e firma i PDF, offline.',
    Icons.picture_as_pdf_outlined,
  ),
  AltraApp(
    'app.vcuria.codicefacile',
    'CodiceFacile',
    'Calcola il codice fiscale e controlla l’IBAN.',
    Icons.badge_outlined,
  ),
  AltraApp(
    'it.spesia.calc',
    'ScontIA Calc',
    'IVA, sconti e preventivi: tutto offline, senza account.',
    Icons.calculate_outlined,
  ),
  AltraApp(
    'app.vcuria.contagiorni',
    'Contagiorni',
    'Giorni tra due date, giorni lavorativi e scadenze, offline.',
    Icons.date_range_outlined,
  ),
  AltraApp(
    'it.soldia.app',
    'soldIA',
    'Spese e budget mensile sul dispositivo, senza collegare la banca.',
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
  AltraApp(
    'app.vcuria.svitati',
    'Svitati',
    'Puzzle rilassante: svita, smista e metti in ordine.',
    Icons.extension_outlined,
  ),
];

/// Le app della vetrina. Su iPhone solo quelle già presenti su App Store.
List<AltraApp> get altreAppVisibili => [
  for (final app in altreApp)
    if (!suApple || idAppStore.containsKey(app.pacchetto)) app,
];

bool get apriPecDisponibile => altreAppVisibili.contains(apriPec);

/// C'è almeno un'altra app da mostrare? Se no, la voce «Altre app» non si mette.
bool get altreAppDisponibili => altreAppVisibili.isNotEmpty;

Future<void> mostraAltreApp(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => const _FoglioAltreApp(),
);

/// Apre la scheda dell'app: Google Play su Android, App Store su iPhone.
Future<void> apriSchedaAltraApp(BuildContext context, AltraApp app) =>
    apriPrimoIndirizzo(
      context,
      suApple
          ? ['https://apps.apple.com/app/id${idAppStore[app.pacchetto]}']
          : [
              'market://details?id=${app.pacchetto}',
              'https://play.google.com/store/apps/details?id=${app.pacchetto}',
            ],
    );

/// Apre il primo indirizzo che il dispositivo accetta; avvisa se nessuno va.
Future<void> apriPrimoIndirizzo(BuildContext context, List<String> indirizzi) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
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

/// Suggerimento nella schermata iniziale, mai sopra un documento aperto:
/// ApriPEC (dove esiste, e finché non lo si chiude) e la vetrina completa.
class SuggerimentoAltreApp extends StatelessWidget {
  const SuggerimentoAltreApp({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: UsoApp.instance,
    builder: (context, _) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (apriPecDisponibile && !UsoApp.instance.suggerimentoNascosto)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              key: const Key('suggerimento_apripec'),
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                contentPadding: const EdgeInsets.only(left: 16, right: 4),
                leading: Icon(apriPec.icona),
                title: const Text('Ricevi anche PEC?'),
                subtitle: const Text(
                  'ApriPEC legge messaggi, ricevute e allegati.',
                ),
                trailing: IconButton(
                  tooltip: 'Nascondi suggerimento',
                  onPressed: UsoApp.instance.nascondiSuggerimento,
                  icon: const Icon(Icons.close, size: 20),
                ),
                onTap: () => apriSchedaAltraApp(context, apriPec),
              ),
            ),
          ),
        if (altreAppDisponibili)
          TextButton.icon(
            key: const Key('altre_app_home'),
            onPressed: () => mostraAltreApp(context),
            icon: const Icon(Icons.apps_outlined),
            label: const Text('Le nostre altre app'),
          ),
      ],
    ),
  );
}
