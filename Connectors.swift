import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Darwin

enum HubConnector: String, CaseIterable, Identifiable {
    case drive = "Google Drive", sheets = "Google Sheets", slack = "Slack", telegram = "Telegram", whatsapp = "WhatsApp", gmail = "Gmail"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .drive: "externaldrive.badge.icloud"
        case .sheets: "tablecells"
        case .slack: "number"
        case .telegram: "paperplane"
        case .whatsapp: "phone.bubble.left"
        case .gmail: "envelope"
        }
    }
    var home: URL {
        let address: String = switch self {
        case .drive: "https://drive.google.com/"
        case .sheets: "https://sheets.google.com/"
        case .slack: "https://app.slack.com/"
        case .telegram: "https://web.telegram.org/"
        case .whatsapp: "https://web.whatsapp.com/"
        case .gmail: "https://mail.google.com/"
        }
        return URL(string: address)!
    }
    var hint: String {
        switch self {
        case .drive: "Collega un link o scegli in Risorse un file già disponibile nel Finder."
        case .sheets: "Collega il foglio; per analizzarne i dati importa il CSV esportato."
        case .slack: "Collega canali e thread. Importa un JSON Slack autorizzato o incolla un estratto."
        case .telegram: "Collega un canale o importa un JSON da Telegram Desktop."
        case .whatsapp: "Importa la chat esportata in TXT senza media, oppure incolla un estratto."
        case .gmail: "Salva il testo di un’email nel progetto senza collegare la casella."
        }
    }
    var format: String {
        switch self {
        case .sheets: "CSV o TSV"
        case .drive: "TXT, Markdown o CSV"
        case .slack, .telegram: "JSON o TXT"
        case .whatsapp, .gmail: "TXT"
        }
    }
    var fileTypes: [UTType] {
        switch self {
        case .sheets: [.commaSeparatedText, .tabSeparatedText, .plainText]
        case .drive: [.plainText, .commaSeparatedText, UTType(filenameExtension: "md") ?? .plainText]
        case .slack, .telegram: [.json, .plainText]
        case .whatsapp, .gmail: [.plainText]
        }
    }
    var kind: ResourceKind { self == .drive || self == .sheets ? .drive : .web }
    func accepts(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased(), url.port == nil || url.port == 443,
              url.user == nil, url.password == nil else { return false }
        let domains: [String]
        switch self {
        case .drive: domains = ["drive.google.com", "docs.google.com"]
        case .sheets: domains = ["sheets.google.com", "docs.google.com"]
        case .slack: domains = ["slack.com"]
        case .telegram: domains = ["t.me", "telegram.org"]
        case .whatsapp: domains = ["whatsapp.com", "wa.me"]
        case .gmail: domains = ["mail.google.com"]
        }
        let approved = domains.contains { host == $0 || ($0.hasSuffix(".com") && ["slack.com", "whatsapp.com"].contains($0) && host.hasSuffix("." + $0)) }
        guard approved else { return false }
        if self == .sheets && host == "docs.google.com" { return url.path.hasPrefix("/spreadsheets/") }
        return true
    }
}
enum HubClipImport {
    static let maxFile = 12 * 1024 * 1024
    static let maxText = 64_000
    enum Failure: LocalizedError {
        case noText, unsupported, size
        var errorDescription: String? {
            switch self {
            case .noText: "Non ho trovato testo in quel file; incolla un estratto o scegli un export senza allegati."
            case .unsupported: "Formato o file non supportato. Usa un export CSV, TXT o JSON della piattaforma selezionata."
            case .size: "Il file supera 12 MB. Esporta una porzione più piccola."
            }
        }
    }
    static func parse(_ data: Data, ext: String, source: HubConnector) throws -> (text: String, limited: Bool) {
        guard data.count <= maxFile else { throw Failure.size }
        var original: String
        var limited = false
        if ext == "json" {
            let payload = try JSONSerialization.jsonObject(with: data)
            let raw: [[String: Any]]
            switch source {
            case .slack: raw = payload as? [[String: Any]] ?? []
            case .telegram: raw = (payload as? [String: Any])?["messages"] as? [[String: Any]] ?? []
            default: throw Failure.unsupported
            }
            limited = raw.count > 80
            original = raw.suffix(80).compactMap { row -> String? in
                let field = row["text"]
                let message: String
                if let string = field as? String { message = string }
                else if source == .telegram, let fragments = field as? [Any] {
                    message = fragments.prefix(80).compactMap { fragment in
                        fragment as? String ?? (fragment as? [String: Any])?["text"] as? String
                    }.joined()
                } else { return nil }
                let clean = message.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !clean.isEmpty else { return nil }
                let author = (row["from"] ?? row["user"] ?? row["username"]) as? String
                let snippet = HubAppleAI.clip(clean, to: 8_000)
                if snippet.utf8.count < clean.utf8.count { limited = true }
                return author.map { HubAppleAI.clip($0, to: 100) + ": " + snippet } ?? snippet
            }.joined(separator: "\n\n")
        } else {
            guard ["txt", "md", "csv", "tsv"].contains(ext), let text = String(data: data, encoding: .utf8),
                  !text.contains("\0") else { throw Failure.unsupported }
            original = text
        }
        original = original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !original.isEmpty else { throw Failure.noText }
        let snippet = HubAppleAI.clip(original, to: maxText)
        return (snippet, limited || snippet.utf8.count < original.utf8.count)
    }
    static func read(_ url: URL, source: HubConnector) throws -> (text: String, limited: Bool) {
        guard url.isFileURL, let fd = url.path.withCString({ raw -> Int32? in
            let openFD = Darwin.open(raw, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
            return openFD >= 0 ? openFD : nil
        }) else { throw Failure.unsupported }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else { throw Failure.unsupported }
        guard info.st_size <= maxFile else { throw Failure.size }
        let bytes = try handle.read(upToCount: maxFile + 1) ?? Data()
        return try parse(bytes, ext: url.pathExtension.lowercased(), source: source)
    }
}

private typealias ConnectorState<T> = SwiftUI.State<T>
struct HubConnectorEditor: View {
    enum Mode: String, CaseIterable, Identifiable {
        case source = "Importa testo / file", link = "Collega link"
        var id: String { rawValue }
    }
    let connector: HubConnector
    let projects: [Project]
    let resources: [HubResource]
    let savePage: (UUID, String, String) -> Void
    let saveResource: (HubResource) -> Void
    let cancel: () -> Void
    @ConnectorState private var project: UUID?
    @ConnectorState private var mode: Mode
    @ConnectorState private var title = ""
    @ConnectorState private var bodyText = ""
    @ConnectorState private var address = ""
    @ConnectorState private var status: String?
    @ConnectorState private var loading = false
    init(connector: HubConnector, projects: [Project], resources: [HubResource], preferred: UUID?, mode: Mode,
         savePage: @escaping (UUID, String, String) -> Void, saveResource: @escaping (HubResource) -> Void, cancel: @escaping () -> Void) {
        self.connector = connector; self.projects = projects; self.resources = resources
        self.savePage = savePage; self.saveResource = saveResource; self.cancel = cancel
        _project = ConnectorState(initialValue: preferred ?? (projects.count == 1 ? projects.first?.id : nil))
        _mode = ConnectorState(initialValue: mode)
    }
    private var cleanTitle: String {
        let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? connector.rawValue : connector.rawValue + " · " + String(value.prefix(120))
    }
    private var resource: HubResource? {
        guard let project else { return nil }
        let item = HubResource(name: cleanTitle, kind: connector.kind, target: address.trimmingCharacters(in: .whitespacesAndNewlines), project: project)
        guard let url = item.url, connector.accepts(url), item.key != nil else { return nil }
        return item
    }
    private var duplicate: Bool {
        guard let candidate = resource else { return false }
        return resources.contains { $0.project == candidate.project && $0.key == candidate.key }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(connector.rawValue, systemImage: connector.icon).font(.title2.bold())
            Picker("Operazione", selection: $mode) {
                ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).disabled(loading)
            Picker("Progetto", selection: $project) {
                Text("Scegli…").tag(UUID?.none)
                ForEach(projects) { Text($0.name).tag(Optional($0.id)) }
            }
            TextField("Titolo (facoltativo)", text: $title)
            if mode == .source {
                HStack {
                    Button("Scegli file…", action: selectFile).disabled(loading)
                    Text(connector.format).font(.caption).foregroundStyle(.secondary)
                }
                TextEditor(text: $bodyText).frame(minHeight: 140).border(.quaternary)
                    .accessibilityLabel("Anteprima del testo da salvare").disabled(loading)
                Text(status ?? "Incolla o controlla il testo. Resta in una pagina privata del progetto. Non importare password o codici.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                TextField("Indirizzo HTTPS del servizio", text: $address)
                Text(duplicate ? "Questo collegamento esiste già nel progetto." : "Salvo il link, non apro l’account e non scarico i contenuti. Non incollare link invito riservati o codici di accesso.")
                    .font(.caption).foregroundStyle(duplicate ? .orange : .secondary)
            }
            HStack {
                Spacer()
                Button("Annulla", action: cancel).keyboardShortcut(.cancelAction)
                if mode == .source {
                    Button("Salva come pagina") {
                        if let project { savePage(project, cleanTitle, bodyText.trimmingCharacters(in: .whitespacesAndNewlines)) }
                    }.keyboardShortcut(.defaultAction)
                        .disabled(loading || project == nil || bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || bodyText.utf8.count > HubClipImport.maxText)
                } else {
                    Button("Salva in Risorse") { if let resource { saveResource(resource) } }.keyboardShortcut(.defaultAction)
                        .disabled(resource == nil || duplicate)
                }
            }
        }.padding(22).frame(width: 550)
    }
    private func selectFile() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false; panel.allowsMultipleSelection = false; panel.allowedContentTypes = connector.fileTypes
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let source = connector
        loading = true; status = "Leggo il file selezionato…"
        Task {
            defer { loading = false }
            do {
                let output = try await Task.detached(priority: .userInitiated) { try HubClipImport.read(url, source: source) }.value
                bodyText = output.text
                if title.isEmpty { title = url.deletingPathExtension().lastPathComponent }
                status = output.limited ? "Anteprima parziale: controlla e scegli il passaggio utile." : "Controlla l’anteprima prima di salvare."
            } catch { status = error.localizedDescription }
        }
    }
}
