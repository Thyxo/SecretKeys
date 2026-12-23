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
        var input = input
        let _ = (input.clock = design.clock)
        ZStack {
            Color(hex: design.background)
            ForEach(design.layers) { l in
                if input.shows(l, forget: design.forget) {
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

/// Ét lag med effekter: skygge om det hele, kant uden om, og farven med gradient og relief
private struct LayerView: View {
    let l: FaceLayer
    let input: FaceInput
    let forget: Int
    let w: CGFloat
    let h: CGFloat
    let k: CGFloat

    var body: some View {
        if l.shadow > 0 {
            outlined
                .compositingGroup()
                .shadow(color: Color(hex: l.shadowColor).opacity(l.shadow), radius: l.shadowBlur * k / 2, x: l.shadowX * k, y: l.shadowY * k)
        } else {
            outlined
        }
    }

    // MARK: Kant

    @ViewBuilder private var outlined: some View {
        if l.outline > 0 {
            let o = l.outline * k
            ZStack {
                switch l.kind {
                case .shape where l.line > 0:
                    outline.stroke(Color(hex: l.outlineColor), lineWidth: l.line * k + 2 * o).padding(l.line * k / 2)
                case .shape, .image:
                    outline.stroke(Color(hex: l.outlineColor), lineWidth: 2 * o)
                default:
                    // Tekst og ikoner har ingen kant i SwiftUI: kopier hele vejen rundt giver den
                    ForEach(0..<12, id: \.self) { i in
                        let a = Double(i) / 12 * 2 * .pi
                        content(tint: l.outlineColor).offset(x: CGFloat(cos(a)) * o, y: CGFloat(sin(a)) * o)
                    }
                }
                content(tint: nil)
            }
        } else {
            content(tint: nil)
        }
    }

    /// `tint` = hele laget i én farve (kanten)
    @ViewBuilder private func content(tint: String?) -> some View {
        switch l.kind {
        case .text: text(tint)
        case .ring: ring(tint)
        case .shape: shape
        case .icon:
            Image(systemName: l.symbol)
                .resizable()
                .scaledToFit()
                .foregroundStyle(paint(tint))
                .frame(width: w, height: h)
        case .image: image
        case .dial: DialView(l: l, k: k, tint: tint)
        case .hands: HandsView(l: l, date: input.date(l), k: k, tint: tint)
        }
    }

    // MARK: Farve

    private func paint(_ tint: String?) -> AnyShapeStyle {
        if let tint { return AnyShapeStyle(Color(hex: tint)) }
        let colors = [Color(hex: l.color), Color(hex: l.gradientColor)]
        switch l.gradient {
        case "linear":
            let a = l.gradientAngle * .pi / 180
            let dx = cos(a) / 2, dy = sin(a) / 2
            return relief(LinearGradient(colors: colors, startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy), endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy)))
        case "radial":
            return relief(RadialGradient(colors: colors, center: .center, startRadius: 0, endRadius: max(w, h) / 2))
        case "angular":
            return relief(AngularGradient(colors: colors, center: .center, startAngle: .zero, endAngle: .degrees(l.kind == .ring ? l.arcSpan : 360)))
        default:
            return relief(Color(hex: l.color))
        }
    }

    /// Emboss: lys og mørk indre skygge fra hver sin side
    private func relief<S: ShapeStyle>(_ s: S) -> AnyShapeStyle {
        guard l.emboss != "none" else { return AnyShapeStyle(s) }
        let d = max(0.4, l.embossSize * k), up = l.emboss == "raised"
        let light = Color.white.opacity(0.65), dark = Color.black.opacity(0.6)
        return AnyShapeStyle(s
            .shadow(.inner(color: up ? light : dark, radius: d / 2, x: d / 2, y: d / 2))
            .shadow(.inner(color: up ? dark : light, radius: d / 2, x: -d / 2, y: -d / 2)))
    }

    // MARK: Tekst

    private func text(_ tint: String?) -> some View {
        let alignment: Alignment = l.align == "leading" ? .leading : l.align == "trailing" ? .trailing : .center
        let multi: TextAlignment = l.align == "leading" ? .leading : l.align == "trailing" ? .trailing : .center
        return Text(input.text(l, forget: forget))
            .font(FaceFont.font(l, size: l.size * k))
            .kerning(l.kerning * k)
            .foregroundStyle(paint(tint))
            .multilineTextAlignment(multi)
            .lineLimit(max(1, l.lines))
            .minimumScaleFactor(l.fit ? 0.2 : 1)
            .truncationMode(.tail)
            .frame(width: w, height: h, alignment: alignment)
    }

    // MARK: Ring

    private func ring(_ tint: String?) -> some View {
        let line = max(0.5, l.line * k)
        let span = max(0.02, min(1, l.arcSpan / 360))
        let style = StrokeStyle(lineWidth: line, lineCap: l.round ? .round : .butt)
        return ZStack {
            Circle().trim(from: 0, to: span).stroke(Color(hex: tint ?? l.color2).opacity(tint == nil ? l.track : 1), style: style)
            Circle().trim(from: 0, to: max(0.0001, input.amount(l) * span)).stroke(paint(tint), style: style)
        }
        .rotationEffect(.degrees(l.arcStart - 90))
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
            outline.stroke(paint(nil), lineWidth: l.line * k).padding(l.line * k / 2)
        } else {
            outline.fill(paint(nil))
        }
    }

    @ViewBuilder private var image: some View {
        if let i = FaceImages.shared.image(l.image) {
            Image(uiImage: i).resizable().scaledToFill()
                .frame(width: w, height: h)
                .saturation(l.saturation)
                .blur(radius: l.blur * k, opaque: l.blur > 0)
                .overlay { Color.black.opacity(l.dim) }
                .clipShape(outline)
                .overlay {
                    if l.emboss != "none" {
                        let up = l.emboss == "raised"
                        outline
                            .stroke(LinearGradient(colors: up ? [.white.opacity(0.7), .black.opacity(0.7)] : [.black.opacity(0.7), .white.opacity(0.7)],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: max(0.8, l.embossSize * k))
                            .clipShape(outline)
                    }
                }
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
    let tint: String?

    private static let roman = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII"]

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) / 2
            func at(_ a: Double, _ r: CGFloat) -> CGPoint { CGPoint(x: c.x + CGFloat(sin(a)) * r, y: c.y - CGFloat(cos(a)) * r) }
            let n = max(0, l.ticks)
            let long = 0.12 * l.tickLength, short = 0.07 * l.tickLength
            for i in 0..<n {
                let hour = l.hourTicks && i * 12 % n == 0
                let a = Double(i) / Double(n) * 2 * .pi
                var p = Path()
                p.move(to: at(a, r * (1 - (hour ? long : short))))
                p.addLine(to: at(a, r))
                ctx.stroke(p, with: .color(Color(hex: tint ?? l.color)), lineWidth: r * (hour ? 0.016 : 0.009) * l.tickWidth)
            }
            guard l.numbers > 0 else { return }
            let ring = (n > 0 ? r * (0.98 - (l.hourTicks ? long : short)) : r) - l.size * k * 0.7
            for i in 1...12 where l.numbers == 12 || i % 3 == 0 {
                let t = Text(l.roman ? Self.roman[i - 1] : "\(i)").font(FaceFont.font(l, size: l.size * k)).foregroundStyle(Color(hex: tint ?? l.color2))
                ctx.draw(t, at: at(Double(i) / 12 * 2 * .pi, ring))
            }
        }
    }
}

private struct HandsView: View {
    let l: FaceLayer
    let date: Date
    let k: CGFloat
    let tint: String?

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
            let main = Color(hex: tint ?? l.color), second = Color(hex: tint ?? l.color2)
            let lw = max(1, l.line * k)
            func hand(_ a: Double, _ len: CGFloat) {
                switch l.handStyle {
                case "bar":
                    line(c, at(a, len), main, lw)
                case "pointed":
                    let side = a + .pi / 2
                    var p = Path()
                    let base = at(a + .pi, r * 0.08)
                    func shift(_ q: CGPoint, _ d: CGFloat) -> CGPoint { CGPoint(x: q.x + CGFloat(sin(side)) * d, y: q.y - CGFloat(cos(side)) * d) }
                    p.move(to: shift(base, lw * 0.6))
                    p.addLine(to: at(a, len))
                    p.addLine(to: shift(base, -lw * 0.6))
                    p.closeSubpath()
                    ctx.fill(p, with: .color(main))
                default:
                    line(c, at(a, len), main, lw * 0.45)                    // smal ved midten, bred udad, som Apples
                    line(at(a, r * 0.17), at(a, len), main, lw)
                }
            }
            if l.hourHand { hand(hour / 12 * 2 * .pi, r * 0.56) }
            if l.minuteHand { hand(min / 60 * 2 * .pi, r * 0.86) }
            if l.dot { dot(lw * 0.6, main) }
            if l.seconds {
                let a = sec / 60 * 2 * .pi
                line(at(a + .pi, r * 0.14), at(a, r), second, max(0.6, lw * 0.22))
                if l.dot { dot(lw * 0.45, second) }
            }
        }
    }
}
