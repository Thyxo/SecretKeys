import Foundation
import WatchConnectivity

/// Forbindelsen til SecretKeys på uret: rum og relæ, hvilken urskive der er valgt, og egne urskiver.
/// Uret melder tilbage, hvor stor skærmen er, og hvilke skiver det har. Uden ur eller uden ur-app sker der intet.
final class WatchLink: NSObject, ObservableObject, WCSessionDelegate {
    @Published var paired = false
    @Published var installed = false
    /// Antal skiver på vej
    @Published var sending = 0

    /// Urets melding: {have, images, w, h, face, faceAt}
    var onReport: (([String: Any]) -> Void)?

    private var pending: [String: Any]?
    private var active = false
    /// Sendt som besked, men ikke besvaret endnu (id → rev)
    private var inFlight: [String: Double] = [:]

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Rum, relæ og valgt skive. Gemmes i iOS' "application context", så uret får det, også når ur-appen er lukket.
    func send(_ ctx: [String: Any]) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { pending = ctx; return }
        let s = WCSession.default
        guard s.isPaired, s.isWatchAppInstalled else { pending = ctx; return }
        // iOS sender ikke en context, der er magen til den sidste: tidspunktet gør den ny
        var c = ctx
        c["at"] = Date().timeIntervalSince1970
        do {
            try s.updateApplicationContext(c)
            if s.isReachable { s.sendMessage(c, replyHandler: nil) }
            pending = nil
        } catch {
            pending = ctx
        }
    }

    /// Send en skive. Er ur-appen åben og skiven lille, vises den med det samme. Ellers som fil, der kommer frem, når uret kan.
    /// Svarer false, hvis der ikke er et ur at sende til.
    @discardableResult
    func send(_ p: FacePack) -> Bool {
        guard WCSession.isSupported() else { return false }
        let s = WCSession.default
        guard s.activationState == .activated, s.isPaired, s.isWatchAppInstalled, let data = p.data() else { return false }
        let id = p.design.id, rev = p.design.rev
        // En ældre udgave af samme skive, der stadig venter, er spild. Den samme udgave skal ikke sendes to gange.
        for t in s.outstandingFileTransfers where t.file.metadata?["id"] as? String == id {
            if t.file.metadata?["rev"] as? Double == rev { return true }
            t.cancel()
        }
        if inFlight[id] == rev { return true }
        if s.isReachable, data.count < 50_000 {          // en besked må højst fylde 64 KB
            inFlight[id] = rev
            count()
            s.sendMessage(["pack": data], replyHandler: { [weak self] r in
                DispatchQueue.main.async { self?.landed(id, rev); self?.onReport?(r) }
            }, errorHandler: { [weak self] _ in
                DispatchQueue.main.async { self?.landed(id, rev); self?.transfer(data, id: id, rev: rev) }
            })
        } else {
            transfer(data, id: id, rev: rev)
        }
        return true
    }

    private func landed(_ id: String, _ rev: Double) {
        if inFlight[id] == rev { inFlight[id] = nil }
        count()
    }

    private func transfer(_ data: Data, id: String, rev: Double) {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("face-\(id)-\(Int64(rev)).json")
        guard (try? data.write(to: u, options: .atomic)) != nil else { return }
        WCSession.default.transferFile(u, metadata: ["id": id, "rev": rev])
        count()
    }

    private func count() { sending = inFlight.count + WCSession.default.outstandingFileTransfers.count }

    private func refresh(_ s: WCSession) {
        let ctx = s.receivedApplicationContext
        DispatchQueue.main.async {
            self.paired = s.isPaired
            self.installed = s.isWatchAppInstalled
            self.count()
            if let p = self.pending { self.send(p) }
            // Den sidste melding gælder, også fra før appen blev åbnet
            if !self.active, s.activationState == .activated, !ctx.isEmpty { self.onReport?(ctx) }
            self.active = s.activationState == .activated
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

    func session(_ s: WCSession, didFinish t: WCSessionFileTransfer, error: Error?) {
        try? FileManager.default.removeItem(at: t.file.fileURL)
        // listen over filer på vej er først opdateret bagefter
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.count() }
    }
}
