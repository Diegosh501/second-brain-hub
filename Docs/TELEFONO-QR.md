# Collega telefono senza installare nulla

1. Collega il Mac e il telefono alla stessa rete privata. Non usare Wi-Fi pubblico o reti ospiti.
2. Nell’Hub sul Mac apri **Centro Hub → Connessioni → Collega telefono** e scegli un progetto. Di base saranno condivisi solo i conteggi. Puoi includere il nome e fino a 40 titoli delle attività, solo se non contengono informazioni riservate.
3. Accetta l’avviso e premi **Genera QR**. Se macOS chiede accesso alla rete locale, concedilo solo se stai usando questa funzione. Inquadra il QR con Fotocamera e aprilo in Safari.
4. Controlla che il codice sul telefono coincida con quello sul Mac. Sul Mac premi **Conferma questo telefono**. Sul telefono premi **Ho confermato sul Mac**.
5. Quando hai finito premi **Interrompi accesso**. L’accesso finisce anche chiudendo l’Hub e, comunque, dopo dieci minuti dall’approvazione.

## Limiti
È un’anteprima in sola lettura, fissata al momento della generazione del QR. Non espone note, pagine, allegati, chat, agenda, conti o account; il browser non modifica il Mac. Non funziona a distanza, con il Mac spento/in stop o se il router isola i dispositivi. Non è una sincronizzazione e non funziona offline.

Usa HTTP locale **senza cifratura**. Non ha la sicurezza di WhatsApp: il QR associa una singola sessione, ma chi controlla la rete potrebbe osservare o alterare il traffico. Non inoltrare il QR, non configurare port forwarding o tunnel pubblici e non usarlo con dati sensibili. Nessun cloud, log del QR o accesso permanente.

## Prova consigliata prima del rilascio
Prova un progetto fittizio su Safari con display piccolo e tema scuro. Prima della conferma il telefono deve mostrare il codice e non il progetto. Un altro browser senza sessione non deve leggere nulla. Dopo la revoca ricarica: la pagina deve smettere di rispondere. Il test automatico non sostituisce una scansione su un dispositivo fisico.
