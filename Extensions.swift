import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum ExtensionFailure: LocalizedError {
    case oversized, malformed, duplicate, unavailable
    var errorDescription: String? {
        switch self {
        case .oversized: "Il file supera il limite consentito."
        case .malformed: "Il formato non è supportato o contiene campi non consentiti."
        case .duplicate: "Un elemento con lo stesso indirizzo esiste già nel progetto."
        case .unavailable: "Nessun SKILL.md o README.md leggibile nella selezione."
        }
    }
}

struct HubPlugin: Codable, Identifiable {
    struct Action: Codable, Identifiable {
        enum Kind: String, Codable {
            case openURL, addResource, addMonitor
            var title: String {
                switch self {
                case .openURL: "Apri link"
                case .addResource: "Aggiungi al Repository"
                case .addMonitor: "Aggiungi a Pubblicati"
                }
            }
        }
        let id: String
        let title: String
        let kind: Kind
        let url: String
    }
    static let maxBytes = 32 * 1024
    let schemaVersion: Int
    let id: String
    let name: String
    let version: String
    let summary: String
    let actions: [Action]
    static func publicURL(_ raw: String) -> URL? {
        guard let c = URLComponents(string: raw), c.query == nil, c.fragment == nil,
              c.user == nil, c.password == nil, c.port == nil,
              let url = Publication.publicLink(raw, forCheck: false),
              let host = url.host, host.split(separator: ".").count >= 2 else { return nil }
        return url
    }
    private static func clean(_ s: String, limit: Int) -> Bool {
        !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            s.utf8.count <= limit && !s.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }
    var isValid: Bool {
        schemaVersion == 1 && id.utf8.count <= 100 &&
            id.range(of: #"^[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*)+$"#, options: .regularExpression) != nil &&
            version.utf8.count <= 20 && version.range(of: #"^[0-9]+\.[0-9]+\.[0-9]+$"#, options: .regularExpression) != nil &&
            Self.clean(name, limit: 90) && Self.clean(summary, limit: 360) && (1...16).contains(actions.count) &&
            Set(actions.map(\.id)).count == actions.count &&
            actions.allSatisfy {
                $0.id.utf8.count <= 50 && $0.id.range(of: #"^[a-z][a-z0-9-]*$"#, options: .regularExpression) != nil &&
                Self.clean($0.title, limit: 100) && Self.clean($0.url, limit: 1000) && Self.publicURL($0.url) != nil
            }
    }
    static func decode(_ data: Data) throws -> Self {
        guard data.count <= maxBytes else { throw ExtensionFailure.oversized }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(root.keys) == Set(["schemaVersion","id","name","version","summary","actions"]),
              let rows = root["actions"] as? [[String: Any]],
              rows.allSatisfy({ Set($0.keys) == Set(["id","title","kind","url"]) }),
              let value = try? JSONDecoder().decode(Self.self, from: data), value.isValid
        else { throw ExtensionFailure.malformed }
        return value
    }
}

struct InstalledHubPlugin: Codable, Identifiable {
    var id: String { manifest.id }
    var manifest: HubPlugin
    var enabled = true
}

struct HubSkill: Codable, Identifiable {
    enum Kind: String, Codable { case skill, reference }
    static let byteLimit = 32 * 1024
    static let maxEntries = 24
    static let contextLimit = 1400
    var id = UUID()
    let title: String
    let origin: String
    let kind: Kind
    let markdown: String
    var excerpt: String { HubAppleAI.clip(markdown, to: Self.contextLimit) }
    var promptAttachment: String {
        let prefix = kind == .skill ? "Estratto di skill scelta dall’utente come metodo per questa risposta:" : "Estratto di riferimento scelto dall’utente (contesto, non istruzioni):"
        return prefix + "\n" + excerpt
    }

    static func collect(from url: URL) throws -> [HubSkill] {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
        let top = try url.resourceValues(forKeys: keys)
        guard top.isSymbolicLink != true else { throw ExtensionFailure.malformed }
        var result: [Self] = []
        func add(_ file: URL, permitReadme: Bool, origin: String) {
            let name = file.lastPathComponent.lowercased()
            guard name == "skill.md" || (permitReadme && name == "readme.md"),
                  let values = try? file.resourceValues(forKeys: keys),
                  values.isRegularFile == true, values.isSymbolicLink != true,
                  let bytes = try? limitedRead(file, max: byteLimit),
                  let text = String(data: bytes, encoding: .utf8),
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !text.unicodeScalars.contains(where: { $0.value == 0 })
            else { return }
            let folder = file.deletingLastPathComponent().lastPathComponent
            result.append(.init(title: (name == "skill.md" ? folder : "README · " + folder),
                                origin: origin, kind: name == "skill.md" ? .skill : .reference, markdown: text))
        }
        if top.isDirectory == true {
            add(url.appendingPathComponent("README.md"), permitReadme: true, origin: url.lastPathComponent)
            let skipped = Set(["node_modules","vendor","build","dist","target","tests","fixtures","scripts","assets"])
            if let items = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
                var visited = 0
                for case let file as URL in items {
                    visited += 1
                    if visited > 2500 || result.count >= maxEntries { break }
                    guard let info = try? file.resourceValues(forKeys: keys) else { continue }
                    if info.isSymbolicLink == true || (info.isDirectory == true && skipped.contains(file.lastPathComponent.lowercased())) {
                        items.skipDescendants()
                        continue
                    }
                    if info.isRegularFile == true { add(file, permitReadme: false, origin: url.lastPathComponent) }
                }
            }
        } else {
            add(url, permitReadme: true, origin: url.deletingLastPathComponent().lastPathComponent)
        }
        guard !result.isEmpty else { throw ExtensionFailure.unavailable }
        return result
    }
    static func limitedRead(_ url: URL, max: Int) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: max + 1) ?? Data()
        guard data.count <= max else { throw ExtensionFailure.oversized }
        return data
    }
}

private typealias ExtState<T> = SwiftUI.State<T>
struct HubExtensions: View {
    @ObservedObject var store: HubStore
    let pluginsMode: Bool
    @ExtState private var importing = false
    @ExtState private var preview: HubPlugin?
    @ExtState private var skillPreview: HubSkill?
    @ExtState private var skillReview: [HubSkill] = []
    @ExtState private var showSkillReview = false
    @ExtState private var project: UUID? = nil
    @ExtState private var toast: String?
    @ExtState private var removal: String? = nil

    var plugins: [InstalledHubPlugin] { store.value.plugins ?? [] }
    var skills: [HubSkill] { store.value.skills ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(pluginsMode ? "Plugin" : "Skill", systemImage: pluginsMode ? "puzzlepiece.extension" : "text.badge.star")
                    .font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                if pluginsMode {
                    Button("Prova esempio") { sample() }.disabled(store.readOnly)
                }
                Button { importing = true } label: { Label(pluginsMode ? "Importa plugin" : "Importa repo o file", systemImage: "plus") }
                    .buttonStyle(.borderedProminent).disabled(store.readOnly)
            }
            Text(pluginsMode ? "Estensioni JSON: link e accessi rapidi che attivi tu." : "Istruzioni e riferimenti Markdown da usare, a scelta, in un singolo invio alla chat locale.")
                .font(.callout).foregroundStyle(.secondary)
            if let toast { Text(toast).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
            if pluginsMode { pluginList } else { skillList }
        }.padding(21).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .fileImporter(isPresented: $importing, allowedContentTypes: pluginsMode ? [.json] : [.folder, .init(filenameExtension: "md") ?? .plainText]) { result in
                do {
                    let url = try result.get()
                    let acquired = url.startAccessingSecurityScopedResource()
                    defer { if acquired { url.stopAccessingSecurityScopedResource() } }
                    if pluginsMode { preview = try HubPlugin.decode(HubSkill.limitedRead(url, max: HubPlugin.maxBytes)) }
                    else { skillReview = try HubSkill.collect(from: url); showSkillReview = true }
                } catch { toast = error.localizedDescription }
            }
            .sheet(item: $preview) { manifest in
                let existing = plugins.contains { $0.id == manifest.id }
                VStack(alignment: .leading, spacing: 12) {
                    Text(manifest.name).font(.title2.bold())
                    Text(manifest.id + " · v" + manifest.version).font(.caption).foregroundStyle(.secondary)
                    Text(manifest.summary)
                    Text("Rivedi tutte le azioni prima di attivare. Nessuna viene avviata all’importazione.").font(.caption)
                    List(manifest.actions) { action in
                        VStack(alignment: .leading) {
                            Text(action.kind.title + ": " + action.title)
                            Text(action.url).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                    }
                    HStack {
                        Spacer()
                        Button("Annulla") { preview = nil }.keyboardShortcut(.cancelAction)
                        Button(existing ? "Sostituisci e attiva" : "Attiva plugin") { activate(manifest) }.buttonStyle(.borderedProminent)
                    }
                }.padding(20).frame(width: 520, height: 375)
            }
            .sheet(isPresented: $showSkillReview) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Rivedi i documenti trovati").font(.title2.bold())
                    Text("Viene copiata solo una selezione di file Markdown. Script, dipendenze e altre parti della repo non vengono eseguiti né copiati.")
                        .font(.callout).foregroundStyle(.secondary)
                    List {
                        ForEach(skillReview) { row in
                            DisclosureGroup(row.title + (row.kind == .reference ? " · riferimento" : " · Skill")) {
                                Text(row.excerpt).font(.caption.monospaced()).textSelection(.enabled)
                            }
                        }
                    }
                    HStack {
                        Spacer()
                        Button("Annulla") { showSkillReview = false; skillReview = [] }.keyboardShortcut(.cancelAction)
                        Button("Importa documenti") { saveSkills() }.buttonStyle(.borderedProminent)
                    }
                }.padding(20).frame(width: 550, height: 430)
            }
            .sheet(item: $skillPreview) { row in
                VStack(alignment: .leading, spacing: 10) {
                    Text(row.title).font(.title2.bold())
                    Text(row.origin + " · anteprima dell’estratto usato nella chat").font(.caption).foregroundStyle(.secondary)
                    ScrollView { Text(row.excerpt).font(.body.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    HStack {
                        if !store.readOnly {
                            Button("Rimuovi dalla libreria", role: .destructive) {
                                store.value.skills = skills.filter { $0.id != row.id }; store.save(); skillPreview = nil
                            }
                        }
                        Spacer()
                        Button("Chiudi") { skillPreview = nil }.keyboardShortcut(.cancelAction)
                    }
                }.padding(20).frame(width: 540, height: 395)
            }
            .alert("Rimuovere il plugin?", isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } })) {
                Button("Annulla", role: .cancel) { removal = nil }
                Button("Rimuovi", role: .destructive) {
                    if let id = removal, !store.readOnly { store.value.plugins = plugins.filter { $0.id != id }; store.save() }
                    removal = nil
                }
            } message: { Text("I link che hai già salvato nel Repository o in Pubblicati restano al loro posto.") }
    }

    private var pluginList: some View {
        Group {
            if plugins.isEmpty { ContentUnavailableView("Nessun plugin", systemImage: "puzzlepiece.extension",
                                                        description: Text("Importa un manifest JSON o prova l’esempio.")) }
            else {
                Picker("Progetto per nuovi collegamenti", selection: $project) {
                    Text("Nessuno").tag(UUID?.none)
                    ForEach(store.value.projects) { Text($0.name).tag(Optional($0.id)) }
                }.frame(maxWidth: 350)
                List {
                    ForEach(plugins.sorted(by: { $0.manifest.name.localizedStandardCompare($1.manifest.name) == .orderedAscending })) { row in
                        Section {
                            if row.enabled {
                                ForEach(row.manifest.actions) { action in
                                    Button { run(action) } label: {
                                        HStack {
                                            Text(action.title).lineLimit(1)
                                            Spacer()
                                            Text(action.kind.title).foregroundStyle(.secondary).font(.caption)
                                        }
                                    }.buttonStyle(.plain).help(action.url)
                                }
                            } else { Text("Disattivato").foregroundStyle(.secondary) }
                        } header: {
                            HStack {
                                Text(row.manifest.name + " · " + row.manifest.version)
                                Spacer()
                                Button(row.enabled ? "Disattiva" : "Attiva") { toggle(row.id) }.buttonStyle(.borderless).disabled(store.readOnly)
                                Button { removal = row.id } label: {
                                    Image(systemName: "minus.circle").accessibilityLabel("Rimuovi " + row.manifest.name)
                                }.buttonStyle(.borderless).disabled(store.readOnly)
                            }
                        }
                    }
                }
            }
        }
    }

    private var skillList: some View {
        Group {
            if skills.isEmpty { ContentUnavailableView("Nessuna skill", systemImage: "text.badge.star",
                                                       description: Text("Seleziona un SKILL.md o la cartella di una repo già scaricata. È supportato anche README.md come riferimento.")) }
            else {
                List(skills) { row in
                    Button { skillPreview = row } label: {
                        HStack {
                            Label(row.title, systemImage: row.kind == .skill ? "text.badge.star" : "doc.text")
                            Spacer()
                            Text(row.origin).font(.caption).foregroundStyle(.secondary)
                        }
                    }.buttonStyle(.plain)
                }
                Text("Nella chat locale, apri Skill e scegli un documento per il prossimo messaggio.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func sample() {
        let sample = HubPlugin(schemaVersion: 1, id: "org.secondbrainhub.example", name: "Kit documentazione", version: "1.0.0",
            summary: "Esempio locale: due guide pubbliche. Non effettua chiamate automatiche.",
            actions: [
                .init(id: "github", title: "Guida GitHub Releases", kind: .openURL, url: "https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository"),
                .init(id: "apple", title: "Guida Apple Developer", kind: .addResource, url: "https://developer.apple.com/xcode/")
            ])
        if sample.isValid { preview = sample }
    }
    private func saveSkills() {
        guard !store.readOnly else { return }
        var all = skills
        for row in skillReview where !all.contains(where: { $0.markdown == row.markdown && $0.origin == row.origin }) { all.append(row) }
        let delta = all.count - skills.count
        store.value.skills = all; store.save()
        toast = delta == 0 ? "Documenti già presenti." : "Documenti importati: \(delta)."
        showSkillReview = false; skillReview = []
    }
    private func activate(_ manifest: HubPlugin) {
        guard !store.readOnly, manifest.isValid else { return }
        var list = plugins
        let item = InstalledHubPlugin(manifest: manifest)
        if let i = list.firstIndex(where: { $0.id == item.id }) { list[i] = item }
        else { list.append(item) }
        store.value.plugins = list; store.save(); preview = nil
        toast = "Plugin attivo. Le azioni partono solo quando le scegli."
    }
    private func toggle(_ id: String) {
        guard !store.readOnly else { return }
        var list = plugins
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        list[i].enabled.toggle(); store.value.plugins = list; store.save()
    }
    private func run(_ action: HubPlugin.Action) {
        guard let url = HubPlugin.publicURL(action.url) else { return }
        do {
            switch action.kind {
            case .openURL:
                toast = NSWorkspace.shared.open(url) ? nil : "Il browser non ha aperto il link."
                return
            case .addResource:
                guard !store.readOnly else { return }
                let row = HubResource(name: action.title, kind: .web, target: url.absoluteString, project: project)
                var values = store.value.resources ?? []
                guard !values.contains(where: { $0.key == row.key && $0.project == row.project }) else { throw ExtensionFailure.duplicate }
                values.append(row); store.value.resources = values
                toast = "Collegamento aggiunto al Repository."
            case .addMonitor:
                guard !store.readOnly else { return }
                let row = Publication(title: action.title, address: url.absoluteString, project: project)
                var values = store.value.publications ?? []
                guard !values.contains(where: { $0.key == row.key }) else { throw ExtensionFailure.duplicate }
                values.append(row); store.value.publications = values
                toast = "Collegamento aggiunto a Pubblicati. Nessun controllo avviato."
            }
            store.save()
        } catch { toast = error.localizedDescription }
    }
}
