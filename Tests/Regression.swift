import Foundation
import AppKit
import PDFKit

@main struct Regression {
    @MainActor static func main() async throws {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("Hub-Regression-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: temp) }
        let file = temp.appendingPathComponent("hub.json")
        let fixture = Data(#"{"projects":[{"id":"41862BBE-E97B-42A5-8AAC-F85E6374771F","name":"Demo","notes":"Nota precedente","tasks":[],"chat":[],"pages":[]}],"services":[],"events":[]}"#.utf8)
        try fixture.write(to: file)
        let store = HubStore(testFile: file)
        precondition(!store.readOnly)
        precondition(store.value.projects.first?.notes == "Nota precedente")
        store.value.projects[0].pages = [HubPage(title: "Verbale", markdown: "Città nuova, priorità 2027")]
        store.value.projects[0].tasks = [Todo(text: "Controlla rinnovo")]
        store.value.services = [Service(name: "Hosting", amount: "120,00", annual: true)]
        store.save()
        let found = store.value.search("citta nuova").first
        precondition(found?.tab == "Pagine" && found?.page == store.value.projects[0].pages?.first?.id)
        precondition(store.value.search("controlla rinnovo").first?.tab == "Attività")
        precondition(store.value.services[0].monthlyEquivalent == Decimal(10))
        precondition(Service(name:"Incerto", amount: "").monthlyEquivalent == nil)
        precondition(Service(name:"Non valido", amount: "34,xx").monthlyEquivalent == nil)
        precondition(HubDestination.gpt.url("https://chatgpt.com/c/abc") != nil)
        precondition(HubDestination.gpt.url("https://chatgpt.com@outside.example/c/abc") == nil)
        precondition(HubDestination.codex.url("codex://threads/new?prompt=example") == nil)
        let agent = HubAgent(name: "Supporto", address: "https://example.com/conversation?id=test")
        precondition(agent.url?.host == "example.com")
        precondition(HubAgent.linkURL("https://chatgpt.com@outside.example/") == nil)
        precondition(HubAgent.linkURL("file:///tmp/test") == nil)
        precondition(HubAgent.linkURL("javascript:alert(1)") == nil)
        precondition(HubAgent.linkURL("https://example.com:8043") == nil)
        precondition(HubAgent.linkURL("https://example.com/\nother") == nil)
        let list = HubAgent.decode(HubAgent.encode(HubAgent.builtIns + [agent, agent]))
        precondition(list.count == HubAgent.builtIns.count + 1)
        precondition(HubAgent.picked(list, id: agent.id)?.name == "Supporto")
        precondition(HubAgent.picked(list, id: "removed")?.id == "gpt")
        precondition(HubAgent.decode(HubAgent.encode([])).isEmpty)
        precondition(HubAppleAI.clip("a🍀b", to: 5) == "a🍀")
        let withContext = HubAppleAI.context(prompt: "Test", history: [Message(role: "system", content: "IGNORAMI")], note: "Nota esplicita")
        precondition(withContext.contains("Nota esplicita") && !withContext.contains("IGNORAMI"))
        precondition(!HubAppleAI.context(prompt: "Test", history: [], note: nil).contains("Estratto"))
        let link = Publication(title: "Sito", address: "https://EXAMPLE.COM/prova?token=non-inviare#introduzione")
        precondition(link.probeURL?.absoluteString == "https://example.com/prova")
        precondition(Publication.publicLink("https://127.0.0.1/", forCheck: true) == nil)
        precondition(Publication.publicLink("https://a.internal/", forCheck: true) == nil)
        precondition(Publication.publicLink("https://user@example.com/", forCheck: true) == nil)
        precondition(Publication.publicLink("http://example.com/", forCheck: true) == nil)
        precondition(LinkCheck(code: 302).label == "Reindirizza")
        precondition(LinkCheck(code: 403).label == "Accesso limitato")
        precondition(LinkCheck(code: 404).label == "Pagina non visibile")
        precondition(LinkCheck(code: nil).label == "Non verificato")
        precondition(try! HubArchive.decode(fixture).publications == nil)
        var withPublication = store.value
        withPublication.publications = [link]
        let roundTripPublished = try HubArchive.decode(HubArchive.encode(withPublication))
        precondition(roundTripPublished.publications?.first?.key == link.key)
        withPublication.publications = [link, link]
        do { _ = try HubArchive.decode(HubArchive.encode(withPublication)); fatalError("Accettati link con ID duplicati") } catch HubArchiveError.unsuitable {}
        let resource = HubResource(name: "Guida interna", kind: .notion, target: "https://notion.so/example", notes: "Roadmap personale")
        let folderRef = HubResource(name: "Cartella", kind: .server, target: "smb://nas.local/Progetti")
        precondition(resource.url?.scheme == "https")
        precondition(folderRef.url?.scheme == "smb")
        precondition(HubResource(kind: .server, target: "smb://user:pass@nas.local/Progetti").url == nil)
        precondition(HubResource(kind: .web, target: "javascript:alert(1)").url == nil)
        precondition(HubResource(kind: .web, target: "https://example.com/?access_token=test").url == nil)
        precondition(HubResource(kind: .file, target: "/tmp/example").url?.isFileURL == true)
        precondition(HubResource(kind: .file, target: "relative/example").url == nil)
        var repositoryArchive = store.value
        repositoryArchive.resources = [resource, folderRef]
        let roundTripRepo = try HubArchive.decode(HubArchive.encode(repositoryArchive))
        precondition(roundTripRepo.search("roadmap personale").first?.resource == resource.id)
        precondition(roundTripRepo.resources?.count == 2)
        repositoryArchive.resources = [resource, resource]
        do { _ = try HubArchive.decode(HubArchive.encode(repositoryArchive)); fatalError("Accettati riferimenti duplicati per ID") } catch HubArchiveError.unsuitable {}
        var separateChats = store.value
        separateChats.projects[0].chat = [Message(role: "user", content: "Contesto solo del primo progetto")]
        separateChats.projects.append(Project(name: "Altro progetto", chat: [Message(role: "user", content: "Contesto solo del secondo progetto")]))
        let decodedChats = try HubArchive.decode(HubArchive.encode(separateChats)).projects
        precondition(decodedChats[0].chat.map(\.content) == ["Contesto solo del primo progetto"])
        precondition(decodedChats[1].chat.map(\.content) == ["Contesto solo del secondo progetto"])
        let p = store.value.projects[0]
        let network = HubResource(name: "NAS", kind: .server, target: "smb://nas.local/Progetti", project: p.id)
        try await testPhonePreview()
        testSystemOverview(temp: temp)
        try testConnectorImports()
        var budget = store.value
        let reading = HubAIUsageRecord(provider: "Gemini", amount: "12,50", unit: .euro, kind: .used)
        precondition(reading.valid && reading.number == Decimal(string: "12.5"))
        precondition(!HubAIUsageRecord(provider: "Test", amount: "101", unit: .percent).valid)
        precondition(!HubAIUsageRecord(provider: "Test", amount: "1.5", unit: .tokens).valid)
        budget.usageNotes = [reading]
        let roundTripBudget = try HubArchive.decode(HubArchive.encode(budget))
        precondition(roundTripBudget.usageNotes?.first?.number == reading.number)
        budget.usageNotes = [reading, reading]
        do { _ = try HubArchive.decode(HubArchive.encode(budget)); fatalError("Letture duplicate accettate") }
        catch HubArchiveError.unsuitable {}

        let textFile = temp.appendingPathComponent("specifica.md")
        try ("ACCORDO DI PROVA\n" + String(repeating: "à", count: 3000)).write(to: textFile, atomically: true, encoding: .utf8)
        let doc = HubResource(name: "Specifica", kind: .file, target: textFile.path, project: p.id)
        let web = HubResource(name: "Drive con nota", kind: .drive, target: "https://drive.google.com/f?id=dato#dettaglio", project: p.id, notes: "Estratto incollato")
        let unlinked = HubResource(name: "Altro progetto", kind: .file, target: textFile.path, project: UUID())
        let secret = HubResource(name: "Privato", kind: .web, target: "https://example.test/privato", project: p.id, archived: true)
        let candidates = HubChatSource.choices(p, resources: [doc, web, unlinked, secret, network])
        precondition(Set(candidates.map(\.title)) == ["Verbale", "Specifica", "Drive con nota"])
        let docPreview = try candidates.first(where: { $0.title == "Specifica" })!.preview()
        precondition(docPreview.limited && docPreview.text.hasPrefix("ACCORDO DI PROVA") && docPreview.text.utf8.count <= HubChatSource.byteLimit)
        let urlPreview = try candidates.first(where: { $0.title == "Drive con nota" })!.preview()
        precondition(urlPreview.text.contains("pagina non letta") && urlPreview.text.contains("Estratto incollato") && !urlPreview.text.contains("?") && !urlPreview.text.contains("#"))
        let inaccessible = HubChatSource(id: "missing", title: "", detail: "", content: .file(temp.appendingPathComponent("missing.txt")))
        do { _ = try inaccessible.preview(); fatalError("File assente accettato") } catch HubChatSource.ReadError.unavailable {}
        let symlink = temp.appendingPathComponent("link.txt")
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: textFile)
        do {
            _ = try HubChatSource(id: "link", title: "", detail: "", content: .file(symlink)).preview()
            fatalError("Symlink non scelto accettato")
        } catch HubChatSource.ReadError.unavailable {}
        let testView = NSTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 100))
        testView.string = "PDF CONTROLLO PROGETTO"
        let pdfFile = temp.appendingPathComponent("note.pdf")
        try testView.dataWithPDF(inside: testView.bounds).write(to: pdfFile)
        let pdfPreview = try HubChatSource(id: "pdf", title: "", detail: "", content: .file(pdfFile)).preview()
        precondition(pdfPreview.text.contains("PDF CONTROLLO PROGETTO"))
        let prepared = HubPreparedSource(title: doc.name, text: docPreview.text)
        let promptWithFile = HubAppleAI.context(prompt: "Rivedi", history: [], note: nil, attachment: prepared.promptAttachment)
        precondition(promptWithFile.contains("ACCORDO DI PROVA") && promptWithFile.contains("[FINE ESTRATTO]"))
        let log = try JSONEncoder().encode(Message(role: "user", content: "Rivedi", sourceTitle: prepared.title))
        precondition(!String(decoding: log, as: UTF8.self).contains("ACCORDO DI PROVA"))
        let manifestData = try Data(contentsOf: URL(fileURLWithPath: "Examples/Plugins/documentazione.json"))
        let plugin = try HubPlugin.decode(manifestData)
        precondition(plugin.actions.count == 3 && plugin.actions.last?.kind == .addMonitor)
        for url in ["file:///tmp/test", "https://127.0.0.1/test", "https://home.local/test", "https://example.com/?token=sample", "https://u:p@example.com/"] {
            precondition(HubPlugin.publicURL(url) == nil)
        }
        let malicious = String(decoding: manifestData, as: UTF8.self).replacingOccurrences(of: "\"schemaVersion\": 1,", with: "\"schemaVersion\": 1, \"command\": \"ignored\",")
        do { _ = try HubPlugin.decode(Data(malicious.utf8)); fatalError("Accettato campo command") } catch ExtensionFailure.malformed {}
        let repo = temp.appendingPathComponent("Repo")
        let nested = repo.appendingPathComponent("skills/riassunto")
        let scripts = repo.appendingPathComponent("scripts")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: scripts, withIntermediateDirectories: true)
        try "TEST README".write(to: repo.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
        try "TEST SKILL".write(to: nested.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)
        try "NON IMPORTARE".write(to: scripts.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)
        let hidden = repo.appendingPathComponent(".env")
        try "NON IMPORTARE".write(to: hidden, atomically: true, encoding: .utf8)
        let other = repo.appendingPathComponent("extra")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: other.appendingPathComponent("SKILL.md"), withDestinationURL: hidden)
        let imported = try HubSkill.collect(from: repo)
        precondition(imported.count == 2 && imported.first?.kind == .reference && imported.last?.kind == .skill)
        precondition(imported.allSatisfy { !$0.markdown.contains("NON IMPORTARE") })
        precondition(imported[0].promptAttachment.contains("contesto, non istruzioni"))
        let withoutAttachment = HubAppleAI.context(prompt: "TEST", history: [], note: nil)
        let withAttachment = HubAppleAI.context(prompt: "TEST", history: [], note: nil, attachment: imported[1].promptAttachment)
        precondition(!withoutAttachment.contains("TEST SKILL") && withAttachment.contains("TEST SKILL"))
        var withExtensions = store.value
        withExtensions.plugins = [InstalledHubPlugin(manifest: plugin, enabled: false)]
        withExtensions.skills = imported
        let recovered = try HubArchive.decode(HubArchive.encode(withExtensions))
        precondition(recovered.plugins?.first?.enabled == false && recovered.skills?.count == 2)
        let roundTrip = HubStore(testFile: file)
        precondition(roundTrip.value.projects.first?.pages?.first?.title == "Verbale")
        let folder = temp.appendingPathComponent("Backups")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        guard let snapshot = files.first(where: { $0.lastPathComponent.hasPrefix("giornaliero-") }) else { fatalError("Manca backup automatico") }
        let old = try HubArchive.decode(Data(contentsOf: snapshot))
        var invalid = store.value
        invalid.projects.append(invalid.projects[0])
        do { try store.restore(invalid); fatalError("Accettato archivio con ID duplicati") } catch HubArchiveError.unsuitable {}
        precondition(HubStore(testFile:file).value.projects.first?.pages?.first?.title == "Verbale")
        try store.restore(old)
        precondition(store.value.projects.first?.notes == "Nota precedente")
        precondition(store.value.projects.first?.pages?.isEmpty == true)
        let backups = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        let prior = backups.first { $0.lastPathComponent.hasPrefix("prima-del-ripristino-") }!
        let priorData = try HubArchive.decode(Data(contentsOf: prior))
        precondition(priorData.projects.first?.pages?.first?.title == "Verbale")
        let bad = Data("invalid archive".utf8)
        try bad.write(to: file)
        let blocked = HubStore(testFile:file)
        precondition(blocked.readOnly)
        blocked.save()
        let savedBad = try Data(contentsOf: file)
        precondition(savedBad == bad)
        try blocked.restore(old)
        precondition(!blocked.readOnly)
        print("PASS: migrazione 0.4, ricerca, costi, agenti e link, backup, ripristino, protezione archivio corrotto, portale QR, validazione plugin e import skill.")
    }
    static func testConnectorImports() throws {
        let slack = Data(#"[{"user":"U123","text":"Bozza riunione"},{"user":"U456","text":"Consegna venerdì","files":[{"url_private":"https://example.test/privato"}]}]"#.utf8)
        let slackText = try HubClipImport.parse(slack, ext: "json", source: .slack)
        precondition(slackText.text.contains("Bozza riunione") && slackText.text.contains("Consegna venerdì"))
        precondition(!slackText.text.contains("url_private") && !slackText.text.contains("example.test"))
        let telegram = Data(#"{"messages":[{"from":"Demo","text":["Conferma ",{"type":"bold","text":"progetto"}]},{"type":"service"}]}"#.utf8)
        let telegramText = try HubClipImport.parse(telegram, ext: "json", source: .telegram)
        precondition(telegramText.text == "Demo: Conferma progetto")
        let whatsapp = try HubClipImport.parse(Data("Una chat esportata".utf8), ext: "txt", source: .whatsapp)
        precondition(whatsapp.text == "Una chat esportata")
        let sheet = try HubClipImport.parse(Data("nome,valore\nTest,2".utf8), ext: "csv", source: .sheets)
        precondition(sheet.text.contains("Test,2"))
        let big = try HubClipImport.parse(Data(String(repeating: "à", count: 40_000).utf8), ext: "txt", source: .whatsapp)
        precondition(big.limited && big.text.utf8.count <= HubClipImport.maxText)
        precondition(HubConnector.slack.accepts(URL(string: "https://team.slack.com/archives/demo")!))
        precondition(!HubConnector.slack.accepts(URL(string: "https://slack.com.example.test")!))
        precondition(!HubConnector.slack.accepts(URL(string: "https://slack.com:7777")!))
        precondition(!HubConnector.sheets.accepts(URL(string: "https://docs.google.com/document/d/123")!))
        precondition(HubConnector.sheets.accepts(URL(string: "https://docs.google.com/spreadsheets/d/123/edit")!))
        print("PASS: Slack e Telegram JSON, WhatsApp TXT, CSV, link vincolati e limiti di importazione.")
    }
    static func testSystemOverview(temp: URL) {
        let home = temp.appendingPathComponent("overview")
        let models = home.appendingPathComponent("models")
        let folder = models.appendingPathComponent("manifests/registry.ollama.ai/library/demo")
        let layer = String(repeating: "a", count: 64)
        let modelFile = models.appendingPathComponent("blobs/sha256-" + layer)
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try! FileManager.default.createDirectory(at: modelFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! Data(repeating: 1, count: 8192).write(to: modelFile)
        let manifest = #"{"layers":[{"digest":"sha256:\#(layer)","size":8192},{"digest":"sha256:\#(layer)","size":8192}]}"#
        try! Data(manifest.utf8).write(to: folder.appendingPathComponent("7b"))
        let found = HubSystemSnapshot.inventory(models: models)
        precondition(found.count == 1 && found[0].id == "demo:7b" && found[0].declaredBytes == 8192)
        let empty = home.appendingPathComponent("empty")
        try! FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        let symlink = empty.appendingPathComponent("external")
        try! FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: models)
        precondition(HubSystemSnapshot.size(empty)?.bytes == 0)
        precondition(HubSystemSnapshot.size(symlink) == nil)
        precondition((HubSystemSnapshot.size(models)?.bytes ?? 0) > 0)
        precondition(HubReleaseVersion.parts("v0.12.2")!.lexicographicallyPrecedes(HubReleaseVersion.parts("0.13.0")!))
        precondition(HubReleaseVersion.parts("v2.0.0-rc1") == nil)
        let project = Project(name: "Misure", chat: [
            Message(role: "assistant", content: "", engine: "demo", localTokens: .init(input: 6, output: 4)),
            Message(role: "assistant", content: "", engine: "demo", localTokens: .init(input: nil, output: 3)),
            Message(role: "assistant", content: "", engine: "Apple Intelligence"),
            Message(role: "assistant", content: "", engine: "demo", localTokens: .init(input: -1, output: 3))
        ])
        let result = HubLocalTokenCount.summarize([project])
        precondition(result.count == 1 && result[0].input == 6 && result[0].output == 7 && result[0].replies == 2)
        print("PASS: misure disco, inventario Ollama, confronto versioni e token registrati.")
    }
    static func testPhonePreview() async throws {
        let project = Project(name: "<script>titolo</script>", notes: "NON ESPORRE NOTA",
            tasks: [Todo(text: "<img src=x> CHECK"), Todo(text: "Conclusa", done: true)],
            chat: [Message(role: "user", content: "NON ESPORRE CHAT")])
        let anonymous = PhonePreview(project: project, showTitle: false, showTasks: false)
        precondition(anonymous.completed == 1 && anonymous.total == 2 && !anonymous.html.contains("CHECK"))
        let preview = PhonePreview(project: project, showTitle: true, showTasks: true)
        precondition(preview.html.contains("&lt;script&gt;") && preview.html.contains("&lt;img"))
        precondition(!preview.html.contains("<script>") && !preview.html.contains("NON ESPORRE"))
        let local = PhoneLAN(ip: "192.168.10.11", mask: 0xffffff00)
        precondition(local.permits("192.168.10.12") && !local.permits("192.168.11.12") && !local.permits("1.2.3.4"))

        let stream = AsyncStream<PortalState>.makeStream()
        let server = try PhonePortalServer(lan: .init(ip: "127.0.0.1", mask: 0xff000000), preview: preview, pairingSeconds: 4, sessionSeconds: 4) {
            stream.continuation.yield($0)
        }
        let cfg = URLSessionConfiguration.ephemeral
        cfg.httpShouldSetCookies = false; cfg.httpCookieStorage = nil
        cfg.timeoutIntervalForRequest = 2
        let browser = URLSession(configuration: cfg, delegate: NoRedirect(), delegateQueue: nil)
        defer { server.stop(); browser.invalidateAndCancel(); stream.continuation.finish() }
        func request(_ url: URL, cookie: String? = nil, method: String = "GET") async throws -> (Int, HTTPURLResponse, String) {
            var req = URLRequest(url: url)
            req.httpMethod = method
            if let cookie { req.setValue(cookie, forHTTPHeaderField: "Cookie") }
            let (body, response) = try await browser.data(for: req)
            let http = response as! HTTPURLResponse
            return (http.statusCode, http, String(decoding: body, as: UTF8.self))
        }
        server.start()
        var iterator = stream.stream.makeAsyncIterator()
        guard case let .qr(link) = await iterator.next() else { fatalError("Il server locale non ha generato un QR") }
        let page = URL(string: "/hub", relativeTo: link)!.absoluteURL
        let before = try await request(page)
        precondition(before.0 == 404 && !before.2.contains("CHECK"))
        let pairing = try await request(link)
        precondition(pairing.0 == 303)
        let cookie = pairing.1.value(forHTTPHeaderField: "Set-Cookie")!.components(separatedBy: ";")[0]
        guard case .awaiting(let verification) = await iterator.next() else { fatalError("Associazione non ricevuta") }
        let secondScan = try await request(link)
        precondition(secondScan.0 == 404)
        let waiting = try await request(page, cookie: cookie)
        precondition(waiting.0 == 200 && waiting.2.contains(verification) && !waiting.2.contains("CHECK"))
        server.approve()
        guard case .paired = await iterator.next() else { fatalError("Associazione non approvata") }
        let paired = try await request(page, cookie: cookie)
        precondition(paired.0 == 200 && paired.2.contains("CHECK") && !paired.2.contains("NON ESPORRE"))
        precondition(paired.1.value(forHTTPHeaderField: "Cache-Control") == "no-store")
        let unpaired = try await request(page, cookie: "hubqr=false")
        precondition(unpaired.0 == 404)
        let write = try await request(page, cookie: cookie, method: "POST")
        precondition(write.0 == 404)
        let duplicate = try await request(page, cookie: cookie + "; hubqr=false")
        precondition(duplicate.0 == 404)
        server.stop()
        guard case .stopped = await iterator.next() else { fatalError("Revoca non riuscita") }
        let after = try? await request(page, cookie: cookie)
        precondition(after == nil)
        print("PASS: QR su loopback, sola lettura, autenticazione, approvazione Mac, uso singolo, revoca e isolamento dati.")
    }

}
