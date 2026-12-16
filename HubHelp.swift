import SwiftUI

extension Notification.Name {
    static let openHubHelp = Notification.Name("HubPersonale.openHelp")
}

enum HubGuide: String, CaseIterable, Identifiable {
    case start, planner, workspace, repository, publications, brainly, assistants, plugins, skills, expenses, phone, backup, preferences, release
    var id: String { rawValue }
    var title: String {
        switch self {
        case .start: "Parti da Oggi"
        case .planner: "Pianifica la giornata"
        case .workspace: "Organizza un progetto"
        case .repository: "Collega file e servizi"
        case .publications: "Segui un rilascio"
        case .brainly: "Usa la chat locale"
        case .plugins: "Aggiungi plugin"
        case .skills: "Importa skill e repo"
        case .assistants: "Apri un assistente esterno"
        case .expenses: "Tieni d’occhio i rinnovi"
        case .phone: "Apri il progetto sul telefono con QR"
        case .backup: "Metti al sicuro i dati"
        case .preferences: "Personalizza l’Hub"
        case .release: "Pubblica l’Hub su GitHub"
        }
    }
    var icon: String {
        switch self {
        case .start: "sun.max"
        case .planner: "calendar"
        case .workspace: "folder"
        case .repository: "books.vertical"
        case .publications: "network"
        case .brainly: "sparkles"
        case .plugins: "puzzlepiece.extension"
        case .skills: "text.badge.star"
        case .assistants: "arrow.up.right.square"
        case .expenses: "creditcard"
        case .phone: "iphone"
        case .backup: "externaldrive"
        case .preferences: "gearshape"
        case .release: "shippingbox"
        }
    }
    var destination: String? {
        switch self {
        case .start: "home"
        case .planner: "agenda"
        case .workspace: "projects"
        case .repository: "repository"
        case .publications: "published"
        case .brainly: "projects"
        case .plugins: "plugins"
        case .skills: "skills"
        case .assistants: "assistants"
        case .expenses: "costs"
        case .phone: "phone"
        case .backup: "backup"
        case .preferences, .release: nil
        }
    }
    var path: String {
        switch self {
        case .start: "Quotidiano → Oggi"
        case .planner: "Quotidiano → Agenda"
        case .workspace: "Lavoro → Progetti e Da fare"
        case .repository: "Centro Hub → Archivio → Repository"
        case .publications: "Centro Hub → Archivio → Pubblicati"
        case .brainly: "Progetti → [progetto] → Chat locale"
        case .plugins: "Centro Hub → Archivio → Plugin"
        case .skills: "Centro Hub → Archivio → Skill"
        case .assistants: "Centro Hub → Connessioni → Assistenti esterni"
        case .expenses: "Centro Hub → Sistema → Costi e rinnovi"
        case .phone: "Centro Hub → Connessioni → Collega telefono"
        case .backup: "Centro Hub → Archivio → Backup e ripristino"
        case .preferences: "Impostazioni → Generali e Agenti"
        case .release: "Distribuzione dell’Hub · facoltativa"
        }
    }
    var steps: [String] {
        switch self {
        case .start: [
            "Guarda mini agenda, attività aperte e quote nella Home.",
            "Clicca una card per aprire il riepilogo corrispondente.",
            "Usa ⌘K per trovare una nota o ⇧⌘N per inserire un’attività."
        ]
        case .planner: [
            "Apri Agenda e scegli il giorno.",
            "Aggiungi un impegno locale. Per vedere gli eventi del Mac, abilita l’accesso al Calendario quando richiesto.",
            "Torna a Oggi per una vista rapida."
        ]
        case .workspace: [
            "Crea un progetto e apri Note o Pagine per scrivere.",
            "In Risorse collega documenti, file e link. Da fare riunisce le attività aperte di tutti i progetti attivi.",
            "Dal menu del progetto puoi fissarlo tra i Preferiti o archiviarlo."
        ]
        case .repository: [
            "Aggiungi una risorsa, poi incolla il link di Notion o Drive, oppure scegli un file o una cartella nel Finder.",
            "Per un NAS, scegli Server e usa un indirizzo SMB. Per un pannello di amministrazione incolla l’indirizzo HTTPS.",
            "Associa la risorsa a un progetto. Ritrovala con i filtri o con ⌘K."
        ]
        case .publications: [
            "Aggiungi il link di un sito, profilo, repo o store.",
            "Indica lo stato reale, la versione e la data. Se vuoi, collega il record a un progetto.",
            "Premi Controlla link per una verifica e apri Cronologia dal menu del record."
        ]
        case .brainly: [
            "Apri un progetto e seleziona la scheda dell’assistente; da Oggi puoi scegliere il progetto con il pulsante AI.",
            "Scegli Apple Intelligence, se disponibile, oppure Ollama. Avvia Ollama e scegli un modello già presente sul Mac.",
            "Usa la graffetta per scegliere una pagina o una risorsa, rivedi l’estratto e invialo solo quando è pronto."
        ]
        case .assistants: [
            "Usa la tendina Agenti per aprire Puff, ChatGPT, Codex o i tuoi collegamenti.",
            "Apri Quote Codex e premi Aggiorna per leggere quelle disponibili."
        ]
        case .plugins: [
            "Importa il JSON di un plugin oppure premi Prova esempio.",
            "Controlla indirizzi e azioni, poi decidi se attivarlo.",
            "Apri un link o salva una voce nel Repository o in Pubblicati."
        ]
        case .skills: [
            "Scarica una repo che conosci e scompattala, oppure scegli un singolo SKILL.md.",
            "Apri Centro Hub → Archivio → Skill, importa il file o la cartella e controlla l’anteprima.",
            "Nella chat locale apri Skill e scegli un estratto per il prossimo messaggio."
        ]
        case .expenses: [
            "Aggiungi un servizio, per esempio hosting, dominio o abbonamento.",
            "Inserisci importo, frequenza e data di rinnovo. Un importo sconosciuto resta vuoto.",
            "Controlla l’equivalente mensile e i prossimi 30 giorni."
        ]
        case .phone: [
            "Collega Mac e telefono alla stessa rete privata e scegli un progetto in Collega telefono.",
            "Genera il QR, inquadralo con la fotocamera e controlla che il numero coincida con quello sul Mac.",
            "Conferma dal Mac. Sul telefono tocca Ho confermato sul Mac e interrompi l’accesso quando hai finito."
        ]
        case .backup: [
            "Esporta una copia dell’archivio e conservala in un posto privato.",
            "Per recuperarla, seleziona il file in Backup e ripristino, leggi il riepilogo e conferma.",
            "Prima di sostituire i dati l’Hub conserva una copia dell’archivio attuale."
        ]
        case .preferences: [
            "Scegli tema chiaro, scuro o quello del Mac.",
            "Aggiungi o modifica i collegamenti e scegli l’agente principale.",
            "Imposta i link generali di ChatGPT e Codex. I link specifici del progetto hanno la precedenza."
        ]
        case .release: []
        }
    }
    var note: String {
        switch self {
        case .start: "Le quote Codex non sono il contatore dei messaggi ChatGPT."
        case .planner: "L’Hub legge il Calendario del Mac solo se autorizzato e non modifica i suoi eventi."
        case .workspace: "Note, pagine e attività sono salvate sul Mac."
        case .repository: "L’Hub salva il riferimento, non il contenuto. Nessuna indicizzazione dei file o sincronizzazione diretta. Non incollare token o chiavi."
        case .publications: "Controllo su richiesta: verifica la risposta del link, non il deploy o la disponibilità dietro login. Non pubblica nulla."
        case .brainly: "Un modello locale non consuma crediti API; usa la memoria del Mac. La chat non sfoglia i link del Repository."
        case .assistants: "I link esterni non ricevono note o prompt. L’Hub non sincronizza conversazioni né passa al cloud in automatico."
        case .plugins: "Nessun plugin avvia comandi, scarica dipendenze o legge il tuo archivio."
        case .skills: "Importa solo Markdown, non script. Un README è un riferimento; non installa i tool dichiarati nelle skill."
        case .expenses: "È un registro manuale. Non importa fatture, non addebita e non disdice."
        case .phone: "Anteprima in sola lettura e non cifrata, valida 10 minuti su una rete fidata. Niente app da installare."
        case .backup: "Il file contiene i tuoi dati in chiaro: non allegarlo a una release pubblica."
        case .preferences: "Apri Impostazioni anche con ⌘,."
        case .release: ""
        }
    }
}

private typealias GuideState<T> = SwiftUI.State<T>
struct HubHelp: View {
    @GuideState private var active: HubGuide? = .start
    let open: (String) -> Void
    let close: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Aiuto", systemImage: "questionmark.circle").font(.title2.bold())
                Spacer()
                Text("Second Brain Hub " + HubRelease.version).font(.caption).foregroundStyle(.secondary)
                Button("Chiudi", action: close).keyboardShortcut(.cancelAction)
            }.padding(13)
            Divider()
            HStack(spacing: 0) {
                List(selection: $active) {
                    Section("Usa l’Hub") {
                        ForEach(HubGuide.allCases.filter { $0 != .release }) { guide in
                            Label(guide.title, systemImage: guide.icon).tag(guide)
                        }
                    }
                    Section("Distribuzione") {
                        Label(HubGuide.release.title, systemImage: HubGuide.release.icon).tag(HubGuide.release)
                    }
                }.listStyle(.sidebar).frame(width: 223)
                Divider()
                if active == .release { HubReleasePanel() }
                else { instructions(active ?? .start) }
            }
        }.frame(width: 850, height: 510)
    }
    private func instructions(_ guide: HubGuide) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                Label(guide.title, systemImage: guide.icon).font(.title.bold()).accessibilityAddTraits(.isHeader)
                Text(guide.path).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                ForEach(Array(guide.steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .top, spacing: 10) {
                        Text(String(i + 1)).font(.caption.bold()).frame(width: 24, height: 24)
                            .background(.indigo.opacity(0.13), in: Circle())
                            .accessibilityLabel("Passaggio " + String(i + 1))
                        Text(step).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Label(guide.note, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let route = guide.destination {
                    Button { open(route) } label: { Label("Apri sezione", systemImage: "arrow.right") }.buttonStyle(.borderedProminent)
                } else if guide == .preferences {
                    SettingsLink { Label("Apri Impostazioni", systemImage: "gearshape") }.buttonStyle(.borderedProminent)
                }
            }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(maxWidth: .infinity)
    }
}
