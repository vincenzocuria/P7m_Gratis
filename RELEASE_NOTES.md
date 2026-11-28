## P7M Viewer PA 2.4.2 - Salvataggio dell'originale e password

- Salvataggio: la prima scelta è ora «Salva il file firmato originale (.p7m) così com'è», identico byte per byte al file ricevuto e con la firma valida. La seconda salva solo il documento estratto (.pdf, .xml, .jpg… secondo il contenuto).
- «Salva una copia PDF senza password» compare solo se il PDF richiede davvero una password (verificato con il motore PDF) e dopo che l'hai inserita. Non compare più per PDF normali né per PDF con sole restrizioni di stampa, copia o modifica (AES-256, AES-128, RC4), che si aprono liberamente.
- La parola «/Encrypt» scritta nel testo di un PDF non lo fa più considerare protetto; i PDF con sole restrizioni sono segnalati come tali.
- I file aperti direttamente (PDF, XML…) mantengono il loro nome invece di diventare «estratto.pdf»; una busta firmata senza estensione viene salvata come .p7m.
- I file .p7m in Base64 puro, senza intestazioni (come arrivano da PEC e posta), ora si aprono.
- Messaggi d'errore chiari: file vuoto, file non firmato o danneggiato, cartella protetta, file aperto in un altro programma, disco pieno. Il salvataggio è atomico: un errore non lascia file a metà.
- Nuove prove automatiche con file firmati con openssl: PDF, PDF con restrizioni (AES-256/128, RC4), PDF con password vera, Base64, doppia firma, fattura XML, JPG, DOCX, nomi particolari, file corrotti.

## P7M Viewer PA 2.4.1 - Nuova icona Windows

- Nuova icona con colori chiari, sfondo trasparente e senza cornice esterna.
- Icona Windows con risoluzioni da 16 a 256 pixel per desktop, collegamenti e installer.
- Mantiene le funzionalità della 2.4.0 per PDF protetti e salvataggio.

## P7M Viewer PA 2.4.0 - PDF protetti e salvataggio

- Richiesta password in italiano per PDF diretti e contenuti in P7M, con riprova e annullamento.
- Salvataggio del documento estratto oppure dell'originale ricevuto, conservato byte per byte.
- Esportazione di una copia PDF senza password, verificata riaprendola, con conferma esplicita dell'autorizzazione e avviso sulle firme digitali.
- L'esportazione di un documento estratto o riscritto non può sovrascrivere il percorso dell'originale.
- I PDF cifrati sono segnalati con firme interne non verificate; lo sblocco dell'anteprima non costituisce verifica delle firme.
- TSD/M7M: apertura dei contenitori CMS SignedData riconosciuti; messaggio dedicato per gli altri formati, senza dichiararli danneggiati. Non implica verifica completa delle marche temporali di questi formati.

## P7M Viewer PA 2.3.1 - Correzione documenti Word

Correzione di sicurezza per l'anteprima dei documenti Word 97-2003 (`.doc`) introdotta nella 2.3.0.

- **`.doc` malformati:** un documento `.doc` danneggiato o costruito ad arte dentro un `.p7m` poteva bloccare il programma durante l'anteprima. Ora il file viene rifiutato: il documento resta estraibile e apribile con il programma predefinito, ma senza anteprima del testo.

### Download

- **P7MViewer_Setup.exe**: installer per utente Windows. È il pacchetto che il controllo aggiornamenti scarica all'avvio.
- **P7MViewer_Portable_v2.3.1.zip**: estrarre tutta la cartella e avviare P7MViewer.exe.
- **SHA256SUMS.txt**: impronte dei pacchetti.

### Limiti espliciti

L'anteprima mostra solo il testo: impaginazione, immagini e oggetti incorporati restano visibili con il programma predefinito. Documenti Word cifrati con password non hanno anteprima. Qualifica eIDAS non verificata; non è una validazione completa eIDAS.

### Verifica

Nuovo test di regressione con un `.doc` malformato, che deve terminare senza anteprima, insieme alla suite completa di documenti Office, firme, sicurezza e validazione.
