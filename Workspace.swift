import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Combine

struct HubSearchHit: Identifiable {
    let id: String
    let project: UUID
    let projectName: String
    let title: String
    let detail: String
    let tab: String
    let page: UUID?
    let icon: String
    var resource: UUID? = nil
}
extension DataHub {
    func search(_ input: String, limit: Int = 36) -> [HubSearchHit] {
        let terms = input.split(whereSeparator: \.isWhitespace).prefix(12).map(String.init)
        guard !terms.isEmpty else { return [] }
        var result: [(Int, HubSearchHit)] = []
        func add(_ p: Project, _ id: String, _ title: String, _ text: String, _ tab: String, _ page: UUID?, _ icon: String, _ rank: Int) {
            let combined = title + " " + text
            guard terms.allSatisfy({ combined.localizedStandardContains($0) }) else { return }
            let titleScore = terms.allSatisfy { title.localizedStandardContains($0) } ? 0 : 6
            let flat = String(text.prefix(12_000)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
            let excerpt: String
            if let range = flat.range(of: terms[0], options: [.caseInsensitive,.diacriticInsensitive]) {
                let start = flat.index(range.lowerBound, offsetBy: -42, limitedBy: flat.startIndex) ?? flat.startIndex
                excerpt = (start == flat.startIndex ? "" : "…") + String(flat[start...].prefix(115))
            } else { excerpt = String(flat.prefix(115)) }
            result.append((rank + titleScore + (p.archived == true ? 5 : 0),
                HubSearchHit(id: id, project: p.id, projectName: p.name, title: title, detail: excerpt, tab: tab, page: page, icon: icon)))
        }
        for p in projects {
            add(p, p.id.uuidString + "/project", p.name, "", "Note", nil, "folder", 0)
            if !p.notes.isEmpty { add(p, p.id.uuidString + "/notes", "Nota principale", p.notes, "Note", nil, "note.text", 2) }
            for page in p.pages ?? [] {
                add(p, p.id.uuidString + page.id.uuidString, page.title, page.markdown, "Pagine", page.id, "doc.text", 1)
            }
            for task in p.tasks { add(p, p.id.uuidString + task.id.uuidString, task.text, "", "Attività", nil, task.done ? "checkmark.circle" : "circle", 3) }
        }
        for row in resources ?? [] {
            let text = [row.name, row.kind.rawValue, row.shortTarget, row.notes].joined(separator: " ")
            guard terms.allSatisfy({ text.localizedStandardContains($0) }) else { continue }
            let projectName = row.project.flatMap { id in projects.first(where: { $0.id == id })?.name } ?? "Repository"
            result.append((row.archived ? 8 : 2, HubSearchHit(id: "resource/" + row.id.uuidString, project: row.project ?? row.id,
                projectName: projectName, title: row.name, detail: row.kind.rawValue, tab: "", page: nil,
                icon: row.kind.icon, resource: row.id)))
        }
        return result.sorted { a,b in
            a.0 == b.0 ? a.1.title.localizedStandardCompare(b.1.title) == .orderedAscending : a.0 < b.0
        }.prefix(limit).map { $0.1 }
    }
}

@MainActor final class HubQuery: ObservableObject { @Published var text = "" }
struct HubSearchPanel: View {
    @StateObject private var query = HubQuery()
    let archive: DataHub
    let open: (HubSearchHit) -> Void
    let close: () -> Void
    var body: some View {
        let hits = archive.search(query.text)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Trova nel Hub").font(.title2.bold())
            TextField("Cerca in progetti, note, attività e risorse", text: $query.text)
                .textFieldStyle(.roundedBorder).onSubmit { if let first = hits.first { open(first) } }
            if hits.isEmpty {
                Text(query.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "La ricerca avviene solo sul Mac." : "Nessun risultato. Prova con meno parole.")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(hits) { hit in
                            Button { open(hit) } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: hit.icon).frame(width: 19).foregroundStyle(.indigo)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(hit.title).fontWeight(.semibold).lineLimit(1)
                                        Text(hit.detail.isEmpty ? hit.projectName : hit.projectName + " · " + hit.detail)
                                            .foregroundStyle(.secondary).font(.caption).lineLimit(2)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
                                }.padding(9).contentShape(Rectangle())
                                  .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            HStack { Spacer(); Button("Chiudi", action: close).keyboardShortcut(.cancelAction) }
        }.padding(22).frame(width: 540, height: 390)
    }
}

enum HubArchiveError: LocalizedError {
    case unsuitable, large
    var errorDescription: String? {
        switch self {
        case .unsuitable: "Il file non è un archivio Hub valido oppure contiene ID duplicati."
        case .large: "Il file supera il limite di 50 MB."
        }
    }
}
enum HubArchive {
    static func encode(_ value: DataHub) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }
    static func decode(_ data: Data) throws -> DataHub {
        guard data.count <= 50 * 1024 * 1024 else { throw HubArchiveError.large }
        guard let hub = try? JSONDecoder().decode(DataHub.self, from: data) else { throw HubArchiveError.unsuitable }
        func unique<I: Hashable>(_ ids: [I]) -> Bool { Set(ids).count == ids.count }
        guard unique(hub.projects.map(\.id)), unique(hub.services.map(\.id)),
              unique((hub.events ?? []).map(\.id)), unique((hub.publications ?? []).map(\.id)), unique((hub.resources ?? []).map(\.id)),
              unique((hub.plugins ?? []).map(\.id)), (hub.plugins ?? []).allSatisfy({ $0.manifest.isValid }),
              unique((hub.skills ?? []).map(\.id)), (hub.skills ?? []).allSatisfy({ $0.markdown.utf8.count <= HubSkill.byteLimit }),
              (hub.usageNotes ?? []).count <= 150, unique((hub.usageNotes ?? []).map(\.id)),
              (hub.usageNotes ?? []).allSatisfy(\.valid),
              hub.projects.allSatisfy({ project in
                  unique(project.tasks.map(\.id)) && unique(project.chat.map(\.id)) &&
                    unique((project.pages ?? []).map(\.id))
              }) else { throw HubArchiveError.unsuitable }
        return hub
    }
    static func makeBackup(for file: URL, daily: Bool, now: Date = Date()) throws {
        let manager = FileManager.default
        guard manager.fileExists(atPath: file.path) else { return }
        let folder = file.deletingLastPathComponent().appendingPathComponent("Backups", isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let date = DateFormatter(); date.locale = Locale(identifier: "en_US_POSIX"); date.dateFormat = "yyyy-MM-dd"
        let name = daily ? "giornaliero-" + date.string(from: now) + ".json" : "prima-del-ripristino-" + UUID().uuidString + ".json"
        let destination = folder.appendingPathComponent(name)
        if manager.fileExists(atPath: destination.path) { return }
        let data = try Data(contentsOf: file)
        if daily { _ = try decode(data) }
        try data.write(to: destination, options: .atomic)
        if daily {
            let backups = try manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.hasPrefix("giornaliero-") && $0.pathExtension == "json" }
                .sorted { $0.lastPathComponent > $1.lastPathComponent }
            for old in backups.dropFirst(14) { try? manager.removeItem(at: old) }
        }
    }
}
struct HubRecovery: View {
    @ObservedObject var store: HubStore
    @StateObject private var info = RecoveryState()
    let restored: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Label("Backup e ripristino", systemImage: "externaldrive").font(.largeTitle.bold())
            Text("Il Hub conserva fino a 14 copie giornaliere locali prima di salvare modifiche. Un backup esportato contiene note, chat locali, agenda e costi in chiaro: tienilo in un posto privato.").font(.callout).foregroundStyle(.secondary)
            HStack {
                Button("Esporta backup", action: export).disabled(store.readOnly)
                Button("Apri cartella backup") { reveal() }
                Button("Scegli backup da ripristinare", action: choose)
            }
            if let status = info.status { Text(status).foregroundStyle(info.failed ? Color.orange : .secondary) }
            Spacer()
        }.padding(26).frame(maxWidth: .infinity, alignment: .topLeading)
        .alert("Sostituire l’archivio corrente?", isPresented: $info.confirm) {
            Button("Annulla", role: .cancel) { info.candidate = nil }
            Button("Ripristina", role: .destructive) {
                guard let candidate = info.candidate else { return }
                defer { info.candidate = nil }
                do { try store.restore(candidate); info.set("Archivio ripristinato. La copia precedente è nella cartella backup."); restored() }
                catch { info.set("Ripristino non completato: " + error.localizedDescription, failed: true) }
            }
        } message: {
            if let archive = info.candidate {
                Text("\(archive.projects.count) progetti, \(archive.services.count) servizi e \((archive.events ?? []).count) appuntamenti. Il Hub salva prima una copia dell’archivio attuale.")
            }
        }
    }
    func reveal() {
        let folder = store.file.deletingLastPathComponent().appendingPathComponent("Backups", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            NSWorkspace.shared.open(folder)
        } catch { info.set(error.localizedDescription, failed: true) }
    }
    func export() {
        let panel = NSSavePanel(); panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Backup Hub " + Date().formatted(.iso8601.year().month().day()) + ".json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard url.standardizedFileURL != store.file.standardizedFileURL,
              !url.standardizedFileURL.path.hasPrefix(store.file.deletingLastPathComponent().path + "/Backups/") else {
            info.set("Scegli una destinazione diversa dall’archivio gestito dal Hub.", failed: true); return
        }
        do { try HubArchive.encode(store.value).write(to: url, options: .atomic); info.set("Backup esportato.") }
        catch { info.set("Esportazione non riuscita: " + error.localizedDescription, failed: true) }
    }
    func choose() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.json]; panel.allowsMultipleSelection = false
        let folder = store.file.deletingLastPathComponent().appendingPathComponent("Backups", isDirectory: true)
        if FileManager.default.fileExists(atPath: folder.path) { panel.directoryURL = folder }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 50 * 1024 * 1024 { throw HubArchiveError.large }
            info.candidate = try HubArchive.decode(Data(contentsOf: url)); info.confirm = true
        } catch { info.set(error.localizedDescription, failed: true) }
    }
}
@MainActor final class RecoveryState: ObservableObject {
    @Published var status: String?
    @Published var failed = false
    @Published var confirm = false
    var candidate: DataHub?
    func set(_ text: String, failed: Bool = false) { self.failed = failed; status = text }
}

extension Service {
    var price: Decimal? {
        let t = amount.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard t.range(of: #"^[0-9]{1,9}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil else { return nil }
        return Decimal(string: t, locale: Locale(identifier: "en_US_POSIX"))
    }
    var monthlyEquivalent: Decimal? { price.map { annual ? $0 / 12 : $0 } }
}
struct HubServiceEdit: View {
    @StateObject private var state: ServiceState
    let save: (Service) -> Void
    let cancel: () -> Void
    init(_ service: Service, save: @escaping (Service) -> Void, cancel: @escaping () -> Void) {
        _state = StateObject(wrappedValue: ServiceState(service)); self.save = save; self.cancel = cancel
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Servizio o abbonamento").font(.title2.bold())
            TextField("Nome", text: $state.service.name)
            Picker("Categoria", selection: $state.category) {
                ForEach(["Altro", "AI", "Hosting", "Dominio", "Database", "Software", "Musica"], id: \.self) { Text($0) }
            }
            TextField("Importo in euro (vuoto se sconosciuto)", text: $state.service.amount)
            Picker("Periodo", selection: $state.service.annual) { Text("Mensile").tag(false); Text("Annuale").tag(true) }.pickerStyle(.segmented)
            Toggle("Aggiungi data di rinnovo", isOn: $state.hasRenewal)
            if state.hasRenewal { DatePicker("Prossimo rinnovo", selection: $state.renewal, displayedComponents: .date) }
            Toggle("Archiviato (non contare nella stima)", isOn: $state.inactive)
            if !state.service.amount.isEmpty && state.service.price == nil { Text("Usa un importo come 19,90. Lascia vuoto se non noto.").foregroundStyle(.orange).font(.caption) }
            HStack {
                Spacer()
                Button("Annulla", action: cancel).keyboardShortcut(.cancelAction)
                Button("Salva") { save(state.finalized) }.keyboardShortcut(.defaultAction)
                    .disabled(state.service.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                              (!state.service.amount.isEmpty && state.service.price == nil))
            }
        }.padding(22).frame(width: 395)
    }
}
@MainActor final class ServiceState: ObservableObject {
    @Published var service: Service
    @Published var hasRenewal: Bool
    @Published var renewal: Date
    @Published var inactive: Bool
    @Published var category: String
    init(_ service: Service) {
        self.service = service
        self.hasRenewal = service.renewal != nil; self.renewal = service.renewal ?? Date()
        self.inactive = service.inactive ?? false; self.category = service.category ?? "Altro"
    }
    var finalized: Service {
        var row = service
        row.name = row.name.trimmingCharacters(in: .whitespacesAndNewlines)
        row.category = category; row.inactive = inactive; row.renewal = hasRenewal ? renewal : nil
        return row
    }
}

struct HubCapture: View {
    @StateObject private var draft: CaptureState
    let projects: [Project]
    let save: (UUID, String) -> Void
    let cancel: () -> Void
    init(projects: [Project], preferred: UUID?, save: @escaping (UUID, String) -> Void, cancel: @escaping () -> Void) {
        self.projects = projects; self.save = save; self.cancel = cancel
        _draft = StateObject(wrappedValue: CaptureState(projects.contains { $0.id == preferred } ? preferred : projects.first?.id))
    }
    var body: some View {
        let cleaned = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 13) {
            Text("Nuova attività").font(.title2.bold())
            TextField("Cosa devi fare?", text: $draft.text)
            Picker("Progetto", selection: $draft.project) {
                ForEach(projects) { p in Text(p.name).tag(Optional(p.id)) }
            }
            HStack {
                Spacer()
                Button("Annulla", action: cancel).keyboardShortcut(.cancelAction)
                Button("Aggiungi") { if let id = draft.project, !cleaned.isEmpty { save(id, cleaned) } }
                    .keyboardShortcut(.defaultAction).disabled(cleaned.isEmpty || draft.project == nil)
            }
        }.padding(22).frame(width: 350)
    }
}
@MainActor final class CaptureState: ObservableObject {
    @Published var text = ""
    @Published var project: UUID?
    init(_ project: UUID?) { self.project = project }
}

struct HubMarkdownPreview: View {
    let source: String
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(source.split(separator: "\n", omittingEmptySubsequences: false).enumerated()), id: \.offset) { _, raw in
                    let line = String(raw)
                    if line.hasPrefix("# ") { styled(String(line.dropFirst(2))).font(.title.bold()) }
                    else if line.hasPrefix("## ") { styled(String(line.dropFirst(3))).font(.title2.bold()) }
                    else if line.hasPrefix("### ") { styled(String(line.dropFirst(4))).font(.headline) }
                    else if line.hasPrefix("- ") { HStack(alignment: .top, spacing: 7) { Text("•"); styled(String(line.dropFirst(2))) } }
                    else if !line.isEmpty { styled(line) }
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(10).textSelection(.enabled)
        }.border(.quaternary)
        .environment(\.openURL, OpenURLAction { url in
            url.scheme?.lowercased() == "https" ? .systemAction : .discarded
        })
    }
    func styled(_ string: String) -> Text {
        Text((try? AttributedString(markdown: string, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(string))
    }
}
