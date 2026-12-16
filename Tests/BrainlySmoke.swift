import Foundation
@main struct BrainlySmoke {
    @MainActor static func main() async throws {
        let local = LocalAI()
        await local.start()
        defer { local.stop() }
        let name = CommandLine.arguments.dropFirst().first ?? "qwen2.5-coder:7b"
        guard local.models.contains(name) else {
            print("Modello mancante. Motore: " + local.status)
            throw URLError(.resourceUnavailable)
        }
        let result = try await local.send(model: name, prompt: "Scrivi soltanto la parola PRONTO.", history: [], note: nil)
        print("PASS Brainly / " + name + " / " + String(result.prefix(120)))
    }
}
