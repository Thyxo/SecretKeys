// Den falske låseskærm: indstillinger, baggrund, skrifter, hjemmeskærm og relæet under Perform.
import CoreImage
import SwiftUI
import UIKit
import Vision

@MainActor
final class LockModel: ObservableObject {
    @Published var s: LockSettings { didSet { if s != oldValue { save(); refreshBadges() } } }
    @Published private(set) var wallpaper: UIImage? { didSet { blurred = wallpaper.flatMap(Self.blur); cutout = nil } }
    /// Baggrunden sløret (bag kode-skærmen), regnet én gang
    @Published private(set) var blurred: UIImage?
    /// Motivet fritlagt (Dybde)
    @Published private(set) var cutout: UIImage?
    /// ClockPlus i denne Perform
    @Published private(set) var run = ClockRun()
    /// Uret ruller synligt lige nu
    @Published private(set) var rolling = false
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

    init() {
        if let d = UserDefaults.standard.data(forKey: Self.key), let v = try? JSONDecoder().decode(LockSettings.self, from: d) {
            s = v
        } else {
            s = LockSettings()
        }
        wallpaper = UIImage(contentsOfFile: Self.wallpaperURL.path)
        blurred = wallpaper.flatMap(Self.blur)
        if s.depth { Task { await makeCutout() } }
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
        s.wallZoom = 1; s.wallX = 0; s.wallY = 0
        if s.depth { Task { await makeCutout() } }
        return true
    }

    /// Fortryd i editoren: læg det gamle billede tilbage
    func restoreWallpaper(_ old: UIImage?) {
        guard let old else { removeWallpaper(); return }
        if let jpg = old.jpegData(compressionQuality: 0.95) { try? jpg.write(to: Self.wallpaperURL) }
        wallpaper = old
        if s.depth { Task { await makeCutout() } }
    }

    /// Hvor meget billedet er større end skærmen, før der zoomes (del af skærmen)
    func wallSlack(_ size: CGSize) -> (x: Double, y: Double) {
        guard let w = wallpaper, w.size.width > 0, w.size.height > 0, size.width > 0, size.height > 0 else { return (0, 0) }
        let k = max(size.width / w.size.width, size.height / w.size.height)
        return (Double(w.size.width * k / size.width) - 1, Double(w.size.height * k / size.height) - 1)
    }

    /// Fritlæg motivet (Vision). false = der er ikke noget tydeligt motiv.
    @discardableResult
    func makeCutout() async -> Bool {
        guard let w = wallpaper else { return false }
        if cutout != nil { return true }
        let img = await Task.detached(priority: .userInitiated) { Self.subject(w) }.value
        guard wallpaper === w else { return false }      // billedet er skiftet imens
        cutout = img
        return img != nil
    }

    nonisolated private static func subject(_ img: UIImage) -> UIImage? {
        guard let cg = img.cgImage else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cg)
        guard (try? handler.perform([request])) != nil, let r = request.results?.first, !r.allInstances.isEmpty,
              let buffer = try? r.generateMaskedImage(ofInstances: r.allInstances, from: handler, croppedToInstancesExtent: false) else { return nil }
        let ci = CIImage(cvPixelBuffer: buffer)
        return CIContext().createCGImage(ci, from: ci.extent).map { UIImage(cgImage: $0) }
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

    // MARK: Uret

    private var paths: [String: CGPath] = [:]

    private func path(_ text: String, font: String, weight: Double, stretch: Double, width: Double) -> CGPath {
        let key = "\(text)|\(font)|\(weight)|\(stretch)|\(width)|\(fontRev)"
        if let p = paths[key] { return p }
        if paths.count > 200 { paths = [:] }
        let p = ClockShape.make(text, LockFonts.font(font, size: 200, axes: ["wght": weight, "HGHT": stretch, "wdth": width, "opsz": 256]))
        paths[key] = p
        return p
    }

    /// Klokkeslættet som form i den valgte skrift
    func clockPath(_ text: String) -> CGPath {
        path(text, font: s.font, weight: s.clockWeight, stretch: s.clockHeight, width: s.clockWidth)
    }

    /// Prøven i skriftvælgeren
    func samplePath(_ font: String) -> CGPath { path("12", font: font, weight: 600, stretch: 100, width: 100) }

    func timeText(_ d: Date, sep: String? = nil) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return LockLogic.time(hour: c.hour ?? 0, minute: c.minute ?? 0, sep: sep ?? s.clockSep)
    }

    /// Cifrene fylder så meget i bredden på en ægte iOS 26-låseskærm (målt på "16.39", pt af 393)
    static let fullWidth = 335.0
    private static let mostWidth = 352.0

    /// Bredden af et typisk klokkeslæt i pt
    private func width(_ size: Double, _ stretch: Double) -> Double {
        Double(path("16.39", font: s.font, weight: s.clockWeight, stretch: stretch, width: s.clockWidth).boundingBoxOfPath.width) * size
    }

    /// Bredden, uret skal holde, mens der trækkes i det
    var holdWidth: Double { s.clockHeight > 101 ? min(Self.mostWidth, width(s.clockSize, s.clockHeight)) : Self.fullWidth }

    /// Ny højde, vægt eller skrift: som på iPhone vokser uret først, til det fylder bredden, og strækkes så.
    func reshape(size: Double? = nil, weight: Double? = nil, font: String? = nil, hold: Double) {
        var n = s
        if let weight { n.clockWeight = weight }
        if let font { n.font = font }
        n.clockSize = max(70, min(360, size ?? n.clockSize))
        func w(_ h: Double) -> Double {
            Double(path("16.39", font: n.font, weight: n.clockWeight, stretch: h, width: n.clockWidth).boundingBoxOfPath.width)
        }
        n.clockHeight = ClockFit.stretch(hold) { w($0) * n.clockSize }
        // En skrift, der ikke kan strækkes, må ikke blive bredere end skærmen
        let one = w(n.clockHeight)
        if one * n.clockSize > Self.mostWidth, one > 0 { n.clockSize = Self.mostWidth / one }
        s = n
    }

    func resetClock() {
        let d = LockSettings()
        var n = s
        n.clockSize = d.clockSize; n.clockWeight = d.clockWeight; n.clockHeight = d.clockHeight; n.clockWidth = d.clockWidth
        n.clockY = d.clockY; n.clockOpacity = d.clockOpacity; n.clockColor = d.clockColor; n.clockGlass = d.clockGlass
        s = n
    }

    // MARK: ClockPlus

    /// Klokken, låseskærmen viser. Uden for Perform: som den ser ud, når Perform begynder.
    func clockDate(_ d: Date) -> Date {
        var r = performing ? run : ClockRun()
        r.plan = s.clock
        return r.shown(d)
    }

    /// Dobbelttryk på uret: tæl synligt hen til den rigtige tid
    func rollBack() {
        guard performing, run.rollBack(RelayCodec.nowMs()) else { return }
        rolling = true
        let secs = s.clock.rollSecs + 0.15
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(secs * 1e9))
            rolling = false
        }
    }

    /// Fra det usynlige tastatur: 4 eller 3 cifre = klokkeslæt, 1–2 = kun minutterne
    func setClock(_ digits: String) -> Bool {
        let now = Date()
        let hour = Calendar.current.component(.hour, from: clockDate(now))
        let m = digits.count > 2 ? ClockTime.digits(digits) : Int(digits).flatMap { $0 < 60 ? hour * 60 + $0 : nil }
        guard let m else { return false }
        rolling = false
        run.set(m, now: now.timeIntervalSince1970 * 1000)
        return true
    }

    /// Klokkeslættet, tilskueren har skrevet. Huskes, selvom de skriver noget andet bagefter.
    private func refreshTyped() {
        guard s.clock.on, s.clock.kind == "typed" else { return }
        var st = typedState
        st["lock"] = nil            // koden kommer direkte (`finished`), ikke fra et tidligere show
        if let t = ClockTyped.find(UrPeek.read(st), source: s.clock.source), t.at > (run.typed?.at ?? 0) { run.typed = t }
    }

    // MARK: Perform

    func startPerform(relay r: String, room: String) {
        relay.configure(relay: r, room: room)
        performStarted = RelayCodec.nowMs()
        run = ClockRun(plan: s.clock, start: performStarted)
        rolling = false
        UIDevice.current.isBatteryMonitoringEnabled = true
        typedState = [:]
        prev = nil
        tried = []
        lastCode = nil
        if s.unlock == "typed" || (s.badges && s.badgeSource == "typed")
            || (s.clock.on && s.clock.kind == "typed" && s.clock.source != "code") {
            relay.onState = { [weak self] st in MainActor.assumeIsolated { self?.typedState = st; self?.refreshBadges(); self?.refreshTyped() } }
            relay.fetchState { [weak self] st in
                MainActor.assumeIsolated {
                    if let st, self?.typedState.isEmpty == true { self?.typedState = st; self?.refreshBadges(); self?.refreshTyped() }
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
        // Din egen kode er ikke et klokkeslæt fra tilskueren
        let own = ok && s.unlock == "fixed"
        if !own, s.clock.on, s.clock.kind == "typed", ["any", "code"].contains(s.clock.source), let m = ClockTime.digits(code) {
            run.typed = ClockTyped(minutes: m, at: RelayCodec.nowMs())
        }
        let text = LockConvert.text(code, mode: s.convert)
        let now = RelayCodec.nowMs()
        relay.send(LockLogic.patch(digits: code, text: text, done: true, attempt: attempt, unlocked: ok, now: now, own: own))
        prev = (code, text, now)
        return ok
    }

    /// Tilskuerens tal (relæet), koden eller dit faste tal → de røde badges
    private func refreshBadges() {
        let typed = LockLogic.typedNumbers(typedState, since: performStarted - 30 * 60 * 1000)
        let n = LockBadges.number(s, typed: typed, code: lastCode)
        if n != badgeNumber { badgeNumber = n }
    }
}
