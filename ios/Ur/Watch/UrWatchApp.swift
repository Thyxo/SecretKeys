import SwiftUI
import WatchKit
import WatchConnectivity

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
                .onChange(of: phase) { _, p in if p == .active { model.becameActive() } }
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
    /// Hvornår skiven blev valgt (s). Det nyeste valg gælder, uanset om det skete på uret eller i appen.
    private var faceAt: Double
    /// Valgt i appen, men designet er ikke kommet endnu: den gamle skive bliver stående så længe
    private var pendingFace: String?
    @Published var performing = false

    private(set) var relay: String
    private let poller = UrPoller()
    private var lastFinalAt = 0.0
    private let startedAt = UrPoller.nowMs()
    private var runtime: WKExtendedRuntimeSession?
    private let defaults = UserDefaults.standard

    override init() {
        room = defaults.string(forKey: "ur.room") ?? ""
        face = defaults.string(forKey: "ur.face") ?? "activity"
        relay = defaults.string(forKey: "ur.relay") ?? UrPoller.defaultRelay
        faceAt = defaults.double(forKey: "ur.faceAt")
        super.init()
        faces.cleanImages()
        WKInterfaceDevice.current().isBatteryMonitoringEnabled = true
        if !FaceID.isBuiltin(face), faces.design(face) == nil { face = "activity" }
        poller.onOnline = { [weak self] in self?.online = $0 }
        poller.onPeek = { [weak self] in self?.got($0) }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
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
        report()
    }

    private func show(_ f: String) {
        face = f
        defaults.set(f, forKey: "ur.face")
        defaults.set(faceAt, forKey: "ur.faceAt")
    }

    /// Meld til appen: skærmens mål, hvilke skiver uret har, og hvilken der er valgt
    private func report(live: Bool = true) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let r = reportContext
        try? WCSession.default.updateApplicationContext(r)
        if live, WCSession.default.isReachable { WCSession.default.sendMessage(r, replyHandler: nil) }
    }

    private var reportContext: [String: Any] {
        let b = WKInterfaceDevice.current().screenBounds.size
        var r = faces.report
        r["w"] = Double(b.width)
        r["h"] = Double(b.height)
        r["face"] = pendingFace ?? face
        r["faceAt"] = faceAt
        return r
    }

    private func install(_ data: Data) {
        guard let p = FacePack.read(data) else { return }
        faces.install(p)
        if pendingFace == p.design.id { pendingFace = nil; show(p.design.id) }
    }

    func perform() {
        performing = true
        if !showing { startShowing() }
    }

    func becameActive() {
        restart()
        if !showing { startShowing() }
    }

    private var lastCodeAt = 0.0
    private var lastSongSince = 0.0

    private func got(_ p: UrPeek) {
        if UrPeek.isNew(p, lastFinalAt: lastFinalAt, startedAt: startedAt) { buzz() }
        else if UrPeek.isNewCode(p, lastCodeAt: lastCodeAt, startedAt: startedAt) { buzz() }
        // Den nye sang høres nu: én lang vibration, så den kan skelnes fra tekst (to korte)
        if UrPeek.isNewSong(p, lastSongSince: lastSongSince, startedAt: startedAt) { WKInterfaceDevice.current().play(.success) }
        if p.songSince > lastSongSince { lastSongSince = p.songSince }
        if p.finalAt > lastFinalAt { lastFinalAt = p.finalAt }
        if p.codeAt > lastCodeAt { lastCodeAt = p.codeAt }
        if p != peek { peek = p }
    }

    /// To tydelige vibrationer: kan mærkes, selvom armen er nede
    private func buzz() {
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

extension WatchModel: WCSessionDelegate {
    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let ctx = session.receivedApplicationContext
        DispatchQueue.main.async { self.apply(ctx); self.report() }
    }

    func session(_ session: WCSession, didReceiveApplicationContext ctx: [String: Any]) {
        DispatchQueue.main.async { self.apply(ctx); self.report() }
    }

    func session(_ session: WCSession, didReceiveMessage msg: [String: Any]) {
        DispatchQueue.main.async { self.apply(msg); self.report() }
    }

    /// Et lille design (uden nye billeder) kommer som besked og ses med det samme. Svaret siger, hvad uret nu har.
    func session(_ session: WCSession, didReceiveMessage msg: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        DispatchQueue.main.async {
            if let d = msg["pack"] as? Data { self.install(d) } else { self.apply(msg) }
            replyHandler(self.reportContext)
            self.report(live: false)
        }
    }

    /// Et design med billeder kommer som fil. Filen slettes, når denne funktion er færdig, så den læses med det samme.
    func session(_ session: WCSession, didReceive file: WCSessionFile) {
        guard let d = try? Data(contentsOf: file.fileURL) else { return }
        DispatchQueue.main.async { self.install(d); self.report() }
    }

    private func apply(_ ctx: [String: Any]) {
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
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let b = Double(WKInterfaceDevice.current().batteryLevel)
            FaceView(face: m.face, design: faces.design(m.face),
                     input: FaceInput(peek: m.peek, date: ctx.date, battery: b < 0 ? 1 : b), size: size)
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
                Button { picking = true } label: { Image(systemName: "applewatch.watchface") }
                    .frame(width: 46)
                    .accessibilityLabel("Vælg urskive")
            }
        }
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .onLongPressGesture { settings = true }
        .sheet(isPresented: $picking) { NavigationStack { FacePicker(faces: m.faces).environmentObject(m) } }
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
            NavigationLink("Urskive") { FacePicker(faces: m.faces).environmentObject(m) }
            Text("Rummet sendes selv fra SecretKeys på iPhonen.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .onAppear { room = m.room }
    }
}
