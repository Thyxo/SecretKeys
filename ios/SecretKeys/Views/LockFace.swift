// Låseskærmens lag: baggrund, ur, dato, motiv foran uret, knapper og statuslinje.
// Bruges af Perform, editoren og den lille forhåndsvisning, så de altid ser ens ud.
// Målt på ægte iOS 26 (iPhone 15 Pro, 393 × 852 pt) og skaleret til `size`.
import CoreText
import Network
import SwiftUI
import UIKit

/// Baggrundens udsnit (samme for billedet, den slørede kopi og motivet)
struct LockWallpaper: View {
    let image: UIImage
    let s: LockSettings
    let size: CGSize

    var body: some View {
        Image(uiImage: image).resizable().scaledToFill()
            .frame(width: size.width, height: size.height)
            .scaleEffect(s.wallZoom)
            .offset(x: s.wallX * size.width, y: s.wallY * size.height)
            .frame(width: size.width, height: size.height)
            .clipped()
    }
}

struct LockBackground: View {
    @ObservedObject var lock: LockModel
    let size: CGSize
    /// 0 = låseskærm, 1 = kode-skærm
    var p: CGFloat = 0
    /// Mørket bag notifikationerne nederst, og hele skærmen mørk (Notifikationscenter)
    var shade = 0.0
    var open = 0.0

    var body: some View {
        ZStack {
            if let w = lock.wallpaper {
                LockWallpaper(image: w, s: lock.s, size: size)
                if lock.s.softTop, let b = lock.softened {
                    // Målt på iOS 26: fuldt ned til 250 pt, væk ved 360 pt
                    LockWallpaper(image: b, s: lock.s, size: size)
                        .mask {
                            LinearGradient(stops: [.init(color: .black.opacity(0.78), location: 250.0 / 852), .init(color: .clear, location: 360.0 / 852)],
                                           startPoint: .top, endPoint: .bottom)
                        }
                }
                if p > 0, let b = lock.blurred {
                    LockWallpaper(image: b, s: lock.s, size: size).opacity(Double(p) * lock.s.passcodeBlur)
                }
            } else {
                LinearGradient(colors: [Color(red: 0.05, green: 0.10, blue: 0.28), Color(red: 0.30, green: 0.16, blue: 0.45),
                                        Color(red: 0.80, green: 0.38, blue: 0.36)], startPoint: .top, endPoint: .bottom)
            }
            Color.black.opacity(lock.s.dim + Double(p) * 0.28)
            NoteShade(size: size).opacity(shade * (1 - open))
            Color.black.opacity(0.5 * open)
        }
        .frame(width: size.width, height: size.height)
    }
}

/// Mørket bag notifikationerne: 0 % ved 200 pt, 34,5 % fra 500 pt og ned (målt på iOS 26)
struct NoteShade: View {
    let size: CGSize

    var body: some View {
        let a = 200.0 / 852, b = 500.0 / 852
        LinearGradient(stops: [(0, 0), (0.25, 0.156), (0.5, 0.5), (0.75, 0.844), (1, 1)].map { (t, v) in
            Gradient.Stop(color: .black.opacity(0.345 * v), location: a + (b - a) * t)
        }, startPoint: .top, endPoint: .bottom)
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }
}

/// Motivet i billedet foran uret (Dybde)
struct LockSubject: View {
    @ObservedObject var lock: LockModel
    let size: CGSize
    var shade = 0.0

    var body: some View {
        if lock.s.depth, let c = lock.cutout {
            let subject = LockWallpaper(image: c, s: lock.s, size: size)
            subject
                .overlay { NoteShade(size: size).mask(subject).opacity(shade) }
                // Samme mørke som baggrunden, men kun på motivet
                .colorMultiply(Color(white: 1 - lock.s.dim))
                .allowsHitTesting(false)
        }
    }
}

// MARK: - Uret

/// Cifrene som form: højden er præcis, og bredden følger skriften. `path` er 1 høj og centreret om x = 0.
struct ClockShape: Shape {
    let path: CGPath
    let top: CGFloat
    let height: CGFloat

    func path(in r: CGRect) -> Path {
        var t = CGAffineTransform(a: height, b: 0, c: 0, d: height, tx: r.midX, ty: r.minY + top)
        return path.copy(using: &t).map { Path($0) } ?? Path()
    }

    /// Teksten som én sti. Højden måles på "0", så uret ikke hopper, når cifrene skifter.
    static func make(_ text: String, _ font: CTFont) -> CGPath {
        func line(_ s: String) -> CTLine {
            CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
        }
        let ref = CTLineGetBoundsWithOptions(line("0"), .useGlyphPathBounds)
        let out = CGMutablePath()
        for run in (CTLineGetGlyphRuns(line(text)) as? [CTRun]) ?? [] {
            let n = CTRunGetGlyphCount(run)
            guard n > 0 else { continue }
            var glyphs = [CGGlyph](repeating: 0, count: n)
            var at = [CGPoint](repeating: .zero, count: n)
            CTRunGetGlyphs(run, CFRange(location: 0, length: n), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: n), &at)
            let attrs = CTRunGetAttributes(run) as NSDictionary
            // Mangler et tegn i skriften, vælger Core Text en anden til det
            let f = attrs[kCTFontAttributeName as String].map { $0 as! CTFont } ?? font
            for i in 0..<n {
                if let g = CTFontCreatePathForGlyph(f, glyphs[i], nil) { out.addPath(g, transform: CGAffineTransform(translationX: at[i].x, y: at[i].y)) }
            }
        }
        guard ref.height > 0, !out.isEmpty else { return out }
        let k = 1 / ref.height
        var t = CGAffineTransform(a: k, b: 0, c: 0, d: -k, tx: -out.boundingBoxOfPath.midX * k, ty: ref.maxY * k)
        // Variable skrifter bygger cifre af dele, der ligger over hinanden: saml dem, så kun yderkanten er tilbage
        return (out.copy(using: &t) ?? out).normalized()
    }
}

/// Uret: glas som på iPhonens egen låseskærm (Glass/ClockGlass) eller dækkende farve
struct LockClock: View {
    @ObservedObject var lock: LockModel
    let time: String
    let size: CGSize
    /// false = et stillbillede (forhåndsvisning og miniaturer)
    var real = true
    /// Det lave ur, når notifikationerne skal have pladsen
    var compact = false
    var shade = 0.0
    var open = 0.0

    static let top = 114.0

    var body: some View {
        let s = lock.s, sy = size.height / 852
        let f = lock.clockFace(time, compact: compact)
        let shape = ClockShape(path: f.path, top: f.top * sy, height: f.height * sy)
        let color = s.clockColor.isEmpty ? Color.white : Color(hex: s.clockColor)
        if s.clockGlass, let glass = ClockGlass.shared {
            let look = GlassLook(key: f.key, path: f.path, top: f.top * sy, height: f.height * sy, round: s.clockRound, color: rgb(color), strength: s.clockOpacity,
                                 tinted: !s.clockColor.isEmpty, wallpaper: lock.backdrop, zoom: s.wallZoom, pan: CGPoint(x: s.wallX, y: s.wallY),
                                 dim: 1 - (1 - s.dim) * (1 - 0.5 * open), noteShade: shade)
            if real {
                GlassClockView(glass: glass, look: look, size: size, moves: s.clockShine)
                    .frame(width: size.width, height: min(size.height, (f.top + f.height + 30) * sy))
                    .frame(width: size.width, height: size.height, alignment: .top)
                    .allowsHitTesting(false)
            } else if let img = glass.image(look, size: size) {
                Image(uiImage: img).resizable().frame(width: size.width, height: size.height)
            }
        } else {
            shape.fill(color.opacity(s.clockOpacity))
                .shadow(color: .black.opacity(0.12), radius: 8 * sy, y: 2 * sy)
        }
    }

    private func rgb(_ c: Color) -> SIMD3<Float> {
        let r = c.resolve(in: EnvironmentValues())
        return SIMD3(r.red, r.green, r.blue)
    }
}

/// Dato, knapper, streg og tekst nederst
struct LockExtras: View {
    let s: LockSettings
    let size: CGSize
    let date: Date
    /// Editoren tegner selv knapperne (de kan trykkes på)
    var buttons = true
    /// "2 notifikationer" mellem knapperne (Vis som: Antal)
    var count = ""

    static func dateLine(_ s: LockSettings, _ d: Date) -> String {
        switch s.dateMode {
        case "none": return ""
        case "text": return s.dateText
        default:
            let c = Calendar.current.dateComponents([.weekday, .day, .month], from: d)
            return LockLogic.dateLine(weekday: c.weekday ?? 1, day: c.day ?? 1, month: c.month ?? 1)
        }
    }

    var body: some View {
        let sx = size.width / 393, sy = size.height / 852
        ZStack(alignment: .topLeading) {
            Text(Self.dateLine(s, date))
                .font(.system(size: 22 * sx, weight: .semibold))
                .foregroundStyle(.white.opacity(0.95))
                .shadow(color: .black.opacity(0.12), radius: 6 * sx, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: 350 * sx)
                .position(x: size.width / 2, y: 93 * sy)
            if s.grabber {
                Capsule().fill(.white.opacity(0.42))
                    .frame(width: 55 * sx, height: 2.4 * sx)
                    .position(x: 321.5 * sx, y: 45 * sy)
            }
            if buttons {
                if !s.leftButton.isEmpty { QuickButton(symbol: s.leftButton, d: 57.7 * sx, icon: 24 * sx).position(x: 75 * sx, y: 773 * sy) }
                if !s.rightButton.isEmpty { QuickButton(symbol: s.rightButton, d: 57.7 * sx, icon: 23 * sx).position(x: 318 * sx, y: 773 * sy) }
            }
            if !count.isEmpty {
                HStack(spacing: 6.3 * sx) {
                    Circle().fill(.white).frame(width: 11.3 * sx, height: 11.3 * sx)
                    Text(count).font(.system(size: 15 * sx))
                }
                .foregroundStyle(.white)
                .fixedSize()
                .position(x: size.width / 2, y: 772.7 * sy)
            }
            if s.homeBar {
                Capsule().fill(.white)
                    .frame(width: 140 * sx, height: 5 * sx)
                    .position(x: size.width / 2, y: 841.6 * sy)
            }
            if !s.footer.isEmpty {
                Text(s.footer)
                    .font(.system(size: 13 * sx, weight: .regular))
                    .foregroundStyle(.white.opacity(0.92))
                    .fixedSize()
                    .position(x: size.width / 2, y: 819 * sy)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// Er telefonen på wi-fi lige nu? (til den tegnede statuslinje)
final class NetKind: @unchecked Sendable {
    static let shared = NetKind()
    private let monitor = NWPathMonitor()
    private(set) var wifi = true

    private init() {
        monitor.pathUpdateHandler = { [weak self] p in
            let on = p.usesInterfaceType(.wifi)
            DispatchQueue.main.async { self?.wifi = on }
        }
        monitor.start(queue: .global(qos: .utility))
    }
}

/// Statuslinjen, når iPhonens egen er skjult (ClockPlus): den ægte ville vise den rigtige tid.
struct FakeStatusBar: View {
    /// Operatøren på låseskærmen, klokken på hjemmeskærmen
    let left: String
    let clock: Bool
    let s: LockSettings
    let size: CGSize
    /// Den korte linje ved siden af den store island: tid, net og batteri
    var short = false

    private var level: Double {
        let b = Double(UIDevice.current.batteryLevel)
        return b < 0 ? 1 : b
    }

    var body: some View {
        let sx = size.width / 393, sy = size.height / 852
        ZStack(alignment: .topLeading) {
            Text(left)
                .font(.system(size: (clock ? 17 : 15) * sx, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: 88 * sx)
                .position(x: (short ? 52.8 : 66) * sx, y: (short ? 29.3 : 30) * sy)
            HStack(spacing: 6 * sx) {
                if !short { Image(systemName: "cellularbars").font(.system(size: 14.5 * sx, weight: .semibold)) }
                if !short || NetKind.shared.wifi {
                    Image(systemName: "wifi").font(.system(size: 14.5 * sx, weight: .semibold))
                } else {
                    Text("5G").font(.system(size: 14 * sx, weight: .medium))
                }
                battery(sx)
            }
            .fixedSize()
            .position(x: (short ? 338 : 321.5) * sx, y: (short ? 29.3 : 30) * sy)
        }
        .foregroundStyle(.white)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private func battery(_ k: CGFloat) -> some View {
        HStack(spacing: 1 * k) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4.2 * k, style: .continuous).fill(.white.opacity(s.batteryNumber ? 0.45 : 0))
                if !s.batteryNumber {
                    RoundedRectangle(cornerRadius: 4.2 * k, style: .continuous).stroke(.white.opacity(0.45), lineWidth: 1 * k)
                }
                Rectangle().fill(.white)
                    .frame(width: 25 * k * level)
                    .frame(width: 25 * k, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: (s.batteryNumber ? 4.2 : 2.6) * k, style: .continuous))
                    .padding(s.batteryNumber ? 0 : 2 * k)
                if s.batteryNumber {
                    Text("\(Int((level * 100).rounded()))")
                        .font(.system(size: 11 * k, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 25 * k)
                }
            }
            .frame(width: 25 * k, height: 13 * k)
            Capsule().fill(.white.opacity(0.5)).frame(width: 1.4 * k, height: 4 * k)
        }
    }
}

/// Hele låseskærmen i en vilkårlig størrelse (forhåndsvisning)
struct LockPreview: View {
    @ObservedObject var lock: LockModel
    let height: CGFloat
    /// Et bestemt tidspunkt (miniaturen), ellers går uret
    var still: Date?

    var body: some View {
        if let still { face(still) } else { TimelineView(.periodic(from: .now, by: 1)) { ctx in face(ctx.date) } }
    }

    private func face(_ now: Date) -> some View {
        let screen = UIScreen.main.bounds.size
        let size = CGSize(width: screen.width * height / screen.height, height: height)
        let shown = lock.clockDate(now)
        let notes = lock.previewNotes(now).filter { !$0.note.old }
        let cards = !notes.isEmpty && lock.s.noteStyle != "count"
        let compact = cards && NoteLayout.needsRoom(notes, lock.s)
        return ZStack {
            LockBackground(lock: lock, size: size, shade: cards ? 1 : 0)
            LockClock(lock: lock, time: lock.timeText(shown), size: size, real: false, compact: compact, shade: cards ? 1 : 0)
            if !compact { LockSubject(lock: lock, size: size, shade: cards ? 1 : 0) }
            LockExtras(s: lock.s, size: size, date: shown, count: notes.isEmpty || cards ? "" : LockNotes.countText(notes))
            if cards { NoteStack(lock: lock, notes: notes, size: size, stacked: lock.s.noteStyle == "stack") }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(name: NoteLayout.space)
        .clipShape(RoundedRectangle(cornerRadius: 0.13 * size.width, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 0.13 * size.width, style: .continuous).stroke(Color(white: 0.3), lineWidth: 1.5) }
    }
}
