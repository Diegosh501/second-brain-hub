# Second Brain Hub 3.0.0

App nativa SwiftUI per macOS 14+, compilabile senza Xcode completo con i Command Line Tools e senza dipendenze esterne per note, attività e costi. Per la chat serve Ollama già installato e almeno un modello locale.

- Apri **Second Brain Hub.app** da **Finder → Vai → Inizio → Applicazioni**.
- Crea un progetto, scrivi una nota Markdown e aggiungi attività. Cerca titolo e contenuto dalla sidebar.
- Apri **Chat AI → Avvia Ollama locale**. La cronologia resta nel progetto; le note sono incluse nel prompt solo se selezioni l’opzione per quel singolo invio.
- **Costi**: registro manuale in euro. Le cifre annue sono divise per 12 per la stima mensile, che non è il totale pagato.
- Build: esegui `./build.sh`; la copia è in `build/Second Brain Hub.app`. Non sovrascrivere una versione già installata senza verificarla.
- L’archivio JSON è in `~/Library/Application Support/HubPersonale/hub.json`. Per fare un backup chiudi l’app e copia il file in una posizione privata. Contiene anche la cronologia in chiaro; usa una destinazione protetta. Se il file non si può leggere l’app non lo sovrascrive.
- Ollama è avviato solo su richiesta, sul loopback 127.0.0.1, con cloud disabilitato. Nessuna chiave API, telemetria applicativa, download di modelli o fallback cloud. [Configurazione Ollama](https://docs.ollama.com/faq#how-do-i-disable-ollamas-cloud-features).
- Non importa ancora account o cronologie da Notion e ChatGPT; non ci sono collaborazione, ricerca AI tra tutti i progetti o lettura automatica dei consumi.

## 0.2.1: dashboard
La Home aggiorna conteggi di progetti/attività e mostra l’ultima lettura autenticata delle quote del piano esposte da Codex. L’aggiornamento è in sola lettura tramite `account/rateLimits/read`; non crea thread, non invia prompt, non compra o riscatta crediti. Puoi avviarlo a mano o attivare il controllo ogni 5 minuti in Home e in primo piano. Una lettura fallita lascia l’ultimo dato disponibile con data e avviso. Il piano può avere quote condivise: non rappresenta un totale separato dei messaggi ChatGPT. [Documentazione App Server](https://learn.chatgpt.com/docs/app-server).

## 0.3.0: Oggi, Agenda, Pagine e Mac/iPhone
- Oggi mette in alto l’agenda settimanale e le attività aperte, mantiene la dashboard delle quote, l’AI locale e i progetti. La scheda Agenda permette di creare/modificare appuntamenti locali e scegliere il giorno.
- Il collegamento opzionale legge gli eventi del solo giorno selezionato tramite Calendario macOS e richiede il permesso di macOS. Il Hub non scrive eventi o inviti esterni e non salva una copia degli eventi Apple/Google. Per Google, l’account va già aggiunto al Calendario del Mac. In assenza di accesso, gli appuntamenti locali funzionano comunque.
- Le Pagine Markdown sono documenti aggiuntivi per progetto; le note e le chat esistenti non vengono migrate o eliminate. Il progetto usa la nota principale come contesto AI solo su selezione esplicita, non tutte le pagine. La ricerca della sidebar filtra i progetti anche per parole contenute nelle pagine.
- Mac e iPhone offre scorciatoie alle app Apple installate. Non attiva iCloud, non accede all’iPhone e non sincronizza il Hub. Condividi un testo o esporta un Markdown usando i canali macOS disponibili. Duplica iPhone dipende dai requisiti Apple.

## 0.4.0: Home compatta e accessi rapidi
Oggi non scorre: le sei metriche stanno su una sola riga; mini agenda e progetti/attività sono affiancati. La vista completa dei reset, del saldo e dell’ora di lettura si apre da Dettagli quote. La barra ChatGPT/Codex/Ollama è disponibile da ogni sezione. ChatGPT apre il browser, Codex apre il proprio compositore desktop vuoto (senza avviare un lavoro), Ollama apre la chat locale del progetto. Il pulsante con i cursori consente di conservare un link ChatGPT e uno Codex, generali dalla Home o specifici entrando nel progetto. Quelli specifici prevalgono su quelli generali. Non vengono sincronizzati contenuti né inviati prompt a GPT o Codex.
Il Desktop contiene un alias all’unica app installata in Applicazioni utente. Icona originale generata dalle curve vettoriali in Artwork/RenderIcon.swift; la build rigenera il file .icns.

## 1.0.0
- La Home resta compatta. Lente o ⌘K cerca in locale dentro progetti, note, pagine e attività e apre il risultato. Il pulsante + nella barra superiore (⇧⌘N) aggiunge un’attività al progetto scelto. Nei progetti, il menu ⋯ permette di fissare o archiviare senza eliminare dati. Le pagine includono un’anteprima Markdown.
- Costi e rinnovi è un registro manuale in euro con categoria, prossimo rinnovo, servizi archiviati, stima mensile e rinnovi registrati nei prossimi 30 giorni. Gli importi mancanti non sono conteggiati come zero. Non legge fatture e non invia pagamenti o avvisi di rinnovo.
- La scheda Backup esporta e ripristina l’archivio JSON locale. Prima della prima modifica del giorno il Hub conserva il file precedente, fino a 14 copie giornaliere. Il ripristino verifica il file, mostra i conteggi, richiede conferma e conserva una copia dell’archivio precedente. Le copie locali non proteggono da perdita del Mac: l’export può essere salvato in una destinazione privata separata. Il JSON contiene testo in chiaro; non raccoglie password o credenziali, quote e preferenze generali restano fuori dall’archivio. I collegamenti per progetto fanno parte del backup.
- Test riproducibili: `Tests/run.sh` usa solo file temporanei e verifica lettura 0.4, ricerca, calcoli, URL, backup/ripristino e protezione degli archivi corrotti.

## 1.0.1: agenti e preferenze
- Nuova icona vettoriale: sfera lilla, due occhi e una piccola orbita, senza riferimenti a mascotte o loghi esterni.
- Il pulsante nella barra apre l’agente selezionato. La tendina Agenti cambia scelta e apre subito il servizio. ChatGPT, Codex e Ollama sono pronti; puoi rinominarli o toglierli e ripristinare quelli mancanti.
- In Impostazioni (ingranaggio o ⌘,) puoi aggiungere agenti via URL HTTPS, scegliere il pulsante principale, impostare tema e lettura delle quote, e cambiare i collegamenti generali. I link per progetto restano sui cursori nella barra del progetto.
- I collegamenti esterni aprono pagine nel browser con l’account già connesso, non importano conversazioni e non inviano note o prompt. Ollama resta l’integrazione locale. Le preferenze, compresi i link personalizzati, non entrano nell’esportazione del Hub.

## Distribuzione pubblica: preparazione
1. Parti da un checkout pulito e verifica cosa finirà nella pubblicazione. Non includere archivi, backup, credenziali, preferenze locali, link privati, log o screenshot con dati reali.
2. Verifica build, architettura e versione minima di macOS. Lo script corrente compila per l’architettura del Mac che esegue la build, e la firma locale non è Developer ID.
3. Per distribuirla fuori dal Mac App Store, firma con Developer ID, notarizza seguendo [Apple](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution/) e prova il file scaricato su un Mac pulito. Poi allega lo ZIP o DMG, con note di rilascio, a [GitHub Releases](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository).
4. Pubblica il pacchetto sorgente MIT in un repository pubblico. Il binario notarizzato può essere allegato a una GitHub Release nel medesimo repository.

## 1.0.2
- Selettore tema chiaro/scuro/sistema nella barra superiore; impostazione salvata localmente.
- La chat offre Apple Intelligence sul dispositivo o Ollama. I motori non si sostituiscono automaticamente. Se Apple Intelligence non è disponibile il Hub rimane utilizzabile. Le note sono incluse solo per l’invio in cui selezioni il pulsante relativo. Per il modello Apple, vengono limitati l’estratto della nota e la cronologia per non riempire il contesto.
- Per la distribuzione vedi [RILASCIO.md](RILASCIO.md). Sul telefono si usa il browser via QR, non un’app nativa o la sincronizzazione iCloud.

## 1.0.3
- La sezione Rilascio riunisce kit locale, guide Apple e passaggi GitHub. Il menu Agenti consente di aggiungere facilmente Gemini, Claude e Grok come collegamenti esterni.

## 1.0.4
- Quotidiano: Oggi e Agenda. Lavoro: tutti i Progetti e il riepilogo Da fare da più progetti. Strumenti: Assistenti AI, Costi e rinnovi, App Apple. Dati: Backup e ripristino. I progetti fissati compaiono anche tra i Preferiti.
- Da Oggi, le card Progetti e Da fare aprono i rispettivi riepiloghi. Ogni progetto conserva Note, Pagine, Attività e Chat AI. La guida alla pubblicazione è nel menu Aiuto (?).

## 1.0.5
- Lavoro → Pubblicati: siti, social, repository e store, con stato, data e versione di rilascio segnati manualmente. I record si possono associare a un progetto, filtrare e archiviare.
- Controlla link esegue HEAD via HTTPS su richiesta, senza credenziali, query, cookie o redirect; 2xx indica una risposta del link, non che l’app sia funzionante. Fino a 12 controlli per link nel backup locale. Nessun controllo in background, nessuna pubblicazione automatica.
- Aiuto (?) include mini-guide pratiche con passaggi, limiti e accessi diretti. La guida GitHub rimane in Aiuto → Distribuzione.

## 1.0.6
- Second Brain Hub è il nuovo nome di Hub Personale. Identificativo e archivio locale restano gli stessi.
- Lavoro → Repository: collegamenti a Notion, Drive, file/cartelle locali, SMB e pagine HTTPS. Filtri per tipo e progetto, accesso da ciascun progetto e ricerca ⌘K su nomi, note, fornitore e destinazione, non sul contenuto dei file.
- Nessuna copia, scansione, sincronizzazione o chiave dei servizi salvata. File e cartelle si aprono con macOS; per SMB vale l’accesso Finder. I riferimenti sono inclusi nel backup locale come dati privati.
- Assistente locale è la chat interna sul Mac, con scelta del progetto e dei motori Apple Intelligence / Ollama. Nessun fallback online. Le risorse del Repository non vengono incluse di nascosto.

## 1.0.7
- Icona originale: visiera geometrica color grafite e menta in una cartella lavanda. Illustrazione vettoriale senza asset di terzi e senza componenti di personaggi esistenti.

## 1.1.0
- Home con accesso diretto a Assistente locale e Repository e dettagli delle quote separati. Funzioni precedenti mantenute.
- La 2.0 sostituisce il vecchio esperimento di app nativa con una vista nel browser via QR.

## 3.0.0 · Centro Hub

- La barra laterale tiene Oggi, Agenda, Progetti, Da fare e Centro Hub, più gli eventuali Preferiti. Il Centro Hub riunisce Connessioni, Archivio e Sistema. Le pagine, i file e la chat restano nel rispettivo progetto.
- In **Centro Hub → Connessioni → Servizi** trovi Google Drive, Google Sheets, Slack, Telegram, WhatsApp e Gmail. Puoi registrare un collegamento HTTPS del servizio, importare un file scelto o incollare testo e salvarlo nel progetto. [Formati, limiti e bozza](Docs/CONNESSIONI.md).
- **Brainly → graffetta → Usa per… → Bozza da rivedere** lavora sull’estratto scelto. La bozza resta locale; nessun invio, lettura continua di chat o automazione in background.
- **Centro Hub → Sistema → Spazio e AI** riunisce spazio locale, archivio, quote e modelli.

## Spazio e AI

La pagina **Spazio e AI** riunisce disponibilità del volume, dati dell’Hub (con archivio e backup), app installata, cartella Ollama, modelli sul disco e versioni rilevate delle app AI. I valori su disco sono misure di file, non una promessa di spazio immediatamente recuperabile su APFS. I file collegati non sono copiati né inclusi nelle dimensioni dell’Hub.

La lettura Codex riusa l’account locale. Le altre piattaforme hanno collegamenti ufficiali e un registro di letture manuali con unità e periodo; non vengono lette chiavi API. Le risposte Ollama generate da questa versione conservano i conteggi restituiti dal modello, dove disponibili. Nessuna stima per conversazioni passate, Apple Intelligence o provider esterni. Il controllo della release stabile di Ollama è facoltativo e consulta GitHub senza scaricare o aggiornare nulla.

## 2.0.0 · Collega telefono

Mac e telefono devono essere sulla stessa rete privata. In **Collega telefono** scegli un progetto, genera il QR e confronta il codice sul Mac e nel browser. Conferma dal Mac. La vista è una breve anteprima in sola lettura con conteggi e, solo se selezionati, nome e titoli delle attività. Nessun accesso a note, chat, file e account. QR monouso, sessione breve e revoca dal Mac. [Uso, limiti e prova su telefono](Docs/TELEFONO-QR.md).

## 1.2.2 · Risorse, estratti e Connessioni

- **Progetto → Risorse:** collega file, cartelle, Notion, Google Drive, server o link HTTPS. Si salva il riferimento, non il documento; se lo sposti, ricollegalo.
- **Chat → graffetta:** seleziona una pagina o un file leggibile (PDF con testo, TXT, Markdown, CSV, TSV, JSON o log in UTF-8). Anteprima modificabile prima dell’invio. Un estratto per messaggio, massimo 2.800 byte; file fino a 12 MiB e prime 12 pagine per i PDF. Niente OCR. Per i link usa indirizzo e nota salvata, non visita il sito. Il modello non apre né modifica gli originali; puoi salvare la risposta come nuova pagina. L’archivio della chat conserva il titolo della fonte, non una copia dell’estratto; la risposta può citare il testo.
- **Connessioni:** il calendario legge gli eventi visibili nel Calendario macOS, se autorizzato (incluso Google Calendar dopo configurazione in Account Internet). Gmail si apre con la sessione del browser: puoi salvare testo scelto come pagina privata. Non legge o invia email automaticamente e non conserva credenziali.

## 1.2.1 · Chat nei progetti

La chat dell’assistente locale vive solo nella scheda del progetto, accanto a Note, Pagine e Attività. Da Oggi il pulsante AI chiede quale progetto aprire; da un progetto la tendina Agenti apre direttamente la sua chat locale. Le cronologie esistenti non vengono spostate. I collegamenti esterni aprono il servizio corrispondente e non ne importano le chat.

## 1.2.0 · Open source
- Licenza MIT, esempi e guida per contribuire. Sono esclusi credenziali, dati personali e modelli.
- Plugin JSON v1 per aggiungere azioni esplicite: apri un sito, salva un link nel Repository o registralo in Pubblicati senza avviare verifiche.
- Skill singole o import da una cartella di repo: solo Markdown controllato. In chat si sceglie un estratto per un invio; niente script, esecuzione tool o compatibilità automatica con MCP.
- Vedi [Guida estensioni](Docs/ESTENSIONI.md) e [GITHUB.md](GITHUB.md). I plugin e le skill sono per il Mac.

### Collaudo automatico
Esegui `./Scripts/prepare-release.sh` per build, verifica e pacchetti. Su GitHub trovi il workflow di sola lettura Collaudo Mac e QR. Vedi [AUTOMAZIONE.md](AUTOMAZIONE.md).
