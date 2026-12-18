// Perform: den falske iOS 26-låseskærm. Tilskueren stryger op og taster en kode. Hvert ciffer går til relæet
// (feltet `lock`), så uret og Peek viser det. Din kode (eller tilskuerens eget tal) låser op til den falske
// hjemmeskærm; alt andet ryster som en forkert kode.
//
// Hemmeligt:
//   Hold øverst til højre 1 sek.   → ud af Perform (også fra hjemmeskærmen). Zonen = et app-ikon i hjørnet.
//   3 tryk på et tomt sted på hjemmeskærmen → lås igen
import SwiftUI
import UIKit

struct PerformView: View {
    @ObservedObject var lock: LockModel
    @ObservedObject var home: HomeStore

    enum Phase { case lock, code, home }

    @State private var phase: Phase = .lock
    /// 0 = låseskærm, 1 = kode-skærm (følger fingeren)
    @State private var p: CGFloat = 0
    @State private var dragging = false
    @State private var code = ""
    @State private var attempt = 1
    @State private var shakes: CGFloat = 0
    @State private var busy = false
    @State private var homeIn: CGFloat = 0

    private var s: LockSettings { lock.s }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let ins = geo.safeAreaInsets
            ZStack {
                Color.black
                background(size)

                if phase != .home || homeIn < 1 {
                    lockContent(size: size, ins: ins)
                        .offset(y: -p * 70)
                        .opacity(Double(max(0, 1 - p * 1.6)))
                        .allowsHitTesting(phase == .lock)

                    if p > 0.01 {
                        PasscodePad(lock: lock, size: size, code: code, shakes: shakes,
                                    onKey: press, onDelete: deleteOrCancel)
                            .opacity(Double(min(1, max(0, (p - 0.25) / 0.75))))
                            .scaleEffect(1.06 - 0.06 * p)
                            .allowsHitTesting(phase == .code && !busy)
                    }
                }

                if phase == .home, let g = home.geo, home.ready {
                    FakeHomeScreen(geo: g, pages: home.pages, bottoms: home.bottoms,
                                   badges: g.badges(s, number: lock.badgeNumber), style: s) { relock() }
                        .scaleEffect(1.18 - 0.18 * homeIn)
                        .opacity(Double(homeIn))
                        .blur(radius: (1 - homeIn) * 12)
                }

                if phase != .home {
                    IslandOverlay(p: p, size: size, pill: s.island)
                        .allowsHitTesting(false)
                }

                zones(size: size)
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .gesture(swipeUp(size), including: phase == .lock ? .all : .subviews)
        }
        .ignoresSafeArea()
        .statusBarHidden(false)
        .preferredColorScheme(.dark)
    }

    // MARK: Baggrund

    @ViewBuilder
    private func background(_ size: CGSize) -> some View {
        ZStack {
            if let w = lock.wallpaper {
                Image(uiImage: w).resizable().scaledToFill()
                    .frame(width: size.width, height: size.height).clipped()
                if let b = lock.blurred {
                    Image(uiImage: b).resizable().scaledToFill()
                        .frame(width: size.width, height: size.height).clipped()
                        .opacity(Double(p) * s.passcodeBlur)
                }
            } else {
                LinearGradient(colors: [Color(red: 0.05, green: 0.10, blue: 0.28), Color(red: 0.30, green: 0.16, blue: 0.45),
                                        Color(red: 0.80, green: 0.38, blue: 0.36)], startPoint: .top, endPoint: .bottom)
            }
            Color.black.opacity(s.dim + Double(p) * 0.28)
        }
        .frame(width: size.width, height: size.height)
    }

    // MARK: Låseskærmen
    // Målt på ægte iOS 26 (iPhone 15 Pro, 393 × 852 pt) og skaleret til skærmen. Statuslinjen er iOS' egen.

    private func lockContent(size: CGSize, ins: EdgeInsets) -> some View {
        let sx = size.width / 393, sy = size.height / 852
        return ZStack(alignment: .topLeading) {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let c = Calendar.current.dateComponents([.hour, .minute, .weekday, .day, .month], from: ctx.date)
                let time = LockLogic.time(hour: c.hour ?? 0, minute: c.minute ?? 0, sep: s.clockSep)
                ZStack(alignment: .topLeading) {
                    clock(time, size: size, top: (114 + CGFloat(s.clockY)) * sy, height: CGFloat(s.clockSize) * sy)
                    Text(LockLogic.dateLine(weekday: c.weekday ?? 1, day: c.day ?? 1, month: c.month ?? 1))
                        .font(.system(size: 22 * sx, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 1)
                        .fixedSize()
                        .position(x: size.width / 2, y: 93 * sy)
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
            }

            // Kontrolcenter-håndtaget under batteriet
            Capsule().fill(.white.opacity(0.42))
                .frame(width: 55 * sx, height: 2.4 * sx)
                .position(x: 321.5 * sx, y: 45 * sy)

            QuickButton(symbol: "flashlight.off.fill", d: 56 * sx, icon: 25 * sx)
                .position(x: 75 * sx, y: 773 * sy)
            QuickButton(symbol: "camera.fill", d: 56 * sx, icon: 23 * sx)
                .position(x: 318 * sx, y: 773 * sy)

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

    /// Uret: glas (sløret, lysnet baggrund i cifrenes form) eller ensfarvet hvid. Højden er cifrenes højde.
    @ViewBuilder
    private func clock(_ time: String, size: CGSize, top: CGFloat, height: CGFloat) -> some View {
        let shape = ClockGlyphs(text: time, font: lock.clockFont(size: 200), color: .white, height: height, rev: lock.fontRev)
            .frame(height: height)
            .frame(width: size.width)
            .padding(.top, top)
            .frame(width: size.width, height: size.height, alignment: .top)
        if s.clockGlass, let b = lock.blurred ?? lock.wallpaper {
            ZStack {
                Image(uiImage: b).resizable().scaledToFill()
                    .frame(width: size.width, height: size.height).clipped()
                    .brightness(0.10)
                    .saturation(1.2)
                    .overlay(Color.white.opacity(0.34 * s.clockOpacity))
                    .mask(shape)
                shape.opacity(0.08)
                    .blendMode(.plusLighter)
            }
            .shadow(color: .black.opacity(0.12), radius: 10, y: 2)
        } else {
            shape.opacity(s.clockOpacity)
                .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        }
    }

    // MARK: Stryg op

    private func swipeUp(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { v in
                guard phase == .lock else { return }
                dragging = true
                p = max(0, min(1, -v.translation.height / 320))
            }
            .onEnded { v in
                guard phase == .lock else { return }
                dragging = false
                let up = v.translation.height < -70 || v.predictedEndTranslation.height < -220
                withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { p = up ? 1 : 0 }
                if up { phase = .code; code = "" }
            }
    }

    // MARK: Koden

    private func press(_ n: String) {
        guard phase == .code, !busy, code.count < s.length else { return }
        code += n
        lock.digit(code, attempt: attempt)
        guard code.count == s.length else { return }
        busy = true
        let entered = code
        after(0.12) {
            let ok = lock.finished(entered, attempt: attempt)
            attempt += 1
            if ok { unlock() } else { wrong() }
        }
    }

    /// Vent lidt (på main actor)
    private func after(_ sec: Double, _ f: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(sec * 1_000_000_000))
            f()
        }
    }

    private func wrong() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        withAnimation(.linear(duration: 0.5)) { shakes += 1 }
        after(0.5) {
            code = ""
            busy = false
        }
    }

    private func unlock() {
        guard s.showHome, home.ready else {
            // Ingen hjemmeskærm: tilbage til låseskærmen, som når iPhonen låses igen
            withAnimation(.easeInOut(duration: 0.35)) { p = 0 }
            after(0.35) { phase = .lock; code = ""; busy = false }
            return
        }
        homeIn = 0
        phase = .home
        withAnimation(.timingCurve(0.2, 0.85, 0.25, 1, duration: 0.5)) { homeIn = 1 }
        after(0.5) { code = ""; busy = false }
    }

    private func deleteOrCancel() {
        guard phase == .code, !busy else { return }
        if code.isEmpty {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.92)) { p = 0 }
            phase = .lock
        } else {
            code.removeLast()
            lock.digit(code, attempt: attempt)
        }
    }

    private func relock() {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            phase = .lock
            p = 0
            homeIn = 0
            code = ""
            busy = false
        }
    }

    // MARK: Hemmelig zone

    /// Hold fingeren øverst til højre i 1 sek. = ud af Perform (låseskærm, kode-skærm og hjemmeskærm).
    /// Zonen er så stor som et app-ikon: øverste højre kolonne fra toppen og ned under hjemmeskærmens første ikon.
    private func zones(size: CGSize) -> some View {
        VStack {
            HStack {
                Spacer()
                Color.clear
                    .frame(width: max(96, size.width / 4), height: exitHeight(size))
                    .contentShape(Rectangle())
                    .onLongPressGesture(minimumDuration: 1) {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        lock.stopPerform()
                    }
            }
            Spacer()
        }
    }
}

extension PerformView {
    /// Fra toppen til lige under hjemmeskærmens øverste ikonrække (ca. 140 pt uden hjemmeskærm)
    func exitHeight(_ size: CGSize) -> CGFloat {
        guard let g = home.geo, let top = g.rows.first, g.W > 0 else { return 140 }
        let k = size.width / CGFloat(g.W)
        let stageTop = size.height - CGFloat(g.H) * k
        return max(110, min(200, stageTop + CGFloat(top + g.icon) * k + 10))
    }
}

// MARK: - Dynamic Island

/// Den sorte pille om Dynamic Island med låsen (og Face ID på kode-skærmen), som iOS 26.
/// Vokser fra låseskærmens pille til kode-skærmens, mens der strøges op (`p`).
struct IslandOverlay: View {
    let p: CGFloat
    let size: CGSize
    /// Tegn den sorte pille (fra = kun iPhonens egen island; låsen står under den)
    var pill = true

    static var hasIsland: Bool {
        let w = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first
        return (w?.safeAreaInsets.top ?? 0) >= 51
    }

    private func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * p }

    var body: some View {
        let sx = size.width / 393, sy = size.height / 852
        if Self.hasIsland && !pill {
            Image(systemName: "lock.fill")
                .font(.system(size: 15 * sx, weight: .semibold))
                .foregroundStyle(.white)
                .position(x: size.width / 2, y: 66 * sy)
                .opacity(Double(1 - p))
                .frame(width: size.width, height: size.height, alignment: .topLeading)
        } else if Self.hasIsland {
            let x0 = mix(110, 93), x1 = mix(278, 280), y0 = mix(11, 10), y1 = mix(48, 62)
            ZStack(alignment: .topLeading) {
                Capsule().fill(.black)
                    .frame(width: (x1 - x0) * sx, height: (y1 - y0) * sy)
                    .position(x: (x0 + x1) / 2 * sx, y: (y0 + y1) / 2 * sy)
                Image(systemName: "lock.fill")
                    .resizable().scaledToFit()
                    .frame(width: mix(12, 18) * sx, height: mix(16, 23) * sx)
                    .foregroundStyle(.white.opacity(0.92))
                    .position(x: mix(128, 120) * sx, y: mix(30, 36) * sy)
                Image(systemName: "faceid")
                    .resizable().scaledToFit()
                    .frame(width: 22 * sx, height: 22 * sx)
                    .foregroundStyle(Color(red: 0.55, green: 0.86, blue: 0.47))
                    .opacity(Double(max(0, (p - 0.5) * 2)))
                    .position(x: 256 * sx, y: 36 * sy)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        } else {
            Image(systemName: "lock.fill")
                .font(.system(size: 19 * sx, weight: .semibold))
                .foregroundStyle(.white)
                .position(x: size.width / 2, y: 34 * sy)
                .opacity(Double(1 - p))
                .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
    }
}

// MARK: - Kode-skærmen

struct PasscodePad: View {
    @ObservedObject var lock: LockModel
    let size: CGSize
    let code: String
    let shakes: CGFloat
    let onKey: (String) -> Void
    let onDelete: () -> Void

    private static let letters = ["", "ABC", "DEF", "GHI", "JKL", "MNO", "PQRS", "TUV", "WXYZ"]

    var body: some View {
        // Målt på ægte iOS 26 (393 × 852 pt) og skaleret til skærmen
        let sx = size.width / 393, sy = size.height / 852
        let s = lock.s
        let sub = s.faceIDText
        ZStack {
            Text(s.title)
                .font(.system(size: 22 * sx, weight: .regular))
                .fixedSize()
                .position(x: size.width / 2, y: (sub ? 150 : 164) * sy)
            if sub {
                Text("Din kode skal bruges for at\nslå Face ID til")
                    .font(.system(size: 13 * sx))
                    .multilineTextAlignment(.center)
                    .fixedSize()
                    .position(x: size.width / 2, y: 180 * sy)
            }
            HStack(spacing: 24 * sx) {
                ForEach(0..<s.length, id: \.self) { i in
                    Circle()
                        .strokeBorder(.white, lineWidth: 1.3 * sx)
                        .background(Circle().fill(i < code.count ? Color.white : .clear))
                        .frame(width: 13 * sx, height: 13 * sx)
                }
            }
            .modifier(Shake(animatableData: shakes))
            .position(x: size.width / 2, y: (sub ? 214 : 203) * sy)

            ForEach(1...10, id: \.self) { i in
                let n = i == 10 ? 0 : i
                let row = i == 10 ? 3 : (i - 1) / 3
                let col = i == 10 ? 1 : (i - 1) % 3
                GlassKey(digit: String(n), letters: n == 0 ? "" : Self.letters[n - 1], d: 76 * sx) { onKey(String(n)) }
                    .position(x: size.width / 2 + CGFloat(col - 1) * 101.6 * sx, y: (332 + CGFloat(row) * 95.7) * sy)
            }

            Text("Nødsituation")
                .font(.system(size: 17 * sx))
                .fixedSize()
                .position(x: size.width / 2 - 101.6 * sx, y: 784 * sy)
            Button(action: onDelete) {
                Text(code.isEmpty ? "Annuller" : "Slet")
                    .font(.system(size: 17 * sx))
                    .frame(width: 110, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .position(x: size.width / 2 + 101.6 * sx, y: 784 * sy)
        }
        .foregroundStyle(.white)
        .frame(width: size.width, height: size.height)
    }
}

/// Kode-tast: Liquid Glass (iOS 26) eller frostet glas. Cifferet tæller, når fingeren rører (som iPhone),
/// og tasten lyser op og falder blødt tilbage. Cifferet står 6,5 pt over midten, bogstaverne 17 pt under (målt).
struct GlassKey: View {
    let digit: String
    let letters: String
    let d: CGFloat
    let action: () -> Void
    @State private var down = false

    var body: some View {
        let k = d / 76
        ZStack {
            Text(digit)
                .font(.system(size: 38 * k, weight: .regular))
                .offset(y: letters.isEmpty ? 0 : -6.5 * k)
            if !letters.isEmpty {
                Text(letters)
                    .font(.system(size: 10.5 * k, weight: .bold))
                    .kerning(2.6 * k)
                    .offset(x: 1.3 * k, y: 17 * k)
            }
        }
        .frame(width: d, height: d)
        .background {
            Circle().fill(.white.opacity(down ? 0.42 : 0))
                .animation(.easeOut(duration: down ? 0.04 : 0.45), value: down)
        }
        .glassCircle()
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !down { down = true; action() }
                }
                .onEnded { _ in down = false }
        )
    }
}

extension View {
    /// Liquid Glass i en cirkel (iOS 26), ellers frostet materiale
    @ViewBuilder
    func glassCircle() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.clear.interactive(), in: Circle())
        } else {
            self.background(Circle().fill(.ultraThinMaterial).opacity(0.9))
                .background(Circle().fill(.white.opacity(0.10)))
        }
    }
}

/// "Forkert kode"-rystelse
struct Shake: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        let f = animatableData - floor(animatableData)
        guard f > 0 else { return ProjectionTransform(.identity) }
        let x = sin(f * .pi * 8) * 14 * (1 - f)
        return ProjectionTransform(CGAffineTransform(translationX: x, y: 0))
    }
}

// MARK: - Dele

/// Lygte og kamera (mørkt glas med lys kant, målt 56 pt)
struct QuickButton: View {
    let symbol: String
    var d: CGFloat = 56
    var icon: CGFloat = 24
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: icon, weight: .regular))
            .foregroundStyle(.white)
            .frame(width: d, height: d)
            .background(Circle().fill(.black.opacity(0.18)))
            .glassCircle()
    }
}

// MARK: - Uret (Core Text, så variable akser og den præcise højde virker)

/// Teksten skaleres, så cifrene er præcis `height` høje (glyffernes egne kanter), og centreres vandret.
struct ClockGlyphs: UIViewRepresentable {
    let text: String
    let font: CTFont
    let color: UIColor
    var height: CGFloat = 0
    var rev = 0

    func makeUIView(context: Context) -> GlyphView { GlyphView() }

    func updateUIView(_ v: GlyphView, context: Context) { v.set(text, font, color, height) }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: GlyphView, context: Context) -> CGSize? {
        uiView.set(text, font, color, height)
        return uiView.intrinsicContentSize
    }
}

final class GlyphView: UIView {
    private var line: CTLine?
    private var box: CGRect = .zero
    private var key = ""
    private var target: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(_ text: String, _ font: CTFont, _ color: UIColor, _ height: CGFloat) {
        let k = text + "|" + (CTFontCopyPostScriptName(font) as String) + "|\(CTFontGetSize(font))|\(ObjectIdentifier(font).hashValue)|\(color)|\(height)"
        guard k != key else { return }
        key = k
        target = height
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor,
        ]
        let l = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
        line = l
        box = CTLineGetBoundsWithOptions(l, .useGlyphPathBounds)
        invalidateIntrinsicContentSize()
        setNeedsDisplay()
    }

    private var scale: CGFloat { target > 0 && box.height > 0 ? target / box.height : 1 }

    override var intrinsicContentSize: CGSize {
        CGSize(width: ceil(box.width * scale) + 4, height: ceil(box.height * scale) + (target > 0 ? 0 : 4))
    }

    override func draw(_ rect: CGRect) {
        guard let line, let ctx = UIGraphicsGetCurrentContext() else { return }
        let k = scale
        ctx.textMatrix = .identity
        ctx.translateBy(x: 0, y: bounds.height)
        ctx.scaleBy(x: 1, y: -1)
        // glyfferne midt i visningen, skaleret til højden
        ctx.translateBy(x: (bounds.width - box.width * k) / 2, y: (bounds.height - box.height * k) / 2)
        ctx.scaleBy(x: k, y: k)
        ctx.textPosition = CGPoint(x: -box.minX, y: -box.minY)
        CTLineDraw(line, ctx)
    }
}
