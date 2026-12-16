import SwiftUI
import AppKit
import Combine

struct HubAIUsageRecord: Identifiable, Codable {
    enum Unit: String, Codable, CaseIterable, Identifiable {
        case credits = "crediti", tokens = "token", percent = "%", euro = "€"
        var id: String { rawValue }
    }
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case remaining = "Residuo", used = "Usato"
        var id: String { rawValue }
    }
    var id = UUID()
    var provider: String
    var amount: String
    var unit: Unit = .credits
    var kind: Kind = .remaining
    var period = ""
    var updated = Date()
    var number: Decimal? {
        let cleaned = amount.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard cleaned.range(of: #"^[0-9]{1,14}(\.[0-9]{1,4})?$"#, options: .regularExpression) != nil,
              let value = Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX")),
              unit != .percent || value <= 100,
              unit != .tokens || !cleaned.contains(".") else { return nil }
        return value
    }
    var valid: Bool {
        let name = provider.trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty && name.count <= 60 && period.count <= 60 && number != nil
    }
}

struct HubLocalTokenCount: Codable, Equatable, Sendable {
    let input: Int?
    let output: Int?
    var valid: Bool {
        let measurements = [input, output].compactMap { $0 }
        return !measurements.isEmpty && measurements.allSatisfy { (0...10_000_000).contains($0) }
    }
    static func summarize(_ projects: [Project]) -> [ModelUsage] {
        let pairs = projects.flatMap(\.chat).compactMap { msg -> (String, Self)? in
            guard msg.role == "assistant", let model = msg.engine, let usage = msg.localTokens, usage.valid else { return nil }
            return (model, usage)
        }
        return Dictionary(grouping: pairs, by: { $0.0 }).map { key, values in
            let inputs = values.compactMap { $0.1.input }, outputs = values.compactMap { $0.1.output }
            return ModelUsage(id: key, input: inputs.isEmpty ? nil : inputs.reduce(0, +), output: outputs.isEmpty ? nil : outputs.reduce(0, +), replies: values.count)
        }.sorted { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
    }
    struct ModelUsage: Identifiable {
        let id: String
        let input: Int?
        let output: Int?
        let replies: Int
    }
}

struct HubSystemSnapshot: Sendable {
    struct Size: Sendable {
        let bytes: Int64
        let partial: Bool
    }
    struct Model: Identifiable, Sendable {
        let id: String
        let declaredBytes: Int64?
    }
    struct App: Identifiable, Sendable {
        let id: String
        let version: String?
    }
    let time: Date
    let diskTotal: Int64?
    let diskFree: Int64?
    let archive: Size?
    let backups: Size?
    let hubData: Size?
    let app: Size?
    let modelsDisk: Size?
    let models: [Model]
    let modelFolderExists: Bool
    let apps: [App]
    let memory: Int64

    static func localModelFolder(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        if let configured = ProcessInfo.processInfo.environment["OLLAMA_MODELS"], configured.hasPrefix("/") {
            return URL(fileURLWithPath: configured, isDirectory: true)
        }
        return home.appendingPathComponent(".ollama/models", isDirectory: true)
    }
    static func check(archive: URL, runningApp: URL?) -> Self {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let disk = try? home.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey])
        let data = archive.deletingLastPathComponent()
        let models = localModelFolder(home: home)
        let modelFolderExists = (try? models.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        let knownApps = [("Ollama", ["Ollama"]), ("ChatGPT", ["ChatGPT"]), ("Codex", ["Codex"]), ("Claude", ["Claude"]), ("Private LLM", ["Private LLM"])]
        let found = knownApps.map { label, candidates in
            let bundle = [URL(fileURLWithPath: "/Applications", isDirectory: true), home.appendingPathComponent("Applications", isDirectory: true)]
                .flatMap { base in candidates.map { base.appendingPathComponent($0 + ".app", isDirectory: true) } }
                .compactMap { Bundle(url: $0) }.first
            return App(id: label, version: bundle?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        }
        return .init(time: Date(), diskTotal: disk?.volumeTotalCapacity.map(Int64.init),
                     diskFree: disk?.volumeAvailableCapacity.map(Int64.init), archive: size(archive),
                     backups: size(data.appendingPathComponent("Backups", isDirectory: true)), hubData: size(data),
                     app: runningApp.flatMap { size($0) }, modelsDisk: size(models.resolvingSymlinksInPath()),
                     models: inventory(models: models.resolvingSymlinksInPath()), modelFolderExists: modelFolderExists, apps: found,
                     memory: Int64(ProcessInfo.processInfo.physicalMemory))
    }
    static func size(_ url: URL, cap: Int = 30_000) -> Size? {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileAllocatedSizeKey, .totalFileAllocatedSizeKey, .fileSizeKey]
        guard let top = try? url.resourceValues(forKeys: keys), top.isSymbolicLink != true else { return nil }
        func allocated(_ m: URLResourceValues) -> (Int, Bool)? {
            if let bytes = m.totalFileAllocatedSize ?? m.fileAllocatedSize { return (max(0, bytes), false) }
            return m.fileSize.map { (max(0, $0), true) }
        }
        if top.isRegularFile == true, let (bytes, partial) = allocated(top) { return Size(bytes: Int64(bytes), partial: partial) }
        guard top.isDirectory == true else { return nil }
        var partial = false
        guard let enumeration = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [],
            errorHandler: { _, _ in partial = true; return true }) else { return nil }
        var total: Int64 = 0, count = 0
        for case let file as URL in enumeration {
            count += 1
            if count > cap { partial = true; break }
            guard let m = try? file.resourceValues(forKeys: keys) else { partial = true; continue }
            if m.isSymbolicLink == true { enumeration.skipDescendants(); continue }
            if m.isRegularFile == true, let (bytes, estimated) = allocated(m) {
                let (sum, overflow) = total.addingReportingOverflow(Int64(bytes))
                if overflow { partial = true; break }
                total = sum
                partial = partial || estimated
            }
        }
        return Size(bytes: total, partial: partial)
    }
    static func inventory(models: URL) -> [Model] {
        let root = models.appendingPathComponent("manifests", isDirectory: true)
        let keys: Set<URLResourceKey> = [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey]
        guard (try? root.resourceValues(forKeys: keys).isSymbolicLink) != true else { return [] }
        let canonicalRoot = root.resolvingSymlinksInPath()
        guard let walk = FileManager.default.enumerator(at: canonicalRoot, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]) else { return [] }
        struct Manifest: Decodable {
            struct Part: Decodable { let digest: String; let size: Int64 }
            let layers: [Part]
        }
        var result: [Model] = []
        for (index, item) in walk.enumerated() {
            if index >= 1500 || result.count >= 200 { break }
            guard let file = item as? URL, let info = try? file.resourceValues(forKeys: keys) else { continue }
            if info.isSymbolicLink == true { walk.skipDescendants(); continue }
            guard info.isRegularFile == true, (info.fileSize ?? Int.max) <= 64_000,
                  let raw = try? Data(contentsOf: file), raw.count <= 64_000,
                  let metadata = try? JSONDecoder().decode(Manifest.self, from: raw) else { continue }
            let absolute = file.resolvingSymlinksInPath().pathComponents
            guard absolute.starts(with: canonicalRoot.pathComponents) else { continue }
            let fields = absolute.dropFirst(canonicalRoot.pathComponents.count)
            guard fields.count == 4, let tag = fields.last else { continue }
            let base = Array(fields.dropLast())
            let name = (base[0] == "registry.ollama.ai" && base[1] == "library" ? base[2] :
                (base[0] == "registry.ollama.ai" ? base[1...].joined(separator: "/") : base.joined(separator: "/"))) + ":" + tag
            let weights = metadata.layers.filter {
                $0.digest.range(of: #"^sha256:[0-9a-f]{64}$"#, options: .regularExpression) != nil &&
                $0.size > 0 && $0.size <= 1_000_000_000_000 &&
                FileManager.default.fileExists(atPath: models.appendingPathComponent("blobs", isDirectory: true).appendingPathComponent($0.digest.replacingOccurrences(of: ":", with: "-")).path)
            }
            guard !weights.isEmpty else { continue }
            let bytes = Dictionary(grouping: weights, by: \.digest).values.reduce(Int64(0)) { $0 + ($1.first?.size ?? 0) }
            result.append(.init(id: name, declaredBytes: bytes > 0 ? bytes : nil))
        }
        return result.sorted { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
    }
}

enum HubReleaseVersion {
    static func parts(_ value: String) -> [Int]? {
        let version = value.hasPrefix("v") ? String(value.dropFirst()) : value
        let fields = version.split(separator: ".", omittingEmptySubsequences: false)
        guard fields.count == 3 else { return nil }
        let numbers = fields.compactMap { field -> Int? in
            guard (1...6).contains(field.count), field.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
            return Int(field)
        }
        return numbers.count == 3 ? numbers : nil
    }
    static func newestOllama() async throws -> String {
        struct Release: Decodable { let tag_name: String; let prerelease: Bool; let draft: Bool }
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 8; cfg.httpShouldSetCookies = false; cfg.httpCookieStorage = nil
        let session = URLSession(configuration: cfg, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let url = URL(string: "https://api.github.com/repos/ollama/ollama/releases/latest")!
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 600_000,
              let release = try? JSONDecoder().decode(Release.self, from: data),
              !release.prerelease, !release.draft, parts(release.tag_name) != nil else { throw URLError(.cannotParseResponse) }
        return String(release.tag_name.drop(while: { $0 == "v" }))
    }
}

@MainActor final class HubSystemMonitor: ObservableObject {
    @Published var snapshot: HubSystemSnapshot?
    @Published var busy = false
    @Published var latest: String?
    @Published var checkingVersion = false
    @Published var errorVersion: String?
    @Published var checkedAt: Date?
    func refresh(archive: URL) async {
        guard !busy else { return }
        busy = true; defer { busy = false }
        let bundle = Bundle.main.bundleURL
        let app = bundle.pathExtension == "app" ? bundle : nil
        let fresh = await Task.detached(priority: .utility) { HubSystemSnapshot.check(archive: archive, runningApp: app) }.value
        if !Task.isCancelled { snapshot = fresh }
    }
    func checkVersion() async {
        guard !checkingVersion else { return }
        checkingVersion = true; defer { checkingVersion = false }
        do { latest = try await HubReleaseVersion.newestOllama(); checkedAt = Date(); errorVersion = nil }
        catch { errorVersion = "Versione online non verificata. Riprova o apri le release ufficiali." }
    }
}

private typealias OverviewState<T> = SwiftUI.State<T>
struct HubSystemOverview<Quota: View>: View {
    @ObservedObject var store: HubStore
    @StateObject private var meter = HubSystemMonitor()
    @OverviewState private var draft: HubAIUsageRecord?
    @OverviewState private var confirmRemoval: HubAIUsageRecord?
    let selectedEngine: String
    let preferredModel: String
    let runState: String
    let quota: Quota
    let manageBackup: () -> Void
    let manageCosts: () -> Void
    let providers: [(name: String, url: String)] = [
        ("ChatGPT", "https://chatgpt.com/"), ("OpenAI API", "https://platform.openai.com/usage"),
        ("Gemini API", "https://aistudio.google.com/usage"), ("Claude API", "https://platform.claude.com/"),
        ("Grok / xAI", "https://console.x.ai/"), ("Kling", "https://klingai.com/")
    ]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Label("Spazio e AI", systemImage: "gauge.with.dots.needle.67percent").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { Task { await meter.refresh(archive: store.file) } } label: {
                        Label(meter.busy ? "Misuro…" : "Aggiorna dati locali", systemImage: "arrow.clockwise")
                    }.disabled(meter.busy)
                }
                if let view = meter.snapshot { storage(view); localAI(view) }
                else if meter.busy { ProgressView("Misuro spazio e versioni…") }
                quota
                usageNotes
            }.padding(22).frame(maxWidth: 840, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }.task { await meter.refresh(archive: store.file) }
        .sheet(item: $draft) { item in
            HubAIUsageEditor(seed: item, providers: providers.map(\.name)) { saved in
                guard !store.readOnly else { return }
                var rows = store.value.usageNotes ?? []
                if let index = rows.firstIndex(where: { $0.id == saved.id }) { rows[index] = saved }
                else if rows.count < 150 { rows.append(saved) }
                store.value.usageNotes = rows
                draft = nil
            } cancel: { draft = nil }
        }
        .alert("Rimuovere questa lettura manuale?", isPresented: Binding(get: { confirmRemoval != nil }, set: { if !$0 { confirmRemoval = nil } })) {
            Button("Annulla", role: .cancel) { confirmRemoval = nil }
            Button("Rimuovi", role: .destructive) {
                if !store.readOnly, let id = confirmRemoval?.id {
                    store.value.usageNotes?.removeAll(where: { $0.id == id })
                }
                confirmRemoval = nil
            }
        }
    }

    private func bytes(_ value: Int64?) -> String {
        guard let value else { return "Non rilevato" }
        return ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
    }
    private func size(_ value: HubSystemSnapshot.Size?) -> String {
        guard let value else { return "Non rilevato" }
        return bytes(value.bytes) + (value.partial ? " (parziale)" : "")
    }
    private func card(_ label: String, _ amount: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(amount).font(.title3.bold()).monospacedDigit().minimumScaleFactor(0.7).lineLimit(1)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9))
    }
    private func dataRow(_ title: String, _ data: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(data).fontWeight(.medium).monospacedDigit().lineLimit(1)
        }.font(.callout)
    }
    private func storage(_ snap: HubSystemSnapshot) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    card("Libero sul Mac", bytes(snap.diskFree))
                    card("Capacità volume", bytes(snap.diskTotal))
                    card("Dati dell’Hub", size(snap.hubData))
                }
                dataRow("Archivio (note, progetti, chat)", size(snap.archive))
                dataRow("Backup dell’Hub", size(snap.backups))
                dataRow("Applicazione installata", size(snap.app))
                dataRow("Cartella modelli Ollama", size(snap.modelsDisk))
                Text("Archivio e backup sono già inclusi nei dati dell’Hub. I file e le cartelle collegati non sono copiati. Lettura locale: " + snap.time.formatted(date: .omitted, time: .shortened) + ".")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("Apri dati nel Finder") { NSWorkspace.shared.open(store.file.deletingLastPathComponent()) }
                        .disabled(snap.hubData == nil)
                    Button("Backup e ripristino", action: manageBackup)
                    Spacer()
                    Button("Costi e rinnovi", action: manageCosts)
                }.controlSize(.small)
            }.padding(4)
        } label: { Label("Spazio e archivio", systemImage: "internaldrive").font(.headline) }
    }
    private func localAI(_ snap: HubSystemSnapshot) -> some View {
        let ollama = snap.apps.first { $0.id == "Ollama" }?.version
        let stats = HubLocalTokenCount.summarize(store.value.projects)
        return GroupBox {
            VStack(alignment: .leading, spacing: 9) {
                dataRow("Motore scelto", selectedEngine)
                dataRow("RAM del Mac", bytes(snap.memory))
                dataRow("Modello Ollama preferito", preferredModel)
                dataRow("Stato Ollama nell’Hub", runState)
                dataRow("Apple Intelligence", HubAppleAI.availability() == .ready ? "Disponibile" : "Non pronta")
                Text(ProcessInfo.processInfo.operatingSystemVersionString + " · Apple Intelligence si aggiorna con macOS.")
                    .font(.caption).foregroundStyle(.secondary)
                Divider()
                ForEach(snap.apps.filter { $0.version != nil }) { item in dataRow(item.id, item.version ?? "Non rilevato") }
                if ollama == nil { dataRow("Ollama", "Versione app non rilevata") }
                HStack {
                    Button(meter.checkingVersion ? "Controllo…" : "Verifica aggiornamento Ollama") {
                        Task { await meter.checkVersion() }
                    }.disabled(meter.checkingVersion)
                    Link("Release ufficiali", destination: URL(string: "https://github.com/ollama/ollama/releases")!)
                }.controlSize(.small)
                if let latest = meter.latest, let when = meter.checkedAt {
                    let online = HubReleaseVersion.parts(latest)
                    let installed = ollama.flatMap(HubReleaseVersion.parts)
                    let update = installed.flatMap { old in online.map { old.lexicographicallyPrecedes($0) } }
                    Text("\(update == true ? "Disponibile una release più recente." : update == false ? "L’app non risulta indietro." : "Confronto automatico non disponibile.") Ultima stabile: \(latest) · \(when.formatted(date: .omitted, time: .shortened)).")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let error = meter.errorVersion { Text(error).font(.caption).foregroundStyle(.orange) }
                Divider()
                Text("Modelli sul disco").font(.subheadline.bold())
                if snap.models.isEmpty { Text(snap.modelFolderExists ? "Nessun modello verificato nel percorso di Ollama." : "Cartella modelli Ollama non rilevata.").font(.caption).foregroundStyle(.secondary) }
                ForEach(snap.models) { item in dataRow(item.id, bytes(item.declaredBytes)) }
                Text("La dimensione di ogni modello viene dal suo indice; modelli diversi possono condividere file. Prova prima quelli già installati. Nessun download o aggiornamento automatico.")
                    .font(.caption).foregroundStyle(.secondary)
                Divider()
                Text("Token Ollama misurati dall’Hub").font(.subheadline.bold())
                if stats.isEmpty { Text("Ancora nessuna risposta misurata: i conteggi partono da questa versione.").font(.caption).foregroundStyle(.secondary) }
                ForEach(stats) { row in
                    dataRow(row.id, "\(row.input?.formatted() ?? "—") in · \(row.output?.formatted() ?? "—") out")
                    Text("\(row.replies) risposte nell’archivio").font(.caption).foregroundStyle(.secondary)
                }
                Text("Conteggi restituiti dal modello, non quote cloud. Non includono Apple Intelligence o chat fuori dall’Hub.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(4)
        } label: { Label("Versioni e modelli locali", systemImage: "cpu").font(.headline) }
    }
    private var usageNotes: some View {
        let rows = (store.value.usageNotes ?? []).sorted { $0.updated > $1.updated }
        return GroupBox {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text("Letture dai pannelli dei provider").font(.subheadline.bold())
                    Spacer()
                    Button { draft = HubAIUsageRecord(provider: "", amount: "") } label: { Label("Annota una lettura", systemImage: "plus") }
                        .disabled(store.readOnly || rows.count >= 150)
                }
                ForEach(providers, id: \.name) { provider in
                    HStack {
                        Text(provider.name)
                        Spacer()
                        if !rows.contains(where: { $0.provider.localizedCaseInsensitiveCompare(provider.name) == .orderedSame }) {
                            Text("Nessuna lettura").foregroundStyle(.secondary)
                        }
                        Link("Apri pannello", destination: URL(string: provider.url)!)
                    }.font(.callout)
                }
                Divider()
                ForEach(rows) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(item.provider) · \(item.kind.rawValue) \(item.number?.formatted() ?? "—") \(item.unit.rawValue)")
                                .font(.callout.bold())
                            Text(([item.period, item.updated.formatted(date: .abbreviated, time: .shortened)].filter { !$0.isEmpty }).joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { draft = item } label: { Image(systemName: "pencil").accessibilityLabel("Modifica lettura") }.disabled(store.readOnly)
                        Button { confirmRemoval = item } label: { Image(systemName: "trash").accessibilityLabel("Rimuovi lettura") }.disabled(store.readOnly)
                    }.buttonStyle(.borderless)
                }
                Text("Dati manuali, non un saldo in tempo reale. Crediti, token, percentuali e costi non si sommano. Non inserire chiavi API o password.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(4)
        } label: { Label("Altre piattaforme", systemImage: "link").font(.headline) }
    }
}
struct HubAIUsageEditor: View {
    @OverviewState private var draft: HubAIUsageRecord
    let providers: [String]
    let save: (HubAIUsageRecord) -> Void
    let cancel: () -> Void
    init(seed: HubAIUsageRecord, providers: [String], save: @escaping (HubAIUsageRecord) -> Void, cancel: @escaping () -> Void) {
        _draft = OverviewState(initialValue: seed); self.providers = providers; self.save = save; self.cancel = cancel
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Lettura manuale", systemImage: "gauge").font(.title2.bold())
            HStack {
                TextField("Piattaforma", text: $draft.provider)
                Menu("Scegli") {
                    ForEach(providers, id: \.self) { name in Button(name) { draft.provider = name } }
                }
            }
            TextField("Valore", text: $draft.amount)
            Picker("Misura", selection: $draft.unit) { ForEach(HubAIUsageRecord.Unit.allCases) { Text($0.rawValue).tag($0) } }
            Picker("Tipo", selection: $draft.kind) { ForEach(HubAIUsageRecord.Kind.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
            TextField("Periodo o data di reset (facoltativo)", text: $draft.period)
            Text("Non inserire chiavi API o password. La lettura resta nell’archivio locale.").font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Annulla", action: cancel).keyboardShortcut(.cancelAction)
                Button("Salva") {
                    draft.provider = draft.provider.trimmingCharacters(in: .whitespacesAndNewlines)
                    draft.updated = Date()
                    save(draft)
                }.keyboardShortcut(.defaultAction).disabled(!draft.valid)
            }
        }.padding(22).frame(width: 440)
    }
}
