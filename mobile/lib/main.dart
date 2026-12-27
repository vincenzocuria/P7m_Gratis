import 'dart:convert';
import 'dart:typed_data';
import 'dart:async';
import 'dart:io';

import 'core/certificate_service.dart';
import 'core/office_preview.dart';
import 'core/revocation.dart';
import 'core/timestamp.dart';

import 'package:flutter/services.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

import 'core/fatturapa.dart';
import 'core/p7m.dart';
import 'core/temporary_files.dart';
import 'fattura_pdf.dart';
import 'fattura_view.dart';
import 'altre_app.dart';
import 'app_theme.dart';
import 'settings.dart';
import 'supported_formats.dart';
import 'pdf_preview.dart';
import 'pdf_export.dart';
import 'uso.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings.instance.load();
  await UsoApp.instance.load();
  runApp(const P7mApp());
}

class P7mApp extends StatelessWidget {
  const P7mApp({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([AppSettings.instance, AppSettings.instance.accentIndex]),
    builder: (context, _) => _app(AppSettings.instance.value, AppSettings.instance.accentIndex.value),
  );

  Widget _app(AppThemeChoice choice, int accent) => MaterialApp(
      title: 'P7M Viewer',
      debugShowCheckedModeBanner: false,
      // L'interfaccia è in italiano: anche i testi del sistema (annulla, copia, indietro) restano in italiano.
      locale: const Locale('it', 'IT'),
      supportedLocales: const [Locale('it', 'IT')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppThemes.themeFor(choice, accent: accent),
      darkTheme: AppThemes.darkFor(accent),
      themeMode: AppThemes.modeFor(choice),
      home: const Home(),
    );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  static const channel = MethodChannel('app.vcuria.p7m/files');
  P7mDocument? doc;
  // Text preview of a Word/ODF document, computed once per document.
  Future<String?>? officePreview;
  // Fattura elettronica o notifica SdI, analizzata una volta per documento.
  Future<XmlContent>? xmlContent;
  bool busy = false;

  /// Selettore dei file aperto: il documento di prima resta al suo posto.
  bool choosing = false;
  bool exporting = false;
  late final Future<void> startupCleanup;
  Map? pending;
  List<CertificateAssessment?> assessments = [];
  List<String> timestampDetails = [];
  bool checkingRevocation = false;
  int revocationDone = 0;
  int generation = 0;
  String? unlockedPassword;

  /// Tempo di lettura prima di poter chiedere una recensione.
  static const attesaRecensione = Duration(seconds: 30);
  Timer? timerRecensione;

  /// Secondi senza tocchi né operazioni prima di chiedere una recensione.
  static const attesaQuiete = Duration(seconds: 8);
  Timer? quiete;
  Future<void> updateCertificates(P7mDocument document, int id) async {
    for (var i = 0; i < document.signers.length; i++) {
      final assessment = await CertificateService.assess(document.signers[i]);
      if (!mounted || generation != id) return;
      setState(() => assessments[i] = assessment);
      final signer = document.signers[i];
      final details = <String>[];
      for (final token in signer.timestampTokens) {
        if (signer.signatureBytes == null) break;
        final timestamp = await compute(inspectTimestamp, (
          token,
          signer.signatureBytes!,
        ));
        if (!mounted || generation != id) return;
        var text = timestamp.detail;
        if (timestamp.time != null) {
          text += ': ${formatDateTime(timestamp.time!)}';
        }
        if (timestamp.integrity == true) {
          for (final tsa in timestamp.signers) {
            final trust = await CertificateService.assess(
              tsa,
              at: timestamp.time,
            );
            text += '\nTSA: ${trust.detail}';
          }
          text += '\nValidità storica complessiva non accertata: revoca storica TSA non disponibile';
        }
        details.add(text);
      }
      if (!mounted || generation != id) return;
      setState(
        () => timestampDetails[i] = details.isEmpty
            ? 'Marca temporale assente'
            : details.join('\n'),
      );
    }
  }

  void showDocument(P7mDocument document) {
    final id = ++generation;
    setState(() {
      doc = document;
      unlockedPassword = null;
      officePreview =
          officeExtensions.contains(document.name.toLowerCase().split('.').last)
          ? compute(officeText, document.bytes)
          : null;
      xmlContent = looksLikeXml(document.bytes)
          ? compute(parseXmlContent, document.bytes)
          : null;
      assessments = List.filled(document.signers.length, null);
      timestampDetails = List.filled(
        document.signers.length,
        'Controllo marca temporale…',
      );
      checkingRevocation = false;
    });
    unawaited(updateCertificates(document, id));
    unawaited(UsoApp.instance.documentoAperto());
    timerRecensione?.cancel();
    timerRecensione = Timer(attesaRecensione, () => chiediRecensione(id));
  }

  /// Un tocco qualsiasi, anche in una finestra, rimanda la richiesta.
  void segnaTocco(PointerEvent event) {
    quiete?.cancel();
    quiete = Timer(attesaQuiete, () {});
  }

  /// Documento in primo piano: mai sopra una finestra, un'altra pagina, un
  /// errore o un'operazione in corso.
  bool momentoAdatto(int id) =>
      mounted &&
      generation == id &&
      doc != null &&
      !busy &&
      !choosing &&
      !exporting &&
      !checkingRevocation &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      ModalRoute.of(context)?.isCurrent == true;

  /// Chiede la recensione solo mentre si legge, senza toccare lo schermo da
  /// qualche secondo; altrimenti riprova più tardi con lo stesso documento.
  void chiediRecensione(int id) {
    if (!mounted || generation != id || doc == null) return;
    if (!UsoApp.instance.puoChiedereRecensione()) return;
    bool adatto() => momentoAdatto(id) && quiete?.isActive != true;
    if (!adatto()) {
      timerRecensione = Timer(attesaQuiete, () => chiediRecensione(id));
      return;
    }
    unawaited(UsoApp.instance.chiediRecensione(momentoAdatto: adatto));
  }

  void drainPending() {
    final file = pending;
    pending = null;
    if (mounted && file != null) unawaited(receive(file));
  }

  Future<void> checkRevocation() async {
    final document = doc;
    if (document == null || checkingRevocation) return;
    final id = generation;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Controllo revoca online'),
        content: const Text(
          'Gli emittenti riceveranno il tuo indirizzo IP e l’identificativo dei certificati. Il documento non viene inviato. Alcuni servizi usano HTTP, senza cifratura della connessione. Puoi leggere ed estrarre il documento anche senza questo controllo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Controlla online'),
          ),
        ],
      ),
    );
    if (confirmed != true ||
        !mounted ||
        generation != id ||
        checkingRevocation) {
      return;
    }
    if (document.signers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nessun certificato da controllare')),
      );
      return;
    }
    setState(() {
      checkingRevocation = true;
      revocationDone = 0;
    });
    final results = <(String, CertificateAssessment)>[];
    try {
      for (var i = 0; i < document.signers.length; i++) {
        final current =
            assessments[i] ??
            await CertificateService.assess(document.signers[i]);
        final answer = await CertificateService.checkRevocation(
          document.signers[i],
          current,
        );
        if (!mounted || generation != id) return;
        results.add((document.signers[i].name, answer));
        setState(() {
          assessments[i] = answer;
          revocationDone = i + 1;
        });
      }
    } finally {
      if (mounted && generation == id) {
        setState(() => checkingRevocation = false);
      }
    }
    if (!mounted || generation != id) return;
    await showRevocationResult(results);
  }

  /// Esito ben visibile: prima il controllo cambiava solo una riga in fondo
  /// alla scheda e sembrava che il pulsante non facesse nulla.
  Future<void> showRevocationResult(
    List<(String, CertificateAssessment)> results,
  ) {
    final revoked = results.any(
      (r) => r.$2.revocation == RevocationStatus.revoked,
    );
    final allGood = results.every(
      (r) => r.$2.revocation == RevocationStatus.good,
    );
    final theme = Theme.of(context);
    final color = revoked
        ? theme.colorScheme.error
        : allGood
        ? theme.status.success
        : theme.colorScheme.onSurfaceVariant;
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        icon: Icon(
          revoked
              ? Icons.gpp_bad_outlined
              : allGood
              ? Icons.verified_outlined
              : Icons.help_outline,
          color: color,
        ),
        title: Text(
          revoked
              ? 'Certificato revocato'
              : allGood
              ? 'Nessuna revoca rilevata'
              : 'Revoca non accertata',
        ),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (name, a) in results) ...[
              Text(name, style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(a.revocationDetail),
              const SizedBox(height: 12),
            ],
            if (!revoked && !allGood)
              Text(
                'Non accertata non significa firma falsa: manca una risposta verificabile dell’emittente. Puoi riprovare più tardi o con un’altra connessione.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Chiudi'),
          ),
        ],
      ),
    );
  }

  String? error;
  @override
  void initState() {
    super.initState();
    startupCleanup = cleanOldExports();
    WidgetsBinding.instance.pointerRouter.addGlobalRoute(segnaTocco);
    channel.setMethodCallHandler((call) async {
      if (call.method == 'openFile') {
        await receive(call.arguments);
      } else if (call.method == 'fileError' && mounted) {
        final message = openErrorMessage(
          FormatException(call.arguments.toString()),
        );
        setState(() => error = message);
        unawaited(showOpenErrorDialog(context, message));
      }
    });
    channel
        .invokeMethod<Object?>('initialFile')
        .then((file) async {
          if (file != null) await receive(file);
        })
        .catchError((Object e) {
          if (e is! MissingPluginException && mounted) {
            setState(() => error = openErrorMessage(e));
          }
        });
  }

  Future<void> cleanOldExports() async {
    try {
      await TemporaryFiles.clean(await TemporaryFiles.root());
      if (Platform.isIOS) {
        await TemporaryFiles.cleanPickerCopies(Directory.systemTemp);
      }
    } catch (_) {
      // A later manual cleanup reports errors; opening documents stays available.
    }
  }

  Future<void> receive(Object? data) async {
    if (!mounted || data is! Map) return;
    if (busy || choosing) {
      pending = data;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Il nuovo documento verrà aperto al termine dell’operazione.',
          ),
        ),
      );
      return;
    }
    // Impostazioni, allegati e finestre aperte coprirebbero il nuovo documento.
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() {
      busy = true;
      error = null;
      doc = null;
    });
    try {
      final result = await compute(decodeDocument, (
        data['bytes'] as Uint8List,
        data['name'] as String,
      ));
      if (mounted) showDocument(result);
    } catch (e) {
      if (mounted) {
        final message = openErrorMessage(e);
        setState(() => error = message);
        unawaited(
          showOpenErrorDialog(context, message, fileName: data['name']?.toString()),
        );
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        drainPending();
      }
    }
  }

  @override
  void dispose() {
    timerRecensione?.cancel();
    quiete?.cancel();
    WidgetsBinding.instance.pointerRouter.removeGlobalRoute(segnaTocco);
    channel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<(Uint8List, String)?> pickDocument() async {
    if (Platform.isAndroid) {
      try {
        final data = await channel.invokeMethod<dynamic>('pickFile');
        if (data == null) return null;
        final map = Map<Object?, Object?>.from(data as Map);
        return (map['bytes'] as Uint8List, map['name'] as String);
      } on MissingPluginException {
        // Test o ambiente senza il selettore nativo: si usa FilePicker.
      }
    }
    final selection = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: pickerExtensions,
    );
    if (selection == null) return null;
    try {
      if ((selection.lengthSync() ?? 0) > 50 * 1024 * 1024) {
        throw const FormatException('Limite di 50 MB superato');
      }
      final builder = BytesBuilder();
      await for (final chunk in selection.readAsByteStream().timeout(
        const Duration(seconds: 30),
      )) {
        if (builder.length + chunk.length > 50 * 1024 * 1024) {
          throw const FormatException('Limite di 50 MB superato');
        }
        builder.add(chunk);
      }
      return (builder.takeBytes(), selection.name);
    } finally {
      final path = selection.path;
      if (Platform.isIOS && path != null) {
        await TemporaryFiles.deletePickerCopy(path);
      }
    }
  }

  Future<void> open() async {
    if (busy || choosing || exporting) return;
    setState(() => choosing = true);
    String? fileName;
    try {
      final picked = await pickDocument();
      if (picked == null || !mounted) return;
      setState(() {
        choosing = false;
        busy = true;
        error = null;
        doc = null;
      });
      final (bytes, name) = picked;
      fileName = name;
      if (bytes.length > 50 * 1024 * 1024) {
        throw const FormatException('Limite di 50 MB superato');
      }
      final result = await compute(decodeDocument, (bytes, name));
      if (mounted) showDocument(result);
    } catch (e) {
      if (mounted) {
        final message = openErrorMessage(e);
        setState(() => error = message);
        unawaited(showOpenErrorDialog(context, message, fileName: fileName));
      }
    } finally {
      // Android clears only file_picker/. The iOS plugin clears its whole tmp
      // directory, so it is called only by explicit cleanup after closing preview.
      if (Platform.isAndroid && !exporting) {
        try {
          await TemporaryFiles.cleanPicker();
        } catch (_) {
          // Manual cleanup remains available.
        }
      }
      if (mounted) {
        setState(() {
          choosing = false;
          busy = false;
        });
        drainPending();
      }
    }
  }

  Future<void> export(
    bool share, {
    bool withoutPassword = false,
    SaveChoice? forced,
  }) async {
    final d = doc;
    if (d == null || exporting) return;
    setState(() => exporting = true);
    try {
      var bytes = d.bytes;
      var name = d.name;
      final isP7m = !d.isPlainPdf && !d.isPlainFile && d.originalBytes != null;
      final fattura = (await xmlContent)?.fattura;
      if (!mounted) return;
      // Offer password removal only when the PDF really cannot be opened
      // without a password. PDFs with only permission restrictions (owner
      // password) or with "/Encrypt" in their text open freely.
      final needsPassword =
          isPdf(d.bytes) &&
          d.pdfSignaturesUncertain &&
          (unlockedPassword != null || await pdfRequiresPassword(d.bytes));
      if (!mounted) return;
      SaveChoice? choice;
      if (withoutPassword) {
        choice = SaveChoice.removePassword;
      } else if (forced != null) {
        choice = forced;
      } else if (isP7m || needsPassword || fattura != null) {
        choice = await showModalBottomSheet<SaveChoice>(
          context: context,
          showDragHandle: false,
          isScrollControlled: true,
          builder: (_) => SaveOptionsSheet(
            share: share,
            offerOriginal: isP7m,
            offerRemovePassword: needsPassword,
            offerReadablePdf: fattura != null,
            originalExtension: isP7m
                ? signedExtension(d.originalName ?? '')
                : null,
            documentExtension: fileExtension(d.name),
          ),
        );
        if (!mounted || choice == null) return;
      } else {
        choice = SaveChoice.document;
      }
      if (choice == SaveChoice.original) {
        bytes = d.originalBytes!;
        name = originalSaveName(d.originalName ?? '');
      } else if (choice == SaveChoice.readablePdf) {
        if (fattura == null) return;
        bytes = await buildFatturaPdf(
          fattura,
          nomeFile: d.originalName ?? d.name,
          firmata: isP7m,
        );
        if (!mounted) return;
        name = fatturaPdfName(fattura, d.originalName ?? d.name);
      } else if (choice == SaveChoice.removePassword) {
        final consent = await showDialog<bool>(
          context: context,
          builder: (_) =>
              PdfExportConsentDialog(signed: d.signers.isNotEmpty),
        );
        if (!mounted || consent != true) return;
        var attempts = 0;
        var cancelled = false;
        final known = unlockedPassword;
        try {
          bytes = await pdfWithoutPassword(
            bytes,
            passwordProvider: () async {
              if (known != null && attempts == 0) {
                attempts++;
                return known;
              }
              if (!mounted) {
                cancelled = true;
                return null;
              }
              final incorrect = attempts++ > 0;
              final password = await showDialog<String>(
                context: context,
                builder: (_) => PdfPasswordDialog(incorrect: incorrect),
              );
              cancelled = password == null || !mounted;
              return cancelled ? null : password;
            },
          );
        } catch (_) {
          if (cancelled) return;
          rethrow;
        }
        if (!mounted) return;
        name =
            '${name.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '')}_senza_password.pdf';
      }
      await deliver(bytes, name, share: share);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Esportazione non riuscita')),
        );
      }
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  /// Chiede nome e cartella e salva. Restituisce il nome del file salvato, o
  /// null se si annulla.
  Future<String?> saveCopy(Uint8List bytes, String name) async {
    if (Platform.isAndroid) {
      try {
        return await channel.invokeMethod<String>('saveFile', {
          'bytes': bytes,
          'name': name,
        });
      } on MissingPluginException {
        // Test o ambiente senza il salvataggio nativo: si usa FilePicker.
      }
    }
    try {
      final uri = await FilePicker.saveFile(fileName: name, bytes: bytes);
      if (uri == null) return null;
      // Con «Conserva entrambi» iPhone può restituire la cartella: se non è di
      // certo il file, il messaggio resta senza nome.
      final saved = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
      final extension = fileExtension(name);
      return extension != null && fileExtension(saved) == extension ? saved : '';
    } finally {
      // Anche dopo un annullamento: può essere la copia senza password.
      if (Platform.isIOS) {
        await TemporaryFiles.deletePickerCopy(
          '${Directory.systemTemp.path}/$name',
        );
      }
    }
  }

  /// Salva (scegliendo la cartella) o condivide una copia dei byte.
  Future<void> deliver(
    Uint8List bytes,
    String name, {
    required bool share,
    String savedMessage = 'Documento salvato',
  }) async {
    await startupCleanup;
    if (!mounted) return;
    if (share) {
      final file = await TemporaryFiles.createExport(bytes, name);
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          fileNameOverrides: [TemporaryFiles.exportName(name)],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } else {
      final saved = await saveCopy(bytes, TemporaryFiles.exportName(name));
      if (mounted && saved != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(saved.isEmpty ? savedMessage : '$savedMessage: $saved'),
          ),
        );
      }
    }
  }

  /// Allegato della fattura: salva o condividi, con messaggio chiaro su errore.
  Future<void> deliverAllegato(Allegato allegato, {required bool share}) async {
    if (exporting) return;
    setState(() => exporting = true);
    try {
      await deliver(
        allegato.bytes,
        allegato.nomeFile,
        share: share,
        savedMessage: 'Allegato salvato',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Esportazione dell’allegato non riuscita'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  void openAllegato(Allegato allegato) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AllegatoPage(
          allegato: allegato,
          onSave: () => deliverAllegato(allegato, share: false),
          onShare: () => deliverAllegato(allegato, share: true),
        ),
      ),
    );
  }

  void showXml(P7mDocument d) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            XmlSourcePage(name: d.name, text: previewText(d.bytes)),
      ),
    );
  }

  Future<void> clearDocuments() async {
    if (busy || choosing || exporting || checkingRevocation) return;
    ++generation;
    setState(() {
      busy = true;
      doc = null;
      xmlContent = null;
      assessments = [];
      timestampDetails = [];
      error = null;
    });
    var failed = false;
    if (Platform.isAndroid) {
      try {
        // Un documento chiuso non deve ricomparire se Android ricrea l'app.
        await channel.invokeMethod<void>('forgetFile');
      } catch (_) {
        // Resta la chiusura del documento già fatta qui sopra.
      }
    }
    try {
      await startupCleanup;
      await WidgetsBinding.instance.endOfFrame;
      await TemporaryFiles.clean(await TemporaryFiles.root(), all: true);
    } catch (_) {
      failed = true;
    }
    try {
      await TemporaryFiles.cleanPicker();
    } catch (_) {
      failed = true;
    }
    if (!mounted) return;
    setState(() => busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          failed
              ? 'Documento chiuso. Alcuni temporanei non sono stati cancellati.'
              : 'Documento chiuso e copie temporanee cancellate',
        ),
      ),
    );
    drainPending();
  }

  void openSettings() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          SettingsPage(onClearDocuments: () => unawaited(clearDocuments())),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final d = doc;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'P7M Viewer',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            onPressed: busy || choosing || exporting ? null : open,
            tooltip: 'Apri P7M, PDF o fattura XML',
            icon: const Icon(Icons.folder_open),
          ),
          IconButton(
            onPressed: openSettings,
            tooltip: 'Impostazioni',
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          busy
          ? const Center(child: CircularProgressIndicator())
          : d == null
          ? Center(
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.description_outlined,
                        size: 80,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'I tuoi documenti, aperti.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ConstrainedBox(
                        // Sul tablet righe più corte, facili da leggere.
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: const Text(
                          'Leggi i PDF, apri e verifica i P7M e le fatture elettroniche XML. I tuoi documenti restano sul dispositivo, senza account.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: choosing ? null : open,
                        icon: const Icon(Icons.folder_open),
                        label: const Text('Apri un documento'),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        supportedFormatsHint,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'App indipendente: non rappresenta enti pubblici.',
                        key: const Key('avviso_home'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Text(
                            error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      const SizedBox(height: 24),
                      const SuggerimentoAltreApp(),
                    ],
                  ),
                ),
              ),
            )
          : DefaultTabController(
              length: showSignatures(d) ? 2 : 1,
              child: Column(
                children: [
                  DocumentHeader(
                    name: d.name,
                    isPlainPdf: d.isPlainPdf,
                    signatureCount: d.signers.length,
                    signaturesUncertain: d.pdfSignaturesUncertain,
                    kindLabel: kindLabel(d),
                    onSave: exporting ? null : () => export(false),
                    onShare: exporting ? null : () => export(true),
                  ),
                  if (showSignatures(d))
                    const TabBar(
                      labelPadding: EdgeInsets.symmetric(horizontal: 4),
                      tabs: [
                        Tab(text: 'Documento'),
                        Tab(text: 'Firme'),
                      ],
                    ),
                  Expanded(
                    child: TabBarView(
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        preview(d),
                        if (showSignatures(d))
                          ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              const Card(
                                margin: EdgeInsets.only(bottom: 12),
                                child: Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Text(
                                    'Firma e integrità sono controllate sul dispositivo. La catena usa le radici del sistema. Il controllo online contatta solo gli emittenti dei certificati: il documento non viene caricato. Qualifica eIDAS e validità storica non sono accertate.',
                                  ),
                                ),
                              ),
                              if (d.signers.isEmpty)
                                const ListTile(
                                  title: Text('Nessun firmatario identificato'),
                                ),
                              FilledButton.tonalIcon(
                                onPressed:
                                    checkingRevocation ||
                                        assessments.any((a) => a == null)
                                    ? null
                                    : checkRevocation,
                                icon: checkingRevocation
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.security),
                                label: Text(
                                  checkingRevocation
                                      ? 'Controllo revoca…'
                                      : 'Controlla revoca online',
                                ),
                              ),
                              if (checkingRevocation) ...[
                                const SizedBox(height: 12),
                                LinearProgressIndicator(
                                  value: d.signers.isEmpty
                                      ? null
                                      : (revocationDone + 0.5) /
                                            d.signers.length,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Contatto gli emittenti dei certificati… ${revocationDone + 1 > d.signers.length ? d.signers.length : revocationDone + 1} di ${d.signers.length}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                child: Text(
                                  'Controllo facoltativo: invia IP e identificativo del certificato agli emittenti, senza il documento. Alcuni servizi usano HTTP.',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                ),
                              ),
                              for (final (index, s) in d.signers.indexed)
                                SignerCard(
                                  signer: s,
                                  assessment: assessments[index],
                                  timestamp: timestampDetails[index],
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          // Lettura del file scelto: il documento di prima resta visibile sotto.
          if (choosing)
            const Align(
              alignment: Alignment.topCenter,
              child: LinearProgressIndicator(),
            ),
        ],
      ),
    );
  }

  /// Etichetta per fatture e notifiche XML, null per gli altri documenti.
  String? kindLabel(P7mDocument d) {
    switch (detectXmlKind(d.bytes)) {
      case XmlKind.fattura:
      case XmlKind.fatturaSemplificata:
        return d.isPlainFile
            ? 'Fattura elettronica XML'
            : 'Fattura elettronica firmata (P7M)';
      case XmlKind.notifica:
        return d.isPlainFile ? 'Notifica SdI' : 'Notifica SdI firmata (P7M)';
      case XmlKind.altro:
        return d.isPlainFile ? 'File XML' : null;
    }
  }

  bool showSignatures(P7mDocument d) {
    // P7M containers always keep the signatures tab. Plain PDFs only when
    // embedded PAdES signatures were found. Encrypted plain PDFs hide it.
    // Plain XML files (FatturaPA, SdI receipts) have no CAdES signature.
    if (d.isPlainFile) return false;
    if (!d.isPlainPdf) return true;
    return d.signers.isNotEmpty;
  }

  Widget preview(P7mDocument d) {
    if (d.bytes.length >= 5 &&
        ascii.decode(d.bytes.sublist(0, 5), allowInvalid: true) == '%PDF-') {
      // Keep each document's asynchronous layout separate while switching files.
      return PasswordPdfPreview(
        bytes: d.bytes,
        key: ObjectKey(d),
        name: d.name,
        onPassword: (password) {
          if (mounted) setState(() => unlockedPassword = password);
        },
      );
    }
    final content = xmlContent;
    if (content != null) {
      return FutureBuilder<XmlContent>(
        key: ObjectKey(d),
        future: content,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final value = snapshot.data;
          if (value?.fattura != null) {
            return FatturaView(
              fattura: value!.fattura!,
              signed: !d.isPlainFile,
              onExportPdf: exporting
                  ? null
                  : (share) => export(share, forced: SaveChoice.readablePdf),
              onOpenAllegato: openAllegato,
              onSaveAllegato: (a) => deliverAllegato(a, share: false),
              onShowXml: () => showXml(d),
            );
          }
          if (value?.notifica != null) {
            return NotificaView(
              notifica: value!.notifica!,
              onShowXml: () => showXml(d),
            );
          }
          return xmlText(d, value?.error);
        },
      );
    }
    final ext = d.name.toLowerCase().split('.').last;
    if (['png', 'jpg', 'jpeg', 'gif', 'webp'].contains(ext)) {
      return InteractiveViewer(
        minScale: 0.5,
        maxScale: 8,
        child: Center(
          child: Image.memory(
            d.bytes,
            errorBuilder: (_, _, _) => const NoPreview(),
          ),
        ),
      );
    }
    if (officeExtensions.contains(ext) && officePreview != null) {
      return FutureBuilder<String?>(
        future: officePreview,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final text = snapshot.data;
          if (text == null) {
            return const NoPreview();
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'Anteprima del solo testo. Per vedere impaginazione e immagini salva o condividi il documento.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SelectableText(text),
            ],
          );
        },
      );
    }
    if (['txt', 'csv', 'json'].contains(ext) || ext == 'xml') {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SelectableText(previewText(d.bytes)),
      );
    }
    return const NoPreview();
  }

  /// XML non riconosciuto come fattura: testo leggibile e motivo.
  Widget xmlText(P7mDocument d, String? problem) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      if (problem != null)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(problem),
          ),
        ),
      SelectableText(previewText(d.bytes)),
    ],
  );
}

/// Data e ora locali nel formato italiano: "18/12/2024 09:30".
String formatDateTime(DateTime time) {
  final t = time.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.day)}/${two(t.month)}/${t.year} ${two(t.hour)}:${two(t.minute)}';
}

/// Contenuto che l'app non sa mostrare: spiega cosa fare.
class NoPreview extends StatelessWidget {
  const NoPreview({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.insert_drive_file_outlined,
            size: 64,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            'Anteprima non disponibile',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          const Text(
            'Salva o condividi il documento per aprirlo con un’altra app.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

/// Allegato della fattura: anteprima di PDF e immagini, salva e condividi.
class AllegatoPage extends StatelessWidget {
  const AllegatoPage({
    super.key,
    required this.allegato,
    required this.onSave,
    required this.onShare,
  });
  final Allegato allegato;
  final VoidCallback onSave;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final a = allegato;
    Widget body;
    if (a.isPdf) {
      body = PasswordPdfPreview(bytes: a.bytes, name: a.nomeFile);
    } else if (a.isImage) {
      body = InteractiveViewer(
        minScale: 0.5,
        maxScale: 8,
        child: Center(
          child: Image.memory(
            a.bytes,
            errorBuilder: (_, _, _) => const NoPreview(),
          ),
        ),
      );
    } else {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.insert_drive_file_outlined, size: 64),
              const SizedBox(height: 12),
              Text(a.nomeFile, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              const Text(
                'Anteprima non disponibile per questo tipo di file. Salvalo o condividilo per aprirlo con un’altra app.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onSave,
                icon: const Icon(Icons.save_alt),
                label: const Text('Salva allegato'),
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(a.nomeFile, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            onPressed: onSave,
            tooltip: 'Salva allegato',
            icon: const Icon(Icons.save_alt),
          ),
          IconButton(
            onPressed: onShare,
            tooltip: 'Condividi allegato',
            icon: const Icon(Icons.share),
          ),
        ],
      ),
      body: body,
    );
  }
}

/// Choices offered by [SaveOptionsSheet].
enum SaveChoice { document, original, removePassword, readablePdf }

/// Extension of [name] without the dot, lower case, or null when missing.
String? fileExtension(String name) {
  final base = name.split(RegExp(r'[/\\]')).last;
  final dot = base.lastIndexOf('.');
  if (dot <= 0 || dot == base.length - 1) return null;
  return base.substring(dot + 1).toLowerCase();
}

const _signedExtensions = {'p7m', 'p7s', 'm7m', 'tsd'};

/// Extension shown for the signed original: its own when it is a signed
/// container extension, otherwise "p7m".
String signedExtension(String originalName) {
  final extension = fileExtension(originalName);
  return _signedExtensions.contains(extension) ? extension! : 'p7m';
}

/// File name used to save the signed original unchanged. A P7M received
/// without its extension (e.g. from some chat apps) gets ".p7m" so that it
/// can be opened again.
String originalSaveName(String originalName) {
  final base = originalName.split(RegExp(r'[/\\]')).last.trim();
  if (base.isEmpty) return 'documento.p7m';
  return _signedExtensions.contains(fileExtension(base)) ? base : '$base.p7m';
}

/// Compact bottom sheet for save/share. For a P7M the signed original comes
/// first ("così com'è"); the extracted file is the alternative. The password
/// option appears only for PDFs that really need a password to open.
class SaveOptionsSheet extends StatelessWidget {
  const SaveOptionsSheet({
    super.key,
    this.offerOriginal = false,
    this.offerRemovePassword = false,
    this.offerReadablePdf = false,
    this.share = false,
    this.originalExtension,
    this.documentExtension,
  });

  final bool offerOriginal;
  final bool offerRemovePassword;

  /// Fattura elettronica: offre anche la copia leggibile in PDF.
  final bool offerReadablePdf;

  /// True when the sheet was opened from "Condividi".
  final bool share;
  final String? originalExtension;
  final String? documentExtension;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final verb = share ? 'Condividi' : 'Salva';
    final signed = originalExtension ?? 'p7m';
    final extracted = documentExtension == null
        ? 'il documento estratto'
        : 'il file estratto (.$documentExtension)';
    final documentLabel = offerOriginal
        ? '$verb solo $extracted'
        : offerRemovePassword
        ? '$verb PDF così com’è (con password)'
        : offerReadablePdf
        ? '$verb file XML originale'
        : '$verb documento';
    final buttons = <Widget>[
      if (offerOriginal)
        FilledButton.icon(
          style: FilledButton.styleFrom(padding: paddingPulsante),
          onPressed: () => Navigator.pop(context, SaveChoice.original),
          icon: const Icon(Icons.verified_outlined),
          label: Text('$verb .$signed originale (firmato)'),
        ),
      offerOriginal
          ? OutlinedButton.icon(
              style: OutlinedButton.styleFrom(padding: paddingPulsante),
              onPressed: () => Navigator.pop(context, SaveChoice.document),
              icon: const Icon(Icons.description_outlined),
              label: Text(documentLabel),
            )
          : FilledButton.icon(
              style: FilledButton.styleFrom(padding: paddingPulsante),
              onPressed: () => Navigator.pop(context, SaveChoice.document),
              icon: const Icon(Icons.description_outlined),
              label: Text(documentLabel),
            ),
      if (offerRemovePassword)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(padding: paddingPulsante),
          onPressed: () => Navigator.pop(context, SaveChoice.removePassword),
          icon: const Icon(Icons.lock_open_outlined),
          label: Text('$verb PDF senza password'),
        ),
      if (offerReadablePdf)
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(padding: paddingPulsante),
          onPressed: () => Navigator.pop(context, SaveChoice.readablePdf),
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: Text('$verb fattura leggibile (PDF)'),
        ),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 32,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.4,
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            for (final (index, button) in buttons.indexed) ...[
              if (index > 0) const SizedBox(height: 12),
              button,
            ],
            if (offerOriginal) ...[
              const SizedBox(height: 8),
              Text(
                'L’originale firmato resta identico, con le firme valide.',
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annulla'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kept for older tests and as a thin wrapper around [SaveOptionsSheet]
/// for P7M documents without password options.
class ExportDocumentDialog extends StatelessWidget {
  const ExportDocumentDialog({super.key});

  @override
  Widget build(BuildContext context) =>
      const SaveOptionsSheet(offerOriginal: true);
}

/// A bounded header keeps long filenames from displacing the document.
class DocumentHeader extends StatelessWidget {
  const DocumentHeader({
    super.key,
    required this.name,
    required this.isPlainPdf,
    this.signatureCount = 0,
    required this.onSave,
    required this.onShare,
    this.signaturesUncertain = false,
    this.kindLabel,
  });

  final String name;
  final bool isPlainPdf;

  /// Tipo mostrato al posto di quello predefinito (fatture, notifiche SdI).
  final String? kindLabel;
  final int signatureCount;
  final VoidCallback? onSave;
  final VoidCallback? onShare;
  final bool signaturesUncertain;

  @override
  Widget build(BuildContext context) {
    final type = kindLabel != null
        ? kindLabel!
        : !isPlainPdf
        ? 'P7M • documento estratto'
        : signatureCount > 0
        ? 'PDF firmato (PAdES)'
        : signaturesUncertain
        ? 'PDF protetto'
        : 'PDF';
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 4),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => showDialog<void>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  scrollable: true,
                  title: const Text('Informazioni documento'),
                  content: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SelectableText(name),
                      const SizedBox(height: 12),
                      Text(type),
                      if (signaturesUncertain && !isPlainPdf) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'Il PDF estratto è cifrato: la verifica delle firme interne al PDF non è completa.',
                        ),
                      ],
                      if (isPlainPdf && signatureCount > 0) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'Le firme interne al PDF sono verificate nella scheda Firme.',
                        ),
                      ],
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('Chiudi'),
                    ),
                  ],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            type,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(Icons.info_outline, size: 16),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: onSave,
            tooltip: 'Salva',
            icon: const Icon(Icons.save_alt),
          ),
          IconButton(
            onPressed: onShare,
            tooltip: 'Condividi',
            icon: const Icon(Icons.share),
          ),
        ],
      ),
    );
  }
}

/// Scheda di un firmatario: esito in evidenza, colori dal tema.
class SignerCard extends StatelessWidget {
  const SignerCard({
    super.key,
    required this.signer,
    required this.assessment,
    required this.timestamp,
  });
  final SignerResult signer;
  final CertificateAssessment? assessment;
  final String timestamp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final a = assessment;
    final bad =
        signer.integrity == false ||
        a?.trusted == false ||
        a?.revocation == RevocationStatus.revoked;
    final good =
        signer.integrity == true &&
        a?.trusted == true &&
        a?.revocation == RevocationStatus.good;
    final color = bad
        ? scheme.error
        : good
        ? theme.status.success
        : scheme.onSurfaceVariant;
    final revocationColor = switch (a?.revocation) {
      RevocationStatus.revoked => scheme.error,
      RevocationStatus.good => theme.status.success,
      _ => scheme.onSurfaceVariant,
    };
    final expires = signer.expires;
    final subject = signerSubject(signer);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  bad
                      ? Icons.error_outline
                      : good
                      ? Icons.check_circle_outline
                      : Icons.help_outline,
                  color: color,
                  semanticLabel: bad
                      ? 'Problema'
                      : good
                      ? 'Verificata'
                      : 'Non accertata',
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(signer.name, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              [
                if (signer.role.isNotEmpty) signer.role,
                if (subject?.organization != null)
                  'Organizzazione: ${subject!.organization}',
                if (subject?.identifier != null)
                  'Codice identificativo: ${subject!.identifier}',
                signer.detail,
                timestamp,
                a?.detail ?? 'Controllo certificato…',
                'Scadenza certificato: ${expires == null ? 'non disponibile' : '${expires.day.toString().padLeft(2, '0')}/${expires.month.toString().padLeft(2, '0')}/${expires.year}'}',
              ].join('\n'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.wifi_tethering, size: 18, color: revocationColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    a?.revocationDetail ?? 'Revoca non verificata',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: a?.revocation == RevocationStatus.unknown
                          ? scheme.onSurface
                          : revocationColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
