import SwiftUI
import AppKit
import Network
import Security
import CoreImage
import Darwin

struct PhonePreview: Sendable {
    let title: String
    let completed: Int
    let total: Int
    let tasks: [(title: String, complete: Bool)]
    init(project: Project, showTitle: Bool, showTasks: Bool) {
        title = showTitle ? String(project.name.prefix(100)) : "Il tuo progetto"
        completed = project.tasks.filter(\.done).count
        total = project.tasks.count
        tasks = showTasks ? project.tasks.prefix(40).map { (String($0.text.prefix(160)), $0.done) } : []
    }
    static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }
    var html: String {
        let list = tasks.map { "<li><span>\($0.complete ? "✓" : "○")</span> \(Self.escape($0.title))</li>" }.joined()
        return """
        <p class="eyebrow">PROGETTO · SOLA LETTURA</p><h1>\(Self.escape(title))</h1>
        <div class="metrics"><section><strong>\(total - completed)</strong><p>Da fare</p></section>
        <section><strong>\(completed)</strong><p>Completate</p></section></div>
        \(list.isEmpty ? "" : "<h2>Attività</h2><ul>\(list)</ul>")
        \(tasks.count == 40 && total > 40 ? "<p>Sono visibili le prime 40 attività.</p>" : "")
        <p class="hint">Anteprima creata sul Mac. Non modifica o sincronizza il progetto.</p>
        """
    }
}
struct PhoneLAN: Sendable {
    let ip: String
    let mask: UInt32
    static func number(_ input: String) -> UInt32? {
        let fields = input.split(separator: ".", omittingEmptySubsequences: false)
        guard fields.count == 4 else { return nil }
        var result: UInt32 = 0
        for field in fields {
            guard !field.isEmpty, field.count <= 3,
                  field.utf8.allSatisfy({ (48...57).contains($0) }), let byte = UInt8(field) else { return nil }
            result = (result << 8) | UInt32(byte)
        }
        return result
    }
    static func privateIP(_ input: UInt32) -> Bool {
        input >> 24 == 10 || input >> 20 == 0xAC1 || input >> 16 == 0xC0A8
    }
    func permits(_ peer: String) -> Bool {
        guard let origin = Self.number(ip), let source = Self.number(peer) else { return false }
        let loopback = origin == 0x7F000001 && source >> 24 == 127
        guard loopback || (Self.privateIP(origin) && Self.privateIP(source)) else { return false }
        return origin & mask == source & mask
    }
    static func available() -> [PhoneLAN] {
        func address(_ p: UnsafePointer<sockaddr>?) -> String? {
            guard let p, p.pointee.sa_family == AF_INET else { return nil }
            let a = p.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
            var value = a, buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            guard inet_ntop(AF_INET, &value, &buffer, socklen_t(buffer.count)) != nil else { return nil }
            return String(cString: buffer)
        }
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let head else { return [] }
        defer { freeifaddrs(head) }
        var candidates: [(String, PhoneLAN)] = []
        var node: UnsafeMutablePointer<ifaddrs>? = head
        while let current = node {
            let item = current.pointee
            node = item.ifa_next
            let name = String(cString: item.ifa_name)
            guard (item.ifa_flags & UInt32(IFF_UP | IFF_RUNNING)) == UInt32(IFF_UP | IFF_RUNNING),
                  name.hasPrefix("en"), let ip = address(item.ifa_addr), let n = number(ip), privateIP(n),
                  let maskString = address(item.ifa_netmask), let netmask = number(maskString),
                  netmask.nonzeroBitCount >= 8 else { continue }
            candidates.append((name, PhoneLAN(ip: ip, mask: netmask)))
        }
        return candidates.sorted { $0.0.localizedStandardCompare($1.0) == .orderedAscending }.map(\.1)
    }
}
enum PortalState: Equatable, Sendable {
    case stopped, starting, qr(URL), awaiting(String), paired, failed(String)
    var running: Bool {
        switch self { case .stopped, .failed: false; default: true }
    }
}

/// Ephemeral HTTP listener, scoped to a single interface and an explicitly selected preview.
final class PhonePortalServer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "hub.phone.portal")
    private let lan: PhoneLAN
    private let preview: PhonePreview
    private let pairing: String
    private let session: String
    private let code: String
    private let onState: @Sendable (PortalState) -> Void
    private var listener: NWListener?
    private var timer: DispatchWorkItem?
    private var connections = [UUID: NWConnection]()
    private var stage = 0 // 0 QR, 1 awaiting approval, 2 approved, 3 stopped
    private var deadline: UInt64 = 0
    private var authority = ""
    private let pairingSeconds: Double
    private let sessionSeconds: Double
    enum Failure: LocalizedError {
        case random
        var errorDescription: String? { "Non riesco a generare un codice di accesso sicuro." }
    }
    init(lan: PhoneLAN, preview: PhonePreview, pairingSeconds: Double = 120, sessionSeconds: Double = 600,
         onState: @escaping @Sendable (PortalState) -> Void) throws {
        self.lan = lan; self.preview = preview; self.onState = onState
        self.pairingSeconds = pairingSeconds; self.sessionSeconds = sessionSeconds
        pairing = try Self.randomToken(24); session = try Self.randomToken(32)
        // The confirmation number is for visual matching, never an authentication token.
        code = String(format: "%06d", Int.random(in: 0..<1_000_000))
    }
    private static func randomToken(_ count: Int) throws -> String {
        var bytes = [UInt8](repeating: 0, count: count)
        let result = bytes.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, count, $0.baseAddress!) }
        guard result == errSecSuccess else { throw Failure.random }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
    func start() {
        queue.async { [self] in
            guard self.stage == 0 && self.listener == nil else { return }
            do {
                let parameters = NWParameters.tcp
                parameters.requiredLocalEndpoint = .hostPort(host: NWEndpoint.Host(self.lan.ip), port: .any)
                let listener = try NWListener(using: parameters)
                self.listener = listener
                listener.stateUpdateHandler = { [weak self, weak listener] state in
                    guard let self, self.stage != 3 else { return }
                    switch state {
                    case .ready:
                        guard let port = listener?.port, self.authority.isEmpty else { return }
                        self.authority = "\(self.lan.ip):\(port.rawValue)"
                        guard let url = URL(string: "http://\(self.authority)/pair/\(self.pairing)") else {
                            self.finish(.failed("Indirizzo locale non disponibile.")); return
                        }
                        self.arm(self.pairingSeconds)
                        self.onState(.qr(url))
                    case .failed, .waiting:
                        self.finish(.failed("Rete locale non disponibile. Controlla Wi-Fi, accesso alla rete locale e firewall."))
                    default: break
                    }
                }
                listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) ?? connection.cancel() }
                listener.start(queue: self.queue)
                self.arm(self.pairingSeconds)
            } catch {
                self.finish(.failed("Non riesco ad aprire l’accesso locale."))
            }
        }
    }
    func approve() {
        queue.async {
            guard self.stage == 1, self.valid else { return }
            self.stage = 2
            self.arm(self.sessionSeconds)
            self.onState(.paired)
        }
    }
    func stop() { queue.async { self.finish(.stopped) } }
    private var valid: Bool { DispatchTime.now().uptimeNanoseconds < deadline }
    private func arm(_ seconds: Double) {
        timer?.cancel()
        deadline = DispatchTime.now().uptimeNanoseconds + UInt64(seconds * 1_000_000_000)
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.valid else { return }
            self.finish(.stopped)
        }
        timer = work
        queue.asyncAfter(deadline: .now() + seconds, execute: work)
    }
    private func finish(_ state: PortalState) {
        guard stage != 3 else { return }
        stage = 3; deadline = 0; timer?.cancel(); timer = nil
        listener?.cancel(); listener = nil
        connections.values.forEach { $0.cancel() }; connections.removeAll()
        onState(state)
    }
    private func accept(_ connection: NWConnection) {
        guard valid, connections.count < 8,
              case let .hostPort(host, _) = connection.endpoint, lan.permits("\(host)") else { connection.cancel(); return }
        let id = UUID()
        connections[id] = connection
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 3) { [weak self] in self?.close(id) }
        receive(id, buffer: Data())
    }
    private func close(_ id: UUID) { connections.removeValue(forKey: id)?.cancel() }
    private func receive(_ id: UUID, buffer: Data) {
        guard let connection = connections[id] else { return }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] bytes, _, end, error in
            guard let self, self.connections[id] != nil else { return }
            var data = buffer
            if let bytes { data += bytes }
            guard error == nil, data.count <= 8192 else { self.close(id); return }
            if let stop = data.range(of: Data("\r\n\r\n".utf8)) {
                guard stop.upperBound == data.endIndex, let raw = String(data: data[..<stop.lowerBound], encoding: .utf8) else { self.close(id); return }
                self.respond(id, self.route(raw))
            } else if end { self.close(id) }
            else { self.receive(id, buffer: data) }
        }
    }
    private typealias Reply = (status: String, headers: String, body: String)
    private func route(_ raw: String) -> Reply {
        let lines = raw.components(separatedBy: "\r\n")
        let first = lines.first?.split(separator: " ", omittingEmptySubsequences: false) ?? []
        let generic = ("404 Not Found", "", Self.page("<h1>Link non disponibile</h1><p>Genera un nuovo QR dal Mac.</p>"))
        guard valid, first.count == 3, first[0] == "GET", first[2] == "HTTP/1.1",
              first[1].hasPrefix("/"), !first[1].hasPrefix("//"), !first[1].contains("?") else { return generic }
        var host: String?, cookies: String?
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":"), line.first?.isWhitespace == false else { return generic }
            let name = line[..<colon].lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            switch name {
            case "host": guard host == nil else { return generic }; host = value
            case "cookie": guard cookies == nil else { return generic }; cookies = value
            case "transfer-encoding", "upgrade": return generic
            case "content-length": guard value == "0" else { return generic }
            default: break
            }
        }
        guard host == authority else { return generic }
        let path = String(first[1])
        if stage == 0 && path == "/pair/" + pairing {
            stage = 1
            onState(.awaiting(code))
            return ("303 See Other", "Location: /hub\r\nSet-Cookie: hubqr=\(session); Path=/hub; HttpOnly; SameSite=Strict; Max-Age=720\r\n", "")
        }
        let validCookie = cookies?.split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.hasPrefix("hubqr=") } == ["hubqr=" + session]
        if path == "/hub" && validCookie {
            if stage == 1 {
                return ("200 OK", "", Self.page("<p class=\"eyebrow\">COLLEGA DISPOSITIVO</p><h1>Conferma dal Mac</h1><p>Il numero deve essere lo stesso su entrambi gli schermi.</p><strong class=\"code\">\(code)</strong><p><a href=\"/hub\">Ho confermato sul Mac</a></p>"))
            }
            if stage == 2 { return ("200 OK", "", Self.page(preview.html)) }
        }
        return generic
    }
    private func respond(_ id: UUID, _ reply: Reply) {
        guard let connection = connections[id] else { return }
        let headers = """
        HTTP/1.1 \(reply.status)\r
        Content-Type: text/html; charset=utf-8\r
        Content-Length: \(reply.body.utf8.count)\r
        Cache-Control: no-store\r
        Referrer-Policy: no-referrer\r
        X-Content-Type-Options: nosniff\r
        X-Frame-Options: DENY\r
        Cross-Origin-Resource-Policy: same-origin\r
        Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; form-action 'none'; base-uri 'none'\r
        \(reply.headers)Connection: close\r
        \r

        """
        connection.send(content: Data((headers + reply.body).utf8), completion: .contentProcessed { [weak self] _ in self?.close(id) })
    }
    private static func page(_ content: String) -> String {
        """
        <!doctype html><html lang="it"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="referrer" content="no-referrer"><meta name="color-scheme" content="light dark"><title>Second Brain Hub</title>
        <style>
        :root{color-scheme:light dark}body{font:1rem -apple-system,BlinkMacSystemFont,system-ui;margin:0;padding:max(32px, env(safe-area-inset-top)) 20px 36px;background:Canvas;color:CanvasText}
        main{max-width:550px;margin:auto}header{font-weight:750;margin:0 0 42px}.mark{display:inline-block;background:#5e4bd4;color:white;border-radius:12px;padding:8px 11px;margin-right:8px}
        h1{font-size:clamp(2rem,8vw,3rem);line-height:1.04;margin:.25em 0 .65em;overflow-wrap:anywhere}h2{font-size:1.18rem}
        p{line-height:1.5}.eyebrow,.hint{color:GrayText}.eyebrow{letter-spacing:.13em;font-size:.73rem;font-weight:800}.hint{font-size:.875rem}
        .metrics{display:grid;grid-template-columns:1fr 1fr;gap:12px;margin:20px 0}.metrics section,li{border:1px solid GrayText;border-radius:14px;padding:14px}
        .metrics strong,.code{font-size:2rem;font-variant-numeric:tabular-nums}.metrics p{margin:4px 0 0}
        ul{list-style:none;padding:0;display:grid;gap:8px}li{overflow-wrap:anywhere}li span{margin-right:5px}
        a{display:inline-block;color:white;background:#4d3bb7;padding:12px 16px;border-radius:12px;text-decoration:none}
        </style><main><header><span class="mark">✦</span>Second Brain Hub</header>\(content)</main></html>
        """
    }
}

@MainActor final class HubPhonePortal: ObservableObject {
    @Published private(set) var state: PortalState = .stopped
    private var generation = UUID()
    private var server: PhonePortalServer?
    func start(lan: PhoneLAN, preview: PhonePreview) {
        stop()
        let id = generation
        state = .starting
        do {
            let next = try PhonePortalServer(lan: lan, preview: preview) { [weak self] value in
                DispatchQueue.main.async {
                    guard let self, self.generation == id else { return }
                    self.state = value
                    if !value.running { self.server = nil }
                }
            }
            server = next
            next.start()
        } catch { state = .failed(error.localizedDescription) }
    }
    func approve() { server?.approve() }
    func stop() {
        generation = UUID()
        server?.stop()
        server = nil
        state = .stopped
    }
    deinit { server?.stop() }
}

private typealias PortalViewState<T> = SwiftUI.State<T>
struct PhonePortalPanel: View {
    @ObservedObject var portal: HubPhonePortal
    let projects: [Project]
    var preferred: UUID? = nil
    @PortalViewState private var selected: UUID?
    @PortalViewState private var networks: [PhoneLAN] = []
    @PortalViewState private var ip = ""
    @PortalViewState private var showTitle = false
    @PortalViewState private var showTasks = false
    @PortalViewState private var acknowledgment = false
    var body: some View {
        let project = projects.first(where: { $0.id == selected })
        let network = networks.first(where: { $0.ip == ip })
        VStack(alignment: .leading, spacing: 15) {
            Label("Collega telefono", systemImage: "qrcode").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Text("Stessa rete Wi-Fi. Apri Fotocamera, inquadra il QR e continua nel browser: niente da installare.")
                .font(.callout).foregroundStyle(.secondary)
            switch portal.state {
            case .stopped, .failed:
                Picker("Progetto", selection: $selected) {
                    Text("Scegli un progetto…").tag(UUID?.none)
                    ForEach(projects) { Text($0.name).tag(Optional($0.id)) }
                }
                if networks.count > 1 {
                    Picker("Indirizzo del Mac", selection: $ip) { ForEach(networks.map(\.ip), id: \.self) { Text($0).tag($0) } }
                }
                if network == nil {
                    Label("Nessuna rete locale compatibile. Collega il Mac a una rete privata IPv4.", systemImage: "wifi.slash")
                    Button("Rileva di nuovo", action: findNetworks)
                }
                Toggle("Mostra il nome del progetto", isOn: $showTitle)
                Toggle("Mostra i titoli delle attività", isOn: $showTasks)
                Text("Di base mostro solo i conteggi. Note, chat, file e account non sono accessibili.").font(.caption).foregroundStyle(.secondary)
                Toggle("Uso una rete privata fidata: la pagina locale non è cifrata.", isOn: $acknowledgment)
                if case .failed(let reason) = portal.state {
                    Text(reason).foregroundStyle(.orange).font(.caption)
                }
                Button {
                    if let project, let network {
                        portal.start(lan: network, preview: .init(project: project, showTitle: showTitle, showTasks: showTasks))
                        acknowledgment = false
                    }
                } label: { Label("Genera QR", systemImage: "qrcode") }
                    .buttonStyle(.borderedProminent).disabled(project == nil || network == nil || !acknowledgment)
            case .starting:
                ProgressView("Sto aprendo l’accesso locale…")
            case .qr(let url):
                HStack(alignment: .center, spacing: 16) {
                    if let qr = qrFor(url.absoluteString) {
                        Image(nsImage: qr).interpolation(.none).resizable().frame(width: 188, height: 188).padding(10)
                            .background(.white, in: RoundedRectangle(cornerRadius: 10)).accessibilityLabel("QR di collegamento temporaneo")
                    }
                    Text("Scansiona il QR dal telefono e controlla che il numero coincida. Il QR è monouso e scade dopo 2 minuti.")
                        .font(.callout)
                }
            case .awaiting(let verification):
                Text("Controlla il numero su Safari prima di autorizzare.").font(.callout)
                Text(verification).font(.system(size: 34, weight: .semibold, design: .monospaced))
                Button("Conferma questo telefono") { portal.approve() }.buttonStyle(.borderedProminent)
            case .paired:
                Label("Telefono autorizzato per 10 minuti", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                Text("Sul telefono premi «Ho confermato sul Mac». Puoi revocare subito l’accesso qui.")
                    .foregroundStyle(.secondary)
            }
            if portal.state.running {
                Button("Interrompi accesso", role: .destructive) { portal.stop() }
            }
        }.onAppear {
            if selected == nil { selected = preferred ?? (projects.count == 1 ? projects.first?.id : nil) }
            findNetworks()
        }.onChange(of: preferred) { _, project in if let project { selected = project } }
    }
    private func findNetworks() {
        networks = PhoneLAN.available()
        if !networks.contains(where: { $0.ip == ip }) { ip = networks.first?.ip ?? "" }
    }
    private func qrFor(_ value: String) -> NSImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(value.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let raw = filter.outputImage else { return nil }
        let scaled = raw.transformed(by: CGAffineTransform(scaleX: 6, y: 6))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}
