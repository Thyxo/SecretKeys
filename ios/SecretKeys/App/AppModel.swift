import SwiftUI
import UIKit

/// Appens tilstand: indstillinger (deles med tastaturet), synk-kode og Peek-modtager.
@MainActor
final class AppModel: ObservableObject {
    @Published var cfg: KeysConfig
    @Published var syncCode = ""
    @Published var relayStatus: KeysRelay.Status = .off
    @Published var liveText = ""
    @Published var history: [(at: Date, text: String, real: String, cursor: Bool)] = []
    @Published var lastTest: Date?
    @Published var lastAck = ""

    private let relay = KeysRelay()
    private let started = RelayCodec.nowMs()
    private var lastFinalAt: Double = 0
    private var listening = false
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

    /// Gem (kaldes ved hver ændring i indstillingerne)
    func persist() {
        let saved = Store.save(cfg)
        syncCode = saved.syncCode
        if listening { listen() }
    }

    static var keyboardAdded: Bool {
        let list = UserDefaults.standard.object(forKey: "AppleKeyboards") as? [String] ?? []
        return list.contains { $0.hasPrefix("dk.thyxo.secretkeys") }
    }

    static var groupShared: Bool { Store.hasSharedGroup }

    // MARK: Peek-modtager

    func listen() {
        listening = true
        relay.configure(relay: cfg.relay, room: cfg.room)
        relay.listen()
    }

    func stopListening() {
        listening = false
        relay.stop()
        relayStatus = .off
    }

    private func onState(_ st: [String: Any]) {
        if let k = st["keys"] as? [String: Any] {
            let text = k["text"] as? String ?? ""
            let at = RelayCodec.num(k["at"]) ?? 0
            let done = k["done"] as? Bool ?? false
            if at > started || !liveText.isEmpty { liveText = text }
            if done, at > started, at != lastFinalAt, !text.isEmpty {
                lastFinalAt = at
                history.insert((Date(), text, k["real"] as? String ?? "", k["cursor"] != nil), at: 0)
                if history.count > 30 { history.removeLast() }
                haptic.notificationOccurred(.success)
            }
        } else if let g = st["googleLive"] as? [String: Any], (RelayCodec.num(g["at"]) ?? 0) > started {
            liveText = g["q"] as? String ?? ""
        }
        if let a = st["injectAck"] as? [String: Any], let id = a["id"] as? String { lastAck = id }
    }

    /// Send en kommando til tastaturet på den anden telefon (felt `keysCmd`)
    func send(_ kind: String, _ text: String = "") {
        relay.configure(relay: cfg.relay, room: cfg.room)
        var cmd: [String: Any] = ["id": RelayCodec.newID(), "at": RelayCodec.nowMs()]
        switch kind {
        case "arm": cmd["arm"] = true
        case "disarm": cmd["arm"] = false
        default: cmd[kind] = text
        }
        relay.send(["keysCmd": cmd])
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// Send en test-besked til rummet. Står Peek-fanen (eller Peek-appen) åben, dukker den op dér.
    func testRelay() {
        relay.configure(relay: cfg.relay, room: cfg.room)
        relay.send(RelayCodec.cursorPatch("Test fra SecretKeys-appen", now: RelayCodec.nowMs()))
        lastTest = Date()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    @Published var notifyResult = ""

    /// Send en test-notifikation (ntfy) til dit emne
    func testNotify() {
        notifyResult = "Sender …"
        KeysRelay.notify(cfg, text: "Test fra SecretKeys ✓") { [weak self] ok in
            MainActor.assumeIsolated {
                self?.notifyResult = ok ? "Sendt. Kom den frem på den anden telefon?" : "Fejlede. Tjek emne, server og internet."
            }
        }
    }

    /// Binding til et hemmeligt greb (BarGesture → GestureAction)
    func gestureBinding(_ g: BarGesture) -> Binding<GestureAction> {
        Binding(get: { self.cfg.action(for: g) },
                set: { self.cfg.gestures[g.rawValue] = $0.rawValue })
    }

    func clearRoom() {
        relay.configure(relay: cfg.relay, room: cfg.room)
        relay.send(["keys": NSNull(), "googleLive": NSNull(), "keysCmd": NSNull()])
        liveText = ""
    }
}
