// Låseskærmens lag: baggrund, ur, dato, motiv foran uret, knapper og statuslinje.
// Bruges af Perform, editoren og den lille forhåndsvisning, så de altid ser ens ud.
// Målt på ægte iOS 26 (iPhone 15 Pro, 393 × 852 pt) og skaleret til `size`.
import CoreText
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

    var body: some View {
        ZStack {
            if let w = lock.wallpaper {
                LockWallpaper(image: w, s: lock.s, size: size)
                if p > 0, let b = lock.blurred {
                    LockWallpaper(image: b, s: lock.s, size: size).opacity(Double(p) * lock.s.passcodeBlur)
                }
            } else {
                LinearGradient(colors: [Color(red: 0.05, green: 0.10, blue: 0.28), Color(red: 0.30, green: 0.16, blue: 0.45),
                                        Color(red: 0.80, green: 0.38, blue: 0.36)], startPoint: .top, endPoint: .bottom)
            }
            Color.black.opacity(lock.s.dim + Double(p) * 0.28)
        }
        .frame(width: size.width, height: size.height)
    }
}

/// Motivet i billedet foran uret (Dybde)
struct LockSubject: View {
    @ObservedObject var lock: LockModel
    let size: CGSize

    var body: some View {
        if lock.s.depth, let c = lock.cutout {
            LockWallpaper(image: c, s: lock.s, size: size)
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

/// Uret: ægte Liquid Glass (iOS 26), tegnet glas (sløret, lysnet baggrund i cifrenes form med en lys kant) eller dækkende farve
struct LockClock: View {
    @ObservedObject var lock: LockModel
    let time: String
    let size: CGSize
    /// Ægte Liquid Glass bryder lyset i faste mål, så i den lille forhåndsvisning tegnes det
    var real = true

    static let top = 114.0
    static var hasLiquid: Bool { if #available(iOS 26.0, *) { return true } else { return false } }

    var body: some View {
        let s = lock.s, sy = size.height / 852
        let shape = ClockShape(path: lock.clockPath(time), top: (Self.top + s.clockY) * sy, height: s.clockSize * sy)
        let color = s.clockColor.isEmpty ? Color.white : Color(hex: s.clockColor)
        if s.clockGlass, s.clockLiquid, real, #available(iOS 26.0, *) {
            // Cifrenes egne kanter er glassets form. Ingen compositingGroup her: glasset skal kunne se baggrunden.
            let tint = max(0, (s.clockOpacity - 0.3) / 0.7) * (s.clockColor.isEmpty ? 0.45 : 0.75)
            Color.clear
                .frame(width: size.width, height: size.height)
                .glassEffect(.clear.tint(color.opacity(tint)), in: shape)
        } else if s.clockGlass, let b = lock.blurred ?? lock.wallpaper {
            ZStack {
                LockWallpaper(image: b, s: s, size: size)
                    .brightness(0.10)
                    .saturation(1.2)
                    .overlay(color.opacity((s.clockColor.isEmpty ? 0.34 : 0.6) * s.clockOpacity))
                    .mask(shape)
                shape.fill(.white.opacity(0.08)).blendMode(.plusLighter)
                // Lyset fanger glassets kant: mest foroven, lidt forneden
                shape.stroke(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.12), .white.opacity(0.4)], startPoint: .top, endPoint: .bottom),
                             lineWidth: 1.6 * sy)
                    .mask(shape)
            }
            .compositingGroup()
            .shadow(color: .black.opacity(0.12), radius: 10 * sy, y: 2 * sy)
        } else {
            shape.fill(color.opacity(s.clockOpacity))
                .shadow(color: .black.opacity(0.12), radius: 8 * sy, y: 2 * sy)
        }
    }
}

/// Dato, knapper, streg og tekst nederst
struct LockExtras: View {
    let s: LockSettings
    let size: CGSize
    let date: Date
    /// Editoren tegner selv knapperne (de kan trykkes på)
    var buttons = true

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
                if !s.leftButton.isEmpty { QuickButton(symbol: s.leftButton, d: 56 * sx, icon: 24 * sx).position(x: 75 * sx, y: 773 * sy) }
                if !s.rightButton.isEmpty { QuickButton(symbol: s.rightButton, d: 56 * sx, icon: 23 * sx).position(x: 318 * sx, y: 773 * sy) }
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

/// Statuslinjen, når iPhonens egen er skjult (ClockPlus): den ægte ville vise den rigtige tid.
struct FakeStatusBar: View {
    /// Operatøren på låseskærmen, klokken på hjemmeskærmen
    let left: String
    let clock: Bool
    let s: LockSettings
    let size: CGSize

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
                .position(x: 66 * sx, y: 30 * sy)
            HStack(spacing: 6 * sx) {
                Image(systemName: "cellularbars").font(.system(size: 14.5 * sx, weight: .semibold))
                Image(systemName: "wifi").font(.system(size: 14.5 * sx, weight: .semibold))
                battery(sx)
            }
            .fixedSize()
            .position(x: 321.5 * sx, y: 30 * sy)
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

    var body: some View {
        let screen = UIScreen.main.bounds.size
        let size = CGSize(width: screen.width * height / screen.height, height: height)
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let shown = lock.clockDate(ctx.date)
            ZStack {
                LockBackground(lock: lock, size: size)
                LockClock(lock: lock, time: lock.timeText(shown), size: size, real: false)
                LockSubject(lock: lock, size: size)
                LockExtras(s: lock.s, size: size, date: shown)
            }
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: 0.13 * size.width, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 0.13 * size.width, style: .continuous).stroke(Color(white: 0.3), lineWidth: 1.5) }
        }
    }
}
