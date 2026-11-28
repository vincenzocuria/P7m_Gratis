// Descrizioni in italiano semplice dei codici del tracciato FatturaPA
// (fattura ordinaria 1.2.x fino alla 1.2.4 valida dall'11 gennaio 2027,
// fattura semplificata 1.0.x). I riferimenti normativi cambiano con il
// Testo unico IVA: qui restano descrizioni brevi valide per tutte le versioni.

const tipiDocumento = {
  'TD01': 'Fattura',
  'TD02': 'Acconto/anticipo su fattura',
  'TD03': 'Acconto/anticipo su parcella',
  'TD04': 'Nota di credito',
  'TD05': 'Nota di debito',
  'TD06': 'Parcella',
  'TD07': 'Fattura semplificata',
  'TD08': 'Nota di credito semplificata',
  'TD09': 'Nota di debito semplificata',
  'TD16': 'Integrazione fattura reverse charge interno',
  'TD17': 'Integrazione/autofattura per acquisto servizi dall’estero',
  'TD18': 'Integrazione per acquisto di beni intraunionali',
  'TD19': 'Integrazione/autofattura per acquisto di beni da non residenti',
  'TD20': 'Autofattura per regolarizzazione e integrazione delle fatture',
  'TD21': 'Autofattura per splafonamento',
  'TD22': 'Estrazione beni da Deposito IVA',
  'TD23': 'Estrazione beni da Deposito IVA con versamento dell’IVA',
  'TD24': 'Fattura differita (beni con DDT o servizi)',
  'TD25': 'Fattura differita (triangolazione interna)',
  'TD26': 'Cessione di beni ammortizzabili e passaggi interni',
  'TD27': 'Fattura per autoconsumo o cessioni gratuite senza rivalsa',
  'TD28': 'Acquisti da San Marino con IVA',
  'TD29': 'Comunicazione per omessa o irregolare fatturazione',
};

/// Tipi documento che riducono il credito (note di credito).
const tipiNotaCredito = {'TD04', 'TD08'};

const nature = {
  'N1': 'Escluse dalla base imponibile',
  'N2': 'Non soggette',
  'N2.1': 'Non soggette (operazioni senza IVA in Italia)',
  'N2.2': 'Non soggette – altri casi',
  'N3': 'Non imponibili',
  'N3.1': 'Non imponibili – esportazioni',
  'N3.2': 'Non imponibili – cessioni intraunionali',
  'N3.3': 'Non imponibili – cessioni verso San Marino',
  'N3.4': 'Non imponibili – operazioni assimilate alle esportazioni',
  'N3.5': 'Non imponibili – dichiarazione d’intento',
  'N3.6': 'Non imponibili – altre operazioni fuori plafond',
  'N4': 'Esenti',
  'N5': 'Regime del margine / IVA non esposta in fattura',
  'N6': 'Inversione contabile (reverse charge)',
  'N6.1': 'Reverse charge – rottami e materiali di recupero',
  'N6.2': 'Reverse charge – oro e argento',
  'N6.3': 'Reverse charge – subappalto nel settore edile',
  'N6.4': 'Reverse charge – cessione di fabbricati',
  'N6.5': 'Reverse charge – telefoni cellulari',
  'N6.6': 'Reverse charge – prodotti elettronici',
  'N6.7': 'Reverse charge – comparto edile e settori connessi',
  'N6.8': 'Reverse charge – settore energetico',
  'N6.9': 'Reverse charge – altri casi',
  'N7': 'IVA assolta in altro Stato UE (OSS/IOSS)',
};

const regimiFiscali = {
  'RF01': 'Regime ordinario',
  'RF02': 'Contribuenti minimi',
  'RF04': 'Agricoltura e attività connesse, pesca',
  'RF05': 'Vendita sali e tabacchi',
  'RF06': 'Commercio fiammiferi',
  'RF07': 'Editoria',
  'RF08': 'Gestione servizi di telefonia pubblica',
  'RF09': 'Rivendita documenti di trasporto e sosta',
  'RF10': 'Intrattenimenti, giochi e altre attività',
  'RF11': 'Agenzie di viaggi e turismo',
  'RF12': 'Agriturismo',
  'RF13': 'Vendite a domicilio',
  'RF14': 'Rivendita beni usati, arte, antiquariato',
  'RF15': 'Agenzie di vendite all’asta di beni usati',
  'RF16': 'IVA per cassa P.A.',
  'RF17': 'IVA per cassa',
  'RF18': 'Altro',
  'RF19': 'Regime forfettario',
  'RF20': 'Franchigia IVA transfrontaliera (UE)',
  'RF21': 'Regime forfettario Terzo settore (art. 86 D.Lgs. 117/2017)',
};

const modalitaPagamento = {
  'MP01': 'Contanti',
  'MP02': 'Assegno',
  'MP03': 'Assegno circolare',
  'MP04': 'Contanti presso Tesoreria',
  'MP05': 'Bonifico',
  'MP06': 'Vaglia cambiario',
  'MP07': 'Bollettino bancario',
  'MP08': 'Carta di pagamento',
  'MP09': 'RID',
  'MP10': 'RID utenze',
  'MP11': 'RID veloce',
  'MP12': 'RiBa',
  'MP13': 'MAV',
  'MP14': 'Quietanza erario',
  'MP15': 'Giroconto su conti di contabilità speciale',
  'MP16': 'Domiciliazione bancaria',
  'MP17': 'Domiciliazione postale',
  'MP18': 'Bollettino di c/c postale',
  'MP19': 'SEPA Direct Debit',
  'MP20': 'SEPA Direct Debit CORE',
  'MP21': 'SEPA Direct Debit B2B',
  'MP22': 'Trattenuta su somme già riscosse',
  'MP23': 'PagoPA',
};

const condizioniPagamento = {
  'TP01': 'Pagamento a rate',
  'TP02': 'Pagamento completo',
  'TP03': 'Anticipo',
};

const esigibilitaIva = {
  'I': 'IVA a esigibilità immediata',
  'D': 'IVA a esigibilità differita',
  'S': 'Scissione dei pagamenti (split payment)',
};

const tipiRitenuta = {
  'RT01': 'Ritenuta d’acconto persone fisiche',
  'RT02': 'Ritenuta d’acconto persone giuridiche',
  'RT03': 'Contributo INPS',
  'RT04': 'Contributo ENASARCO',
  'RT05': 'Contributo ENPAM',
  'RT06': 'Altro contributo previdenziale',
};

const tipiCassa = {
  'TC01': 'Cassa avvocati',
  'TC02': 'Cassa dottori commercialisti',
  'TC03': 'Cassa geometri',
  'TC04': 'Cassa ingegneri e architetti (Inarcassa)',
  'TC05': 'Cassa del notariato',
  'TC06': 'Cassa ragionieri e periti commerciali',
  'TC07': 'ENASARCO',
  'TC08': 'ENPACL (consulenti del lavoro)',
  'TC09': 'ENPAM (medici)',
  'TC10': 'ENPAF (farmacisti)',
  'TC11': 'ENPAV (veterinari)',
  'TC12': 'ENPAIA (impiegati agricoltura)',
  'TC13': 'Fondo spedizionieri e agenzie marittime',
  'TC14': 'INPGI (giornalisti)',
  'TC15': 'ONAOSI (orfani sanitari)',
  'TC16': 'CASAGIT (giornalisti)',
  'TC17': 'EPPI (periti industriali)',
  'TC18': 'EPAP (pluricategoriale)',
  'TC19': 'ENPAB (biologi)',
  'TC20': 'ENPAPI (infermieri)',
  'TC21': 'ENPAP (psicologi)',
  'TC22': 'INPS (gestione separata)',
};

const formatiTrasmissione = {
  'FPA12': 'Fattura verso la Pubblica Amministrazione',
  'FPR12': 'Fattura verso privati',
  'FSM10': 'Fattura semplificata',
};

const tipiCessionePrestazione = {
  'SC': 'Sconto',
  'PR': 'Premio',
  'AB': 'Abbuono',
  'AC': 'Spesa accessoria',
};

/// Descrizione del codice oppure il codice stesso se sconosciuto
/// (es. un valore aggiunto da una versione futura del tracciato).
String describe(Map<String, String> table, String? code) {
  if (code == null || code.isEmpty) return '';
  final text = table[code.trim()];
  return text == null ? code : '$code – $text';
}

/// Errori di scarto più frequenti spiegati in parole semplici.
/// Per gli altri codici si mostra la descrizione inviata dallo SdI.
const erroriScarto = {
  '00001': 'Il nome del file non rispetta lo standard (IT + identificativo + _ + progressivo).',
  '00002': 'Un file con lo stesso nome è già stato trasmesso: cambia il progressivo e reinvia.',
  '00003': 'Il file supera le dimensioni ammesse (di solito per allegati troppo grandi).',
  '00100': 'Il certificato di firma è scaduto: serve una firma con un certificato valido.',
  '00101': 'Il certificato di firma è revocato.',
  '00102': 'La firma non è valida: il file è stato modificato dopo la firma.',
  '00103': 'Alla firma manca il riferimento temporale.',
  '00104': 'Il certificato non è stato emesso da un’autorità di certificazione affidabile.',
  '00105': 'Il riferimento temporale della firma è successivo alla ricezione del file.',
  '00106': 'Il file compresso è vuoto o illeggibile.',
  '00107': 'Il certificato di firma non è valido (es. sospeso).',
  '00200': 'Il file XML non rispetta lo schema della fattura elettronica.',
  '00201': 'Troppi errori di formato (oltre 50): il file va rigenerato.',
  '00300': 'L’identificativo fiscale di chi trasmette non è valido.',
  '00301': 'La partita IVA di chi emette la fattura non è valida.',
  '00302': 'Il codice fiscale di chi emette la fattura non è valido.',
  '00305': 'La partita IVA del cliente non esiste in Anagrafe Tributaria: quasi sempre è digitata male.',
  '00306': 'Il codice fiscale del cliente non è valido.',
  '00311': 'Il codice destinatario non esiste.',
  '00312': 'Il codice destinatario non è più attivo.',
  '00313': 'Il codice XXXXXXX vale solo per clienti esteri.',
  '00330': 'Come PEC del destinatario è stata indicata una casella dello SdI.',
  '00400': 'Una riga ha aliquota IVA zero ma manca la natura (N1–N7).',
  '00401': 'Una riga ha la natura IVA insieme a un’aliquota diversa da zero.',
  '00403': 'La data della fattura è successiva alla data di ricezione dello SdI.',
  '00404': 'Fattura duplicata: stesso emittente, anno e numero di una fattura già trasmessa.',
  '00409': 'Fattura duplicata all’interno dello stesso lotto.',
  '00411': 'Ci sono righe soggette a ritenuta ma mancano i dati della ritenuta.',
  '00417': 'Il cliente non ha né partita IVA né codice fiscale.',
  '00418': 'La data è precedente a quella del documento collegato (tipico delle note di credito).',
  '00419': 'Manca il riepilogo IVA per una delle aliquote presenti.',
  '00421': 'L’imposta non corrisponde a imponibile × aliquota.',
  '00422': 'L’imponibile del riepilogo non corrisponde alla somma delle righe.',
  '00423': 'Il prezzo totale di una riga non corrisponde a quantità × prezzo.',
  '00424': 'Aliquota non espressa in percentuale (es. 0.22 invece di 22.00).',
  '00425': 'Il numero della fattura non contiene cifre.',
  '00427': 'Lunghezza del codice destinatario non adatta: 6 caratteri per la PA, 7 per i privati.',
  '00428': 'Formato di trasmissione incoerente con la versione dichiarata nel file.',
  '00429': 'Riepilogo con aliquota zero senza natura.',
  '00430': 'Riepilogo con natura e aliquota diversa da zero.',
  '00443': 'Un’aliquota usata nelle righe non compare nei riepiloghi.',
  '00444': 'Una natura usata nelle righe non compare nei riepiloghi.',
  '00445': 'Codice natura generico (N2, N3, N6) non più ammesso: serve il dettaglio (es. N2.2).',
  '00460': 'Fattura semplificata oltre il limite di importo ammesso.',
  '00471': 'Emittente e cliente coincidono ma il tipo documento non lo ammette.',
  '00473': 'Paese dell’emittente non ammesso per questo tipo documento.',
  '00475': 'Per questo tipo documento serve la partita IVA del cliente.',
};

/// Tipi di file messaggio dello SdI (dal suffisso del nome o dalla radice XML).
class TipoNotifica {
  final String sigla, titolo, spiegazione;
  final bool positivo;
  final bool? negativo;
  const TipoNotifica(this.sigla, this.titolo, this.spiegazione,
      {this.positivo = false, this.negativo});
}

const tipiNotifica = {
  'RicevutaConsegna': TipoNotifica(
    'RC',
    'Ricevuta di consegna',
    'La fattura è stata consegnata al destinatario. È il buon esito: l’invio è concluso.',
    positivo: true,
  ),
  'NotificaScarto': TipoNotifica(
    'NS',
    'Notifica di scarto',
    'Lo SdI ha scartato la fattura: per il Fisco non è stata emessa. Correggi gli errori indicati e inviala di nuovo entro 5 giorni, con la stessa data e lo stesso numero.',
    negativo: true,
  ),
  'NotificaMancataConsegna': TipoNotifica(
    'MC',
    'Mancata consegna (fattura a disposizione)',
    'La fattura è valida ed emessa, ma non è stato possibile recapitarla (es. canale o PEC non attivi). Il cliente la trova nella sua area riservata «Fatture e corrispettivi»: è buona norma avvisarlo e mandargli una copia.',
  ),
  'NotificaEsito': TipoNotifica(
    'NE',
    'Notifica di esito della PA',
    'La Pubblica Amministrazione destinataria ha comunicato se accetta o rifiuta la fattura.',
  ),
  'NotificaDecorrenzaTermini': TipoNotifica(
    'DT',
    'Decorrenza termini',
    'Sono passati 15 giorni dalla consegna senza risposta della Pubblica Amministrazione: la procedura SdI si chiude. Non è un’accettazione del pagamento.',
  ),
  'AttestazioneTrasmissioneFattura': TipoNotifica(
    'AT',
    'Attestazione di avvenuta trasmissione con impossibilità di recapito',
    'Fattura verso la PA che non è stato possibile consegnare. L’attestazione vale come prova dell’invio: va inoltrata alla PA con la fattura.',
  ),
  'NotificaEsitoCommittente': TipoNotifica(
    'EC',
    'Esito del committente',
    'Messaggio con cui la Pubblica Amministrazione accetta o rifiuta la fattura ricevuta.',
  ),
  'ScartoEsitoCommittente': TipoNotifica(
    'SE',
    'Scarto dell’esito committente',
    'Lo SdI non ha accettato l’esito inviato dalla PA (es. inviato fuori termine o non conforme).',
    negativo: true,
  ),
  'MetadatiInvioFile': TipoNotifica(
    'MT',
    'File metadati',
    'Accompagna la fattura ricevuta: contiene l’identificativo SdI, il nome del file e il codice destinatario. La fattura vera è nell’altro file.',
  ),
};

const esitiCommittente = {
  'EC01': 'Accettata dalla Pubblica Amministrazione',
  'EC02': 'Rifiutata dalla Pubblica Amministrazione',
};

const scartiEsito = {
  'EN00': 'Notifica non conforme al formato',
  'EN01': 'Notifica non ammissibile (es. fuori termine)',
};
