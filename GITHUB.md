# Pubblicare Second Brain Hub come open source

1. [Crea un repository pubblico](https://github.com/new) chiamato per esempio `second-brain-hub`. Scompatta il pacchetto sorgente e carica il suo **contenuto**, non l’intera cartella di lavoro del Mac. Il pacchetto include già LICENSE (MIT), README, CONTRIBUTING, SECURITY e gli esempi. Non aggiungere archivi, link privati, certificati o preferenze.
2. Puoi pubblicare il **sorgente** prima dell’app firmata. Per distribuire lo ZIP Mac a terzi, segui RILASCIO.md con un certificato Developer ID Application e notarizzazione; prova il download su un secondo Mac Apple Silicon. Non pubblicare il pacchetto SOLO-TEST-LOCALE.
3. In [GitHub Releases](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository), crea una bozza per `v3.0.0`, allega lo ZIP notarizzato e la SHA-256, copia le note e pubblica quando le verifiche passano.
4. Il telefono usa il browser via QR, senza installare nulla. Non distribuire un’IPA.
5. Il nome dell’assistente pubblico è neutro e modificabile in Impostazioni. I nomi personalizzati e i tuoi collegamenti rimangono nella tua installazione.
