import Foundation
import Combine

struct UsageWindow: Codable {
    let usedPercent: Double
    let windowDurationMins: Int?
    let resetsAt: Double?
    var remaining: Double { min(100, max(0, 100 - usedPercent)) }
    var title: String {
        switch windowDurationMins {
        case 300: "Ultime 5 ore"
        case 10080: "Finestra settimanale"
        case let mins?: mins % 60 == 0 ? "Finestra di \(mins / 60) ore" : "Finestra di \(mins) min"
        default: "Finestra di utilizzo"
        }
    }
}
struct UsageSnapshot: Codable {
    struct Credits: Codable { let hasCredits: Bool?; let unlimited: Bool?; let balance: String? }
    let primary: UsageWindow?
    let secondary: UsageWindow?
    let credits: Credits?
}
struct UsageReading: Codable {
    let date: Date
    let snapshot: UsageSnapshot
}
enum UsageError: LocalizedError {
    case cli, read, missing
    var errorDescription: String? {
        switch self {
        case .cli: "CLI Codex non trovata. Apri la pagina Utilizzo."
        case .read: "Lettura non riuscita. Controlla rete e accesso a ChatGPT sul Mac."
        case .missing: "L’account non ha restituito quote o saldo."
        }
    }
}
@MainActor final class UsageMeter: ObservableObject {
    @Published var reading: UsageReading?
    @Published var pending = false
    @Published var error: String?
    private static let key = "HubCodexUsageReading"
    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key) {
            reading = try? JSONDecoder().decode(UsageReading.self, from: data)
        }
    }
    func refresh() async {
        guard !pending else { return }
        pending = true; defer { pending = false }
        do {
            let snapshot = try await Task.detached(priority: .utility) { try Self.read() }.value
            let row = UsageReading(date: Date(), snapshot: snapshot)
            reading = row; error = nil
            if let data = try? JSONEncoder().encode(row) { UserDefaults.standard.set(data, forKey: Self.key) }
        } catch { self.error = error.localizedDescription }
    }
    private nonisolated static func read() throws -> UsageSnapshot {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = [
            "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex",
            home + "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex",
            "/Applications/Codex.app/Contents/Resources/codex",
            "/opt/homebrew/bin/codex", "/usr/local/bin/codex"
        ]
        guard let executable = paths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { throw UsageError.cli }
        let proc = Process(), input = Pipe(), output = Pipe()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.currentDirectoryURL = FileManager.default.temporaryDirectory
        proc.arguments = ["app-server"]
        var environment = ProcessInfo.processInfo.environment
        ["CODEX_HOME", "CODEX_API_KEY", "OPENAI_API_KEY", "OPENAI_BASE_URL"].forEach { environment.removeValue(forKey: $0) }
        proc.environment = environment
        proc.standardInput = input; proc.standardOutput = output; proc.standardError = FileHandle.nullDevice
        try proc.run()
        let deadline = DispatchWorkItem { if proc.isRunning { proc.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 16, execute: deadline)
        defer { deadline.cancel(); try? input.fileHandleForWriting.close(); if proc.isRunning { proc.terminate() } }
        func send(_ line: String) throws { try input.fileHandleForWriting.write(contentsOf: Data((line + "\n").utf8)) }
        try send(#"{"method":"initialize","id":0,"params":{"clientInfo":{"name":"hub_personale","title":"Second Brain Hub","version":"3.0.0"}}}"#)
        var buffer = Data()
        let reader = output.fileHandleForReading
        while true {
            let chunk = reader.availableData
            if chunk.isEmpty { break }
            buffer.append(chunk)
            while let newline = buffer.firstIndex(of: 10) {
                let line = Data(buffer[..<newline]); buffer.removeSubrange(...newline)
                guard let m = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any], let id = m["id"] as? Int else { continue }
                if id == 0 {
                    guard m["result"] != nil else { throw UsageError.read }
                    try send(#"{"method":"initialized","params":{}}"#)
                    try send(#"{"method":"account/rateLimits/read","id":1}"#)
                } else if id == 1 {
                    guard let result = m["result"] as? [String: Any] else { throw UsageError.read }
                    let groups = result["rateLimitsByLimitId"] as? [String: Any]
                    guard let bucket = (groups?["codex"] ?? result["rateLimits"]) as? [String: Any] else { throw UsageError.missing }
                    let row = try JSONDecoder().decode(UsageSnapshot.self, from: JSONSerialization.data(withJSONObject: bucket))
                    guard row.primary != nil || row.secondary != nil || row.credits != nil else { throw UsageError.missing }
                    return row
                }
            }
            if buffer.count > 1_000_000 { throw UsageError.read }
        }
        throw UsageError.read
    }
}
