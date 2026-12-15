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

    private(set) var relay: String
    private let poller = UrPoller()
    private var lastFinalAt = 0.0
    private let startedAt = UrPoller.nowMs()
    private var runtime: WKExtendedRuntimeSession?
    private let defaults = UserDefaults.standard

    override init() {
        room = defaults.string(forKey: "ur.room") ?? ""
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

    func becameActive() {
        restart()
        if !showing { startShowing() }
    }

    private func got(_ p: UrPeek) {
        if UrPeek.isNew(p, lastFinalAt: lastFinalAt, startedAt: startedAt) { buzz() }
        if p.finalAt > lastFinalAt { lastFinalAt = p.finalAt }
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
        guard let r = ctx["room"] as? String, !r.isEmpty else { return }
        setRoom(r, relay: ctx["relay"] as? String)
    }
}

struct WatchView: View {
    @EnvironmentObject var m: WatchModel
    @State private var settings = false

    var body: some View {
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
            Text(m.peek.final.isEmpty ? "—" : m.peek.final)
                .font(.system(size: 34, weight: .bold))
                .minimumScaleFactor(0.3)
                .lineLimit(4)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .onLongPressGesture { settings = true }
        .sheet(isPresented: $settings) { WatchSettings().environmentObject(m) }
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
            Text("Rummet sendes normalt fra SecretKeys Ur på iPhonen.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .onAppear { room = m.room }
    }
}
