import SwiftUI
import WatchKit

/// SecretKeys på uret: viser tilskuerens tekst stort og vibrerer, når de er færdige.
/// Henter selv fra relæet, så det virker, også når iPhonen er låst op (notifikationer gør ikke).
@main
struct UrWatchApp: App {
    @StateObject private var model = WatchModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            WatchView()
                .environmentObject(model)
                .onChange(of: phase) { _, p in if p == .active { model.becameActive() } else if p == .background { model.wentToBackground() } }
        }
    }
}

final class WatchModel: NSObject, ObservableObject {
    @Published var peek = UrPeek()
    @Published var online = false
    @Published var room: String
    @Published var showing = false      // skærmen holdes i gang (op til 1 time ad gangen)
    /// Falsk urskive (Perform): en indbygget (FaceID.builtin) eller id'et på et eget design
    @Published var face: String
    let faces = WatchFaces()
    let sync = WatchSync()
    /// Tidspunktet for den sidste besked fra appen: en ældre, der kommer ad en anden vej, må ikke rulle noget tilbage
    private var contextAt: Double
    /// Hvornår skiven blev valgt (s). Det nyeste valg gælder, uanset om det skete på uret eller i appen.
    private var faceAt: Double
    /// Valgt i appen, men designet er ikke kommet endnu: den gamle skive bliver stående så længe
    private var pendingFace: String?
    @Published var performing = false { didSet {
        sync.performing = performing
        if performing != oldValue { clockStart = UrPoller.nowMs(); clockOverride = nil; rolling = false }
    } }
    // ClockPlus på egne skiver: hvornår Perform begyndte, rul til rigtig tid, og tilskuerens klokkeslæt
    private(set) var clockStart = 0.0
    @Published private(set) var clockOverride: ClockAnchor?
    @Published private(set) var rolling = false
    @Published private(set) var clockTyped: ClockTyped?

    private(set) var relay: String
    private let poller = UrPoller()
    private var lastFinalAt = 0.0
    private let startedAt = UrPoller.nowMs()
    private var runtime: WKExtendedRuntimeSession?
    private let defaults = UserDefaults.standard

    /// Åbn urskiven med det samme, når appen åbnes
    @Published var startInFace: Bool { didSet { defaults.set(startInFace, forKey: "ur.startInFace") } }
    /// Vibrationer ved ny tekst, kode og sang
    @Published var haptics: Bool { didSet { defaults.set(haptics, forKey: "ur.haptics") } }
    private var clearedAt: Double
    private var justOpened = true

    override init() {
        startInFace = defaults.bool(forKey: "ur.startInFace")
        haptics = defaults.object(forKey: "ur.haptics") as? Bool ?? true
        clearedAt = defaults.double(forKey: "ur.clearedAt")
        room = defaults.string(forKey: "ur.room") ?? ""
        face = defaults.string(forKey: "ur.face") ?? "activity"
        relay = defaults.string(forKey: "ur.relay") ?? UrPoller.defaultRelay
        faceAt = defaults.double(forKey: "ur.faceAt")
        contextAt = defaults.double(forKey: "ur.contextAt")
        super.init()
        faces.cleanImages()
        WKInterfaceDevice.current().isBatteryMonitoringEnabled = true
        if !FaceID.isBuiltin(face), faces.design(face) == nil { face = "activity" }
        poller.onOnline = { [weak self] in self?.online = $0 }
        poller.onPeek = { [weak self] in self?.got($0) }
        sync.report = { [weak self] in self?.report ?? FaceReport() }
        sync.relay = { [weak self] in self?.relay ?? UrPoller.defaultRelay }
        sync.onContext = { [weak self] in self?.apply($0) }
        sync.onPack = { [weak self] in self?.install($0) }
        restart()
    }

    func setRoom(_ r: String, relay newRelay: String? = nil) {
        let clean = KeysConfig.clean(r)
        let rel = (newRelay?.isEmpty == false) ? newRelay! : relay
        guard clean != room || rel != relay else { return }
        room = clean
        relay = rel
        defaults.set(room, forKey: "ur.room")
        defaults.set(relay, forKey: "ur.relay")
        restart()
    }

    func restart() { poller.start(relay: relay, room: room) }

    /// Valgt på uret
    func setFace(_ f: String) {
        faceAt = Date().timeIntervalSince1970
        pendingFace = nil
        show(f)
        sync.tell()
    }

    private func show(_ f: String) {
        if f != face { clockTyped = nil; nameTried = "" }        // en anden skive kan have en anden kilde
        face = f
        defaults.set(f, forKey: "ur.face")
        defaults.set(faceAt, forKey: "ur.faceAt")
    }

    /// Skærmens mål, hvilke skiver uret har, og hvilken der er valgt
    private var report: FaceReport {
        let b = WKInterfaceDevice.current().screenBounds.size
        var r = FaceReport()
        r.have = faces.have
        r.images = faces.savedImages
        r.w = Double(b.width)
        r.h = Double(b.height)
        r.face = pendingFace ?? face
        r.faceAt = faceAt
        return r
    }

    private func install(_ data: Data) {
        guard let p = FacePack.read(data) else { return }
        faces.install(p)
        if p.design.id == face { clockTyped = nil; nameTried = "" }
        if pendingFace == p.design.id { pendingFace = nil; show(p.design.id) }
    }

    func perform() {
        performing = true
        if !showing { startShowing() }
    }

    func becameActive() {
        restart()
        sync.start()
        // Kun når appen lige er åbnet, ikke hver gang armen løftes
        if startInFace && justOpened { performing = true }
        justOpened = false
        if !showing { startShowing() }
    }

    func wentToBackground() {
        justOpened = true
        sync.stop()
    }

    private var lastCodeAt = 0.0
    private var lastSongSince = 0.0

    private func got(_ p: UrPeek) {
        if UrPeek.isNew(p, lastFinalAt: lastFinalAt, startedAt: startedAt) { buzz() }
        else if UrPeek.isNewCode(p, lastCodeAt: lastCodeAt, startedAt: startedAt) { buzz() }
        // Den nye sang høres nu: én lang vibration, så den kan skelnes fra tekst (to korte)
        if UrPeek.isNewSong(p, lastSongSince: lastSongSince, startedAt: startedAt), haptics { WKInterfaceDevice.current().play(.success) }
        if p.songSince > lastSongSince { lastSongSince = p.songSince }
        if p.finalAt > lastFinalAt { lastFinalAt = p.finalAt }
        if p.codeAt > lastCodeAt { lastCodeAt = p.codeAt }
        var shown = p.cleared(before: clearedAt)
        if shown.fullName.isEmpty { shown.take(name) }
        if shown != peek { peek = shown }
        findName()
        findClock()
        followRoll(p.lockClock)
    }

    /// Navnet, uret selv har slået op, og teksten, det sidst blev prøvet med
    private var name: PersonGuess?
    private var nameTried = ""
    private var nameTask: Task<Void, Never>?

    /// Viser skiven peeket "Fuldt navn", slår uret selv op (telefonens app kan være lukket).
    /// Har Peek på telefonen allerede lagt et navn i rummet, gælder det.
    private func findName() {
        let text = peek.final
        guard !text.isEmpty, peek.fullName.isEmpty, text != nameTried, PersonSearch.couldBeName(text),
              let d = faces.design(face), d.uses("person") else { return }
        nameTried = text
        nameTask?.cancel()
        nameTask = Task { @MainActor [weak self] in
            for _ in 0..<2 {        // uret kan være ved at vågne: prøv én gang til
                guard let found = try? await PersonSearch.live.find(text) else {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    if Task.isCancelled { return }
                    continue
                }
                guard let self, !Task.isCancelled else { return }
                self.name = PersonGuess(q: text, found: found, now: UrPoller.nowMs())
                if self.peek.fullName.isEmpty { self.peek.take(self.name) }
                return
            }
        }
    }

    /// Ruller klokken på telefonen, skal skiven tegnes lige så tit
    private func followRoll(_ a: ClockAnchor?) {
        guard let a, a.behavior == "roll", !rolling, performing, let d = faces.design(face), d.usesClock, d.clock.kind == "lock" else { return }
        let left = (a.t0 + a.dur - UrPoller.nowMs()) / 1000
        guard left > 0, left < 60 else { return }
        rolling = true
        DispatchQueue.main.asyncAfter(deadline: .now() + left + 0.15) { self.rolling = false }
    }

    /// Det nyeste klokkeslæt fra tilskueren. Huskes, selvom de skriver noget andet bagefter.
    private func findClock() {
        guard let d = faces.design(face), d.usesClock, d.clock.kind == "typed" else { return }
        if let t = ClockTyped.find(peek, source: d.clock.source), t.at > (clockTyped?.at ?? 0) { clockTyped = t }
    }

    func faceInput(_ date: Date, battery: Double) -> FaceInput {
        var i = FaceInput(peek: peek, date: date, battery: battery)
        i.clockStart = clockStart
        i.clockOverride = clockOverride
        i.clockTyped = clockTyped
        return i
    }

    /// Dobbelttryk på skiven: klokken tæller synligt hen til den rigtige tid
    func rollClock() {
        guard performing, let d = faces.design(face), d.usesClock else { return }
        var i = faceInput(Date(), battery: 1)
        i.clock = d.clock
        var r = i.run
        guard r.rollBack(UrPoller.nowMs()) else { return }
        clockOverride = r.override
        rolling = true
        DispatchQueue.main.asyncAfter(deadline: .now() + d.clock.rollSecs + 0.15) { self.rolling = false }
    }

    /// Fjern den gamle tekst før næste tilskuer (kun på uret, rummet røres ikke)
    func clear() {
        clearedAt = UrPoller.nowMs()
        defaults.set(clearedAt, forKey: "ur.clearedAt")
        clockTyped = nil
        nameTried = ""
        peek = peek.cleared(before: clearedAt)
        WKInterfaceDevice.current().play(.click)
    }

    var hasPeek: Bool { !(peek.live + peek.final + peek.codeShown).isEmpty }

    /// To tydelige vibrationer: kan mærkes, selvom armen er nede
    private func buzz() {
        guard haptics else { return }
        WKInterfaceDevice.current().play(.notification)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { WKInterfaceDevice.current().play(.notification) }
    }

    // MARK: Hold appen i gang under showet (WKExtendedRuntimeSession, type "mindfulness" = op til 1 time)

    func startShowing() {
        guard runtime == nil else { return }
        let s = WKExtendedRuntimeSession()
        s.delegate = self
        runtime = s
        s.start()
    }

    func stopShowing() {
        runtime?.invalidate()
        runtime = nil
        showing = false
    }

    func toggleShowing() { showing ? stopShowing() : startShowing() }
}

extension WatchModel: WKExtendedRuntimeSessionDelegate {
    func extendedRuntimeSessionDidStart(_ s: WKExtendedRuntimeSession) {
        DispatchQueue.main.async { self.showing = true }
    }

    func extendedRuntimeSessionWillExpire(_ s: WKExtendedRuntimeSession) {
        // Timen er ved at være gået: et lille tik, så du ved det
        WKInterfaceDevice.current().play(.click)
    }

    func extendedRuntimeSession(_ s: WKExtendedRuntimeSession, didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason, error: Error?) {
        DispatchQueue.main.async {
            if self.runtime === s { self.runtime = nil }
            self.showing = false
        }
    }
}

extension WatchModel {
    /// Fra appen: rum, relæ, valgt skive og listen over skiver
    private func apply(_ ctx: [String: Any]) {
        let at = ctx["at"] as? Double ?? 0
        guard at > contextAt else { return }
        contextAt = at
        defaults.set(at, forKey: "ur.contextAt")
        if let ids = ctx["designs"] as? [String] {
            faces.keep(ids)
            if !FaceID.isBuiltin(face), faces.design(face) == nil { face = "activity" }
        }
        // Appens valg gælder kun, hvis det er nyere end valget på uret
        if let f = ctx["face"] as? String, let at = ctx["faceAt"] as? Double, at > faceAt {
            faceAt = at
            if FaceID.isBuiltin(f) || faces.design(f) != nil { pendingFace = nil; show(f) } else { pendingFace = f }
        }
        guard let r = ctx["room"] as? String, !r.isEmpty else { return }
        setRoom(r, relay: ctx["relay"] as? String)
    }
}

/// Den valgte skive i hele skærmen (også under systemets ur)
struct PerformFace: View {
    @EnvironmentObject var m: WatchModel
    @ObservedObject var faces: WatchFaces

    var body: some View {
        let size = WKInterfaceDevice.current().screenBounds.size
        TimelineView(.periodic(from: .now, by: m.rolling ? 0.1 : 1)) { ctx in
            let b = Double(WKInterfaceDevice.current().batteryLevel)
            FaceView(face: m.face, design: faces.design(m.face),
                     input: m.faceInput(ctx.date, battery: b < 0 ? 1 : b), size: size)
        }
        .frame(width: size.width, height: size.height)
        .background(Color.black)
        .ignoresSafeArea()
    }
}

struct WatchView: View {
    @EnvironmentObject var m: WatchModel
    @State private var settings = false
    @State private var picking = false

    var body: some View {
        if m.performing {
            // Falsk urskive i hele skærmen. Hold fingeren 1 sek. hvor som helst = tilbage til appen.
            PerformFace(faces: m.faces)
                .overlay {
                    Color.black.opacity(0.001)
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { m.rollClock() }
                        .onLongPressGesture(minimumDuration: 1) {
                            WKInterfaceDevice.current().play(.click)
                            m.performing = false
                        }
                }
                .ignoresSafeArea()
                ._statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
        } else {
            main
        }
    }

    private var main: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle().fill(m.online ? Color.green : Color.red).frame(width: 6, height: 6)
                Text(m.room.isEmpty ? "Intet rum" : m.room).font(.caption2).foregroundStyle(.secondary)
                Spacer()
                if m.showing { Image(systemName: "eye.fill").font(.caption2).foregroundStyle(.orange) }
            }
            if !m.peek.live.isEmpty {
                Text("✎ " + m.peek.live)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .lineLimit(2)
            }
            if !m.peek.codeShown.isEmpty {
                Text("🔒 " + m.peek.codeShown + (m.peek.codeLive.isEmpty && !m.peek.codeText.isEmpty && m.peek.codeText != m.peek.code ? " · " + m.peek.codeText : ""))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.orange)
                    .lineLimit(2)
            }
            Text(m.peek.final.isEmpty ? "—" : m.peek.final)
                .font(.system(size: 34, weight: .bold))
                .minimumScaleFactor(0.3)
                .lineLimit(4)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !m.peek.person.isEmpty {
                Text(m.peek.person + "?")
                    .font(.headline)
                    .foregroundStyle(.orange)
                    .minimumScaleFactor(0.7)
                    .lineLimit(2)
            }
            if !m.peek.song.isEmpty {
                Text((m.peek.songPlaying ? "♪ " : "❚❚ ") + m.peek.song + (m.peek.artist.isEmpty ? "" : " – " + m.peek.artist))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(m.peek.songTyped ? .green : .secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                Button { m.perform() } label: {
                    Text("Perform").lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                }
                .tint(.orange)
                if m.hasPeek {
                    Button { m.clear() } label: { Image(systemName: "xmark") }
                        .frame(width: 40)
                        .accessibilityLabel("Ryd teksten")
                }
                Button { picking = true } label: { Image(systemName: "applewatch.watchface") }
                    .frame(width: 46)
                    .accessibilityLabel("Vælg urskive")
            }
        }
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .onLongPressGesture { settings = true }
        .sheet(isPresented: $picking) { NavigationStack { FacePicker(faces: m.faces, sync: m.sync).environmentObject(m) } }
        .sheet(isPresented: $settings) { NavigationStack { WatchSettings().environmentObject(m) } }
    }
}

/// Hold fingeren på skærmen: rum og "hold skærmen i gang"
struct WatchSettings: View {
    @EnvironmentObject var m: WatchModel
    @State private var room = ""

    var body: some View {
        Form {
            TextField("Rum", text: $room)
                .textInputAutocapitalization(.never)
                .onSubmit { m.setRoom(room) }
            Toggle("Hold i gang", isOn: Binding(get: { m.showing }, set: { _ in m.toggleShowing() }))
            Toggle("Vibrér ved ny tekst", isOn: $m.haptics)
            Toggle("Start i urskiven", isOn: $m.startInFace)
            NavigationLink("Urskive") { FacePicker(faces: m.faces, sync: m.sync).environmentObject(m) }
            Section { SyncRow(sync: m.sync) }
            Text("Rum og skiver kommer selv fra SecretKeys på iPhonen, mens appen er åben.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .onAppear { room = m.room }
    }
}
