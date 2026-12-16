# Second Brain Hub: prima release scaricabile

Questa build è un candidato **macOS 14+ · Apple Silicon**. Apple Intelligence è opzionale: serve un Mac idoneo con macOS 26 o successivo e modello Apple attivo e pronto. Ollama è separato. Non distribuire lo ZIP contrassegnato `SOLO-TEST-LOCALE`.

## Checklist
1. Testa ricerca, note, backup/ripristino con dati fittizi, i tre temi, la chat locale e il caso senza Apple Intelligence. Prova anche un altro Mac senza i tuoi account o file; su macOS 14/15 la chat Apple deve dire che non è disponibile ma il resto dell’app deve aprirsi.
2. Per l’installazione pubblica, configura un certificato **Developer ID Application** e un profilo Portachiavi per `notarytool`, senza annotare password o chiavi nel repository. Guida: [Apple: notarizzazione](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution/).
3. Imposta le variabili `HUB_DEVELOPER_ID` e `HUB_NOTARY_PROFILE` con i nomi locali del certificato e del profilo; poi esegui `Scripts/package-release.sh --notarize`. Il comando firma una copia di staging, la sottopone a notarizzazione Apple, verifica il ticket e crea ZIP e SHA-256 in `build/release`. Non pubblica nulla.
4. Crea il repository pubblico `second-brain-hub` con il pacchetto sorgente MIT. Puoi usare GitHub Releases nello stesso repository per i download ufficiali. Mai aggiungere la cartella di lavoro intera, il tuo archivio, le preferenze, i backup o link personali.
5. [GitHub Releases](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository): apri **Draft a new release**, crea il tag `v3.0.0`, allega lo ZIP notarizzato e la sua somma SHA-256, scrivi requisiti e novità. Marca **pre-release** finché non hai completato il test su un altro Mac; pubblica quando sei soddisfatto.
6. Riapri il file scaricato (non la copia usata per lo sviluppo) su un Mac diverso. L’installazione consiste nello scompattare lo ZIP e trascinare l’app in Applicazioni. Non chiedere agli utenti di disattivare Gatekeeper.

Le icone dell’interfaccia sono simboli di sistema e l’icona principale è originale. I nomi delle piattaforme identificano collegamenti, non affiliazioni. Non presentare il Hub come prodotto ufficiale Apple, OpenAI o di altri fornitori.

Prova la scansione del QR con un telefono reale sulla stessa rete privata, l’approvazione dal Mac e la revoca. Non servono un progetto iOS, Xcode per il telefono o TestFlight. Vedi [TELEFONO-QR.md](Docs/TELEFONO-QR.md).

## Passaggi per certificato e Terminale
- Se non sei ancora iscritto, valuta il costo prima di procedere: [Apple Developer Program](https://developer.apple.com/programs/enroll/).
- Richiedi e installa un certificato [Developer ID Application](https://developer.apple.com/help/account/certificates/create-developer-id-certificates) sul Mac. Nel Terminale, `security find-identity -v -p codesigning` deve mostrare il certificato valido.
- Dalla [guida Apple](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution/) configura un profilo Portachiavi per notarytool. Per esempio, Terminale: `xcrun notarytool store-credentials "HubNotary"` (rispondi solo alle richieste locali del comando; non condividere le credenziali).
- Sostituisci il valore di esempio con il nome esatto del certificato mostrato sul tuo Mac, poi esegui:
  ```bash
  cd "$HOME/Developer/Hub Personale"
  export HUB_DEVELOPER_ID="Developer ID Application: NOME REALE (TEAMID)"
  export HUB_NOTARY_PROFILE="HubNotary"
  ./Scripts/package-release.sh --notarize
  open build/release
  ```
- Allega lo ZIP senza il suffisso SOLO-TEST-LOCALE, e il suo file .sha256, nella release GitHub. Non caricare tutta la cartella.
