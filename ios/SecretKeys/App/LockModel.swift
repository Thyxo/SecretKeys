// Den falske låseskærm: indstillinger, baggrund, skrifter, hjemmeskærm og relæet under Perform.
import CoreImage
import SwiftUI
import UIKit

@MainActor
final class LockModel: ObservableObject {
    @Published var s: LockSettings { didSet { if s != oldValue { save(); refreshBadges() } } }
    @Published private(set) var wallpaper: UIImage? { didSet { blurred = wallpaper.flatMap(Self.blur) } }
    /// Baggrunden sløret (bag kode-skærmen), regnet én gang
    @Published private(set) var blurred: UIImage?
    @Published private(set) var fonts: Set<String> = LockFonts.installed()
    @Published var performing = false
    /// Tallet på hjemmeskærmens røde badges (opdateres live fra relæet under Perform)
    @Published private(set) var badgeNumber = ""
    /// Sidste kode tastet på låseskærmen i denne Perform
    private var lastCode: String?
    /// Ændres når skrifterne er hentet ind (uret tegnes igen)
    @Published private(set) var fontRev = 0
    let home = HomeStore()

    private static let key = "secretkeys.lock.v1"
    private let relay = KeysRelay()
    private var typedState: [String: Any] = [:]
    private var performStarted = 0.0
    /// Sidste færdige kode (følger med i relæet, mens næste kode tastes)
    private var prev: (digits: String, text: String, at: Double)?
    /// Koder tastet i denne Perform (til "Samme tal anden gang")
    private var tried: [String] = []
    var onFace: ((String) -> Void)?

    init() {
        if let d = UserDefaults.standard.data(forKey: Self.key), let v = try? JSONDecoder().decode(LockSettings.self, from: d) {
            s = v
        } else {
            s = LockSettings()
        }
        wallpaper = UIImage(contentsOfFile: Self.wallpaperURL.path)
        blurred = wallpaper.flatMap(Self.blur)
    }

    /// Sløring som iOS bag kode-skærmen (radius efter billedets størrelse)
    static func blur(_ img: UIImage) -> UIImage? {
        guard let ci = CIImage(image: img) else { return nil }
        let r = max(img.size.width, img.size.height) * img.scale / 45
        guard let f = CIFilter(name: "CIGaussianBlur") else { return nil }
        f.setValue(ci.clampedToExtent(), forKey: kCIInputImageKey)
        f.setValue(r, forKey: kCIInputRadiusKey)
        guard let out = f.outputImage?.cropped(to: ci.extent),
              let cg = CIContext().createCGImage(out, from: ci.extent) else { return nil }
        return UIImage(cgImage: cg, scale: img.scale, orientation: .up)
    }

    private func save() {
        if let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: Self.key) }
    }

    // MARK: Baggrund

    static var wallpaperURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("LockWallpaper.jpg")
    }

    /// Ethvert billede kan bruges. Gemmes nedskaleret til skærmens pixels (højst 3 × skærmen).
    func setWallpaper(_ data: Data) -> Bool {
        guard let img = UIImage(data: data) else { return false }
        let screen = UIScreen.main.bounds.size
        let maxSide = max(screen.width, screen.height) * 3
        let k = min(1, maxSide / max(img.size.width, img.size.height))
        let size = CGSize(width: (img.size.width * k).rounded(), height: (img.size.height * k).rounded())
        let f = UIGraphicsImageRendererFormat.default()
        f.scale = 1
        let out = UIGraphicsImageRenderer(size: size, format: f).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        guard let jpg = out.jpegData(compressionQuality: 0.9) else { return false }
        try? FileManager.default.createDirectory(at: Self.wallpaperURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard (try? jpg.write(to: Self.wallpaperURL)) != nil else { return false }
        wallpaper = out
        return true
    }

    func removeWallpaper() {
        try? FileManager.default.removeItem(at: Self.wallpaperURL)
        wallpaper = nil
    }

    // MARK: Skrifter

    func importFonts(_ urls: [URL]) -> Int {
        let n = LockFonts.importFiles(urls)
        fonts = LockFonts.installed()
        fontRev += 1
        return n
    }

    func removeFonts() {
        LockFonts.removeAll()
        fonts = []
        fontRev += 1
    }

    var fontReady: Bool { fonts.contains(s.font) }

    func clockFont(size: CGFloat? = nil) -> CTFont {
        LockFonts.font(s.font, size: size ?? 200,
                       axes: ["wght": s.clockWeight, "HGHT": s.clockHeight, "wdth": s.clockWidth, "opsz": 256])
    }

    // MARK: Perform

    func startPerform(relay r: String, room: String) {
        relay.configure(relay: r, room: room)
        performStarted = RelayCodec.nowMs()
        typedState = [:]
        prev = nil
        tried = []
        lastCode = nil
        if s.unlock == "typed" || (s.badges && s.badgeSource == "typed") {
            relay.onState = { [weak self] st in MainActor.assumeIsolated { self?.typedState = st; self?.refreshBadges() } }
            relay.fetchState { [weak self] st in
                MainActor.assumeIsolated {
                    if let st, self?.typedState.isEmpty == true { self?.typedState = st; self?.refreshBadges() }
                }
            }
            relay.listen()
        }
        refreshBadges()
        performing = true
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func stopPerform() {
        relay.stop()
        relay.onState = nil
        performing = false
        UIApplication.shared.isIdleTimerDisabled = false
    }

    /// Et ciffer er tastet (live peek)
    func digit(_ digits: String, attempt: Int) {
        guard s.sendLive else { return }
        relay.send(LockLogic.patch(digits: digits, text: "", done: false, attempt: attempt, unlocked: false,
                                   now: RelayCodec.nowMs(), prev: prev))
    }

    /// Koden er tastet: send den, og svar om den låser op
    func finished(_ code: String, attempt: Int) -> Bool {
        // tal skrevet op til en halv time før showet tæller
        let typed = LockLogic.typedNumbers(typedState, since: performStarted - 30 * 60 * 1000)
        let ok = LockLogic.unlocks(code, attempt: attempt, s: s, typed: typed, previous: tried)
        tried.append(code)
        lastCode = code
        refreshBadges()
        let text = LockConvert.text(code, mode: s.convert)
        let now = RelayCodec.nowMs()
        relay.send(LockLogic.patch(digits: code, text: text, done: true, attempt: attempt, unlocked: ok, now: now))
        prev = (code, text, now)
        return ok
    }

    /// Tilskuerens tal (relæet), koden eller dit faste tal → de røde badges
    private func refreshBadges() {
        let typed = LockLogic.typedNumbers(typedState, since: performStarted - 30 * 60 * 1000)
        let n = LockBadges.number(s, typed: typed, code: lastCode)
        if n != badgeNumber { badgeNumber = n }
    }

    func setWatchFace(_ f: String) {
        s.watchFace = f
        onFace?(f)
    }
}
