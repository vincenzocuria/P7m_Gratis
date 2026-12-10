import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'altre_app.dart';
import 'app_theme.dart';
import 'help.dart';
import 'piattaforma.dart';
import 'pro.dart';

const publisher = 'Multimedia Services di Amato Helena';
const developer = 'Vincenzo Curia';

/// Apre un link nel browser o nell'app di posta; avvisa se non è possibile.
Future<void> openExternal(BuildContext context, String address) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    if (await launchUrl(
      Uri.parse(address),
      mode: LaunchMode.externalApplication,
    )) {
      return;
    }
  } catch (_) {
    // Nessuna app disponibile: si avvisa sotto.
  }
  messenger?.showSnackBar(
    SnackBar(
      content: Text(
        address.startsWith('mailto:')
            ? 'Nessuna app di posta disponibile. Scrivi a $supportEmail'
            : 'Impossibile aprire il browser',
      ),
    ),
  );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, this.onClearDocuments});

  /// Chiude il documento aperto e pulisce le copie temporanee.
  final VoidCallback? onClearDocuments;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Impostazioni')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          const _AboutHeader(),
          const _SectionTitle('Aspetto'),
          _Group(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text('Tema', style: theme.textTheme.titleMedium),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Text(
                  'Vale per tutta l’app: documenti, fatture, firme e finestre.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 0, 12, 16),
                child: ThemePicker(),
              ),
              const _Divider(),
              const _AccentSection(),
            ],
          ),
          const _SectionTitle('Verifica firme'),
          _Group(
            children: [
              ListTile(
                leading: const Icon(Icons.verified_user_outlined),
                title: const Text('Verifica sul dispositivo'),
                subtitle: const Text(
                  'Integrità e certificati si controllano senza internet, con le radici del telefono.',
                ),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.wifi_tethering),
                title: const Text('Controllo revoca online'),
                subtitle: const Text(
                  'Facoltativo, dalla scheda Firme. Contatta solo gli emittenti dei certificati: il documento non viene inviato.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('Controllo revoca online'),
                    content: const SingleChildScrollView(
                      child: Text(
                        'Premi Controlla revoca online nella scheda Firme. L’app chiede agli emittenti (OCSP o CRL) se il certificato è stato revocato. '
                        'Ricevono il tuo indirizzo IP e il numero di serie del certificato, mai il documento. Alcuni servizi usano HTTP. '
                        'Se manca la rete o l’emittente non risponde, l’esito resta “non accertato”: non significa che la firma sia falsa.',
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        child: const Text('Chiudi'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const _SectionTitle('Documenti'),
          _Group(
            children: [
              ListTile(
                leading: const Icon(Icons.cleaning_services_outlined),
                title: const Text('Chiudi documento e pulisci temporanei'),
                subtitle: const Text(
                  'Gli originali e i file salvati non vengono toccati.',
                ),
                enabled: onClearDocuments != null,
                onTap: onClearDocuments == null
                    ? null
                    : () {
                        Navigator.pop(context);
                        onClearDocuments!();
                      },
              ),
            ],
          ),
          const _SectionTitle('Guida e assistenza'),
          _Group(
            children: [
              ListTile(
                leading: const Icon(Icons.school_outlined),
                title: const Text('Come funziona'),
                subtitle: const Text(
                  'P7M, PDF firmati, fatture elettroniche e ricevute SdI',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const HelpPage()),
                ),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.mail_outline),
                title: const Text('Scrivi all’assistenza'),
                subtitle: const Text(supportEmail),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => openExternal(context, 'mailto:$supportEmail'),
              ),
            ],
          ),
          const _SectionTitle('Privacy'),
          _Group(
            children: [
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Informativa privacy'),
                subtitle: const Text('Disponibile anche senza connessione'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const PrivacyPage()),
                ),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.public),
                title: const Text('Informativa online'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => openExternal(context, privacyUrl),
              ),
            ],
          ),
          const _SectionTitle('Informazioni'),
          _Group(
            children: [
              if (altreAppDisponibili) ...[
                ListTile(
                  key: const Key('altre_app_voce'),
                  leading: const Icon(Icons.apps_outlined),
                  title: const Text('Altre app'),
                  subtitle: Text('Le altre app dello stesso sviluppatore su $nomeNegozio'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => mostraAltreApp(context),
                ),
                const _Divider(),
              ],
              ListTile(
                leading: const Icon(Icons.language),
                title: const Text('Scopri vcuria.app'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => openExternal(context, 'https://vcuria.app/'),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.desktop_windows_outlined),
                title: const Text('Versione per Windows'),
                subtitle: const Text('Apri ed estrai i P7M sul computer'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => openExternal(
                  context,
                  'https://github.com/vincenzocuria/P7m_Gratis/releases/latest',
                ),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.code),
                title: const Text('Licenze open source'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'P7M Viewer',
                  applicationVersion: appVersion,
                  applicationLegalese: '© $publisher',
                ),
              ),
            ],
          ),
          const _SectionTitle('Avviso e fonti ufficiali'),
          _Group(
            children: [
              const ListTile(
                key: Key('avviso_enti_pubblici'),
                leading: Icon(Icons.info_outline),
                title: Text('App indipendente'),
                subtitle: Text(
                  'P7M Viewer non rappresenta né è collegata ad AgID, all’Agenzia delle Entrate, al Sistema di Interscambio o ad altri enti pubblici. Le verifiche mostrate non hanno valore legale.',
                ),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.account_balance_outlined),
                title: const Text('AgID: firme elettroniche'),
                subtitle: const Text('agid.gov.it'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => openExternal(
                  context,
                  'https://www.agid.gov.it/it/piattaforme/firma-elettronica-qualificata',
                ),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: const Text('Fattura elettronica: regole ufficiali'),
                subtitle: const Text('fatturapa.gov.it'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => openExternal(context, 'https://www.fatturapa.gov.it/it/index.html'),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.account_balance_outlined),
                title: const Text('Agenzia delle Entrate'),
                subtitle: const Text('agenziaentrate.gov.it'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => openExternal(context, 'https://www.agenziaentrate.gov.it/'),
              ),
            ],
          ),          Padding(
            padding: const EdgeInsets.fromLTRB(8, 20, 8, 0),
            child: Text(
              'I documenti vengono elaborati sul dispositivo. Nessun account, nessuna pubblicità, nessun tracciamento.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AboutHeader extends StatelessWidget {
  const _AboutHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: const EdgeInsets.only(top: 8),
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset(
                'assets/app_logo.png',
                width: 64,
                height: 64,
                semanticLabel: 'Icona di P7M Viewer',
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'P7M Viewer',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Versione $appVersion',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Scelta del tema con anteprima dei colori di ciascuno.
class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppThemeChoice>(
    valueListenable: AppSettings.instance,
    builder: (context, current, _) => LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 520 ? 4 : 2;
        final choices = AppThemeChoice.values;
        return Column(
          children: [
            for (var i = 0; i < choices.length; i += columns)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var j = 0; j < columns; j++) ...[
                        if (j > 0) const SizedBox(width: 8),
                        Expanded(
                          child: i + j < choices.length
                              ? _ThemeOption(
                                  choice: choices[i + j],
                                  selected: choices[i + j] == current,
                                  onTap: () => AppSettings.instance.setTheme(
                                    choices[i + j],
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.choice,
    required this.selected,
    required this.onTap,
  });
  final AppThemeChoice choice;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final descriptionStyle = theme.textTheme.bodySmall?.copyWith(
      color: selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant,
      height: 1.25,
    );
    final font = descriptionStyle?.fontSize ?? 12;
    final descriptionHeight =
        MediaQuery.textScalerOf(context).scale(font) *
        (descriptionStyle?.height ?? 1.25) *
        2;
    return Semantics(
      selected: selected,
      button: true,
      label: 'Tema ${choice.label}',
      excludeSemantics: true,
      child: Material(
        color: selected
            ? scheme.secondaryContainer
            : scheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Preview(choice: choice),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      selected ? Icons.check_circle : choice.icon,
                      size: 20,
                      color: selected
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        choice.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: selected
                              ? scheme.onSecondaryContainer
                              : scheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                SizedBox(
                  height: descriptionHeight,
                  width: double.infinity,
                  child: Text(
                    choice.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: descriptionStyle,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.choice});
  final AppThemeChoice choice;

  @override
  Widget build(BuildContext context) {
    if (choice == AppThemeChoice.sistema) {
      return SizedBox(
        height: 56,
        child: Row(
          children: [
            Expanded(child: _half(AppThemes.lightScheme, left: true)),
            Expanded(child: _half(AppThemes.darkScheme, left: false)),
          ],
        ),
      );
    }
    final s = AppThemes.themeFor(choice).colorScheme;
    return SizedBox(height: 56, child: _half(s, left: null));
  }

  Widget _half(ColorScheme s, {bool? left}) => Container(
    decoration: BoxDecoration(
      color: s.surface,
      border: Border.all(color: s.outlineVariant),
      borderRadius: BorderRadius.horizontal(
        left: left == false ? Radius.zero : const Radius.circular(10),
        right: left == true ? Radius.zero : const Radius.circular(10),
      ),
    ),
    padding: const EdgeInsets.all(8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Container(
          height: 6,
          width: 34,
          decoration: BoxDecoration(
            color: s.onSurface,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        Container(
          height: 6,
          width: 22,
          decoration: BoxDecoration(
            color: s.onSurfaceVariant,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        Container(
          height: 12,
          width: 30,
          decoration: BoxDecoration(
            color: s.primary,
            borderRadius: BorderRadius.circular(6),
          ),
        ),
      ],
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 24, 8, 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Divider(
    height: 1,
    indent: 56,
    color: Theme.of(context).colorScheme.outlineVariant,
  );
}

/// Colori d'accento: il primo è gratuito, gli altri si aprono con Pro.
class _AccentSection extends StatelessWidget {
  const _AccentSection();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([AppSettings.instance.pro, AppSettings.instance.accentIndex]),
      builder: (context, _) {
        final pro = AppSettings.instance.pro.value;
        final current = AppSettings.instance.accentIndex.value;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Colore dell’app', style: theme.textTheme.titleMedium)),
                  if (!pro)
                    TextButton.icon(
                      key: const Key('scopri_pro'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const ProPage()),
                      ),
                      icon: const Icon(Icons.workspace_premium_outlined, size: 20),
                      label: const Text('Pro'),
                    ),
                ],
              ),
              Text(
                pro
                    ? 'Scegli il colore d’accento, in tema Chiaro e Scuro.'
                    : 'Con Pro scegli il colore d’accento. Tutte le funzioni di lettura e verifica restano gratuite.',
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (var i = 0; i < AppThemes.accents.length; i++)
                    Semantics(
                      button: true,
                      selected: i == current,
                      label: 'Colore ${AppThemes.accents[i].name}${i > 0 && !pro ? ', con Pro' : ''}',
                      excludeSemantics: true,
                      child: InkWell(
                        key: Key('accento_$i'),
                        customBorder: const CircleBorder(),
                        onTap: () {
                          if (i == 0 || pro) {
                            AppSettings.instance.setAccent(i);
                          } else {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(builder: (_) => const ProPage()),
                            );
                          }
                        },
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppThemes.accents[i].seed,
                            border: Border.all(
                              color: i == current ? scheme.onSurface : scheme.outlineVariant,
                              width: i == current ? 3 : 1,
                            ),
                          ),
                          child: Icon(
                            i == current
                                ? Icons.check
                                : (i > 0 && !pro ? Icons.lock_outline : null),
                            size: 22,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}