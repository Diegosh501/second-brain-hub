import SwiftUI
import AppKit
typealias AgentState<T> = SwiftUI.State<T>

enum HubTheme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var icon: String { switch self { case .system: "circle.lefthalf.filled"; case .light: "sun.max"; case .dark: "moon" } }
    var title: String { switch self { case .system: "Come il Mac"; case .light: "Chiaro"; case .dark: "Scuro" } }
    var scheme: ColorScheme? { switch self { case .system: nil; case .light: .light; case .dark: .dark } }
}

struct HubAgent: Codable, Identifiable {
    enum Kind: String, Codable {
        case gpt, codex, apple, ollama, link
        var icon: String {
            switch self { case .gpt: "bubble.left"; case .codex: "chevron.left.forwardslash.chevron.right"; case .apple: "sparkles"; case .ollama: "desktopcomputer"; case .link: "sparkle" }
        }
        var detail: String {
            switch self { case .gpt, .codex: "Usa il collegamento del progetto, se impostato."; case .apple: "Chat locale con Apple Intelligence."; case .ollama: "Chat locale con Ollama."; case .link: "Apre il servizio nel browser." }
        }
    }
    var id: String = UUID().uuidString
    var name: String
    var kind: Kind = .link
    var address = ""
    var icon: String { kind.icon }
    static let builtIns = [
        Self(id: "gpt", name: "ChatGPT", kind: .gpt),
        Self(id: "codex", name: "Codex", kind: .codex),
        Self(id: "apple", name: "Apple Intelligence", kind: .apple),
        Self(id: "ollama", name: "Ollama", kind: .ollama)
    ]
    static let webPresets = [
        Self(id: "gemini", name: "Gemini", address: "https://gemini.google.com/"),
        Self(id: "claude", name: "Claude", address: "https://claude.ai/"),
        Self(id: "grok", name: "Grok", address: "https://grok.com/")
    ]
    static let defaultJSON = encode(builtIns)
    static func encode(_ agents: [Self]) -> String {
        guard let data = try? JSONEncoder().encode(agents) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }
    static func decode(_ text: String) -> [Self] {
        let agents = (try? JSONDecoder().decode([Self].self, from: Data(text.utf8))) ?? builtIns
        var seen = Set<String>()
        return agents.filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && ($0.kind != .link || $0.url != nil) && seen.insert($0.id).inserted }
    }
    static func picked(_ agents: [Self], id: String) -> Self? { agents.first { $0.id == id } ?? agents.first }
    var url: URL? { Self.linkURL(address) }
    static func linkURL(_ raw: String) -> URL? {
        let input = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty, !input.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              !input.contains("\\"), let parts = URLComponents(string: input),
              parts.scheme?.lowercased() == "https", let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.port == nil else { return nil }
        return parts.url
    }
}

struct HubPreferences: View {
    @AppStorage("HubAgents") private var agentJSON = HubAgent.defaultJSON
    @AppStorage("HubPreferredAgent") private var preferredAgent = ""
    @AppStorage("HubGlobalGPT") private var globalGPT = ""
    @AppStorage("HubGlobalCodex") private var globalCodex = ""
    @AppStorage("HubTheme") private var theme = HubTheme.system
    @AppStorage("HubAutoUsageRefresh") private var autoUsage = false
    @AppStorage("HubLocalAssistantName") private var localAssistantName = "Assistente locale"
    @AgentState private var draft: HubAgent? = nil
    @AgentState private var links = false
    @AgentState private var removing: HubAgent? = nil
    private var agents: [HubAgent] { HubAgent.decode(agentJSON) }
    private var preferred: Binding<String> {
        Binding(get: { HubAgent.picked(agents, id: preferredAgent)?.id ?? "" }, set: { preferredAgent = $0 })
    }
    var body: some View {
        TabView {
            Form {
                Section {
                    if !agents.isEmpty {
                        Picker("Pulsante principale", selection: preferred) {
                            ForEach(agents) { agent in Text(agent.name).tag(agent.id) }
                        }
                    }
                    ForEach(agents) { agent in
                        HStack(spacing: 10) {
                            Image(systemName: agent.icon).foregroundStyle(.secondary)
                                .frame(width: 19)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(agent.name).lineLimit(1)
                                Text(agent.kind == .link ? (agent.url?.host ?? "") : (agent.kind == .apple || agent.kind == .ollama ? "Sul Mac" : "Collegamento del progetto"))
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Button { draft = agent } label: { Image(systemName: "pencil").accessibilityLabel("Modifica " + agent.name) }
                                .help("Modifica " + agent.name)
                            Button { removing = agent } label: { Image(systemName: "minus.circle").accessibilityLabel("Rimuovi " + agent.name) }
                                .help("Rimuovi " + agent.name)
                        }.buttonStyle(.borderless)
                    }
                    Menu {
                        Button("Collegamento personalizzato…") { draft = HubAgent(name: "") }
                        ForEach(HubAgent.webPresets.filter { preset in !agents.contains { $0.id == preset.id } }) { preset in
                            Button(preset.name) { draft = preset }
                        }
                    } label: { Label("Aggiungi agente", systemImage: "plus") }
                    if HubAgent.builtIns.contains(where: { standard in !agents.contains { $0.kind == standard.kind } }) {
                        Button("Ripristina gli integrati mancanti") {
                            agentJSON = HubAgent.encode(agents + HubAgent.builtIns.filter { standard in !agents.contains { $0.kind == standard.kind } })
                        }
                    }
                } header: {
                    Text("Agenti nella tendina")
                } footer: {
                    Label("I link esterni non ricevono note o prompt.", systemImage: "lock")
                }
            }.formStyle(.grouped).tabItem { Label("Agenti", systemImage: "sparkles") }
            Form {
                Section("Aspetto") {
                    Picker("Tema", selection: $theme) { ForEach(HubTheme.allCases) { Text($0.title).tag($0) } }
                }
                Section("Assistente locale") {
                    TextField("Nome", text: $localAssistantName)
                    Text("Questa preferenza resta sul Mac.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Quote Codex") {
                    Toggle("Aggiorna ogni 5 minuti in Home e in primo piano", isOn: $autoUsage)
                    Text("L’aggiornamento legge le quote online. Non avvia lavori o chat.").font(.caption).foregroundStyle(.secondary)
                }
                Section("Collegamenti generali") {
                    Button("Imposta link ChatGPT e Codex…") { links = true }
                        .help("I link specifici del progetto hanno la precedenza.")
                }
            }.formStyle(.grouped).tabItem { Label("Generali", systemImage: "gearshape") }
        }
        .frame(width: 535, height: 465)
        .preferredColorScheme(theme.scheme)
        .sheet(item: $draft) { item in
            HubAgentEditor(item: item) { updated in
                var next = agents
                if let index = next.firstIndex(where: { $0.id == updated.id }) { next[index] = updated }
                else { next.append(updated) }
                agentJSON = HubAgent.encode(next)
                draft = nil
            } cancel: { draft = nil }
        }
        .sheet(isPresented: $links) {
            HubLinksSheet(scope: "Tutti i progetti", gpt: globalGPT, codex: globalCodex) { gpt, codex in
                globalGPT = gpt; globalCodex = codex; links = false
            } cancel: { links = false }
        }
        .alert("Rimuovere il collegamento?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { agent in
            Button("Rimuovi", role: .destructive) {
                agentJSON = HubAgent.encode(agents.filter { $0.id != agent.id })
                if preferredAgent == agent.id { preferredAgent = "" }
                removing = nil
            }
            Button("Annulla", role: .cancel) { removing = nil }
        } message: { agent in
            Text("Rimuovi «" + agent.name + "» dalla tendina. Il servizio e le sue conversazioni non cambiano.")
        }
    }
}

struct HubAgentEditor: View {
    @AgentState var item: HubAgent
    let done: (HubAgent) -> Void
    let cancel: () -> Void
    private var name: String { item.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { !name.isEmpty && name.count <= 45 && (item.kind != .link || item.url != nil) }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Collegamento agente").font(.title2.bold())
            TextField("Nome (es. Puff)", text: $item.name)
            if item.kind == .link {
                TextField("Indirizzo https://…", text: $item.address)
                Text("Usa il normale link alla pagina del servizio, senza password o token.").font(.caption).foregroundStyle(.secondary)
            } else {
                Text(item.kind.detail).font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Annulla", action: cancel).keyboardShortcut(.cancelAction)
                Button("Salva") {
                    var next = item; next.name = name
                    next.address = next.address.trimmingCharacters(in: .whitespacesAndNewlines)
                    done(next)
                }.keyboardShortcut(.defaultAction).disabled(!valid)
            }
        }.padding(24).frame(width: 455)
    }
}
