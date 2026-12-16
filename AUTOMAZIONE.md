# Collaudo e pacchetti in un solo passaggio

## Sul Mac
- Doppio clic su **Prepara rilascio.command** nella cartella sorgente (sul Mac di Diego è disponibile anche sulla Scrivania). Equivalentemente, nel Terminale aperto nella cartella sorgente:

  ```bash
  ./Scripts/prepare-release.sh --local-test --output "$HOME/Desktop/Second Brain Hub - Pacchetti"
  ```

- Il comando testa il Mac, crea ZIP Mac locale, sorgente MIT e checksum, verifica gli archivi ed esporta una bozza di note. Il kit ha un nome con versione e ora UTC. Non cambia l’installazione corrente, non firma con un certificato pubblico e non pubblica nulla.
- Test del portale QR in loopback. L’opzione `--check-only` non crea archivi.
- Apri `COLLAUDO.md` prima di distribuire qualcosa. Il test automatico non sostituisce la scansione con il telefono fisico.

## GitHub
1. [Crea un repository pubblico](https://github.com/new) e carica il contenuto del pacchetto sorgente MIT. Il file `.github/workflows/collaudo.yml` è parte del sorgente: non dimenticare la cartella nascosta `.github` quando lo carichi. Un push Git da cartella estratta include anche i file nascosti pertinenti.
2. In [GitHub Actions](https://docs.github.com/en/actions/managing-workflow-runs-and-deployments/managing-workflow-runs/manually-running-a-workflow), lancia **Collaudo Mac e QR**. Si avvia anche sulle pull request se le impostazioni del repository lo consentono. Usa un runner GitHub, non il tuo Mac. Ha accesso di sola lettura e nessuna chiave di firma. Non crea release.
3. Per offrire un download Mac pubblico, prepara Developer ID e il profilo notarytool seguendo [RILASCIO.md](RILASCIO.md). Con quelle impostazioni puoi usare lo stesso comando in modalità pubblica per **generare** il pacchetto, senza pubblicarlo:

   ```bash
   ./Scripts/prepare-release.sh --notarize --output "$HOME/Desktop/Second Brain Hub - Pacchetti"
   ```

4. Prova il download su un altro Mac Apple Silicon. In **Releases → Draft a new release**, copia `BOZZA-RELEASE.md` e allega solo lo ZIP notarizzato e la SHA-256. Controlla la bozza, poi premi **Publish** quando vuoi renderla visibile. Non caricare mai lo ZIP `SOLO-TEST-LOCALE`.

## Telefono
Apri Collega telefono nell’Hub sul Mac, scegli un progetto e genera il QR. Prova con un dispositivo fisico prima di pubblicare. Leggi [TELEFONO-QR.md](Docs/TELEFONO-QR.md).
