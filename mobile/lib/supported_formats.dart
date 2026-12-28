import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'altre_app.dart';
import 'core/formats.dart';
export 'core/formats.dart';

/// Messaggio da mostrare dopo un errore di apertura, con l'elenco dei formati
/// se il file non è di un tipo riconosciuto.
String openErrorMessage(Object error) {
  // Errori di lettura del telefono: contano per il testo, non per il codice.
  if (error is PlatformException) {
    return openErrorMessage(FormatException(error.message ?? ''));
  }
  if (error is FormatException) {
    final message = error.message;
    if (message.contains('Limite di 50') ||
        message.contains('Contenitore') ||
        message.contains('Firma separata') ||
        message.contains('non è supportato') ||
        message.contains('danneggiato') ||
        message.contains('Impossibile leggere') ||
        message.contains('Troppe buste') ||
        message.contains('Troppi firmatari')) {
      return message;
    }
    if (message.contains('busta CMS') || message.contains('ASN.1')) {
      return 'Il file è danneggiato o non è un documento valido.\n\nPuoi aprire: $supportedFormatsList.';
    }
  }
  return unsupportedFileMessage;
}

bool isUnsupportedFileMessage(String message) =>
    message.contains('non è supportato') || message.contains('Puoi aprire:');

String openErrorTitle(String message) {
  if (message.contains('Limite di 50')) return 'File troppo grande';
  if (message.contains('danneggiato') ||
      message.contains('Impossibile leggere') ||
      message.contains('Firma separata')) {
    return 'Impossibile aprire il file';
  }
  if (message.contains('Contenitore')) return 'Formato non supportato';
  return 'File non supportato';
}

/// Per i messaggi email e PEC (.eml, .msg) propone ApriPEC, che li apre.
Future<void> showOpenErrorDialog(
  BuildContext context,
  String message, {
  String? fileName,
}) {
  final email =
      apriPecDisponibile &&
      isUnsupportedFileMessage(message) &&
      ['eml', 'msg'].contains(fileName?.toLowerCase().split('.').last);
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      icon: Icon(
        isUnsupportedFileMessage(message)
            ? Icons.insert_drive_file_outlined
            : Icons.error_outline,
        color: Theme.of(dialogContext).colorScheme.error,
      ),
      title: Text(openErrorTitle(message)),
      content: Text(
        email
            ? 'È un messaggio email o PEC. P7M Viewer apre i file firmati e le fatture; per leggere questo messaggio e i suoi allegati c’è ApriPEC, un’altra nostra app.'
            : message,
      ),
      actions: [
        if (email)
          TextButton(
            key: const Key('errore_apripec'),
            onPressed: () {
              Navigator.pop(dialogContext);
              apriSchedaAltraApp(context, apriPec);
            },
            child: const Text('Scopri ApriPEC'),
          ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Ho capito'),
        ),
      ],
    ),
  );
}
