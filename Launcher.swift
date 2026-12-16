import SwiftUI
import AppKit

enum HubDestination: String {
    case gpt, codex
    var defaultAddress: String { self == .gpt ? "https://chatgpt.com/" : "codex://threads/new" }
    func url(_ address: String) -> URL? {
        let value = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return URL(string: defaultAddress) }
        guard let c = URLComponents(string: value), let host = c.host?.lowercased(), c.user == nil,
              c.password == nil, c.port == nil, let url = c.url else { return nil }
        if c.scheme?.lowercased() == "https", host == "chatgpt.com" || host == "chat.openai.com" { return url }
        if self == .codex, c.scheme?.lowercased() == "codex", host == "threads",
           c.query == nil, c.fragment == nil {
            let parts = c.path.split(separator: "/")
            if parts.count == 1, parts[0] == "new" || UUID(uuidString: String(parts[0])) != nil { return url }
        }
        return nil
    }
}
@MainActor final class HubLinksEditor: ObservableObject {
    @Published var gpt: String
    @Published var codex: String
    init(gpt: String, codex: String) { self.gpt = gpt; self.codex = codex }
}
struct HubLinksSheet: View {
    @StateObject private var draft: HubLinksEditor
    let scope: String
    let done: (String, String) -> Void
    let cancel: () -> Void
    init(scope: String, gpt: String, codex: String, done: @escaping (String, String) -> Void, cancel: @escaping () -> Void) {
        self.scope = scope
        _draft = StateObject(wrappedValue: HubLinksEditor(gpt: gpt, codex: codex))
        self.done = done; self.cancel = cancel
    }
    var valid: Bool { HubDestination.gpt.url(draft.gpt) != nil && HubDestination.codex.url(draft.codex) != nil }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Collegamenti rapidi").font(.title2.bold())
            Text(scope + " · I campi vuoti usano il collegamento predefinito o quello generale.").font(.callout).foregroundStyle(.secondary)
            Text("ChatGPT").font(.caption.bold())
            TextField("https://chatgpt.com/…", text: $draft.gpt)
            Text("Codex").font(.caption.bold())
            TextField("codex://threads/… oppure https://chatgpt.com/…", text: $draft.codex)
            if !valid { Text("Usa un link di ChatGPT o un link a una chat Codex.").foregroundStyle(.orange).font(.caption) }
            HStack {
                Spacer()
                Button("Annulla", action: cancel).keyboardShortcut(.cancelAction)
                Button("Salva") { done(draft.gpt.trimmingCharacters(in: .whitespacesAndNewlines), draft.codex.trimmingCharacters(in: .whitespacesAndNewlines)) }
                    .keyboardShortcut(.defaultAction).disabled(!valid)
            }
        }.padding(24).frame(width: 455)
    }
}
struct HubMetric: View {
    let title: String
    let value: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
                Text(value).font(.title2.weight(.semibold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
            }.frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 9).padding(.vertical, 11)
                .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
        }.buttonStyle(.plain)
        .accessibilityLabel(title + ", " + (value == "—" ? "dato non disponibile" : value))
    }
}
