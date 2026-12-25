// Den falske låseskærm: indstillinger, baggrund, skrifter, hjemmeskærm og relæet under Perform.
import CoreImage
import SwiftUI
import UIKit
import Vision

@MainActor
final class LockModel: ObservableObject {
    @Published var s: LockSettings { didSet { if s != oldValue { save(); refreshBadges() } } }
    @Published private(set) var wallpaper: UIImage? { didSet { makeBlurs(); cutout = nil } }
    /// Baggrunden sløret (bag kode-skærmen), regnet én gang
    @Published private(set) var blurred: UIImage?
    /// Baggrunden sløret 1,7 pt (bag uret)
    private(set) var softened: UIImage?
    /// Motivet fritlagt (Dybde)
    @Published private(set) var cutout: UIImage?
    /// Baggrunden (eller farverne uden baggrund), som glasset ser den, og en let sløret kopi til notifikationernes glas
    private(set) var backdrop = LockModel.plain
    private(set) var noteBackdrop = LockModel.plain
    /// ClockPlus i denne Perform
    @Published private(set) var run = ClockRun() { didSet { if run != oldValue { tellClock() } } }
    /// Uret ruller synligt lige nu
    @Published private(set) var rolling = false
    @Published private(set) var fonts: Set<String> = LockFonts.installed()
    @Published var performing = false
    /// Tallet på hjemmeskærmens røde badges (opdateres live fra relæet under Perform)
    @Published private(set) var badgeNumber = ""
    /// Sidste kode tastet på låseskærmen i denne Perform
    private var lastCode: String?
    private var lastCodeAt = 0.0
    private var lastCodeOwn = false
    /// Notifikationen, der redigeres i editoren lige nu: kun den vises over panelet
    @Published var editingNote = ""
    /// Dobbelttryk på datoen (notifikationer, der kommer "Når du trykker")
    @Published private var tapAt = 0.0
    private var toldClock: ClockAnchor?
    /// Ændres når skrifterne er hentet ind (uret tegnes igen)
    @Published private(set) var fontRev = 0
    let home = HomeStore()
    private(set) lazy var screens = LockScreens(self)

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
        makeBlurs()
        cleanNoteImages()
        if s.depth { Task { await makeCutout() } }
    }

    private func makeBlurs() {
        blurred = wallpaper.flatMap { Self.blur($0) }
        backdrop = wallpaper ?? Self.plain
        // 3,4 pt på skærmen
        func soft(_ pt: Double) -> UIImage? {
            wallpaper.flatMap { w in Self.blur(w, radius: pt / max(393 / w.size.width, 852 / w.size.height) * w.scale) }
        }
        noteBackdrop = soft(3.4) ?? backdrop
        softened = soft(1.7)
    }

    /// Farverne, når der ikke er valgt en baggrund (samme som LockBackground)
    static let plain: UIImage = {
        let f = UIGraphicsImageRendererFormat.default()
        f.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 393, height: 852), format: f).image { c in
            let colors = [UIColor(red: 0.05, green: 0.10, blue: 0.28, alpha: 1), UIColor(red: 0.30, green: 0.16, blue: 0.45, alpha: 1), UIColor(red: 0.80, green: 0.38, blue: 0.36, alpha: 1)]
            if let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors.map(\.cgColor) as CFArray, locations: [0, 0.5, 1]) {
                c.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: 852), options: [])
            }
        }
    }()

    /// Sløring som iOS bag kode-skærmen (radius efter billedets størrelse)
    static func blur(_ img: UIImage, radius: CGFloat? = nil) -> UIImage? {
        guard let ci = CIImage(image: img) else { return nil }
        let r = radius ?? max(img.size.width, img.size.height) * img.scale / 45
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

    /// Det lave ur over mange notifikationer: 95 pt højt og højst 308 pt bredt (målt)
    private static let compactHeight = 95.0, compactWidth = 308.0

    /// Cifrene, og hvor de står (målte pt)
    func clockFace(_ text: String, compact: Bool = false) -> (path: CGPath, key: String, top: Double, height: Double) {
        let y = LockClock.top + s.clockY
        guard compact, s.clockSize > Self.compactHeight else {
            return (clockPath(text), "\(text)|\(s.font)|\(s.clockWeight)|\(s.clockHeight)|\(s.clockWidth)|\(fontRev)", y, s.clockSize)
        }
        let p = path(text, font: s.font, weight: s.clockWeight, stretch: 100, width: s.clockWidth)
        let one = Double(path("16.39", font: s.font, weight: s.clockWeight, stretch: 100, width: s.clockWidth).boundingBoxOfPath.width)
        let h = one > 0 ? min(Self.compactHeight, Self.compactWidth / one) : Self.compactHeight
        return (p, "\(text)|\(s.font)|\(s.clockWeight)|100|\(s.clockWidth)|\(fontRev)", LockClock.top, h)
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
        n.clockRound = d.clockRound; n.clockShine = d.clockShine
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

    /// Lydstyrkeknapperne under Perform
    private let keys = VolumeKeys()
    private var ready: NSObjectProtocol?

    private func startTriggers() {
        guard s.clock.on, s.clock.roll else { return }
        keys.start(s.clock.rollVolume) { [weak self] in self?.trigger() }
        ready = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.keys.resume() }
        }
        guard s.clock.rollAuto > 0 else { return }
        let mine = performStarted, secs = Double(s.clock.rollAuto)
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(secs * 1e9))
            if let self, self.performStarted == mine { self.rollBack() }
        }
    }

    private func stopTriggers() {
        keys.stop()
        if let ready { NotificationCenter.default.removeObserver(ready) }
        ready = nil
    }

    /// Perform, hvor der er trykket, og nedtællingen venter
    private var waiting: Double?

    /// Performeren har trykket: tæl med det samme eller efter ventetiden. Flere tryk imens ændrer ikke noget.
    func trigger() {
        guard performing, s.clock.on, s.clock.roll else { return }
        let mine = performStarted, secs = Double(s.clock.rollWait)
        guard secs > 0 else { rollBack(); return }
        guard waiting != mine else { return }
        waiting = mine
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(secs * 1e9))
            guard let self, self.waiting == mine else { return }
            self.waiting = nil
            if self.performStarted == mine { self.rollBack() }
        }
    }

    /// Tæl synligt hen til den rigtige tid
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

    /// Fortæl uret, hvad klokken er på låseskærmen (relæ-feltet `lockClock`)
    private func tellClock(force: Bool = false) {
        guard performing || force else { return }
        let a = performing ? run.anchor(RelayCodec.nowMs()) : nil
        guard force || a != toldClock else { return }
        toldClock = a
        relay.send(ClockAnchor.patch(a, now: RelayCodec.nowMs()))
    }

    // MARK: Notifikationer

    /// Notifikationerne på låseskærmen lige nu (Perform)
    func shownNotes(_ now: Date) -> [ShownNote] {
        guard s.notesOn, !s.notes.isEmpty else { return [] }
        let ms = now.timeIntervalSince1970 * 1000
        var p = UrPeek.read(typedState, now: ms)
        // Koden kommer direkte, også uden net. En kode fra et tidligere show i rummet tæller ikke.
        p.code = lastCode ?? ""
        p.codeText = LockConvert.text(p.code, mode: s.convert)
        p.codeAt = lastCodeAt
        p.codeOwn = lastCodeOwn
        return LockNotes.shown(s.notes, LockNotes.Context(start: performStarted, now: ms, shown: clockDate(now).timeIntervalSince1970 * 1000, peek: p,
                                                          codeAt: lastCodeAt, tapAt: tapAt))
    }

    /// Alle notifikationer med prøveord (editor og forhåndsvisning)
    func previewNotes(_ now: Date) -> [ShownNote] {
        guard s.notesOn, !s.notes.isEmpty else { return [] }
        let ms = now.timeIntervalSince1970 * 1000
        return LockNotes.shown(s.notes, LockNotes.Context(start: ms, now: ms, shown: clockDate(now).timeIntervalSince1970 * 1000, peek: FaceInput.sample(now: now), preview: true))
    }

    /// Én notifikation med prøveord
    func preview(_ n: LockNote, _ now: Date) -> ShownNote {
        let ms = now.timeIntervalSince1970 * 1000
        return LockNotes.shown([n], LockNotes.Context(start: ms, now: ms, shown: ms, peek: FaceInput.sample(now: now), preview: true)).first
            ?? ShownNote(note: n, title: n.title, subtitle: n.subtitle, text: n.text, time: n.time, at: ms)
    }

    /// Dobbelttryk på datoen. true = der ligger noget og venter på trykket.
    func tapNotes() -> Bool {
        guard s.notesOn, s.notes.contains(where: { $0.when == "tap" }) else { return false }
        tapAt = RelayCodec.nowMs()
        return true
    }

    static var noteDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("LockNotes", isDirectory: true)
    }

    private static let noteCache = NSCache<NSString, UIImage>()

    /// Et billede til en notifikation ("img:navn" eller "navn")
    func noteImage(_ name: String) -> UIImage? {
        let n = name.hasPrefix("img:") ? String(name.dropFirst(4)) : name
        guard !n.isEmpty, !n.contains("/"), !n.hasPrefix("app:") else { return nil }
        if let i = Self.noteCache.object(forKey: n as NSString) { return i }
        guard let i = UIImage(contentsOfFile: Self.noteDir.appendingPathComponent(n + ".png").path) else { return nil }
        Self.noteCache.setObject(i, forKey: n as NSString)
        return i
    }

    /// Gem et billede beskåret til et kvadrat. Svaret er navnet.
    func saveNoteImage(_ img: UIImage, name: String = LockNote.newID()) -> String? {
        let f = UIGraphicsImageRendererFormat.default()
        f.scale = 1
        let side = 180.0, k = side / max(1, min(img.size.width, img.size.height)), w = img.size.width * k, h = img.size.height * k
        let png = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: f).pngData { _ in
            img.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        }
        try? FileManager.default.createDirectory(at: Self.noteDir, withIntermediateDirectories: true)
        guard (try? png.write(to: Self.noteDir.appendingPathComponent(name + ".png"))) != nil else { return nil }
        return name
    }

    /// Slet billeder, ingen gemt låseskærm bruger mere (ved start, så Fortryd stadig virker)
    private func cleanNoteImages() {
        let used = Set((s.notes + LockScreens.load().all.flatMap(\.s.notes)).flatMap(\.images))
        for u in (try? FileManager.default.contentsOfDirectory(at: Self.noteDir, includingPropertiesForKeys: nil)) ?? []
            where !used.contains(u.deletingPathExtension().lastPathComponent) && !u.lastPathComponent.hasPrefix(Self.own) { try? FileManager.default.removeItem(at: u) }
    }

    // MARK: Dine app-ikoner

    /// Ikoner klippet ud af hjemmeskærmen (navne i `noteDir`), nyeste først. De ryddes ikke væk som andre billeder.
    @Published private(set) var ownIcons: [String] = UserDefaults.standard.stringArray(forKey: "secretkeys.icons.v1") ?? [] {
        didSet { UserDefaults.standard.set(ownIcons, forKey: "secretkeys.icons.v1") }
    }
    private static let own = "eget-"
    private static let homeSeen = "secretkeys.icons.home"

    /// Klip app-ikonerne ud af et screenshot
    nonisolated static func cutIcons(_ data: Data) -> [UIImage] {
        guard let img = UIImage(data: data), let cg = HomeStore.normalized(img).cgImage, let p = HomeStore.pixels(cg) else { return [] }
        let shot = Pixels(w: p.w, h: p.h, px: p.px)
        return IconGrid.find(shot).compactMap { image(IconGrid.cleanBadge(IconGrid.crop(shot, $0))) }
    }

    nonisolated private static func image(_ p: Pixels) -> UIImage? {
        guard let provider = CGDataProvider(data: Data(p.px) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: p.w, height: p.h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: p.w * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider, decode: nil,
                       shouldInterpolate: true, intent: .defaultIntent).map { UIImage(cgImage: $0) }
    }

    nonisolated private static func pixels(_ img: UIImage) -> Pixels? {
        img.cgImage.flatMap(HomeStore.pixels).map { Pixels(w: $0.w, h: $0.h, px: $0.px) }
    }

    /// Læg ikoner i samlingen. Dem, der er der i forvejen, springes over. Svaret er antallet af nye.
    @discardableResult
    func addIcons(_ list: [UIImage]) -> Int {
        var seen = ownIcons.compactMap { noteImage($0) }.compactMap(Self.pixels).map(IconGrid.print)
        var new: [String] = []
        for i in list {
            guard let p = Self.pixels(i) else { continue }
            let mark = IconGrid.print(p)
            guard !seen.contains(where: { IconGrid.same($0, mark) }), let n = saveNoteImage(i, name: Self.own + LockNote.newID()) else { continue }
            seen.append(mark)
            new.append(n)
        }
        if !new.isEmpty { ownIcons = new + ownIcons }
        return new.count
    }

    func removeIcon(_ name: String) {
        ownIcons.removeAll { $0 == name }
        let used = (s.notes + LockScreens.load().all.flatMap(\.s.notes)).flatMap(\.images)
        if !used.contains(name) { try? FileManager.default.removeItem(at: Self.noteDir.appendingPathComponent(name + ".png")) }
    }

    /// Ikonerne fra den falske hjemmeskærm kommer selv med, én gang for hver opsætning
    func importHomeIcons() {
        guard home.ready, let g = home.geo, let d = try? JSONEncoder().encode(g) else { return }
        let mark = "\(d.count)-\(d.reduce(UInt64(5381)) { ($0 &* 33) ^ UInt64($1) })"
        guard UserDefaults.standard.string(forKey: Self.homeSeen) != mark else { return }
        UserDefaults.standard.set(mark, forKey: Self.homeSeen)
        addIcons(home.icons().map { i in Self.pixels(i).flatMap { Self.image(IconGrid.cleanBadge($0)) } ?? i })
    }

    // MARK: Flere låseskærme

    /// Læg en gemt låseskærm på. Koden, oplåsningen og de røde tal bliver, som de er.
    func wear(_ look: LockSettings, wallpaper img: UIImage?) {
        if let img {
            if let jpg = img.jpegData(compressionQuality: 0.95) { try? jpg.write(to: Self.wallpaperURL) }
            wallpaper = img
        } else {
            removeWallpaper()
        }
        s = s.wearing(look)
        if s.depth { Task { await makeCutout() } }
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
        lastCodeAt = 0
        lastCodeOwn = false
        tapAt = 0
        if s.unlock == "typed" || (s.badges && s.badgeSource == "typed")
            || (s.clock.on && s.clock.kind == "typed" && s.clock.source != "code")
            || (s.notesOn && s.notes.contains { $0.when == "typed" || !LockNotes.used($0).isEmpty }) {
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
        startTriggers()
        tellClock(force: true)
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func stopPerform() {
        relay.stop()
        relay.onState = nil
        performing = false
        stopTriggers()
        tellClock(force: true)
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
        lastCodeAt = RelayCodec.nowMs()
        lastCodeOwn = own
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
