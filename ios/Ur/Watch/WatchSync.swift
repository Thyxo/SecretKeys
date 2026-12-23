import Foundation
import WatchConnectivity

/// Henter rum, valgt skive og egne urskiver fra appen, mens ur-appen er åben.
/// Først direkte fra iPhonen. Svarer den ikke, læses det private rum i relæet (FacePipe).
final class WatchSync: NSObject, ObservableObject, WCSessionDelegate {
    enum State: Equatable { case idle, asking, loading, ok, noPhone }

    @Published private(set) var state = State.idle
    @Published private(set) var lastOK: Date?

    /// Alt kaldes på main
    var report: () -> FaceReport = { FaceReport() }
    var relay: () -> String = { UrPoller.defaultRelay }
    var onContext: (([String: Any]) -> Void)?
    var onPack: ((Data) -> Void)?
    var performing = false

    private let secret: String
    private var pipe: FacePipe?
    private var assembler = FaceAssembler()
    private var timer: Timer?
    private var nextAt = Date.distantPast
    private var askedAt: Date?
    private var ticket = 0
    private var live = false
    private var piping = false
    private var pipeWritten: FaceReport?
    private var directOK = Date.distantPast
    private let defaults = UserDefaults.standard

    override init() {
        secret = defaults.string(forKey: "ur.secret") ?? FacePipe.newSecret()
        super.init()
        defaults.set(secret, forKey: "ur.secret")
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Kører, mens ur-appen er åben
    func start() {
        now()
        guard timer == nil else { return }
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() { timer?.invalidate(); timer = nil }

    /// Spørg med det samme (knappen, eller iPhonen prikkede)
    func now() {
        nextAt = .distantPast
        tick()
    }

    private var full: FaceReport {
        var r = report()
        r.at = Date().timeIntervalSince1970
        r.secret = secret
        r.version = FaceReport.current
        return r
    }

    /// Fortæl appen, hvad uret har, og hvilken skive der er valgt
    func tell() {
        let s = WCSession.default
        if WCSession.isSupported(), s.activationState == .activated {
            let d = full.dict
            try? s.updateApplicationContext(d)
            if s.isReachable { s.sendMessage(d, replyHandler: nil, errorHandler: { _ in }) }
        }
        pipeWritten = nil
        now()
    }

    private func tick() {
        // Et svar, der aldrig kom
        if let a = askedAt, Date().timeIntervalSince(a) > 10 { askedAt = nil; ticket += 1; failed() }
        guard askedAt == nil, !piping, Date() >= nextAt else { return }
        ask()
    }

    private func later() {
        // Under Perform spørges der sjældnere for batteriets skyld, medmindre der rettes i designeren lige nu
        nextAt = Date().addingTimeInterval(live ? 1 : performing ? 10 : 4)
    }

    // MARK: Direkte

    private func ask() {
        let s = WCSession.default
        guard WCSession.isSupported(), s.activationState == .activated, s.isReachable else { failed(); return }
        askedAt = Date()
        ticket += 1
        let t = ticket
        if state != .loading, state != .ok { state = .asking }
        var m = full.dict
        if let r = assembler.resume { m["want"] = ["id": r.id, "rev": r.rev, "i": r.index] as [String: Any] }
        s.sendMessage(m, replyHandler: { [weak self] r in
            DispatchQueue.main.async {
                guard let self, self.ticket == t else { return }
                self.askedAt = nil
                self.answered(r)
            }
        }, errorHandler: { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.ticket == t else { return }
                self.askedAt = nil
                self.failed()
            }
        })
    }

    private func answered(_ r: [String: Any]) {
        guard !r.isEmpty else { failed(); return }      // en ældre app på iPhonen svarer tomt
        directOK = Date()
        live = r["live"] as? Bool ?? false
        onContext?(r)
        if let d = r["part"] as? [String: Any], let p = FacePart(d) {
            state = .loading
            if let whole = assembler.add(p) { onPack?(whole) }
            // Næste bid eller næste skive. Lille pause, så en skive, der ikke kan læses, ikke giver en tæt løkke.
            nextAt = Date().addingTimeInterval(assembler.resume == nil ? 0.5 : 0)
            tick()
        } else {
            done()
        }
    }

    private func done() {
        lastOK = Date()
        state = .ok
        later()
    }

    // MARK: Gennem relæet

    private func failed() {
        let r = relay()
        if pipe?.relay != r { pipe = FacePipe(relay: r, secret: secret) }
        guard let pipe else { state = .noPhone; later(); return }
        piping = true
        Task { @MainActor [weak self] in
            await self?.readPipe(pipe)
            self?.piping = false
            self?.later()
        }
    }

    @MainActor private func readPipe(_ p: FacePipe) async {
        guard let f = await p.get()?["m"], let m = try? JSONDecoder().decode(FaceManifest.self, from: f.data) else {
            if Date().timeIntervalSince(directOK) > 15 { state = .noPhone }
            return
        }
        live = m.live && Date().timeIntervalSince1970 - m.at < 600
        onContext?(m.context)
        for k in m.packs where (report().have[k.id] ?? 0) < k.rev && m.designs.contains(k.id) {
            state = .loading
            if let d = await load(k, p) { onPack?(d) }
        }
        // Skriv kun svaret, når noget er ændret, eller appen har lagt noget nyt
        var now = report()
        now.at = m.at
        if pipeWritten != now {
            var r = full
            r.secret = nil
            if let d = try? JSONEncoder().encode(r), await p.post(field: "w", at: (r.at * 1000).rounded(), d) { pipeWritten = now }
        }
        done()
    }

    private func load(_ k: FaceManifest.Pack, _ p: FacePipe) async -> Data? {
        var all = Data()
        var room: [String: (at: Double, data: Data)] = [:]
        for i in 0..<k.count {
            if i % FaceSync.perRoom == 0 { room = await p.get(FaceSync.roomSuffix(k.id, i)) ?? [:] }
            // Er en bid fra en anden udgave, er appen ved at lægge en ny: prøv igen næste gang
            guard let c = room["c\(i % FaceSync.perRoom)"], c.at == k.rev else { return nil }
            all.append(c.data)
        }
        return all
    }

    // MARK: WCSession

    func session(_ s: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let ctx = s.receivedApplicationContext
        DispatchQueue.main.async {
            if !ctx.isEmpty { self.onContext?(ctx) }
            self.tell()
        }
    }

    func sessionReachabilityDidChange(_ s: WCSession) {
        let on = s.isReachable
        DispatchQueue.main.async { if on, self.timer != nil { self.now() } }
    }

    func session(_ s: WCSession, didReceiveApplicationContext ctx: [String: Any]) {
        DispatchQueue.main.async { self.onContext?(ctx); self.now() }
    }

    func session(_ s: WCSession, didReceiveMessage msg: [String: Any]) {
        DispatchQueue.main.async { self.onContext?(msg); self.now() }
    }
}
