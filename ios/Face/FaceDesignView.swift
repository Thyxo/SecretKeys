// Tegner en egen urskive (FaceDesign). Samme kode i designeren og på uret, så forhåndsvisningen passer.
import SwiftUI
import UIKit

extension Color {
    /// "#RRGGBB"
    init(hex: String) {
        let v = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0xFFFFFF
        self.init(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
}

/// Billederne i designs, efter navn. Appen og uret fylder den fra hver deres mappe.
final class FaceImages {
    static let shared = FaceImages()
    var dir: URL
    private var cache: [String: UIImage] = [:]

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        dir = base.appendingPathComponent("Faces/img", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    /// Navnet kommer også fra pakker: kun filnavne, ingen stier
    private func url(_ name: String) -> URL? {
        guard !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber }) else { return nil }
        return dir.appendingPathComponent(name)
    }

    func image(_ name: String) -> UIImage? {
        if let i = cache[name] { return i }
        guard let d = data(name), let i = UIImage(data: d) else { return nil }
        cache[name] = i
        return i
    }

    func data(_ name: String) -> Data? { url(name).flatMap { try? Data(contentsOf: $0) } }

    @discardableResult
    func save(_ d: Data, as name: String) -> Bool {
        guard let u = url(name), (try? d.write(to: u, options: .atomic)) != nil else { return false }
        cache[name] = nil
        return true
    }

    var names: Set<String> { Set((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []) }

    /// Slet billeder, ingen skive bruger mere
    func keep(_ used: Set<String>) {
        for n in names.subtracting(used) {
            if let u = url(n) { try? FileManager.default.removeItem(at: u) }
            cache[n] = nil
        }
    }
}

struct FaceDesignView: View {
    let design: FaceDesign
    let input: FaceInput
    let size: CGSize

    var body: some View {
        let geo = FaceGeo(design, w: size.width, h: size.height)
        ZStack {
            Color(hex: design.background)
            ForEach(design.layers) { l in
                if !l.hidden {
                    let f = geo.frame(l)
                    LayerView(l: l, input: input, forget: design.forget, w: f.w, h: f.h, k: geo.k)
                        .frame(width: f.w, height: f.h)
                        .rotationEffect(.degrees(l.rotation))
                        .opacity(l.opacity)
                        .position(x: f.cx, y: f.cy)
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }
}

private struct LayerView: View {
    let l: FaceLayer
    let input: FaceInput
    let forget: Int
    let w: CGFloat
    let h: CGFloat
    let k: CGFloat

    var body: some View {
        switch l.kind {
        case .text: text
        case .ring: ring
        case .shape: shape
        case .icon:
            Image(systemName: l.symbol)
                .resizable()
                .scaledToFit()
                .foregroundStyle(Color(hex: l.color))
                .frame(width: w, height: h)
        case .image: image
        case .dial: DialView(l: l, k: k)
        case .hands: HandsView(l: l, date: input.date, k: k)
        }
    }

    // MARK: Tekst

    private var text: some View {
        let alignment: Alignment = l.align == "leading" ? .leading : l.align == "trailing" ? .trailing : .center
        let multi: TextAlignment = l.align == "leading" ? .leading : l.align == "trailing" ? .trailing : .center
        return Text(input.text(l, forget: forget))
            .font(FaceFont.font(l, size: l.size * k))
            .kerning(l.kerning * k)
            .foregroundStyle(Color(hex: l.color))
            .multilineTextAlignment(multi)
            .lineLimit(max(1, l.lines))
            .minimumScaleFactor(l.fit ? 0.2 : 1)
            .truncationMode(.tail)
            .frame(width: w, height: h, alignment: alignment)
    }

    // MARK: Ring

    private var ring: some View {
        let line = max(0.5, l.line * k)
        return ZStack {
            Circle().stroke(Color(hex: l.color2).opacity(l.track), lineWidth: line)
            Circle().trim(from: 0, to: max(0.0001, input.amount(l)))
                .stroke(Color(hex: l.color), style: StrokeStyle(lineWidth: line, lineCap: l.round ? .round : .butt))
                .rotationEffect(.degrees(-90))
        }
        .padding(line / 2)
    }

    // MARK: Form og billede

    private var outline: AnyShape {
        switch l.shape {
        case "circle": return AnyShape(Ellipse())
        case "capsule": return AnyShape(Capsule())
        default: return AnyShape(RoundedRectangle(cornerRadius: min(l.radius * k, min(w, h) / 2), style: .continuous))
        }
    }

    @ViewBuilder private var shape: some View {
        if l.line > 0 {
            outline.stroke(Color(hex: l.color), lineWidth: l.line * k).padding(l.line * k / 2)
        } else {
            outline.fill(Color(hex: l.color))
        }
    }

    @ViewBuilder private var image: some View {
        if let i = FaceImages.shared.image(l.image) {
            Image(uiImage: i).resizable().scaledToFill().frame(width: w, height: h).clipShape(outline)
        } else {
            outline.fill(Color(white: 0.2)).overlay { Image(systemName: "photo").foregroundStyle(.gray) }
        }
    }
}

// MARK: - Skrift

enum FaceFont {
    static let weights: [Font.Weight] = [.ultraLight, .thin, .light, .regular, .medium, .semibold, .bold, .heavy, .black]

    static func font(_ l: FaceLayer, size: CGFloat) -> Font {
        let weight = weights[max(1, min(9, l.weight)) - 1]
        let design: Font.Design = l.design == "rounded" ? .rounded : l.design == "serif" ? .serif : l.design == "mono" ? .monospaced : .default
        let width: Font.Width = l.width == "compressed" ? .compressed : l.width == "condensed" ? .condensed : l.width == "expanded" ? .expanded : .standard
        let f = Font.system(size: max(1, size), weight: weight, design: design).width(width)
        return l.monoDigits ? f.monospacedDigit() : f
    }
}

// MARK: - Analog

/// Streger og tal rundt i en cirkel, der fylder rammen
private struct DialView: View {
    let l: FaceLayer
    let k: CGFloat

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) / 2
            func at(_ a: Double, _ r: CGFloat) -> CGPoint { CGPoint(x: c.x + CGFloat(sin(a)) * r, y: c.y - CGFloat(cos(a)) * r) }
            let n = max(0, l.ticks)
            for i in 0..<n {
                let hour = i * 12 % n == 0
                let a = Double(i) / Double(n) * 2 * .pi
                var p = Path()
                p.move(to: at(a, r * (hour ? 0.88 : 0.93)))
                p.addLine(to: at(a, r))
                ctx.stroke(p, with: .color(Color(hex: l.color)), lineWidth: r * (hour ? 0.016 : 0.009))
            }
            guard l.numbers > 0 else { return }
            let ring = (n > 0 ? r * 0.86 : r) - l.size * k * 0.7
            for i in 1...12 where l.numbers == 12 || i % 3 == 0 {
                let t = Text("\(i)").font(FaceFont.font(l, size: l.size * k)).foregroundStyle(Color(hex: l.color2))
                ctx.draw(t, at: at(Double(i) / 12 * 2 * .pi, ring))
            }
        }
    }
}

private struct HandsView: View {
    let l: FaceLayer
    let date: Date
    let k: CGFloat

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) / 2
            let t = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
            let sec = Double(t.second ?? 0)
            let min = Double(t.minute ?? 0) + sec / 60
            let hour = Double((t.hour ?? 0) % 12) + min / 60
            func at(_ a: Double, _ r: CGFloat) -> CGPoint { CGPoint(x: c.x + CGFloat(sin(a)) * r, y: c.y - CGFloat(cos(a)) * r) }
            func line(_ from: CGPoint, _ to: CGPoint, _ color: Color, _ width: CGFloat) {
                var p = Path()
                p.move(to: from)
                p.addLine(to: to)
                ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            func dot(_ r: CGFloat, _ color: Color) {
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(color))
            }
            let main = Color(hex: l.color), second = Color(hex: l.color2)
            let lw = max(1, l.line * k)
            for (a, len) in [(hour / 12 * 2 * .pi, r * 0.56), (min / 60 * 2 * .pi, r * 0.86)] {
                line(c, at(a, len), main, lw * 0.45)                    // smal ved midten, bred udad, som Apples
                line(at(a, r * 0.17), at(a, len), main, lw)
            }
            dot(lw * 0.6, main)
            if l.seconds {
                let a = sec / 60 * 2 * .pi
                line(at(a + .pi, r * 0.14), at(a, r), second, max(0.6, lw * 0.22))
                dot(lw * 0.45, second)
            }
        }
    }
}
