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
    /// Falsk urskive (Perform): "activity", "orange", "modular", "music"
    @Published var face: String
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
        super.init()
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

    func setFace(_ f: String) {
        guard ["activity", "orange", "modular", "music"].contains(f) else { return }
        face = f
        defaults.set(f, forKey: "ur.face")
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
        DispatchQueue.main.async { self.apply(ctx) }
    }

    func session(_ session: WCSession, didReceiveApplicationContext ctx: [String: Any]) {
        DispatchQueue.main.async { self.apply(ctx) }
    }

    func session(_ session: WCSession, didReceiveMessage msg: [String: Any]) {
        DispatchQueue.main.async { self.apply(msg) }
    }

    private func apply(_ ctx: [String: Any]) {
        if let f = ctx["face"] as? String { setFace(f) }
        guard let r = ctx["room"] as? String, !r.isEmpty else { return }
        setRoom(r, relay: ctx["relay"] as? String)
    }
}

struct WatchView: View {
    @EnvironmentObject var m: WatchModel
    @State private var settings = false

    var body: some View {
        if m.performing {
            // Falsk urskive i hele skærmen. Hold fingeren 1 sek. hvor som helst = tilbage til appen.
            FaceView(face: m.face, peek: m.peek)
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
            Button { m.perform() } label: {
                Label("Perform", systemImage: "applewatch.watchface")
                    .frame(maxWidth: .infinity)
            }
            .tint(.orange)
        }
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .onLongPressGesture { settings = true }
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
            Picker("Urskive", selection: Binding(get: { m.face }, set: { m.setFace($0) })) {
                Text("Aktivitet").tag("activity")
                Text("Orange").tag("orange")
                Text("Modulær").tag("modular")
                Text("Musik").tag("music")
            }
            Text("Rummet sendes selv fra SecretKeys på iPhonen.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .onAppear { room = m.room }
    }
}
