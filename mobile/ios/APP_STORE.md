# P7M Viewer su App Store: passi da fare su Mac

Bundle ID: `app.vcuria.p7mGratis` · Nome su App Store: «P7M e Fatture XML - Viewer» · Versione: 1.5.0 (22) · Sviluppatore/venditore: Vincenzo Curia (account Apple Developer *Individual*, Team ID `2Y6WF7GN8B`).

**Nota sul Bundle ID:** su Android il pacchetto è `app.vcuria.p7m_gratis`, ma Apple non accetta il trattino basso negli identificatori: su iOS si usa `app.vcuria.p7mGratis` (già impostato nel progetto Xcode).

**Nota sui prodotti in-app:** l'ID prodotto su iOS è `app.vcuria.p7m_gratis.pro_lifetime` (scoped all'app per evitare conflitti con CategIA che già usa `pro_lifetime` sullo stesso account Apple Developer). Su Android resta `pro_lifetime`.

Il codice è già pronto per iPhone/iPad (StoreKit tramite `in_app_purchase`, «Ripristina» sempre visibile nella pagina Pro, nessun permesso richiesto). Su questo PC non c'è un Mac: la build e l'invio si fanno da Mac.

## 1. Build sul Mac
1. Installa Xcode (ultima stabile) e Flutter alla stessa versione usata su DEV (`flutter --version`).
2. `git clone` del repo, poi nella cartella `mobile`: `flutter pub get`.
3. `cd ios && pod install --repo-update` (se Cocoapods manca: `sudo gem install cocoapods`).
4. Apri `ios/Runner.xcworkspace` in Xcode → target *Runner* → *Signing & Capabilities*: scegli il Team, lascia il Bundle ID `app.vcuria.p7mGratis`, aggiungi la capability **In-App Purchase**.
5. `flutter build ipa --release --build-name 1.5.0 --build-number 21` (il build number deve crescere a ogni invio).
6. Carica `build/ios/ipa/*.ipa` con l'app **Transporter** (o Xcode → Product → Archive → Distribute App → App Store Connect).
7. In App Store Connect → TestFlight prova su un iPhone vero: apertura di un `.p7m` da File/Mail, acquisto in sandbox e «Ripristina», poi invia alla revisione.

## 2. App Store Connect
- *My Apps → + → New App*: iOS, nome «P7M e Fatture XML - Viewer», lingua principale Italiano, Bundle ID `app.vcuria.p7mGratis`, SKU a scelta.
- Categoria: Produttività (secondaria: Business). Prezzo app: Gratis (freemium).
- URL privacy: https://vincenzocuria.github.io/P7m_Gratis/privacy.html · Supporto: https://vcuria.app · Contatto: support@vcuria.app.
- **App Privacy**: «Data Not Collected» (i documenti restano sul dispositivo; il controllo della revoca interroga solo i server degli emittenti dei certificati e non invia i file).
- Classificazione età: 4+.
- Descrizione: usa `mobile/store/google-play/DESCRIZIONE.txt` (già con l'avviso «non rappresenta enti pubblici» e i link alle fonti ufficiali AgID, fatturapa.gov.it, Agenzia delle Entrate: Apple li richiede per le app che trattano documenti della PA). Sostituisci «Google Play» con «App Store» dove compare.
- Schermate: servono almeno quelle per iPhone 6,9" (1320×2868) e, se l'app gira su iPad, iPad 13" (2064×2752); si fanno dal Simulatore Xcode.
- Note per la revisione: spiega che l'app è indipendente e non è collegata a enti pubblici, che apre file `.p7m`/`.xml`/PDF scelti dall'utente e che il Pro (colori d'accento) è facoltativo. Allega un `.p7m` di prova.

## 3. Prodotti in-app (*Monetization → In-App Purchases*)
| ID | Tipo | Prezzo |
|---|---|---|
| `app.vcuria.p7m_gratis.pro_lifetime` | Non-consumable (P7M Viewer Pro) | 2,99 € |

**Importante:** l'ID prodotto iOS è diverso da Android perché CategIA usa già `pro_lifetime` sullo stesso account Apple Developer. Il codice dell'app gestisce automaticamente l'ID corretto per piattaforma.

Nome e descrizione in italiano (e inglese), schermata di revisione (la pagina Pro dell'app). Il pulsante «Ho già comprato: ripristina» è già nell'app (obbligatorio per Apple).

## 4. «Altre app»
Su iPhone la voce «Altre app» compare solo per le app già su App Store. Quando una è creata in App Store Connect, aggiungi il suo numero (*Apple ID* dell'app) in `mobile/lib/piattaforma.dart` (`idAppStore`, chiave = package Android) e ricompila.

## 5. Note
- `Info.plist` ha i tipi di documento per aprire `.p7m` e PDF da altre app e *non* ha stringhe di permesso: l'app non usa camera, foto, posizione né microfono.
- `NSAllowsArbitraryLoads` è attivo perché i punti di controllo della revoca (CRL/OCSP) dei certificatori sono spesso su `http://`. In App Store Connect Apple può chiedere il motivo: scrivi che sono indirizzi imposti dagli emittenti dei certificati e che nessun documento viene inviato.
- Il progetto contiene anche l'app Windows (cartella radice): per iOS conta solo `mobile/`.