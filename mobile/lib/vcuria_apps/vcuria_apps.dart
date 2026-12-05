/// Componente riutilizzabile in tutte le app vcuria: elenco statico delle
/// altre app (nessuna rete, nessun tracciamento), sezione "Altre app" per le
/// Impostazioni e suggerimenti contestuali chiudibili, con frequenza
/// limitata e "Non mostrare più".
///
/// Regole Google Play rispettate: solo app dello stesso account sviluppatore,
/// testo chiaro che porta alla scheda Play (nessun pulsante ingannevole,
/// nessuna notifica push, nessun permesso).
///
/// Per riusarlo: copiare questa cartella e le icone `assets/vcuria_apps/`,
/// dipendenze `path_provider` e `url_launcher` (in P7M Viewer le preferenze
/// stanno in un file JSON privato, come il tema), e nel manifest Android
/// le `<queries>` per gli schemi `market` e `https`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

class VcuriaApp {
  const VcuriaApp({
    required this.id,
    required this.package,
    required this.nameIt,
    required this.nameEn,
    required this.descIt,
    required this.descEn,
  });

  final String id;
  final String package;
  final String nameIt;
  final String nameEn;
  final String descIt;
  final String descEn;

  String icon(String base) => '$base/$id.png';
  String name(bool it) => it ? nameIt : nameEn;
  String description(bool it) => it ? descIt : descEn;
  Uri get marketUri => Uri.parse('market://details?id=$package');
  Uri get webUri =>
      Uri.parse('https://play.google.com/store/apps/details?id=$package');
}

/// Elenco statico delle app. Aggiungere qui le nuove app.
const vcuriaApps = <VcuriaApp>[
  VcuriaApp(
    id: 'p7m',
    package: 'app.vcuria.p7m_gratis',
    nameIt: 'P7M e Fatture XML Viewer',
    nameEn: 'P7M & XML Invoice Viewer',
    descIt: 'Apre file firmati .p7m, PDF e fatture elettroniche XML.',
    descEn: 'Opens signed .p7m files, PDFs and Italian XML e-invoices.',
  ),
  VcuriaApp(
    id: 'apripec',
    package: 'app.vcuria.apripec',
    nameIt: 'ApriPEC',
    nameEn: 'ApriPEC',
    descIt: 'Legge i messaggi PEC .eml con allegati e ricevute.',
    descEn: 'Reads PEC .eml messages with attachments and receipts.',
  ),
  VcuriaApp(
    id: 'textia',
    package: 'app.vcuria.textia',
    nameIt: 'TextIA',
    nameEn: 'TextIA',
    descIt: 'Editor di testo offline, apre anche ZIP e RAR.',
    descEn: 'Offline text editor that also opens ZIP and RAR.',
  ),
  VcuriaApp(
    id: 'codicefacile',
    package: 'app.vcuria.codicefacile',
    nameIt: 'Calcolo Codice Fiscale e IBAN',
    nameEn: 'Italian Tax Code and IBAN',
    descIt: 'Calcola e verifica codice fiscale, IBAN e partita IVA.',
    descEn: 'Calculates and checks tax code, IBAN and VAT number.',
  ),
  VcuriaApp(
    id: 'pdffacile',
    package: 'app.vcuria.pdffacile',
    nameIt: 'PDF Facile',
    nameEn: 'PDF Facile',
    descIt: 'Unisci, dividi, comprimi e firma PDF, anche da foto.',
    descEn: 'Merge, split, compress and sign PDFs, also from photos.',
  ),
];

VcuriaApp? vcuriaAppById(String id) {
  for (final a in vcuriaApps) {
    if (a.id == id) return a;
  }
  return null;
}

bool _isIt(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'it';

/// Apre la scheda Play: app Play Store se c'è, altrimenti il browser.
Future<bool> openVcuriaApp(VcuriaApp app) async {
  try {
    if (await launchUrl(app.marketUri, mode: LaunchMode.externalApplication)) {
      return true;
    }
  } catch (_) {}
  try {
    return await launchUrl(app.webUri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// Preferenze dei suggerimenti, solo sul dispositivo (file privato dell'app,
/// `suggerimenti.json`, nessuna nuova dipendenza).
class VcuriaPromo extends ChangeNotifier {
  VcuriaPromo._();
  static final VcuriaPromo instance = VcuriaPromo._();

  bool enabled = true;
  final _never = <String>{};
  final _counts = <String, int>{};
  bool _loaded = false;

  static Future<File> _file() async => File(
    '${(await getApplicationSupportDirectory()).path}/suggerimenti.json',
  );

  Future<void> load() async {
    try {
      final file = await _file();
      if (file.existsSync()) {
        final data =
            jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        enabled = data['attivi'] as bool? ?? true;
        _never.addAll((data['mai'] as List? ?? const []).cast<String>());
        (data['conta'] as Map? ?? const {}).forEach(
          (k, v) => _counts['$k'] = (v as num).toInt(),
        );
      }
    } catch (_) {
      // Primo avvio o file illeggibile: valori predefiniti.
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    if (!_loaded) return;
    try {
      final file = await _file();
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'attivi': enabled,
          'mai': _never.toList(),
          'conta': _counts,
        }),
      );
    } catch (_) {}
  }

  Future<void> setEnabled(bool v) async {
    enabled = v;
    notifyListeners();
    await _save();
  }

  /// Registra un'occasione per il suggerimento [id] e dice se mostrarlo:
  /// la prima volta e poi una volta ogni [everyN] occasioni.
  bool registerOpportunity(String id, {int everyN = 5}) {
    if (!enabled || _never.contains(id)) return false;
    final n = (_counts[id] ?? 0) + 1;
    _counts[id] = n;
    _save();
    return n == 1 || (n - 1) % everyN == 0;
  }

  Future<void> neverShow(String id) async {
    _never.add(id);
    notifyListeners();
    await _save();
  }

  @visibleForTesting
  void debugReset() {
    enabled = true;
    _never.clear();
    _counts.clear();
    _loaded = false;
  }
}

class _Strings {
  const _Strings(this.it);
  final bool it;
  String get otherApps => it ? 'Altre app' : 'Other apps';
  String get otherAppsNote => it
      ? 'Gratuite, offline e senza pubblicità. Si aprono su Google Play.'
      : 'Free, offline and ad-free. They open on Google Play.';
  String get suggestion => it ? 'Suggerimento' : 'Tip';
  String get open => it ? 'Vedi su Google Play' : 'View on Google Play';
  String get close => it ? 'Chiudi' : 'Close';
  String get never => it ? 'Non mostrare più' : 'Don’t show again';
  String get noStore =>
      it ? 'Impossibile aprire Google Play' : 'Cannot open Google Play';
}

/// Sezione "Altre app" per le Impostazioni.
class VcuriaOtherAppsSection extends StatelessWidget {
  const VcuriaOtherAppsSection({
    super.key,
    required this.ids,
    this.iconBase = 'assets/vcuria_apps',
  });

  final List<String> ids;
  final String iconBase;

  @override
  Widget build(BuildContext context) {
    final it = _isIt(context);
    final s = _Strings(it);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final apps = [for (final id in ids) ?vcuriaAppById(id)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Text(
            s.otherAppsNote,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        for (final app in apps)
          ListTile(
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset(
                app.icon(iconBase),
                width: 44,
                height: 44,
                excludeFromSemantics: true,
              ),
            ),
            title: Text(app.name(it)),
            subtitle: Text(app.description(it)),
            trailing: Icon(Icons.open_in_new, semanticLabel: s.open),
            onTap: () async {
              final messenger = ScaffoldMessenger.maybeOf(context);
              if (!await openVcuriaApp(app)) {
                messenger?.showSnackBar(SnackBar(content: Text(s.noStore)));
              }
            },
          ),
      ],
    );
  }
}

/// Suggerimento contestuale, chiudibile. Va mostrato solo se
/// [VcuriaPromo.registerOpportunity] ha restituito true.
class VcuriaPromoCard extends StatefulWidget {
  const VcuriaPromoCard({
    super.key,
    required this.promoId,
    required this.appId,
    required this.messageIt,
    required this.messageEn,
    this.iconBase = 'assets/vcuria_apps',
  });

  final String promoId;
  final String appId;
  final String messageIt;
  final String messageEn;
  final String iconBase;

  @override
  State<VcuriaPromoCard> createState() => _VcuriaPromoCardState();
}

class _VcuriaPromoCardState extends State<VcuriaPromoCard> {
  bool _closed = false;

  @override
  Widget build(BuildContext context) {
    final app = vcuriaAppById(widget.appId);
    if (_closed || app == null) return const SizedBox.shrink();
    final it = _isIt(context);
    final s = _Strings(it);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      color: scheme.secondaryContainer,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset(
                      app.icon(widget.iconBase),
                      width: 40,
                      height: 40,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${s.suggestion} · ${app.name(it)}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.onSecondaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          it ? widget.messageIt : widget.messageEn,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: s.close,
                  icon: Icon(Icons.close, color: scheme.onSecondaryContainer),
                  onPressed: () => setState(() => _closed = true),
                ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              children: [
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: scheme.onSecondaryContainer,
                  ),
                  onPressed: () {
                    VcuriaPromo.instance.neverShow(widget.promoId);
                    setState(() => _closed = true);
                  },
                  child: Text(s.never),
                ),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.surface,
                    foregroundColor: scheme.primary,
                  ),
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    if (!await openVcuriaApp(app)) {
                      messenger?.showSnackBar(
                        SnackBar(content: Text(s.noStore)),
                      );
                    }
                  },
                  child: Text(s.open),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
