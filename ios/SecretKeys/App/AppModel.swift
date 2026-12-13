import SwiftUI
import UIKit

/// Appens tilstand: indstillinger (deles med tastaturet), status-tjek og Peek-modtager.
@MainActor
final class AppModel: ObservableObject {
    enum Check { case unknown, checking, ok, bad }

    struct Peeked: Identifiable {
        let id = UUID()
        let at: Date
        let text: String
        let real: String
        let cursor: Bool
    }

    @Published var cfg: KeysConfig
    @Published var syncCode = ""
    @Published var relayStatus: KeysRelay.Status = .off
    @Published var liveText = ""
    @Published var history: [Peeked] = []

    // Klar-tjek
    @Published var relayCheck: Check = .unknown
    @Published var seenAt: Double?
    @Published var testResult = ""
    @Published var sendResult = ""
    @Published var notifyResult = ""

    private let relay = KeysRelay()
    private let started = RelayCodec.nowMs()
    private var lastFinalAt: Double = 0
    private var listening = false
    private var listenKey = ""
    private let haptic = UINotificationFeedbackGenerator()

    init() {
        let c = Store.load()
        cfg = c
        syncCode = c.syncCode
        if !c.hasRoom {
            // Første start: et tilfældigt, svært gætteligt rum
            cfg.room = "keys-" + RelayCodec.newID()
            persist()
        }
        if !cfg.hasTopic {
            cfg.ntfyTopic = "sk-" + RelayCodec.newID() + RelayCodec.newID()
            persist()
        }
        // KeysRelay kalder altid på main-køen
        relay.onStatus = { [weak self] s in MainActor.assumeIsolated { self?.relayStatus = s } }
        relay.onState = { [weak self] st in MainActor.assumeIsolated { self?.onState(st) } }
    }

    private var roomKey: String { cfg.relay + "|" + cfg.roomClean }

    /// Gem (kaldes ved hver ændring i indstillingerne). Forbindelsen genstartes kun, hvis relæ eller rum ændres.
    func persist() {
        let saved = Store.save(cfg)
        syncCode = saved.syncCode
        if listening && roomKey != listenKey { listen() }
    }

    static var keyboardAdded: Bool {
        let list = UserDefaults.standard.object(forKey: "AppleKeyboards") as? [String] ?? []
        return list.contains { $0.hasPrefix("dk.thyxo.secretkeys") }
    }

    static var groupShared: Bool { Store.hasSharedGroup }

    static var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return "\(v) (\(b))"
    }

    // MARK: Klar-tjek

    /// Spørger relæet: svarer det, og har tastaturet meldt sig i rummet?
    func checkStatus() {
        relayCheck = .checking
        relay.configure(relay: cfg.relay, room: cfg.room)
        relay.fetchState { [weak self] st in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.relayCheck = st == nil ? .bad : .ok
                if let st { self.seenAt = RelayCodec.seenAt(st) }
            }
        }
    }

    /// Status for tastaturet: nil = ukendt
    var keyboardInRoom: (ok: Bool?, detail: String) {
        let now = RelayCodec.nowMs()
        if let r = Store.keyboardReport, !r.full, r.at > (seenAt ?? 0) {
            return (false, "Fuld adgang er slået fra")
        }
        if let s = seenAt { return (true, "Set " + RelayCodec.ago(s, now: now)) }
        if relayCheck == .bad { return (nil, "Kan ikke tjekkes uden relæ") }
        return (false, "Åbn tastaturet i et felt")
    }

    /// Skriver et testfelt i rummet og læser det igen (relæ + rum, uden at røre Peek eller Bio)
    func testRelay() {
        testResult = "Tester …"
        let id = RelayCodec.newID()
        let t0 = Date()
        relay.configure(relay: cfg.relay, room: cfg.room)
        relay.send(["keysTest": ["id": id, "at": RelayCodec.nowMs()] as [String: Any]]) { [weak self] ok in
            MainActor.assumeIsolated {
                guard let self else { return }
                guard ok else { self.testResult = "✗ Intet svar fra relæet"; self.relayCheck = .bad; return }
                self.relay.fetchState { st in
                    MainActor.assumeIsolated {
                        let got = ((st?["keysTest"] as? [String: Any])?["id"] as? String) == id
                        let s = String(format: "%.1f", Date().timeIntervalSince(t0)).replacingOccurrences(of: ".", with: ",")
                        self.testResult = got ? "✓ Relæet virker (\(s) s)" : "✗ Relæet svarede forkert"
                        self.relayCheck = got ? .ok : .bad
                        if let st { self.seenAt = RelayCodec.seenAt(st) }
                        self.haptic.notificationOccurred(got ? .success : .error)
                    }
                }
            }
        }
    }

    /// Send en test-notifikation (ntfy) til dit emne
    func testNotify() {
        notifyResult = "Sender …"
        KeysRelay.notify(cfg, text: "Test fra SecretKeys") { [weak self] ok in
            MainActor.assumeIsolated {
                self?.notifyResult = ok ? "✓ Sendt. Kom den frem?" : "✗ Ikke sendt. Tjek emne og net."
            }
        }
    }

    // MARK: Peek-modtager

    func listen() {
        listening = true
        listenKey = roomKey
        relay.configure(relay: cfg.relay, room: cfg.room)
        relay.listen()
    }

    func stopListening() {
        listening = false
        listenKey = ""
        relay.stop()
        relayStatus = .off
    }

    private func onState(_ st: [String: Any]) {
        if let s = RelayCodec.seenAt(st) { seenAt = s }
        if let k = st["keys"] as? [String: Any] {
            let text = k["text"] as? String ?? ""
            let at = RelayCodec.num(k["at"]) ?? 0
            let done = k["done"] as? Bool ?? false
            if at > started { liveText = done ? "" : text }
            if done, at > started, at != lastFinalAt, !text.isEmpty {
                lastFinalAt = at
                history.insert(Peeked(at: Date(), text: text, real: k["real"] as? String ?? "", cursor: k["cursor"] != nil), at: 0)
                if history.count > 30 { history.removeLast() }
                haptic.notificationOccurred(.success)
            }
        } else if let g = st["googleLive"] as? [String: Any], (RelayCodec.num(g["at"]) ?? 0) > started {
            liveText = g["q"] as? String ?? ""
        }
    }

    /// Nulstil Peek: lokal historik og rummets tekst (rører ikke indstillingerne)
    func resetPeek() {
        history.removeAll()
        liveText = ""
        relay.configure(relay: cfg.relay, room: cfg.room)
        relay.send(["keys": NSNull(), "googleLive": NSNull(), "keysCmd": NSNull()])
    }

    // MARK: Send til tastaturet

    /// Send en kommando til tastaturet på den anden telefon (felt `keysCmd`)
    func send(_ kind: String, _ text: String = "") {
        let label: String
        var cmd: [String: Any] = ["id": RelayCodec.newID(), "at": RelayCodec.nowMs()]
        switch kind {
        case "arm": cmd["arm"] = true; label = "Force til"
        case "disarm": cmd["arm"] = false; label = "Force fra"
        case "force": cmd[kind] = text; label = "Force: \(text)"
        case "ghost": cmd[kind] = text; label = "Spøgelse: \(text)"
        default: cmd[kind] = text; label = "Indsæt: \(text)"
        }
        sendResult = "Sender …"
        relay.configure(relay: cfg.relay, room: cfg.room)
        relay.send(["keysCmd": cmd]) { [weak self] ok in
            MainActor.assumeIsolated { self?.sendResult = ok ? "✓ Sendt · \(label)" : "✗ Ikke sendt · tjek net" }
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// Binding til et hemmeligt greb (BarGesture → GestureAction)
    func gestureBinding(_ g: BarGesture) -> Binding<GestureAction> {
        Binding(get: { self.cfg.action(for: g) },
                set: { self.cfg.gestures[g.rawValue] = $0.rawValue })
    }

    func resetGestures() {
        cfg.gestures = Dictionary(uniqueKeysWithValues: GestureAction.defaults.map { ($0.key.rawValue, $0.value.rawValue) })
    }
}
