# Second Brain Hub · dal Repository al Second Brain AI

## 1. Repository locale (1.0.6)
- Notion, Google Drive, altri servizi: in **Lavoro → Repository → Aggiungi risorsa** incolla il link HTTPS. Un link privato rimane privato e si apre con la tua sessione browser.
- Finder: scegli **File o cartella** e seleziona l’elemento. Funziona anche con i volumi montati o con una cartella Drive già visibile nel Finder; l’eventuale disponibilità offline dipende dal provider. Se il file viene spostato, aggiorna il riferimento.
- Server: scegli **Server / NAS** e incolla `smb://nas.local/Progetti` (esempio) oppure l’URL HTTPS del pannello. Usa solo server che riconosci. La [connessione SMB su Mac](https://support.apple.com/it-it/guide/mac-help/mchlp1140/mac) è gestita dal Finder: il Hub non memorizza le credenziali e non esegue scansioni.
- Assegna un progetto, cerca con ⌘K e usa il backup privato per conservare i riferimenti. Da qui non partono copie, sincronizzazioni o invii a modelli AI.

## 2. Importazione facoltativa, prima solo lettura
1. Parti dai file locali scelti esplicitamente: Markdown e testo. In una seconda iterazione, estrai testo dai PDF leggibili e mostra l’anteprima prima di indicizzarli. Niente scansione automatica di cartelle o volumi.
2. Google Drive: [Google Picker per desktop](https://developers.google.com/workspace/drive/picker/guides/desktop-mobile-picker) e accesso per file selezionato. Valuta `drive.file` per evitare l’accesso all’intero Drive, ma [questo scope può dare permessi di scrittura sui file scelti](https://developers.google.com/workspace/drive/api/guides/api-specific-auth): il client iniziale deve implementare soltanto la lettura, spiegare il consenso e non presentare lo scope come strettamente read-only.
3. Notion: per uso personale, una [connessione interna](https://developers.notion.com/guides/authorization/overview) configurata con sola lettura e condivisa con le sole pagine volute. Per una distribuzione multiutente, valutare OAuth separatamente e non incorporare il client secret nel pacchetto Mac.
4. Custodisci eventuali token nel Portachiavi. Stato, ultima importazione, errore e revoca devono essere visibili per ogni sorgente. Nessun aggiornamento automatico finché non è attivato. La revoca deve poter rimuovere anche la copia locale indicizzata. Questo passo non è incluso nella 1.0.6.

## 3. Second Brain AI locale
- Indicizza solo fonti scelte, mantenendo identificativo, titolo, data e riferimento al file o alla pagina.
- Prima della domanda mostra quali fonti verranno utilizzate. Le risposte devono indicare i documenti da cui derivano le informazioni e poter dire «non trovato».
- Usa Apple Intelligence o Ollama quando disponibili. Niente fallback cloud automatico e nessun caricamento silenzioso.
- Test: scegli un file fittizio, scollega il Wi-Fi, ritrova il testo, ottieni una risposta citata e rimuovi il file dall’indice. Verifica che la risposta non lo usi più. Anche questo passo è da sviluppare.
