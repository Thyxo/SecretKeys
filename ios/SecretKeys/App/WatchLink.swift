import Foundation
import WatchConnectivity

/// Sender rum og relæ til SecretKeys på uret (ur-appen ligger inde i appen, når den er installeret med WatchBridge).
/// Uden ur eller uden ur-app sker der intet.
final class WatchLink: NSObject, ObservableObject, WCSessionDelegate {
    @Published var paired = false
    @Published var installed = false
    @Published var sent = false

    private var pending: [String: Any]?

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Send rummet. Gemmes i iOS' "application context", så uret får det, også når ur-appen er lukket.
    func send(relay: String, room: String, face: String = "activity") {
        let clean = KeysConfig.roomOrDefault(room)
        let ctx: [String: Any] = ["room": clean, "relay": relay, "face": face, "at": Date().timeIntervalSince1970]
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { pending = ctx; return }
        push(ctx)
    }

    private func push(_ ctx: [String: Any]) {
        let s = WCSession.default
        guard s.isPaired, s.isWatchAppInstalled else { pending = ctx; return }
        do {
            try s.updateApplicationContext(ctx)
            if s.isReachable { s.sendMessage(ctx, replyHandler: nil) }
            pending = nil
            DispatchQueue.main.async { self.sent = true }
        } catch {
            pending = ctx
        }
    }

    private func refresh(_ s: WCSession) {
        DispatchQueue.main.async {
            self.paired = s.isPaired
            self.installed = s.isWatchAppInstalled
            if let p = self.pending { self.push(p) }
        }
    }

    func session(_ s: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) { refresh(s) }
    func sessionDidBecomeInactive(_ s: WCSession) {}
    func sessionDidDeactivate(_ s: WCSession) { s.activate() }
    func sessionWatchStateDidChange(_ s: WCSession) { refresh(s) }
    func sessionReachabilityDidChange(_ s: WCSession) { refresh(s) }
}
