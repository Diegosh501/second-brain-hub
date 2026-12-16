import SwiftUI
import EventKit
import Combine

struct HubPage: Identifiable, Codable {
    var id = UUID()
    var title = "Nuova pagina"
    var markdown = ""
}
struct HubEvent: Identifiable, Codable {
    var id = UUID()
    var title = ""
    var date = Date()
}
@MainActor final class MacCalendar: ObservableObject {
    struct Entry: Identifiable { let id: String; let title: String; let date: Date; let allDay: Bool }
    let store = EKEventStore()
    @Published var entries = [Entry]()
    @Published var permission = EKEventStore.authorizationStatus(for: .event)
    @Published var error: String?
    func refresh(_ day: Date) {
        permission = EKEventStore.authorizationStatus(for: .event)
        guard permission == .fullAccess else { entries = []; return }
        let cal = Calendar.current, start = cal.startOfDay(for: day)
        guard let end = cal.date(byAdding: .day, value: 1, to: start) else { entries = []; return }
        entries = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
            .sorted { $0.startDate < $1.startDate }.enumerated()
            .map { i, e in Entry(id: (e.eventIdentifier ?? "") + "-" + String(i), title: e.title ?? "Senza titolo", date: e.startDate, allDay: e.isAllDay) }
    }
    func connect(_ day: Date) async {
        do { _ = try await store.requestFullAccessToEvents(); error = nil }
        catch { self.error = "Accesso al Calendario non riuscito." }
        refresh(day)
    }
}
enum NativeShortcut: String, CaseIterable, Identifiable {
    case notes, reminders, messages, photos, shortcuts, calendar, mirroring
    var id: String { rawValue }
    var name: String {
        switch self {
        case .notes: "Note"
        case .reminders: "Promemoria"
        case .messages: "Messaggi"
        case .photos: "Foto"
        case .shortcuts: "Comandi Rapidi"
        case .calendar: "Calendario"
        case .mirroring: "Duplica iPhone"
        }
    }
    var icon: String {
        switch self {
        case .notes: "note.text"
        case .reminders: "checklist"
        case .messages: "message"
        case .photos: "photo.on.rectangle"
        case .shortcuts: "square.on.square"
        case .calendar: "calendar"
        case .mirroring: "iphone"
        }
    }
    var bundle: String {
        switch self {
        case .notes: "com.apple.Notes"
        case .reminders: "com.apple.reminders"
        case .messages: "com.apple.iChat"
        case .photos: "com.apple.Photos"
        case .shortcuts: "com.apple.shortcuts"
        case .calendar: "com.apple.iCal"
        case .mirroring: "com.apple.ScreenContinuity"
        }
    }
    var location: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) }
}
struct PhoneCorner: View {
    @StateObject private var state = PhoneState()
    var embedded = false
    var body: some View {
        if embedded { content }
        else { ScrollView { content } }
    }
    private var content: some View {
            VStack(alignment: .leading, spacing: 13) {
                Label("App Apple", systemImage: "iphone").font(.largeTitle.bold())
                Text("Collegamenti alle app Apple del Mac. Eventuali sincronizzazioni con iPhone sono gestite da Apple, non dall’Hub.").foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 165))], spacing: 10) {
                    ForEach(NativeShortcut.allCases.filter { $0 != .mirroring }) { app in
                        Button {
                            if !state.launch(app) { state.notice = app.name + " non è disponibile su questo Mac." }
                        } label: { Label(app.name, systemImage: app.icon).frame(maxWidth: .infinity, alignment: .leading).padding(10) }
                        .buttonStyle(.bordered)
                    }
                }
                GroupBox("Dal Hub al telefono") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Da una nota o pagina, usa Condividi per inviare testo con le opzioni del Mac. Puoi anche esportare un file Markdown.")
                        if NativeShortcut.mirroring.location != nil {
                            Button("Apri Duplica iPhone") {
                                if !state.launch(.mirroring) { state.notice = "Duplica iPhone non è disponibile su questo Mac." }
                            }
                        }
                        Link("Requisiti Apple per Duplica iPhone", destination: URL(string: "https://support.apple.com/it-it/120421")!)
                        Text("Questi collegamenti aprono app Apple. Per un’anteprima del progetto nel browser, usa il QR qui sopra.").font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(8)
                }
                if let notice = state.notice { Text(notice).foregroundStyle(.orange) }
            }.frame(maxWidth: 740, alignment: .leading).padding(24)
    }
}
@MainActor final class PhoneState: ObservableObject {
    @Published var notice: String?
    func launch(_ shortcut: NativeShortcut) -> Bool {
        guard let url = shortcut.location else { return false }
        let cfg = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.openApplication(at: url, configuration: cfg) { _, error in
            if error != nil { Task { @MainActor in self.notice = "Non sono riuscito ad aprire " + shortcut.name + "." } }
        }
        notice = nil; return true
    }
}

struct AgendaCard: View {
    @ObservedObject var model: MacCalendar
    @Binding var day: Date
    @Binding var items: [HubEvent]?
    let detailed: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            if detailed {
                Label("Agenda", systemImage: "calendar").font(.largeTitle.bold())
                Text("Gli appuntamenti del Hub sono locali. Il Calendario del Mac, se collegato, è consultato senza modificare gli eventi.").font(.callout).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Button { move(-7) } label: { Image(systemName: "chevron.left").accessibilityLabel("Settimana precedente") }
                Button("Oggi") { day = Date() }
                Button { move(7) } label: { Image(systemName: "chevron.right").accessibilityLabel("Settimana seguente") }
                Spacer()
                Text(day.formatted(.dateTime.month(.wide).year())).font(.subheadline.bold())
            }
            HStack(spacing: 4) {
                ForEach(week, id: \.self) { date in dateButton(date) }
            }
            Divider()
            HStack {
                Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.headline)
                Spacer()
                if detailed { Button("Aggiungi appuntamento") { state.prepare(for: day) } }
            }
            if localEvents.isEmpty && model.entries.isEmpty { Text("Nessun appuntamento visibile.").font(.callout).foregroundStyle(.secondary) }
            ForEach(localEvents.prefix(detailed ? Int.max : 3)) { item in
                HStack {
                    Label(item.title, systemImage: "circle.fill").font(.callout).lineLimit(1)
                    Spacer()
                    Text(item.date.formatted(.dateTime.hour().minute())).font(.caption).monospacedDigit()
                    if detailed {
                        Button { state.edit(item) } label: { Image(systemName: "pencil").accessibilityLabel("Modifica appuntamento") }.buttonStyle(.borderless)
                    }
                }
            }
            ForEach(model.entries.prefix(detailed ? Int.max : max(0, 3 - localEvents.count))) { item in
                HStack {
                    Label(item.title, systemImage: "calendar").font(.callout).lineLimit(1)
                    Spacer()
                    Text(item.allDay ? "Tutto il giorno" : item.date.formatted(.dateTime.hour().minute())).font(.caption).monospacedDigit()
                }
            }
            if detailed {
                Divider()
                if model.permission == .fullAccess {
                    Label("Calendario del Mac collegato", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.secondary)
                } else if model.permission == .notDetermined || model.permission == .writeOnly {
                    Button("Collega Calendario del Mac") { Task { await model.connect(day) } }
                    Text("macOS chiederà il permesso. Qui verranno mostrati solo gli eventi del giorno selezionato.").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Accesso non disponibile. Verifica Impostazioni di Sistema → Privacy e sicurezza → Calendari. L’agenda locale continua a funzionare.").font(.caption).foregroundStyle(.secondary)
                }
                if let error = model.error { Text(error).font(.caption).foregroundStyle(.orange) }
            }
        }
        .onAppear { model.refresh(day) }
        .onChange(of: day) { _, next in model.refresh(next) }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in model.refresh(day) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.refresh(day) }
        .sheet(item: $state.draft) { original in eventSheet(original) }
        .alert("Eliminare l’appuntamento locale?", isPresented: $state.confirmDelete) {
            Button("Annulla", role: .cancel) {}
            Button("Elimina", role: .destructive) {
                if let id = state.deleteID { items = (items ?? []).filter { $0.id != id } }
                state.deleteID = nil
            }
        }
    }
    @StateObject private var state = AgendaState()
    var week: [Date] {
        let c = Calendar.current
        let first = c.dateInterval(of: .weekOfYear, for: day)?.start ?? day
        return (0..<7).compactMap { c.date(byAdding: .day, value: $0, to: first) }
    }
    var localEvents: [HubEvent] { (items ?? []).filter { Calendar.current.isDate($0.date, inSameDayAs: day) }.sorted { $0.date < $1.date } }
    func move(_ step: Int) { if let next = Calendar.current.date(byAdding: .day, value: step, to: day) { day = next } }
    func dateButton(_ date: Date) -> some View {
        let selected = Calendar.current.isDate(date, inSameDayAs: day)
        return Button {
            day = date
        } label: {
            VStack(spacing: 3) {
                Text(date.formatted(.dateTime.weekday(.abbreviated))).font(.caption)
                Text(date.formatted(.dateTime.day())).font(.headline.monospacedDigit())
            }.frame(maxWidth: .infinity).padding(.vertical, 7)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .background(selected ? Color.indigo : Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain)
        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
    func eventSheet(_ original: HubEvent) -> some View {
        EventEditor(event: original, exists: (items ?? []).contains { $0.id == original.id }) { result in
            var events = items ?? []
            if let i = events.firstIndex(where: { $0.id == result.id }) { events[i] = result } else { events.append(result) }
            items = events; day = result.date; state.draft = nil
        } delete: {
            state.draft = nil
            state.deleteID = original.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { state.confirmDelete = true }
        } cancel: { state.draft = nil }
    }
}
@MainActor final class AgendaState: ObservableObject {
    @Published var draft: HubEvent?
    @Published var confirmDelete = false
    var deleteID: UUID?
    func edit(_ item: HubEvent) { draft = item }
    func prepare(for day: Date) { draft = HubEvent(date: Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day) }
}
struct EventEditor: View {
    @StateObject private var state: EditState
    let exists: Bool
    let save: (HubEvent) -> Void
    let delete: () -> Void
    let cancel: () -> Void
    init(event: HubEvent, exists: Bool, save: @escaping (HubEvent) -> Void, delete: @escaping () -> Void, cancel: @escaping () -> Void) {
        _state = StateObject(wrappedValue: EditState(event)); self.exists = exists; self.save = save; self.delete = delete; self.cancel = cancel
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Appuntamento locale").font(.title2.bold())
            TextField("Titolo", text: $state.event.title)
            DatePicker("Data e ora", selection: $state.event.date)
            HStack {
                if exists { Button("Elimina", role: .destructive, action: delete) }
                Spacer()
                Button("Annulla", action: cancel).keyboardShortcut(.cancelAction)
                Button("Salva") { save(state.event) }.keyboardShortcut(.defaultAction)
                    .disabled(state.event.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.padding(24).frame(width: 390)
    }
    @MainActor final class EditState: ObservableObject { @Published var event: HubEvent; init(_ event: HubEvent) { self.event = event } }
}

struct HubConnections: View {
    @ObservedObject var calendar: MacCalendar
    let day: Date
    let canClip: Bool
    let openAgenda: () -> Void
    let connect: (HubConnector, HubConnectorEditor.Mode) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Label("Connessioni", systemImage: "link.circle").font(.largeTitle.bold())
                Text("Collega la risorsa o importa il contenuto scelto. Brainly lavora sulla copia autorizzata, non entra nei tuoi account e non invia messaggi.").foregroundStyle(.secondary)
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(calendar.permission == .fullAccess ? "Lettura del Calendario del Mac autorizzata" : "Lettura del Calendario del Mac non attiva").fontWeight(.semibold)
                        Text("Per Google Calendar, aggiungi Google in Impostazioni di Sistema → Account Internet e abilita Calendario. L’Hub legge gli eventi visibili nel Calendario del Mac, senza modificarli.").font(.callout)
                        HStack {
                            if calendar.permission == .notDetermined {
                                Button("Consenti lettura") { Task { await calendar.connect(day) } }
                            } else if calendar.permission != .fullAccess {
                                Text("Controlla Privacy e Sicurezza → Calendari.").font(.caption).foregroundStyle(.secondary)
                            }
                            Button("Apri Agenda", action: openAgenda)
                        }
                        if let error = calendar.error { Text(error).font(.caption).foregroundStyle(.orange) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                } label: { Label("Calendario Google / Apple", systemImage: "calendar").font(.headline) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), alignment: .topLeading)], alignment: .leading, spacing: 10) {
                    ForEach(HubConnector.allCases) { source in
                        GroupBox {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(source.hint).font(.caption).foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, minHeight: 38, alignment: .topLeading)
                                HStack(alignment: .center, spacing: 7) {
                                    Link(destination: source.home) {
                                        Image(systemName: "arrow.up.right.square").accessibilityLabel("Apri " + source.rawValue)
                                    }.help("Apri " + source.rawValue)
                                    Button("Collega link") { connect(source, .link) }.disabled(!canClip)
                                    Button("Importa…") { connect(source, .source) }.disabled(!canClip)
                                }.controlSize(.small)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        } label: { Label(source.rawValue, systemImage: source.icon).font(.headline) }
                    }
                }
            }.frame(maxWidth: 760, alignment: .leading).padding(20).frame(maxWidth: .infinity, alignment: .topLeading)
        }.onAppear { calendar.refresh(day) }
    }
}
