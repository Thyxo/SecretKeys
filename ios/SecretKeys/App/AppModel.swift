import SwiftUI
import UIKit
import Combine

/// Appens tilstand: indstillinger (deles med tastaturet), status-tjek og Peek-modtager.
@MainActor
final class AppModel: ObservableObject {
    /// Laves ved start, også når uret vækker appen i baggrunden uden et vindue: ellers får uret intet svar
    static let shared = AppModel()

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
    /// Buddet på det fulde navn (hører til `person.q`)
    @Published var person: PersonGuess?
    /// Indstillingen "Fuldt navn": slå op på Wikipedia, når kun en del af et navn er skrevet. Fra = intet opslag.
    @Published var fullName = UserDefaults.standard.bool(forKey: "secretkeys.fullName") {
        didSet {
            UserDefaults.standard.set(fullName, forKey: "secretkeys.fullName")
            if fullName { if let h = history.first, !h.cursor { findPerson(h.text) } }
            else { clearPerson() }
        }
    }
    private var personTask: Task<Void, Never>?

    // Klar-tjek
    @Published var relayCheck: Check = .unknown
    @Published var seenAt: Double?
    @Published var testResult = ""
    @Published var sendResult = ""
    @Published var notifyResult = ""

    private let relay = KeysRelay()
    let watch = WatchLink()
    /// Den falske låseskærm (Perform)
    let lock = LockModel()
    /// Urskiverne og synk til uret
    let faces: FaceStore
    private var watchSub: AnyCancellable?
    private let started = RelayCodec.nowMs()
    private var lastFinalAt: Double = 0
    private var listening = false
    private var listenKey = ""
    private let haptic = UINotificationFeedbackGenerator()

    init() {
        let c = Store.load()
        cfg = c
        faces = FaceStore(link: watch, oldFace: lock.s.watchFace)
        syncCode = c.syncCode
        oldRooms = [c.roomClean]
        // 1.6: standardrummet er "keys" (ejerens rum til alle tricks). Et automatisk "keys-…"-rum
        // fra tidligere versioner flyttes én gang, ellers ville tastaturet og Fake Google være i hvert sit rum.
        let movedKey = "secretkeys.room.default.v16"
        if !UserDefaults.standard.bool(forKey: movedKey) {
            UserDefaults.standard.set(true, forKey: movedKey)
            if cfg.roomClean.hasPrefix("keys-") || KeysConfig.clean(cfg.room).count < 3 {
                cfg.room = KeysConfig.defaultRoom
                persist()
            }
        }
        if !cfg.hasTopic {
            cfg.ntfyTopic = "sk-" + RelayCodec.newID() + RelayCodec.newID()
            persist()
        }
        // KeysRelay kalder altid på main-køen
        relay.onStatus = { [weak self] s in MainActor.assumeIsolated { self?.relayStatus = s } }
        relay.onState = { [weak self] st in MainActor.assumeIsolated { self?.onState(st) } }
        // Urets status (parret, app installeret) skal opdatere Indstillinger
        watchSub = watch.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.objectWillChange.send() }
        }
        faces.context = { [weak self] in (self?.cfg.roomClean ?? KeysConfig.defaultRoom, self?.cfg.relay ?? KeysConfig().relay) }
        watch.start()
        faces.changed()
        publishConfig(after: 0)
    }

    // MARK: Indstillinger til tastaturet via relæet

    private let syncRelay = KeysRelay()
    private var publishWork: DispatchWorkItem?
    /// Den sidst gemte kopi. `cfg.rev` holdes uændret (ellers udløser `onChange(of: cfg)` en ny gemning),
    /// så det er den gemte kopis rev, tastaturet skal se.
    private var lastSaved: KeysConfig?
    /// Rum brugt i denne kørsel: et tastatur kan stadig lytte på det gamle rum, når rummet skiftes.
    private var oldRooms: [String] = []

    /// Lægger indstillingerne i rummet (`keysSync`), så tastaturet henter dem, når det åbnes, uanset om
    /// App Group virker. Lægges også i standardrummet, som et tastatur uden indstillinger altid lytter på.
    /// Ventes lidt, så hvert tastetryk i et felt ikke giver et kald.
    func publishConfig(after delay: Double = 1.0) {
        publishWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                let c = self.lastSaved ?? Store.load()
                let patch = RelayCodec.syncPatch(c, now: RelayCodec.nowMs())
                var rooms = [c.roomClean]
                for r in self.oldRooms + [KeysConfig.defaultRoom] where !rooms.contains(r) { rooms.append(r) }
                if !self.oldRooms.contains(c.roomClean) { self.oldRooms.append(c.roomClean) }
                for r in rooms {
                    self.syncRelay.configure(relay: c.relay, room: r)
                    self.syncRelay.send(patch)
                }
            }
        }
        publishWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: w)
    }

    private var roomKey: String { cfg.relay + "|" + cfg.roomClean }

    /// Gem (kaldes ved hver ændring i indstillingerne). Forbindelsen genstartes kun, hvis relæ eller rum ændres.
    func persist() {
        let saved = Store.save(cfg)
        syncCode = saved.syncCode
        lastSaved = saved
        publishConfig()
        if listening && roomKey != listenKey { listen() }
        if roomKey != watchKey { watchKey = roomKey; faces.changed() }
    }
    private var watchKey = ""

    /// Hent tastaturets ændringer (force, panik, rum …), før appen viser eller gemmer noget.
    /// Kun en nyere kopi tages; ellers ville appen overskrive tastaturet med en gammel kopi.
    func reload() {
        let c = Store.load()
        var same = c
        same.rev = cfg.rev
        if c.rev > cfg.rev && same != cfg { cfg = c }   // kun hvis indholdet er ændret (ikke bare rev)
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
    /// Tastaturet melder sig kun i rummet med fuld adgang, så "ikke set" kan også betyde, at den mangler.
    var keyboardInRoom: (ok: Bool?, detail: String) {
        if let s = seenAt { return (true, "Tastatur set " + RelayCodec.ago(s, now: RelayCodec.nowMs())) }
        if relayCheck == .bad { return (nil, "Kan ikke tjekkes uden relæ") }
        return (false, "Ikke set · tjek Fuld adgang")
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

    /// Start den falske låseskærm (samme relæ og rum som tastaturet)
    func startPerform() {
        lock.startPerform(relay: cfg.relay, room: cfg.room)
    }

    private var lastLockAt: Double = 0

    private func onState(_ st: [String: Any]) {
        if let s = RelayCodec.seenAt(st) { seenAt = s }
        // Valgt på en anden telefon i samme rum
        if fullName, let g = PersonGuess.read(st), g.at > (person?.at ?? 0), g.at > started { person = g }
        // Koden fra låseskærmen (Perform på en anden telefon)
        let lp = UrPeek.read(st)
        if UrPeek.isNewCode(lp, lastCodeAt: lastLockAt, startedAt: started) {
            lastLockAt = lp.codeAt
            let t = lp.codeText.isEmpty || lp.codeText == lp.code ? "🔒 " + lp.code : "🔒 \(lp.code) · \(lp.codeText)"
            history.insert(Peeked(at: Date(), text: t, real: "", cursor: false), at: 0)
            if history.count > 30 { history.removeLast() }
            if cfg.peekHaptics { haptic.notificationOccurred(.success) }
        }
        if let k = st["keys"] as? [String: Any] {
            let text = k["text"] as? String ?? ""
            let at = RelayCodec.num(k["at"]) ?? 0
            let done = k["done"] as? Bool ?? false
            if at > started { liveText = done ? "" : text }
            if done, at > started, at != lastFinalAt, !text.isEmpty {
                lastFinalAt = at
                history.insert(Peeked(at: Date(), text: text, real: k["real"] as? String ?? "", cursor: k["cursor"] != nil), at: 0)
                if history.count > 30 { history.removeLast() }
                if cfg.peekHaptics { haptic.notificationOccurred(.success) }
                if fullName, k["cursor"] == nil { findPerson(text) }
            }
        } else if let g = st["googleLive"] as? [String: Any], (RelayCodec.num(g["at"]) ?? 0) > started {
            liveText = g["q"] as? String ?? ""
        }
    }

    /// Nulstil Peek: lokal historik og rummets tekst (rører ikke indstillingerne)
    func resetPeek() {
        history.removeAll()
        liveText = ""
        personTask?.cancel()
        person = nil
        relay.configure(relay: cfg.relay, room: cfg.room)
        relay.send(["keys": NSNull(), "googleLive": NSNull(), "keysCmd": NSNull(), "person": NSNull()])
    }

    private static let personSearch = PersonSearch { url in
        var r = URLRequest(url: url, timeoutInterval: 8)
        r.setValue("PeekNames/1", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: r)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    /// Slå teksten op og læg buddet i rummet, så uret får det. Fejl er tavse: Peek viser altid det skrevne.
    private func findPerson(_ text: String) {
        if let g = person, g.fits(text) { return }   // retur + luk giver samme tekst to gange: behold (også et valgt bud)
        personTask?.cancel()
        guard PersonSearch.couldBeName(text) else { return }
        personTask = Task { [weak self] in
            guard let found = try? await Self.personSearch.find(text), !Task.isCancelled, let self, self.fullName,
                  let g = PersonGuess(q: text, found: found, now: RelayCodec.nowMs()) else { return }
            self.person = g
            if !g.full { self.relay.send(g.patch) }
        }
    }

    private func clearPerson() {
        personTask?.cancel()
        guard person != nil else { return }
        person = nil
        relay.send(["person": NSNull()])
    }

    /// Et andet bud på det fulde navn er det rigtige
    func pick(_ p: PersonGuess.Person) {
        guard var g = person else { return }
        g.pick(p, now: RelayCodec.nowMs())
        person = g
        relay.send(g.patch)
        if cfg.peekHaptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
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
        if cfg.peekHaptics { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    }

    /// Binding til et hemmeligt greb (BarGesture → GestureAction)
    func gestureBinding(_ g: BarGesture) -> Binding<GestureAction> {
        Binding(get: { self.cfg.action(for: g) },
                set: { self.cfg.gestures[g.rawValue] = $0.rawValue })
    }

    // MARK: Force-ord

    var forceWordList: [String] { cfg.forceWords.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }

    /// Vælg et force-ord (rydder et live-ord, så valget altid slår igennem)
    var forceIndexBinding: Binding<Int> {
        Binding(get: { self.cfg.forceIndex },
                set: { self.cfg.forceIndex = $0; self.cfg.liveForce = "" })
    }

    func selectForceWord(_ w: String) {
        cfg.forceIndex = forceWordList.firstIndex(of: w) ?? 0
        cfg.liveForce = ""
    }

    /// Slet ord uden at det valgte ord skifter
    func deleteForceWords(at offsets: IndexSet) {
        let selected = forceWordList.indices.contains(cfg.forceIndex) ? forceWordList[cfg.forceIndex] : nil
        cfg.forceWords.remove(atOffsets: offsets)
        cfg.forceIndex = selected.flatMap { forceWordList.firstIndex(of: $0) } ?? 0
    }

    /// Nyt hemmeligt ntfy-emne (hvis det gamle er blevet set)
    func newTopic() {
        cfg.ntfyTopic = "sk-" + RelayCodec.newID() + RelayCodec.newID()
    }

    func resetGestures() {
        cfg.gestures = Dictionary(uniqueKeysWithValues: GestureAction.defaults.map { ($0.key.rawValue, $0.value.rawValue) })
    }

    // MARK: Bogstav-rutine

    /// Kort oversigt, fx "3 K · 7 A"
    var letterSummary: String {
        if cfg.acrostic { return "Akrostikon · \(cfg.forceWord) · plads \(cfg.acroPos)" }
        let m = cfg.letterMap.sorted { $0.key < $1.key }
        return m.isEmpty ? "Ingen pladser" : m.map { "\($0.key) \($0.value.uppercased())" }.joined(separator: " · ")
    }

    func addLetterSlot() {
        let next = (cfg.letterSlots.map { $0.pos }.max() ?? 0) + 1
        cfg.letterSlots.append(LetterSlot(pos: next, letter: ""))
    }

    func deleteLetterSlots(at o: IndexSet) {
        cfg.letterSlots.remove(atOffsets: o)
    }

    /// Lav pladserne ud fra et ord: hvert bogstav på hver n'te plads (fx ord "KAT", hver 3. → 3 K, 6 A, 9 T)
    func lettersFromWord(_ word: String, every n: Int) {
        let w = word.filter { !$0.isWhitespace }
        let step = max(1, n)
        cfg.letterSlots = w.enumerated().map { LetterSlot(pos: ($0.offset + 1) * step, letter: String($0.element)) }
    }
}
