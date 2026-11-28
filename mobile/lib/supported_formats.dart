import 'package:flutter/material.dart';

import 'core/formats.dart';
export 'core/formats.dart';

/// Messaggio da mostrare dopo un errore di apertura, con l'elenco dei formati
/// se il file non è di un tipo riconosciuto.
String openErrorMessage(Object error) {
  if (error is FormatException) {
    final message = error.message;
    if (message.contains('Limite di 50') ||
        message.contains('Contenitore') ||
        message.contains('Firma separata') ||
        message.contains('non è supportato') ||
        message.contains('danneggiato') ||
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
  if (message.contains('danneggiato') || message.contains('Firma separata')) {
    return 'Impossibile aprire il file';
  }
  if (message.contains('Contenitore')) return 'Formato non supportato';
  return 'File non supportato';
}

Future<void> showOpenErrorDialog(BuildContext context, String message) {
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
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Ho capito'),
        ),
      ],
    ),
  );
}
