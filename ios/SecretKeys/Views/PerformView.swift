// Perform: den falske iOS 26-låseskærm. Tilskueren stryger op og taster en kode. Hvert ciffer går til relæet
// (feltet `lock`), så uret og Peek viser det. Din kode (eller tilskuerens eget tal) låser op til den falske
// hjemmeskærm; alt andet ryster som en forkert kode.
//
// Hemmeligt:
//   Hold øverst til højre 1 sek.   → ud af Perform (også fra hjemmeskærmen). Zonen = et app-ikon i hjørnet.
//   3 tryk på et tomt sted på hjemmeskærmen → lås igen
//   Dobbelttryk på datoen          → notifikationen, der venter på trykket, kommer
// Med ClockPlus slået til (LockSettings.clock):
//   Nedtælling (rul til rigtig tid) → det, performeren har valgt: berøring et sted på skærmen, lydknap,
//                                    Action-knap eller af sig selv (ClockTrigger). Standard: 2 tryk på uret.
//   Hold på uret ½ sek.            → skærmen er et usynligt tastatur i 8 sek. (TTMM)
import AudioToolbox
import SwiftUI
import UIKit

struct PerformView: View {
    @ObservedObject var lock: LockModel
    @ObservedObject var home: HomeStore

    enum Phase { case lock, code, home }

    @State private var phase: Phase = .lock
    /// 0 = låseskærm, 1 = kode-skærm (følger fingeren)
    @State private var p: CGFloat = 0
    @State private var code = ""
    @State private var attempt = 1
    @State private var shakes: CGFloat = 0
    @State private var busy = false
    @State private var homeIn: CGFloat = 0
    /// Cifre på det usynlige tastatur (nil = lukket)
    @State private var padDigits: String?
    @State private var padRound = 0

    /// Fingeren er på vej op. Falder tilbage til false, også når iOS afbryder grebet (man går ud af appen).
    @GestureState private var pulling = false
    // Notifikationer
    /// Notifikationscenter er åbent (0–1, animeres)
    @State private var open: CGFloat = 0
    /// Stakken eller antallet er foldet ud
    @State private var unfolded = false
    /// Banneret på hjemmeskærmen
    @State private var banner: ShownNote?

    private var s: LockSettings { lock.s }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                Color.black
                LockBackground(lock: lock, size: size, p: p)

                if phase != .home || homeIn < 1 {
                    lockContent(size: size)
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
                    IslandOverlay(p: p, size: size, pill: s.island, padlock: s.padlock)
                        .allowsHitTesting(false)
                }

                if phase == .home { homeNotes(size) }

                if fakeStatus { status(size) }

                if padDigits != nil { hiddenPad(size) }

                if s.clock.on, s.clock.roll { touch(size) }

                zones(size: size)
            }
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .coordinateSpace(name: NoteLayout.space)
            .gesture(swipeUp(size), including: phase == .lock && padDigits == nil ? .all : .subviews)
        }
        .ignoresSafeArea()
        .statusBarHidden(fakeStatus)
        // Stryg op nederst går til koden, ikke ud af appen. iPhonens egen streg skjules, vores er tegnet.
        .defersSystemGestures(on: .bottom)
        .persistentSystemOverlays(.hidden)
        .onChange(of: pulling) { _, on in
            guard !on else { return }
            // `onEnded` kommer ikke, når iOS afbryder: så ville låseskærmen blive hængende halvvejs
            DispatchQueue.main.async {
                if phase == .lock, p > 0 { withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { p = 0 } }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            // Ud af appen og ind igen = en frisk låseskærm
            if phase != .home { relock() }
        }
        .preferredColorScheme(.dark)
    }

    /// Statuslinjen tegnes med ClockPlus og på kode-skærmen: dér gør iOS den kort, så den store island kan være der
    private var fakeStatus: Bool { s.drawsStatus || wideIsland }
    private var wideIsland: Bool { phase == .code && s.island && IslandOverlay.hasIsland }

    // MARK: Låseskærmen

    /// Uret og resten glider op og forsvinder, når der stryges. Motivet bliver stående foran uret, til det er væk.
    private func lockContent(size: CGSize) -> some View {
        TimelineView(.periodic(from: .now, by: lock.rolling ? 0.04 : 1)) { ctx in
            let shown = lock.clockDate(ctx.date)
            let all = lock.shownNotes(ctx.date), front = all.filter { !$0.note.old }
            let cards = !front.isEmpty && (s.noteStyle != "count" || unfolded)
            let small = cards && (NoteLayout.needsRoom(front, s) || unfolded && front.count > 1 && tooTall(front))
            let shade = cards ? 1.0 : 0
            let fade = Double(max(0, 1 - p * 1.6))
            ZStack {
                LockBackground(lock: lock, size: size, p: p, shade: shade, open: Double(open))
                ZStack {
                    LockClock(lock: lock, time: lock.timeText(shown), size: size, shade: shade)
                        .opacity(small ? 0 : 1 - Double(open))
                    if small || open > 0 {
                        LockClock(lock: lock, time: lock.timeText(shown), size: size, compact: true, shade: open > 0 ? 0 : shade, open: open > 0 ? 1 : 0)
                            .opacity(small ? 1 : Double(open))
                            .transition(.opacity)
                    }
                }
                .opacity(fade)
                .offset(y: -p * 70)
                if !small {
                    // Uret er væk ved p = 0,62. Først derefter viger motivet for sløringen.
                    LockSubject(lock: lock, size: size, shade: shade)
                        .opacity((1 - Double(open)) * Double(max(0, min(1, (1 - p) / 0.38))))
                }
                LockExtras(s: s, size: size, date: shown, count: front.isEmpty || cards || open > 0 ? "" : LockNotes.countText(front))
                    .opacity(fade)
                    .offset(y: -p * 70)
                    .allowsHitTesting(false)
                noteLayer(all, front, cards: cards, size: size)
                    .opacity(fade)
                    .offset(y: -p * 70)
            }
            .animation(.spring(response: 0.5, dampingFraction: 0.86), value: front.map(\.id))
            .animation(.spring(response: 0.45, dampingFraction: 0.88), value: unfolded)
            .onChange(of: front.map(\.id)) { old, new in arrived(old, new) }
        }
        .overlay(alignment: .top) { if open == 0 { clockZone(size) } }
        .overlay(alignment: .top) { if open == 0 { dateZone(size) } }
        .frame(width: size.width, height: size.height)
    }

    // MARK: Notifikationer

    private func tooTall(_ notes: [ShownNote]) -> Bool {
        var list = s
        list.noteStyle = "list"
        return NoteLayout.needsRoom(notes, list)
    }

    @ViewBuilder
    private func noteLayer(_ all: [ShownNote], _ front: [ShownNote], cards: Bool, size: CGSize) -> some View {
        if open > 0 {
            NoteCenter(lock: lock, notes: all, size: size) { center(false) }
                .opacity(Double(open))
                .offset(y: (1 - open) * 120)
        } else if cards {
            let stacked = s.noteStyle == "stack" && !unfolded
            NoteStack(lock: lock, notes: front, size: size, stacked: stacked)
                .onTapGesture { if stacked, front.count > 1 { unfolded = true } }
        } else if !front.isEmpty {
            Color.clear
                .frame(width: 180, height: 56)
                .contentShape(Rectangle())
                .onTapGesture { unfolded = true }
                .position(x: size.width / 2, y: 772.7 / 852 * size.height)
        }
    }

    private func center(_ on: Bool) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.9)) { open = on ? 1 : 0 }
    }

    /// En ny notifikation: telefonen vibrerer, som når en besked kommer
    private func arrived(_ old: [String], _ new: [String]) {
        guard phase == .lock, s.noteBuzz, new.contains(where: { !old.contains($0) }) else { return }
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    }

    /// Er telefonen låst op, kommer nye notifikationer som et banner øverst, som på iPhone
    private func homeNotes(_ size: CGSize) -> some View {
        ZStack(alignment: .top) {
            TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                let list = lock.shownNotes(ctx.date).filter { !$0.note.old }
                Color.clear
                    .onChange(of: list.map(\.id)) { old, new in
                        guard let n = list.first(where: { !old.contains($0.id) }) else { return }
                        show(n)
                    }
                    .onChange(of: list.first { $0.id == banner?.id }?.text) { _, _ in
                        if let b = banner, let n = list.first(where: { $0.id == b.id }) { banner = n }
                    }
            }
            .allowsHitTesting(false)
            if let n = banner {
                NoteCard(lock: lock, n: n, screen: size, banner: true)
                    .environment(\.colorScheme, .dark)
                    .gesture(DragGesture(minimumDistance: 8).onEnded { if $0.translation.height < -8 { hide(n) } })
                    .padding(.top, 58 * size.height / 852)
                    .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.8, anchor: .top)))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    private func show(_ n: ShownNote) {
        if s.noteBuzz { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { banner = n }
        after(5.5) { hide(n) }
    }

    private func hide(_ n: ShownNote) {
        guard banner?.id == n.id else { return }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.95)) { banner = nil }
    }

    /// Usynligt felt over datoen: dobbelttryk = notifikationen, der venter på trykket
    @ViewBuilder
    private func dateZone(_ size: CGSize) -> some View {
        if s.notesOn, s.notes.contains(where: { $0.when == "tap" }) {
            let sy = size.height / 852
            Color.clear
                .frame(width: size.width * 0.5, height: 38 * sy)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { _ = lock.tapNotes() }
                .padding(.top, 72 * sy)
        }
    }

    /// iPhonens egen statuslinje viser den rigtige tid, så med ClockPlus tegnes den
    private func status(_ size: CGSize) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            FakeStatusBar(left: phase == .home || wideIsland ? lock.timeText(lock.clockDate(ctx.date), sep: ".") : s.carrier,
                          clock: phase == .home || wideIsland, s: s, size: size, short: wideIsland)
        }
    }

    // MARK: ClockPlus

    /// Berøringen, der starter nedtællingen, dér hvor performeren har valgt
    private func touch(_ size: CGSize) -> some View {
        let area = s.clockTouchArea, hold = s.clock.rollTouch == "hold", exit = exitHeight(size) / max(1, size.height)
        return SecretTouch(kind: s.clock.rollTouch, allowed: { at in
            guard phase == .lock, p == 0, open == 0, padDigits == nil else { return false }
            // Hold øverst til højre er vejen ud
            if hold, at.x > 0.75, at.y < exit { return false }
            return area.contains(Double(at.x), Double(at.y))
        }, fire: { lock.rollBack() })
        .frame(width: 1, height: 1)
        .allowsHitTesting(false)
    }

    /// Usynligt felt over uret: hold = usynligt tastatur
    @ViewBuilder
    private func clockZone(_ size: CGSize) -> some View {
        if s.clock.on, s.clock.pad, !s.clockHoldTaken, padDigits == nil {
            let sy = size.height / 852
            Color.clear
                .frame(width: size.width, height: max(80, s.clockSize + 20) * sy)
                .contentShape(Rectangle())
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in openPad() })
                .padding(.top, (LockClock.top + s.clockY - 10) * sy)
        }
    }

    private func openPad() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        padDigits = ""
        padRound += 1
        let round = padRound
        after(8) { if padRound == round { padDigits = nil } }
    }

    /// Hele skærmen som et 3 × 4-tastatur: 1 2 3 / 4 5 6 / 7 8 9 / fortryd 0 færdig
    private func hiddenPad(_ size: CGSize) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { v in
                let col = min(2, max(0, Int(v.location.x / size.width * 3))), row = min(3, max(0, Int(v.location.y / size.height * 4)))
                guard let d = padDigits else { return }
                if row == 3, col == 0 { padDigits = nil; return }
                if row == 3, col == 2 { closePad(d); return }
                let n = d + (row == 3 ? "0" : String(row * 3 + col + 1))
                if n.count == 4 { closePad(n) } else { padDigits = n }
            })
    }

    private func closePad(_ d: String) {
        padDigits = nil
        if lock.setClock(d) { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    }

    // MARK: Stryg op

    /// Nederst (eller overalt, når Notifikationscenter er tomt) = koden. Midt på skærmen = Notifikationscenter.
    private func swipeUp(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .updating($pulling) { _, on, _ in on = true }
            .onChanged { v in
                guard phase == .lock, toCode(v, size) else { return }
                p = max(0, min(1, -v.translation.height / 320))
            }
            .onEnded { v in
                guard phase == .lock else { return }
                let up = v.translation.height < -70 || v.predictedEndTranslation.height < -220
                guard toCode(v, size) else {
                    if up { center(true) }
                    return
                }
                if up { phase = .code; code = "" }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.9)) { p = up ? 1 : 0 }
            }
    }

    private func toCode(_ v: DragGesture.Value, _ size: CGSize) -> Bool {
        if v.startLocation.y > size.height * 0.84 { return true }
        return open == 0 && !(s.notesOn && s.notes.contains(where: \.old))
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
            after(0.35) { phase = .lock; code = ""; busy = false; open = 0; unfolded = false }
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
            open = 0
            unfolded = false
            p = 0
            homeIn = 0
            code = ""
            busy = false
            banner = nil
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
    /// Vis hængelåsen på låseskærmen
    var padlock = true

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
                .opacity(padlock ? Double(1 - p) : 0)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
        } else if Self.hasIsland {
            // Målt på iOS 26. Telefonens egen island (133–260 pt) dækker det, der tegnes under den: lås og Face ID står uden for.
            let x0 = mix(110, 94.3), x1 = mix(278, 298.7), y0 = mix(11, 10), y1 = mix(48, 62)
            ZStack(alignment: .topLeading) {
                Capsule().fill(.black)
                    .overlay { Capsule().stroke(.white.opacity(0.1), lineWidth: 1 * sx) }
                    .frame(width: (x1 - x0) * sx, height: (y1 - y0) * sy)
                    .position(x: (x0 + x1) / 2 * sx, y: (y0 + y1) / 2 * sy)
                Image(systemName: "lock.fill")
                    .resizable().scaledToFit()
                    .frame(width: mix(12, 18) * sx, height: mix(16, 23) * sx)
                    .foregroundStyle(.white.opacity(0.92))
                    .opacity(padlock ? 1 : Double(p))
                    .position(x: mix(128, 120) * sx, y: mix(30, 36) * sy)
                Image(systemName: "faceid")
                    .resizable().scaledToFit()
                    .frame(width: 21 * sx, height: 21 * sx)
                    .foregroundStyle(Color(red: 0.55, green: 0.86, blue: 0.47))
                    .opacity(Double(max(0, (p - 0.5) * 2)))
                    .position(x: 273.8 * sx, y: 35.8 * sy)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        } else {
            Image(systemName: "lock.fill")
                .font(.system(size: 19 * sx, weight: .semibold))
                .foregroundStyle(.white)
                .position(x: size.width / 2, y: 34 * sy)
                .opacity(padlock ? Double(1 - p) : 0)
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
