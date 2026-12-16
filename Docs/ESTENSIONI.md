# Estendere Second Brain Hub

| Formato | Scopo | Esecuzione |
| --- | --- | --- |
| Plugin JSON v1 | Aggiunge pulsanti verso servizi e crea collegamenti nel Repository o in Pubblicati | Solo un clic esplicito; non contiene codice |
| SKILL.md | Fornisce un metodo di risposta per la chat locale | Solo un estratto scelto per l’invio corrente |
| README.md | Riferimento testuale | Non viene trattato come istruzione |
| Contributo Swift via PR | Aggiunge capacità nuove nel programma, ad esempio un connettore OAuth | Revisione, build e nuova release separate |

## Creare un plugin
1. Parti da `Examples/Plugins/documentazione.json`. Usa un ID univoco a dominio inverso e una versione `X.Y.Z`.
2. Scegli azioni `openURL` (browser), `addResource` (salva link), `addMonitor` (aggiunge in Pubblicati; non effettua controlli). Ogni azione ha un ID unico.
3. Usa URL HTTPS pubblici senza query, frammenti, password o porte personalizzate. Massimo 16 azioni e 32 KB per manifest. La validazione reale è nell’app; lo [schema](plugin-v1.schema.json) aiuta a scrivere il file.
4. Apri **Estensioni → Plugin → Importa plugin**. Confronta gli indirizzi in anteprima e attiva. Prova con un progetto fittizio, non con i dati di altri.
5. Condividi il file JSON dalla tua repo, con descrizione e versione. L’Hub non si collega a un marketplace, non scarica aggiornamenti e non esegue codice di plugin. Per aggiornare, reimporta e approva il nuovo manifest. Disattivare un plugin non elimina i collegamenti già salvati.

## Riutilizzare skill e repo esistenti
1. Da una repo che conosci scarica una copia locale, per esempio **Code → Download ZIP** in GitHub; scompattala. Non usare installer shell o dipendenze per il solo import.
2. **Estensioni → Skill → Importa repo o file**: scegli una cartella, uno `SKILL.md` o un `README.md`. Dalla cartella l’app cerca file Markdown mirati; non copia l’intera repo. Dimensione massima per documento: 32 KB; massimo 24 documenti per import, esclusi symlink e cartelle tecniche/nascoste. Se un documento non compare, prova a selezionarlo direttamente.
3. Controlla l’anteprima. Nella chat locale scegli **Skill** e il documento per un invio. L’app usa soltanto il primo estratto (fino a 1.400 byte), poi lo deseleziona. Un README viene presentato come materiale di riferimento.
4. Le compatibilità riguardano il testo, non l’ambiente di esecuzione: un file nato per Codex, ChatGPT o un altro agente può richiedere tool, MCP, script o accessi che questa app non possiede. Non promettere la stessa automazione. Nessun caricamento dei documenti nel cloud.

## Aggiungere integrazioni vere
Per un nuovo connettore, proponi una PR separata. Includi il percorso di consenso OAuth ufficiale, autorizzazioni minime, prova con dati fittizi, posizione dei token (Portachiavi), revoca e comportamento offline. Non mettere segreti nel manifest né nella repo. Prima di introdurre nuovi tipi di azione, aggiorna schema, validatore, anteprima e test insieme.

Le estensioni si usano sul Mac. L’anteprima via QR non apre plugin, skill o chat.
