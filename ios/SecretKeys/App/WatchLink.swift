import Foundation
import WatchConnectivity

/// Den direkte forbindelse til SecretKeys på uret.
///
/// Uret spørger, og appen svarer (`onPull`). Den anden vej er kun et prik, så uret spørger med det samme.
/// Stol aldrig på `isWatchAppInstalled`: er ur-appen lagt direkte på uret (SideStore, WatchBridge), siger iOS nej,
/// selvom den er der, og nægter så at sende noget af sted.
final class WatchLink: NSObject, ObservableObject, WCSessionDelegate {
    @Published private(set) var paired = false
    @Published private(set) var installed = false
    @Published private(set) var reachable = false

    /// Urets melding (FaceReport)
    var onReport: (([String: Any]) -> Void)?
    /// Uret spørger: svar med rum, valgt skive og evt. en bid af en skive
    var onPull: (([String: Any]) -> [String: Any])?
    /// Forbindelsen er kommet eller ændret
    var onChange: (() -> Void)?

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Tjek igen (knappen): forbind igen, og læs urets sidste melding
    func recheck() {
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        if s.activationState != .activated { s.activate() }
        refresh(s)
    }

    /// Fortæl uret, at der er noget nyt
    func poke(_ ctx: [String: Any]) {
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        guard s.activationState == .activated else { return }
        try? s.updateApplicationContext(ctx)
        if s.isReachable {
            var m = ctx
            m["poke"] = true
            s.sendMessage(m, replyHandler: nil, errorHandler: { _ in })
        }
    }

    private func refresh(_ s: WCSession) {
        let ctx = s.receivedApplicationContext
        let on = s.activationState == .activated
        let state = (s.isPaired, s.isWatchAppInstalled, s.isReachable)
        DispatchQueue.main.async {
            if on { (self.paired, self.installed, self.reachable) = state }
            if !ctx.isEmpty { self.onReport?(ctx) }
            self.onChange?()
        }
    }

    func session(_ s: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) { refresh(s) }
    func sessionDidBecomeInactive(_ s: WCSession) {}
    func sessionDidDeactivate(_ s: WCSession) { s.activate() }
    func sessionWatchStateDidChange(_ s: WCSession) { refresh(s) }
    func sessionReachabilityDidChange(_ s: WCSession) { refresh(s) }

    func session(_ s: WCSession, didReceiveApplicationContext ctx: [String: Any]) {
        DispatchQueue.main.async { self.onReport?(ctx) }
    }

    func session(_ s: WCSession, didReceiveMessage msg: [String: Any]) {
        DispatchQueue.main.async { self.onReport?(msg) }
    }

    func session(_ s: WCSession, didReceiveMessage msg: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        DispatchQueue.main.async { replyHandler(self.onPull?(msg) ?? [:]) }
    }
}
