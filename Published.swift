import SwiftUI
typealias PublicationState<T> = SwiftUI.State<T>

enum PublicationKind: String, Codable, CaseIterable, Identifiable {
    case site = "Sito", social = "Social", repo = "Repository", store = "Store", other = "Altro"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .site: "globe"
        case .social: "at"
        case .repo: "chevron.left.forwardslash.chevron.right"
        case .store: "app.badge"
        case .other: "link"
        }
    }
}

enum PublicationStage: String, Codable, CaseIterable, Identifiable {
    case published = "Pubblicato", testing = "In test", planned = "Da pubblicare", restricted = "Privato", archived = "Archiviato"
    var id: String { rawValue }
}

struct LinkCheck: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var code: Int?
    var label: String {
        guard let code else { return "Non verificato" }
        return switch code {
        case 200...299: "Risponde"
        case 300...399: "Reindirizza"
        case 401, 403: "Accesso limitato"
        case 404, 410: "Pagina non visibile"
        case 405, 429, 501: "Controllo limitato"
        case 500...599: "Errore del servizio"
        default: "Risposta inattesa"
        }
    }
}

struct Publication: Codable, Identifiable {
    var id = UUID()
    var title = ""
    var address = ""
    var kind: PublicationKind = .site
    var stage: PublicationStage = .planned
    var project: UUID?
    var version = ""
    var releaseDate: Date?
    var checks: [LinkCheck] = []
    var url: URL? { Self.publicLink(address, forCheck: false) }
    var probeURL: URL? { Self.publicLink(address, forCheck: true) }
    var key: String? { probeURL?.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) }
    static func publicLink(_ address: String, forCheck: Bool) -> URL? {
        guard var parts = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              parts.scheme?.lowercased() == "https",
              parts.user == nil, parts.password == nil, parts.port == nil,
              let host = parts.host?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")),
              let tld = host.split(separator: ".").last, host.contains("."),
              tld.range(of: "^[a-z][a-z0-9-]*$", options: .regularExpression) != nil,
              !["localhost", "local", "internal", "test", "example", "invalid", "onion", "lan", "home", "corp"].contains(tld)
        else { return nil }
        parts.scheme = "https"; parts.host = host
        if forCheck { parts.query = nil; parts.fragment = nil }
        return parts.url
    }

}

@MainActor final class PublishedMonitor: ObservableObject {
    @Published private(set) var checking = Set<UUID>()
    func run(_ rows: [Publication], in store: HubStore) async {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 7
        config.timeoutIntervalForResource = 10
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        for row in rows {
            guard !store.readOnly, let url = row.probeURL, checking.insert(row.id).inserted else { continue }
            defer { checking.remove(row.id) }
            var req = URLRequest(url: url)
            req.httpMethod = "HEAD"
            let result = try? await session.data(for: req)
            let code = (result?.1 as? HTTPURLResponse)?.statusCode
            if var current = store.value.publications,
               let i = current.firstIndex(where: { $0.id == row.id && $0.address == row.address }) {
                current[i].checks = Array(([LinkCheck(code: code)] + current[i].checks).prefix(12))
                store.value.publications = current
                store.save()
            }
        }
    }
}

struct PublicationsView: View {
    @ObservedObject var store: HubStore
    @ObservedObject var monitor: PublishedMonitor
    @Binding var projectFilter: UUID?
    @PublicationState private var draft: Publication?
    @PublicationState private var history: Publication?
    @PublicationState private var archived = false
    @PublicationState private var batch = false
    var all: [Publication] { store.value.publications ?? [] }
    var rows: [Publication] {
        all.filter { (archived || $0.stage != .archived) && (projectFilter == nil || $0.project == projectFilter) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Pubblicati", systemImage: "network").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    batch = true
                    Task {
                        await monitor.run(rows.filter { $0.stage != .archived }, in: store)
                        batch = false
                    }
                } label: { Label("Controlla link", systemImage: "arrow.clockwise") }
                    .disabled(store.readOnly || batch || !monitor.checking.isEmpty || !rows.contains { $0.stage != .archived && $0.probeURL != nil })
                Button { draft = Publication(project: projectFilter) } label: { Label("Aggiungi", systemImage: "plus") }
                    .buttonStyle(.borderedProminent).disabled(store.readOnly)
            }
            Text("Stato di rilascio manuale. Il controllo verifica la risposta del link, non login, prestazioni o deploy.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Picker("Progetto", selection: $projectFilter) {
                    Text("Tutti").tag(UUID?.none)
                    ForEach(store.value.projects) { p in Text(p.name).tag(Optional(p.id)) }
                }.frame(maxWidth: 250)
                Spacer()
                Toggle("Mostra archiviati", isOn: $archived).controlSize(.small)
            }
            if rows.isEmpty {
                ContentUnavailableView("Nessun collegamento", systemImage: "network", description: Text("Aggiungi un sito, profilo, repository o scheda nello store."))
            } else {
                List(rows) { row in
                    HStack(spacing: 8) {
                        Image(systemName: row.kind.icon).frame(width: 19).foregroundStyle(.indigo)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(row.title).fontWeight(.semibold).lineLimit(1)
                            Text([row.kind.rawValue, row.url?.host, store.value.projects.first(where: { $0.id == row.project })?.name].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 3) {
                            Text(row.stage.rawValue + (row.version.isEmpty ? "" : " · " + row.version))
                                .font(.caption.weight(.medium)).lineLimit(1)
                            Text(monitor.checking.contains(row.id) ? "Controllo…" :
                                 row.checks.first.map { $0.label + ($0.code.map { " · \($0)" } ?? "") } ?? "Mai controllato")
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        if let url = row.url {
                            Link(destination: url) { Image(systemName: "arrow.up.right").accessibilityLabel("Apri " + row.title) }.help("Apri nel browser")
                        }
                        Menu {
                            Button("Modifica…") { draft = row }.disabled(store.readOnly)
                            Button("Controlla link") { Task { await monitor.run([row], in: store) } }
                                .disabled(store.readOnly || batch || row.probeURL == nil || monitor.checking.contains(row.id))
                            Button("Cronologia…") { history = row }.disabled(row.checks.isEmpty)
                        } label: {
                            Image(systemName: "ellipsis.circle").accessibilityLabel("Azioni: " + row.title)
                        }.menuStyle(.borderlessButton).fixedSize()
                    }.padding(.vertical, 4)
                }
            }
        }.padding(21)
            .sheet(item: $draft) { item in
                PublicationEditor(item: item, projects: store.value.projects, keys: Set(all.filter { $0.id != item.id }.compactMap(\.key))) { updated in
                    guard !store.readOnly else { return }
                    var list = all
                    if let i = list.firstIndex(where: { $0.id == updated.id }) {
                        var next = updated
                        next.checks = list[i].address == updated.address ? list[i].checks : []
                        list[i] = next
                    } else { list.append(updated) }
                    store.value.publications = list
                    store.save()
                    draft = nil
                } cancel: { draft = nil }
            }
            .sheet(item: $history) { row in
                VStack(alignment: .leading) {
                    Text(row.title).font(.title2.bold())
                    List(row.checks) { check in
                        HStack {
                            Text(check.label + (check.code.map { " · \($0)" } ?? ""))
                            Spacer()
                            Text(check.date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary)
                        }
                    }
                    if let date = row.releaseDate {
                        Text("Data di rilascio registrata: " + date.formatted(date: .abbreviated, time: .omitted)).font(.caption)
                    }
                    Button("Chiudi") { history = nil }.keyboardShortcut(.cancelAction)
                }.padding(18).frame(width: 460, height: 330)
            }
    }

}

struct PublicationEditor: View {
    @PublicationState var item: Publication
    let projects: [Project]
    let keys: Set<String>
    let done: (Publication) -> Void
    let cancel: () -> Void
    var body: some View {
        let duplicate = item.key.map { keys.contains($0) } ?? false
        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 13) {
            Text("Collegamento pubblicato").font(.title2.bold())
            Form {
                TextField("Nome", text: $item.title)
                TextField("URL HTTPS", text: $item.address, prompt: Text("https://…"))
                Picker("Tipo", selection: $item.kind) { ForEach(PublicationKind.allCases) { Text($0.rawValue).tag($0) } }
                Picker("Stato", selection: $item.stage) { ForEach(PublicationStage.allCases) { Text($0.rawValue).tag($0) } }
                Picker("Progetto", selection: $item.project) {
                    Text("Nessuno").tag(UUID?.none)
                    ForEach(projects) { Text($0.name).tag(Optional($0.id)) }
                }
                TextField("Versione o tag (facoltativo)", text: $item.version, prompt: Text("v1.0.0"))
                Toggle("Registra la data di rilascio", isOn: Binding(
                    get: { item.releaseDate != nil }, set: { item.releaseDate = $0 ? Date() : nil }
                ))
                if item.releaseDate != nil {
                    DatePicker("Data", selection: Binding(get: { item.releaseDate ?? Date() }, set: { item.releaseDate = $0 }), displayedComponents: .date)
                }
            }
            if duplicate { Text("Questo link è già nel registro.").font(.caption).foregroundStyle(.orange) }
            HStack {
                Spacer()
                Button("Annulla", action: cancel).keyboardShortcut(.cancelAction)
                Button("Salva") {
                    var next = item; next.title = title; next.address = next.address.trimmingCharacters(in: .whitespacesAndNewlines)
                    done(next)
                }.keyboardShortcut(.defaultAction).disabled(title.isEmpty || item.url == nil || duplicate)
            }
        }.padding(21).frame(width: 495)
    }
}
