// Perform: den falske iOS 26-låseskærm. Tilskueren stryger op og taster en kode. Hvert ciffer går til relæet
// (feltet `lock`), så uret og Peek viser det. Din kode (eller tilskuerens eget tal) låser op til den falske
// hjemmeskærm; alt andet ryster som en forkert kode.
//
// Hemmeligt:
//   5 tryk øverst til højre        → ud af Perform
//   Hold øverst til venstre 1 sek. → panik: tilbage til låseskærmen, koden ryddes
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
    @State private var exitTaps: [Date] = []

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
                    FakeHomeScreen(geo: g, pages: home.pages, bottoms: home.bottoms) { relock() }
                        .scaleEffect(1.18 - 0.18 * homeIn)
                        .opacity(Double(homeIn))
                        .blur(radius: (1 - homeIn) * 12)
                }

                zones(ins: ins)
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .gesture(swipeUp(size), including: phase == .lock ? .all : .subviews)
        }
        .ignoresSafeArea()
        .statusBarHidden(phase != .home)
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

    private func lockContent(size: CGSize, ins: EdgeInsets) -> some View {
        let island = ins.top > 50
        let dateTop = ins.top + (island ? 36 : 34)
        return ZStack(alignment: .top) {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let c = Calendar.current.dateComponents([.hour, .minute, .weekday, .day, .month], from: ctx.date)
                let time = LockLogic.time(hour: c.hour ?? 0, minute: c.minute ?? 0, sep: s.clockSep)
                ZStack(alignment: .top) {
                    clock(time, size: size, top: dateTop + 30)
                    Text(LockLogic.dateLine(weekday: c.weekday ?? 1, day: c.day ?? 1, month: c.month ?? 1))
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                        .shadow(color: .black.opacity(0.12), radius: 6, y: 1)
                        .frame(height: 26)
                        .padding(.top, dateTop)
                }
                .frame(width: size.width, height: size.height, alignment: .top)
            }

            StatusBar(carrier: s.carrier)
                .frame(height: island ? 54 : max(20, ins.top))
                .padding(.horizontal, island ? 30 : 20)
                .padding(.top, island ? 0 : 0)

            if !island {
                Image(systemName: "lock.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.top, ins.top + 4)
            }

            VStack {
                Spacer()
                HStack {
                    QuickButton(symbol: "flashlight.off.fill")
                    Spacer()
                    QuickButton(symbol: "camera.fill")
                }
                .padding(.horizontal, 46)
                .padding(.bottom, max(14, ins.bottom - 2))
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// Uret: glas (sløret, lysnet baggrund i cifrenes form) eller ensfarvet hvid
    @ViewBuilder
    private func clock(_ time: String, size: CGSize, top: CGFloat) -> some View {
        let font = lock.clockFont()
        let shape = ClockGlyphs(text: time, font: font, color: .white, rev: lock.fontRev)
            .padding(.top, top + CGFloat(s.clockY))
            .frame(width: size.width, height: size.height, alignment: .top)
        if s.clockGlass, let b = lock.blurred ?? lock.wallpaper {
            ZStack {
                Image(uiImage: b).resizable().scaledToFill()
                    .frame(width: size.width, height: size.height).clipped()
                    .brightness(0.22)
                    .saturation(1.35)
                    .overlay(Color.white.opacity(0.42 * s.clockOpacity))
                    .mask(shape)
                shape.opacity(0.10)
                    .blendMode(.plusLighter)
            }
            .shadow(color: .black.opacity(0.10), radius: 10, y: 2)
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

    // MARK: Hemmelige zoner

    private func zones(ins: EdgeInsets) -> some View {
        let size: CGFloat = 80 + ins.top * 0.3
        return VStack {
            HStack {
                Color.clear
                    .frame(width: size, height: size)
                    .contentShape(Rectangle())
                    .onLongPressGesture(minimumDuration: 1) {
                        relock()
                        attempt = 1
                    }
                Spacer()
                Color.clear
                    .frame(width: size, height: size)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        let now = Date()
                        exitTaps = exitTaps.filter { now.timeIntervalSince($0) < 2.5 } + [now]
                        if exitTaps.count >= 5 {
                            exitTaps = []
                            lock.stopPerform()
                        }
                    }
            }
            Spacer()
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
        // Målt på iOS 26 (393 × 852 pt) og skaleret til skærmen
        let sx = size.width / 393, sy = size.height / 852
        let s = lock.s
        let sub = s.faceIDText
        ZStack {
            Text(s.title)
                .font(.system(size: 20, weight: .regular))
                .position(x: size.width / 2, y: (sub ? 108 : 118) * sy)
            if sub {
                Text("Din kode skal bruges for at\nslå Face ID til")
                    .font(.system(size: 13))
                    .multilineTextAlignment(.center)
                    .position(x: size.width / 2, y: 140 * sy)
            }
            HStack(spacing: 13 * sx) {
                ForEach(0..<s.length, id: \.self) { i in
                    Circle()
                        .strokeBorder(.white, lineWidth: 1.2)
                        .background(Circle().fill(i < code.count ? Color.white : .clear))
                        .frame(width: 13 * sx, height: 13 * sx)
                }
            }
            .modifier(Shake(animatableData: shakes))
            .position(x: size.width / 2, y: (sub ? 178 : 162) * sy)

            ForEach(1...10, id: \.self) { i in
                let n = i == 10 ? 0 : i
                let row = i == 10 ? 3 : (i - 1) / 3
                let col = i == 10 ? 1 : (i - 1) % 3
                GlassKey(digit: String(n), letters: n == 0 ? "" : Self.letters[n - 1], d: 78 * sx) { onKey(String(n)) }
                    .position(x: size.width / 2 + CGFloat(col - 1) * 103 * sx, y: (313 + CGFloat(row) * 104) * sy)
            }

            Text("Nødopkald")
                .font(.system(size: 17))
                .position(x: 76 * sx, y: 772 * sy)
            Button(action: onDelete) {
                Text(code.isEmpty ? "Annuller" : "Slet")
                    .font(.system(size: 17))
                    .frame(width: 110, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .position(x: size.width - 76 * sx, y: 772 * sy)
        }
        .foregroundStyle(.white)
        .frame(width: size.width, height: size.height)
    }
}

/// Kode-tast: Liquid Glass (iOS 26) eller frostet glas. Cifferet tæller, når fingeren rører (som iPhone),
/// og tasten lyser op og falder blødt tilbage.
struct GlassKey: View {
    let digit: String
    let letters: String
    let d: CGFloat
    let action: () -> Void
    @State private var down = false

    var body: some View {
        VStack(spacing: -1) {
            Text(digit).font(.system(size: 37 * d / 78, weight: .regular))
            if !letters.isEmpty {
                Text(letters).font(.system(size: 10 * d / 78, weight: .bold)).kerning(2)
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

struct StatusBar: View {
    let carrier: String
    @State private var level: Float = UIDevice.current.batteryLevel

    var body: some View {
        HStack(spacing: 6) {
            Text(carrier).font(.system(size: 17, weight: .semibold))
            Spacer()
            Image(systemName: "cellularbars")
            Image(systemName: "wifi")
            Image(systemName: batterySymbol)
        }
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.white)
        .onAppear {
            UIDevice.current.isBatteryMonitoringEnabled = true
            level = UIDevice.current.batteryLevel
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)) { _ in
            level = UIDevice.current.batteryLevel
        }
    }

    private var batterySymbol: String {
        guard level >= 0 else { return "battery.100percent" }
        switch level {
        case ..<0.13: return "battery.0percent"
        case ..<0.38: return "battery.25percent"
        case ..<0.63: return "battery.50percent"
        case ..<0.88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }
}

struct QuickButton: View {
    let symbol: String
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 21, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: 50, height: 50)
            .glassCircle()
    }
}

// MARK: - Uret (Core Text, så variable akser og den præcise højde virker)

struct ClockGlyphs: UIViewRepresentable {
    let text: String
    let font: CTFont
    let color: UIColor
    var rev = 0

    func makeUIView(context: Context) -> GlyphView { GlyphView() }

    func updateUIView(_ v: GlyphView, context: Context) { v.set(text, font, color) }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: GlyphView, context: Context) -> CGSize? {
        uiView.set(text, font, color)
        return uiView.intrinsicContentSize
    }
}

final class GlyphView: UIView {
    private var line: CTLine?
    private var box: CGRect = .zero
    private var key = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError() }

    func set(_ text: String, _ font: CTFont, _ color: UIColor) {
        let k = text + "|" + (CTFontCopyPostScriptName(font) as String) + "|\(CTFontGetSize(font))|\(ObjectIdentifier(font).hashValue)|\(color)"
        guard k != key else { return }
        key = k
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

    override var intrinsicContentSize: CGSize {
        CGSize(width: ceil(box.width) + 4, height: ceil(box.height) + 4)
    }

    override func draw(_ rect: CGRect) {
        guard let line, let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.textMatrix = .identity
        ctx.translateBy(x: 0, y: bounds.height)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textPosition = CGPoint(x: (bounds.width - box.width) / 2 - box.minX, y: (bounds.height - box.height) / 2 - box.minY)
        CTLineDraw(line, ctx)
    }
}
