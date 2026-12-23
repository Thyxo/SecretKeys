// Urskiverne i appen: egne designs, billeder, hvilken der er valgt, og hvad uret har fået.
import SwiftUI
import UIKit

@MainActor
final class FaceStore: ObservableObject {
    @Published private(set) var designs: [FaceDesign] = []
    /// Valgt skive: en indbygget (FaceID.builtin) eller id'et på et eget design
    @Published private(set) var current: String
    /// Uret, nye skiver tegnes til. Følger dit eget ur, når det har meldt sig.
    @Published var watch: String { didSet { UserDefaults.standard.set(watch, forKey: "secretkeys.watch") } }
    /// Uret har selv meldt sin størrelse
    @Published private(set) var watchKnown: Bool
    /// Det uret har (id → rev)
    @Published private(set) var have: [String: Double] = [:]

    /// Hvornår uret sidst meldte sig (også fra før appen blev åbnet)
    @Published private(set) var lastSeen: Date?
    /// Uret har en ur-app fra før 2.1, som ikke selv kan hente skiver
    @Published private(set) var oldWatchApp = false
    @Published private(set) var phase = Phase.idle
    /// Sidste forbindelse gik gennem relæet og ikke direkte
    @Published private(set) var viaRelay = false

    enum Phase: Equatable { case idle, waiting, sending, failed }

    /// Rum og relæ, som følger med til uret
    var context: () -> (room: String, relay: String) = { (KeysConfig.defaultRoom, KeysConfig().relay) }
    /// Designeren sender hver ændring: uret spørger oftere
    var live = false { didSet { if live != oldValue { changed() } } }

    private let link: WatchLink
    private var currentAt: Double
    private var watchImages: Set<String> = []
    private var reportAt = 0.0
    private var secret: String?
    private var pipe: FacePipe?
    private var packs: [String: (rev: Double, data: Data)] = [:]
    /// Lagt i relæet (id → udgave og antal bidder), til uret har dem
    private var uploaded: [String: (rev: Double, count: Int)] = [:]
    private var publishTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var deadline: DispatchWorkItem?
    private let file: URL

    init(link: WatchLink, oldFace: String) {
        self.link = link
        let u = UserDefaults.standard
        current = u.string(forKey: "secretkeys.face") ?? oldFace
        currentAt = u.double(forKey: "secretkeys.faceAt")
        watch = u.string(forKey: "secretkeys.watch") ?? "40"
        watchKnown = u.bool(forKey: "secretkeys.watchKnown")
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Faces", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = dir.appendingPathComponent("designs.json")
        if let d = try? Data(contentsOf: file) {
            if let v = try? JSONDecoder().decode([FaceDesign].self, from: d) {
                designs = v
                // Kun ved start: Fortryd i designeren kan have brug for et slettet billede
                FaceImages.shared.keep(v.reduce(into: Set<String>()) { $0.formUnion($1.images) })
            } else {
                // Kan filen ikke læses, gemmes en kopi, før den første nye skive skriver oven i den
                try? d.write(to: dir.appendingPathComponent("designs-defekt.json"))
            }
        }
        if !FaceID.isBuiltin(current), design(current) == nil { current = "activity" }
        secret = u.string(forKey: "secretkeys.watchSecret")
        if let t = u.object(forKey: "secretkeys.watchSeen") as? Double { lastSeen = Date(timeIntervalSince1970: t) }
        link.onReport = { [weak self] r in MainActor.assumeIsolated { self?.report(r, direct: true) } }
        link.onPull = { [weak self] m in MainActor.assumeIsolated { self?.answer(m) ?? [:] } }
        link.onChange = { [weak self] in MainActor.assumeIsolated { self?.poke() } }
    }

    func design(_ id: String) -> FaceDesign? { designs.first { $0.id == id } }

    func name(_ id: String) -> String {
        design(id)?.name ?? FaceID.builtin.first { $0.id == id }?.name ?? "Urskive"
    }

    private func save() {
        if let d = try? JSONEncoder().encode(designs) { try? d.write(to: file, options: .atomic) }
    }

    // MARK: Designs

    /// Ny skive fra en skabelon ("blank" eller en af de indbyggede). Vælges med det samme.
    func create(_ template: String) -> FaceDesign {
        var d = FaceTemplates.make(template, watch: watch)
        d.name = unique(d.name)
        add(d)
        return d
    }

    func duplicate(_ id: String) {
        guard let d = design(id) else { return }
        add(d.copy(name: unique(d.name)))
    }

    private func add(_ design: FaceDesign) {
        var d = design
        d.rev = RelayCodec.nowMs()
        designs.insert(d, at: 0)
        save()
        select(d.id)
    }

    private func unique(_ name: String) -> String {
        let used = Set(designs.map(\.name)).union(FaceID.builtin.map(\.name))
        guard used.contains(name) else { return name }
        var n = 2
        while used.contains("\(name) \(n)") { n += 1 }
        return "\(name) \(n)"
    }

    /// Gem ændringer. `rev` ændres kun, hvis noget er ændret.
    func update(_ d: FaceDesign) {
        guard let i = designs.firstIndex(where: { $0.id == d.id }) else { return }
        var n = d
        n.rev = designs[i].rev
        guard n != designs[i] else { return }
        n.rev = max(RelayCodec.nowMs(), designs[i].rev + 1)
        designs[i] = n
        save()
        if live { changed() }
    }

    func delete(_ id: String) {
        designs.removeAll { $0.id == id }
        save()
        if current == id { select(designs.first?.id ?? "activity") } else { changed() }
    }

    /// Vælg skiven, uret viser under Perform
    func select(_ id: String) {
        guard id != current else { changed(); return }
        current = id
        currentAt = Date().timeIntervalSince1970
        storeCurrent()
        changed()
    }

    private func storeCurrent() {
        UserDefaults.standard.set(current, forKey: "secretkeys.face")
        UserDefaults.standard.set(currentAt, forKey: "secretkeys.faceAt")
    }

    // MARK: Billeder

    /// Gem et billede til en skive, gjort så lille som urets skærm kan bruge. Svarer med navnet og målene.
    func addImage(_ data: Data) -> (name: String, size: CGSize)? {
        guard let img = UIImage(data: data), img.size.width > 0, img.size.height > 0 else { return nil }
        let k = min(1, 520 / max(img.size.width, img.size.height) / img.scale)
        let size = CGSize(width: max(1, (img.size.width * img.scale * k).rounded()), height: max(1, (img.size.height * img.scale * k).rounded()))
        let alpha: Bool
        switch img.cgImage?.alphaInfo {
        case .none, .some(.none), .some(.noneSkipFirst), .some(.noneSkipLast): alpha = false
        default: alpha = true
        }
        let f = UIGraphicsImageRendererFormat.default()
        f.scale = 1
        f.opaque = !alpha
        let out = UIGraphicsImageRenderer(size: size, format: f).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        guard let d = alpha ? out.pngData() : out.jpegData(compressionQuality: 0.85) else { return nil }
        let name = FaceDesign.newID()
        return FaceImages.shared.save(d, as: name) ? (name, size) : nil
    }

    // MARK: Synk
    //
    // 1. Direkte: uret spørger (`answer`) med det samme, når det får et prik, og ellers hvert 4. sekund, mens ur-appen er åben.
    // 2. Reserve: et privat, krypteret rum i relæet (`publish`), som uret læser, når det ikke kan nå iPhonen.

    var missing: [FaceDesign] { FaceID.missing(designs, have: have) }

    /// Har uret nogensinde meldt sig? Det er det eneste sikre tegn på, at ur-appen er der.
    var watchFound: Bool { lastSeen != nil }

    /// Status på Sync-knappen
    var syncText: String {
        let n = missing.count
        if oldWatchApp { return "Ur-appen er fra før 2.1. Installér den igen" }
        switch phase {
        case .waiting: return "Venter på uret. Åbn SecretKeys på uret"
        case .sending: return "Sender " + (n == 1 ? "1 skive" : "\(n) skiver")
        case .failed: return "Uret svarede ikke"
        case .idle:
            if !watchFound { return "Uret har ikke meldt sig endnu" }
            return n == 0 ? "Alt er på uret" : (n == 1 ? "1 skive" : "\(n) skiver") + " hentes, når ur-appen er åben"
        }
    }

    private var manifest: FaceManifest {
        let c = context()
        return FaceManifest(at: Date().timeIntervalSince1970, room: c.room, relay: c.relay, face: current, faceAt: currentAt,
                            designs: designs.map(\.id), live: live)
    }

    private func poke() { link.poke(manifest.context) }

    /// Rum, valgt skive eller et design er ændret: fortæl uret det
    func changed() {
        poke()
        publish(after: 0.8)
    }

    /// Sync-knappen: spørg uret, og sig til, hvis det ikke svarer
    func sync() {
        phase = .waiting
        wait()
        uploaded = [:]          // relæet kan være startet forfra
        link.recheck()          // prikker til uret, når forbindelsen er læst
        publish(after: 0)
    }

    /// Giv uret 30 sek. (forfra, hver gang der sker noget)
    private func wait() {
        deadline?.cancel()
        let w = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { if let self, self.phase != .idle { self.phase = .failed } }
        }
        deadline = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 30, execute: w)
    }

    private func finish() {
        deadline?.cancel()
        deadline = nil
        phase = .idle
    }

    /// Pakken holdes fast, til uret har den: to indpakninger af samme skive er ikke nødvendigvis ens byte for byte
    private func pack(_ d: FaceDesign) -> Data {
        if let p = packs[d.id], p.rev == d.rev { return p.data }
        var images: [String: Data] = [:]
        for n in d.images where !watchImages.contains(n) { images[n] = FaceImages.shared.data(n) }
        let data = FacePack(design: d, images: images).data() ?? Data()
        packs[d.id] = (d.rev, data)
        return data
    }

    /// Uret spørger direkte
    private func answer(_ m: [String: Any]) -> [String: Any] {
        report(m, direct: true)
        var out = manifest.context
        let want = (m["want"] as? [String: Any]).flatMap { w -> (id: String, rev: Double, index: Int)? in
            guard let id = w["id"] as? String, let rev = w["rev"] as? Double, let i = w["i"] as? Int else { return nil }
            return (id, rev, i)
        }
        if let n = FaceSync.next(designs, have: have, current: current, resume: want) {
            let parts = FaceSync.split(pack(n.design), FaceSync.directChunk)
            let i = parts.indices.contains(n.index) ? n.index : 0
            if !parts.isEmpty {
                out["part"] = FacePart(id: n.design.id, rev: n.design.rev, index: i, count: parts.count, data: parts[i]).dict
                if phase != .idle { phase = .sending; wait() }
            }
        }
        return out
    }

    private func report(_ dict: [String: Any], direct: Bool) {
        guard let r = FaceReport(dict) else { return }
        take(r, direct: direct)
    }

    private func take(_ r: FaceReport, direct: Bool) {
        let u = UserDefaults.standard
        if direct, let s = r.secret, s != secret {
            secret = s
            pipe = nil
            uploaded = [:]
            u.set(s, forKey: "secretkeys.watchSecret")
        }
        // Meldinger kommer ad flere veje, og den gemte læses igen: en ældre må ikke rulle en nyere tilbage
        guard r.at == 0 || r.at > reportAt else { return }
        reportAt = r.at
        let seen = r.at > 0 ? Date(timeIntervalSince1970: r.at) : Date()
        // Uret melder sig hvert par sekunder: skærmen behøver ikke tegnes om hver gang
        if abs(seen.timeIntervalSince(lastSeen ?? .distantPast)) > 10 || phase != .idle { lastSeen = seen }
        u.set(seen.timeIntervalSince1970, forKey: "secretkeys.watchSeen")
        if oldWatchApp != (r.version < FaceReport.current) { oldWatchApp.toggle() }
        if viaRelay == direct { viaRelay = !direct }
        if have != r.have { have = r.have }
        watchImages = Set(r.images)
        for (id, rev) in r.have {
            if packs[id]?.rev == rev { packs[id] = nil }
            if let up = uploaded[id], up.rev == rev {
                uploaded[id] = nil
                if let p = currentPipe {
                    let last = max(0, up.count - 1)
                    Task { for i in stride(from: 0, through: last, by: FaceSync.perRoom) { await p.delete(FaceSync.roomSuffix(id, i)) } }
                }
            }
        }
        if r.w > 0, r.h > 0 {
            let id = WatchScreen.nearest(w: r.w, h: r.h).id
            if watch != id { watch = id }
            if !watchKnown {
                watchKnown = true
                u.set(true, forKey: "secretkeys.watchKnown")
            }
        }
        // Skiven er valgt på uret efter det sidste valg her
        if r.faceAt > currentAt, FaceID.isBuiltin(r.face) || design(r.face) != nil {
            current = r.face
            currentAt = r.faceAt
            storeCurrent()
        }
        if phase != .idle {
            if missing.isEmpty && r.face == current && Date().timeIntervalSince(seen) < 60 { finish() }
        }
    }

    // MARK: Reservevejen

    private var currentPipe: FacePipe? {
        guard let secret else { return nil }
        let relay = context().relay
        if pipe?.secret != secret || pipe?.relay != relay { pipe = FacePipe(relay: relay, secret: secret) }
        return pipe
    }

    /// Læg det, uret mangler, i relæet
    private func publish(after delay: Double) {
        publishTask?.cancel()
        publishTask = Task { [weak self] in
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1e9)) }
            guard !Task.isCancelled else { return }
            await self?.upload()
        }
    }

    private func upload() async {
        guard let p = currentPipe else { return }
        for d in missing where uploaded[d.id]?.rev != d.rev {
            let parts = FaceSync.split(pack(d), FaceSync.relayChunk)
            for (i, part) in parts.enumerated() {
                guard !Task.isCancelled, await p.post(FaceSync.roomSuffix(d.id, i), field: "c\(i % FaceSync.perRoom)", at: d.rev, part) else { return }
            }
            uploaded[d.id] = (d.rev, parts.count)
        }
        guard !Task.isCancelled else { return }
        var m = manifest
        m.packs = missing.compactMap { d in
            guard let up = uploaded[d.id], up.rev == d.rev else { return nil }
            return .init(id: d.id, rev: d.rev, count: up.count)
        }
        guard let data = try? JSONEncoder().encode(m) else { return }
        _ = await p.post(field: "m", at: (m.at * 1000).rounded(), data)
    }

    /// Mens Perform-fanen eller designeren ses: læs urets svar i relæet
    func watchPipe(_ on: Bool) {
        pollTask?.cancel()
        pollTask = nil
        guard on else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                if let p = self?.currentPipe, let f = await p.get()?["w"], let r = try? JSONDecoder().decode(FaceReport.self, from: f.data) {
                    self?.take(r, direct: false)
                }
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }
}
