import SwiftUI
import AppKit

enum HubRelease {
    static let newRepository = URL(string: "https://github.com/new")!
    static let githubGuide = URL(string: "https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository")!
    static let membership = URL(string: "https://developer.apple.com/programs/enroll/")!
    static let certificates = URL(string: "https://developer.apple.com/help/account/certificates/create-developer-id-certificates")!
    static let notarization = URL(string: "https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution/")!
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "3.0.0"
    static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true)
            .appendingPathComponent("Second Brain Hub - Rilascio " + version, isDirectory: true)
    }
}
struct HubReleasePanel: View {
    private var hasKit: Bool {
        var dir: ObjCBool = false
        return FileManager.default.fileExists(atPath: HubRelease.folder.path, isDirectory: &dir) && dir.boolValue
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Label("Pubblicazione su GitHub", systemImage: "shippingbox").font(.largeTitle.bold())
                    Text("v" + HubRelease.version).font(.callout.monospaced()).foregroundStyle(.secondary)
                    Spacer()
                    if hasKit {
                        Button { NSWorkspace.shared.open(HubRelease.folder) } label: { Label("Apri kit", systemImage: "folder") }
                    }
                }
                Label("Questa guida serve solo per distribuire l’app. Lo ZIP locale non è quello da pubblicare.", systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.secondary)
                row("1", "Crea il repository") {
                    link("Nuovo repo", HubRelease.newRepository, "plus")
                }
                row("2", "Firma e notarizza") {
                    link("Adesione Apple", HubRelease.membership, "person.crop.circle")
                    link("Developer ID", HubRelease.certificates, "checkmark.seal")
                    link("Notarizzazione", HubRelease.notarization, "lock.shield")
                }
                row("3", "Prova lo ZIP su un altro Mac") {
                    if hasKit {
                        Button { NSWorkspace.shared.open(HubRelease.folder) } label: { Label("File del kit", systemImage: "folder") }
                    }
                }
                row("4", "Carica lo ZIP notarizzato") {
                    link("Guida GitHub Releases", HubRelease.githubGuide, "arrow.up.right")
                }
                if let guide = Bundle.main.url(forResource: "RILASCIO", withExtension: "md") {
                    Button { NSWorkspace.shared.activateFileViewerSelecting([guide]) } label: {
                        Label("Mostra la guida locale nel Finder", systemImage: "doc.text")
                    }.controlSize(.small)
                }
                Label("Mac Apple Silicon · macOS 14+ · telefono via browser e QR su rete locale", systemImage: "desktopcomputer")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(22).frame(maxWidth: 800, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
    private func row<Content: View>(_ n: String, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(n).font(.caption.weight(.bold)).frame(width: 23, height: 23).background(.indigo.opacity(0.13), in: Circle())
                Text(title).font(.headline)
            }
            HStack(spacing: 12, content: content).font(.callout).padding(.leading, 31)
        }.padding(9).frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
    }
    private func link(_ title: String, _ url: URL, _ symbol: String) -> some View {
        Link(destination: url) { Label(title, systemImage: symbol) }
    }
}
