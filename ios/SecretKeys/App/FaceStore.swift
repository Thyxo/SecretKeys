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

    /// Rum og relæ, som følger med til uret
    var context: () -> [String: Any] = { [:] }

    private let link: WatchLink
    private var currentAt: Double
    private var watchImages: Set<String> = []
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
        link.onReport = { [weak self] r in MainActor.assumeIsolated { self?.report(r) } }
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
    }

    func delete(_ id: String) {
        designs.removeAll { $0.id == id }
        save()
        if current == id { select(designs.first?.id ?? "activity") } else { sendContext() }
    }

    /// Vælg skiven, uret viser under Perform
    func select(_ id: String) {
        guard id != current else { sendContext(); return }
        current = id
        currentAt = Date().timeIntervalSince1970
        storeCurrent()
        sendContext()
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

    /// Rum, relæ, valgt skive og listen over skiver (uden selve skiverne)
    func sendContext() {
        var c = context()
        c["face"] = current
        c["faceAt"] = currentAt
        c["designs"] = designs.map(\.id)
        link.send(c)
    }

    var missing: [FaceDesign] { FaceID.missing(designs, have: have) }

    /// Send alt, uret mangler
    func sync() {
        sendContext()
        for d in missing { push(d) }
    }

    /// Send én skive (bruges også live, mens der redigeres)
    func push(_ d: FaceDesign) {
        var images: [String: Data] = [:]
        for n in d.images where !watchImages.contains(n) { images[n] = FaceImages.shared.data(n) }
        link.send(FacePack(design: d, images: images))
    }

    private func report(_ r: [String: Any]) {
        if let h = r["have"] as? [String: Double] { have = h }
        if let i = r["images"] as? [String] { watchImages = Set(i) }
        if let w = r["w"] as? Double, let h = r["h"] as? Double {
            let id = WatchScreen.nearest(w: w, h: h).id
            if watch != id { watch = id }
            if !watchKnown {
                watchKnown = true
                UserDefaults.standard.set(true, forKey: "secretkeys.watchKnown")
            }
        }
        // Skiven er valgt på uret efter det sidste valg her
        if let f = r["face"] as? String, let at = r["faceAt"] as? Double, at > currentAt,
           FaceID.isBuiltin(f) || design(f) != nil {
            current = f
            currentAt = at
            storeCurrent()
        }
    }
}
