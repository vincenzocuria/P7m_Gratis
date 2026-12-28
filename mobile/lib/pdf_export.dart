import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

/// True only when the PDF cannot be opened without a password (a user
/// password is set). PDFs encrypted with an empty user password, i.e. with
/// only permission restrictions, open freely and return false.
Future<bool> pdfRequiresPassword(Uint8List source) async {
  try {
    final document = await PdfDocument.openData(
      source,
      passwordProvider: () => null,
      firstAttemptByEmptyPassword: true,
    );
    await document.dispose();
    return false;
  } on PdfPasswordException {
    return true;
  } catch (_) {
    // Damaged or unsupported PDF: no password to remove.
    return false;
  }
}

/// Rewrites a separate PDF and verifies that it opens without a password.
/// Never pass the signed original to a viewer as though this copy preserved signatures.
Future<Uint8List> pdfWithoutPassword(
  Uint8List source, {
  required PdfPasswordProvider passwordProvider,
}) async {
  final document = await PdfDocument.openData(
    source,
    passwordProvider: passwordProvider,
  );
  try {
    final output = await document.encodePdf(removeSecurity: true);
    if (output.isEmpty) throw StateError('PDF non generato');
    final check = await PdfDocument.openData(output);
    try {
      if (check.isEncrypted || check.pages.length != document.pages.length) {
        throw StateError('Copia PDF non verificata');
      }
    } finally {
      await check.dispose();
    }
    return output;
  } finally {
    await document.dispose();
  }
}

class PdfExportConsentDialog extends StatefulWidget {
  const PdfExportConsentDialog({super.key, this.signed = false});

  /// Documento firmato: la copia è un file nuovo e perde le firme.
  final bool signed;

  @override
  State<PdfExportConsentDialog> createState() => _PdfExportConsentDialogState();
}

class _PdfExportConsentDialogState extends State<PdfExportConsentDialog> {
  bool _authorized = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Esporta senza password'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.signed
              ? 'Crea una copia senza protezione. L\'originale non cambia. La copia non contiene firme valide: per usarle tieni anche l\'originale.'
              : 'Crea una copia senza protezione. L\'originale non cambia.',
        ),
        const SizedBox(height: 12),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _authorized,
          onChanged: (value) => setState(() => _authorized = value ?? false),
          title: const Text('Sono autorizzato'),
          controlAffinity: ListTileControlAffinity.leading,
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Annulla'),
      ),
      FilledButton(
        onPressed: _authorized ? () => Navigator.pop(context, true) : null,
        child: const Text('Continua'),
      ),
    ],
  );
}
