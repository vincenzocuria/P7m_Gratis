/// Elenco dei formati che l'app sa aprire, per messaggi e suggerimenti.
const supportedFormatsHint =
    'Formati: .p7m, .pdf, fatture .xml e .xml.p7m, ricevute SdI.';

const supportedFormatsList =
    'file firmati .p7m, PDF anche firmati (.pdf), fatture elettroniche .xml e .xml.p7m, ricevute SdI (.xml)';

const unsupportedFileMessage =
    'Questo file non è supportato.\n\n'
    'Puoi aprire: $supportedFormatsList.\n'
    'Limite: 50 MB.';

const pickerExtensions = ['p7m', 'p7s', 'pdf', 'xml'];

const pickerMimeTypes = [
  'application/pkcs7-mime',
  'application/x-pkcs7-mime',
  'application/pkcs7-signature',
  'application/x-pkcs7-signature',
  'application/pdf',
  'text/xml',
  'application/xml',
  // Molti .p7m arrivano come ottetti; senza questo il selettore li nasconde.
  'application/octet-stream',
];
