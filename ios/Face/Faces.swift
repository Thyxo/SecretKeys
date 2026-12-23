// De indbyggede falske urskiver (appen viser dem i galleriet, uret under Perform). Peeket ligger i skivens egne felter:
//   Aktivitet (standard): koden i de tre tal (2 cifre pr. ring: 110410 = 11 · 04 · 10), ordet nederst.
//   Orange: koden som det digitale ur øverst til højre, ordet nederst til venstre.
//   Musik: en lydafspiller med sangen, der høres på Hypnotisk lyd (MusicFace).
//   Modulær: ord (hvid), kode/omregning (orange) og det, der skrives lige nu (hvid), i midten.
import SwiftUI

/// Det skiverne viser, ud fra relæet
struct FacePeek {
    var peek: UrPeek

    /// Koden i par af to cifre (højst 3)
    var pairs: [String] {
        let d = Array(peek.codeShown)
        return stride(from: 0, to: min(d.count, 6), by: 2).map { String(d[$0..<min(d.count, $0 + 2)]) }
    }

    /// Ordet: det der skrives lige nu, ellers det sidste færdige. En omregnet kode (dato, kort) tæller, hvis den er nyere.
    var word: String {
        if !peek.live.isEmpty { return peek.live }
        let codeText = peek.codeText != peek.code ? peek.codeText : ""
        if !codeText.isEmpty && peek.codeAt > peek.finalAt { return codeText }
        return peek.finalShown
    }

    /// Koden som et digitalt ur: 12:34 eller 11:04:10
    var codeClock: String {
        pairs.joined(separator: ":")
    }
}

enum FaceText {
    static let days = ["SØN", "MAN", "TIR", "ONS", "TOR", "FRE", "LØR"]

    static func parts(_ d: Date) -> (h: Int, m: Int, s: Int, wd: Int, day: Int) {
        let c = Calendar.current.dateComponents([.hour, .minute, .second, .weekday, .day], from: d)
        return (c.hour ?? 0, c.minute ?? 0, c.second ?? 0, c.weekday ?? 1, c.day ?? 1)
    }

    static func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
}

/// Én skive i en given størrelse: indbygget ("activity" …) eller et eget design.
struct FaceView: View {
    let face: String
    var design: FaceDesign? = nil
    let input: FaceInput
    let size: CGSize

    var body: some View {
        Group {
            if let design {
                FaceDesignView(design: design, input: input, size: size)
            } else {
                switch face {
                case "orange": OrangeFace(date: input.date, p: FacePeek(peek: input.peek), size: size)
                case "modular": ModularFace(date: input.date, p: FacePeek(peek: input.peek), size: size)
                case "music": MusicFace(date: input.date, peek: input.peek, size: size)
                default: ActivityFace(date: input.date, p: FacePeek(peek: input.peek), size: size)
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .background(Color.black)
    }
}

// MARK: - Aktivitet (digital)

struct ActivityFace: View {
    let date: Date
    let p: FacePeek
    let size: CGSize

    static let red = Color(red: 0.98, green: 0.07, blue: 0.31)
    static let green = Color(red: 0.65, green: 1.0, blue: 0.0)
    static let cyan = Color(red: 0.0, green: 0.93, blue: 0.98)

    var body: some View {
        let w = size.width, h = size.height
        let k = w / 162          // målt på 40 mm (162 × 197 pt)
        let t = FaceText.parts(date)
        let pairs = p.pairs
        let nums = [pairs.count > 0 ? pairs[0] : "310", pairs.count > 1 ? pairs[1] : "15", pairs.count > 2 ? pairs[2] : "09"]
        let word = p.word
        ZStack(alignment: .topLeading) {
            Image(systemName: "book.fill")
                .font(.system(size: 13 * k))
                .foregroundStyle(.white)
                .position(x: 20.75 * k, y: 21.5 * k)
            Image(systemName: "moon.fill")
                .font(.system(size: 11 * k))
                .foregroundStyle(Color(red: 0.52, green: 0.45, blue: 1.0))
                .position(x: 80 * k, y: 8 * k)
            ZStack {
                Circle().fill(Color(white: 0.14))
                VStack(spacing: -1 * k) {
                    Text(FaceText.days[(t.wd - 1) % 7] + ".")
                        .font(.system(size: 8.5 * k, weight: .semibold, design: .rounded))
                        .foregroundStyle(Self.red)
                    Text("\(t.day)")
                        .font(.system(size: 15 * k, weight: .medium, design: .rounded))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 30 * k, height: 30 * k)
            .position(x: 142 * k, y: 20 * k)

            Text("\(FaceText.two(t.h)).\(FaceText.two(t.m)).\(FaceText.two(t.s))")
                .font(.system(size: 34 * k, weight: .regular, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color(white: 0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: 150 * k, alignment: .trailing)
                .position(x: 161 * k - 75 * k, y: 59 * k)

            // målt på uret (40 mm): ydre ring 85,5 pt med midte i (44,3; 124,8)
            Rings(k: k)
                .frame(width: 85.5 * k, height: 85.5 * k)
                .position(x: 44.3 * k, y: 124.8 * k)

            ForEach(0..<3, id: \.self) { i in
                Text(nums[i])
                    .font(.system(size: 36 * k, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle([Self.red, Self.green, Self.cyan][i])
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: 80 * k, alignment: .trailing)
                    .position(x: 161 * k - 40 * k, y: (89 + CGFloat(i) * 31) * k)
            }

            Text((word.isEmpty ? "3 begivenheder kl. 10.00" : word).uppercased())
                .font(.system(size: 12.5 * k, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: w - 10 * k, alignment: .leading)
                .position(x: w / 2, y: min(h - 8 * k, 182 * k))
        }
        .frame(width: w, height: h)
    }

    struct Rings: View {
        let k: CGFloat
        var body: some View {
            let lw = 10.5 * k
            ZStack {
                ring(ActivityFace.red, 0.86, inset: 0, lw: lw)
                ring(ActivityFace.green, 0.74, inset: lw + 1.5 * k, lw: lw)
                ring(ActivityFace.cyan, 0.62, inset: 2 * (lw + 1.5 * k), lw: lw)
            }
        }

        private func ring(_ c: Color, _ f: CGFloat, inset: CGFloat, lw: CGFloat) -> some View {
            ZStack {
                Circle().stroke(c.opacity(0.22), lineWidth: lw)
                Circle().trim(from: 0, to: f)
                    .stroke(c, style: StrokeStyle(lineWidth: lw, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .padding(inset + lw / 2)
        }
    }
}

// MARK: - Orange (analog)

struct OrangeFace: View {
    let date: Date
    let p: FacePeek
    let size: CGSize

    static let orange = Color(red: 0.95, green: 0.33, blue: 0.10)

    var body: some View {
        let w = size.width, h = size.height
        let cx = w / 2, cy = h * 0.531, R = w * 0.48
        let t = FaceText.parts(date)
        let code = p.codeClock
        let word = p.word
        ZStack {
            Canvas { ctx, _ in
                let c = CGPoint(x: cx, y: cy)
                func circle(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)) }
                func at(_ a: Double, _ r: CGFloat) -> CGPoint {
                    CGPoint(x: c.x + CGFloat(sin(a)) * r, y: c.y - CGFloat(cos(a)) * r)
                }
                // hvid ring, orange ring, sort midte
                ctx.fill(circle(R), with: .color(Color(white: 0.95)))
                ctx.fill(circle(R * 0.715), with: .color(Self.orange))
                ctx.fill(circle(R * 0.675), with: .color(.black))
                // streger på den hvide ring
                for i in 0..<120 {
                    let a = Double(i) / 120 * 2 * .pi
                    let hour = i % 10 == 0
                    var path = Path()
                    path.move(to: at(a, R * (hour ? 0.86 : 0.90)))
                    path.addLine(to: at(a, R * 0.975))
                    ctx.stroke(path, with: .color(hour ? Self.orange : Color(white: 0.35)), lineWidth: hour ? w * 0.007 : w * 0.0045)
                }
                // minutstreger i midten
                for i in 0..<60 {
                    let a = Double(i) / 60 * 2 * .pi
                    var path = Path()
                    path.move(to: at(a, R * (i % 5 == 0 ? 0.60 : 0.63)))
                    path.addLine(to: at(a, R * 0.66))
                    ctx.stroke(path, with: .color(.white.opacity(i % 5 == 0 ? 0.9 : 0.5)), lineWidth: w * (i % 5 == 0 ? 0.005 : 0.003))
                }
                // små skiver (prikket venstre og nederst, fuld højre)
                for (dx, dy, dotted) in [(-0.356, 0.0, true), (0.0, 0.33, true), (0.317, 0.0, false)] {
                    let sc = CGPoint(x: c.x + R * CGFloat(dx), y: c.y + R * CGFloat(dy))
                    let r = R * 0.19
                    if dotted {
                        for i in 0..<40 {
                            let a = Double(i) / 40 * 2 * .pi
                            var path = Path()
                            path.move(to: CGPoint(x: sc.x + CGFloat(sin(a)) * r * 0.9, y: sc.y - CGFloat(cos(a)) * r * 0.9))
                            path.addLine(to: CGPoint(x: sc.x + CGFloat(sin(a)) * r, y: sc.y - CGFloat(cos(a)) * r))
                            ctx.stroke(path, with: .color(Color(white: 0.45)), lineWidth: w * 0.004)
                        }
                    } else {
                        ctx.stroke(Path(ellipseIn: CGRect(x: sc.x - r, y: sc.y - r, width: 2 * r, height: 2 * r)),
                                   with: .color(Color(white: 0.22)), lineWidth: w * 0.006)
                    }
                }
                // visere
                let mins = Double(t.m) + Double(t.s) / 60
                let hrs = Double(t.h % 12) + mins / 60
                func hand(_ a: Double, _ len: CGFloat, _ width: CGFloat) {
                    var path = Path()
                    path.move(to: c)
                    path.addLine(to: at(a, len))
                    ctx.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: width + w * 0.008, lineCap: .round))
                    ctx.stroke(path, with: .color(Self.orange), style: StrokeStyle(lineWidth: width, lineCap: .round))
                }
                hand(hrs / 12 * 2 * .pi, R * 0.55, w * 0.024)
                hand(mins / 60 * 2 * .pi, R * 0.80, w * 0.024)
                var sec = Path()
                let sa = Double(t.s) / 60 * 2 * .pi
                sec.move(to: at(sa + .pi, R * 0.12))
                sec.addLine(to: at(sa, R * 0.93))
                ctx.stroke(sec, with: .color(Self.orange), lineWidth: w * 0.004)
                ctx.fill(circle(w * 0.026), with: .color(.white))
                ctx.fill(circle(w * 0.02), with: .color(Self.orange))
            }

            // tal på den hvide ring
            ForEach(1...12, id: \.self) { n in
                let a = Double(n) / 12 * 2 * .pi
                Text("\(n)")
                    .font(.system(size: w * 0.042, weight: .bold))
                    .foregroundStyle(.black)
                    .rotationEffect(.radians(a))
                    .position(x: cx + CGFloat(sin(a)) * R * 0.795, y: cy - CGFloat(cos(a)) * R * 0.795)
            }

            // hjørner
            Text("~15m")
                .font(.system(size: w * 0.068, weight: .medium))
                .rotationEffect(.degrees(-35))
                .position(x: w * 0.20, y: h * 0.145)
            Text(code.isEmpty ? "\(t.h):\(FaceText.two(t.m))" : code)
                .font(.system(size: w * 0.075, weight: .medium))
                .monospacedDigit()
                .position(x: w * 0.80, y: h * 0.13)
            Text(word.isEmpty ? FaceText.days[(t.wd - 1) % 7] : word.uppercased())
                .font(.system(size: w * 0.068, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.45)
                .frame(width: w * 0.30)
                .rotationEffect(.degrees(35))
                .position(x: w * 0.17, y: h * 0.90)
            Text("100%")
                .font(.system(size: w * 0.068, weight: .medium))
                .rotationEffect(.degrees(-35))
                .position(x: w * 0.84, y: h * 0.89)
        }
        .foregroundStyle(.white)
        .frame(width: w, height: h)
    }
}

// MARK: - Modulær

struct ModularFace: View {
    let date: Date
    let p: FacePeek
    let size: CGSize

    var body: some View {
        let w = size.width, h = size.height
        let k = w / 184          // målt på 44 mm-forhold (992 × 1126 px)
        let t = FaceText.parts(date)
        let word = p.peek.final.isEmpty ? (p.peek.live.isEmpty ? "Ingen begivenheder" : "") : p.peek.finalShown
        let codeLine = p.peek.codeShown.isEmpty ? "" : (p.peek.codeLive.isEmpty && !p.peek.codeText.isEmpty ? p.peek.codeText : p.peek.codeShown)
        ZStack(alignment: .topLeading) {
            HStack(spacing: 4 * k) {
                Text(FaceText.days[(t.wd - 1) % 7]).foregroundStyle(Color(white: 0.62))
                Text("\(t.day)").foregroundStyle(.white)
            }
            .font(.system(size: 15 * k, weight: .semibold))
            .position(x: 138 * k, y: 16 * k)

            Text("\(t.h).\(FaceText.two(t.m))")
                .font(.system(size: 40 * k, weight: .regular))
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(width: 120 * k, alignment: .trailing)
                .position(x: 104 * k, y: 45 * k)

            Circle().fill(Color(white: 0.17))
                .frame(width: 43 * k, height: 43 * k)
                .overlay(Image(systemName: "banknote.fill").font(.system(size: 17 * k)).foregroundStyle(Color(white: 0.62)))
                .position(x: 31 * k, y: 45 * k)

            VStack(alignment: .leading, spacing: 4 * k) {
                line(word, .white, k)
                line(codeLine, ModularFace.orange, k)
                line(p.peek.live, .white, k)
            }
            .frame(width: w - 24 * k, alignment: .leading)
            .position(x: w / 2, y: 107 * k)

            Circle().fill(Color(white: 0.17))
                .frame(width: 43 * k, height: 43 * k)
                .overlay(Image(systemName: "music.note").font(.system(size: 20 * k, weight: .semibold)).foregroundStyle(Color(white: 0.62)))
                .position(x: 31 * k, y: min(h - 26 * k, 175 * k))
            Circle().fill(Color(white: 0.17))
                .frame(width: 43 * k, height: 43 * k)
                .overlay(Image(systemName: "stopwatch").font(.system(size: 20 * k)).foregroundStyle(Color(white: 0.62)))
                .position(x: 87 * k, y: min(h - 26 * k, 175 * k))
            VStack(alignment: .leading, spacing: 0) {
                Text("5.652")
                Text("3,9 km")
            }
            .font(.system(size: 13 * k, weight: .regular))
            .foregroundStyle(.white)
            .position(x: 150 * k, y: min(h - 26 * k, 175 * k))
        }
        .frame(width: w, height: h)
    }

    static let orange = Color(red: 0.95, green: 0.45, blue: 0.25)

    private func line(_ s: String, _ c: Color, _ k: CGFloat) -> some View {
        Text(s.uppercased())
            .font(.system(size: 12 * k, weight: .regular))
            .kerning(1.2 * k)
            .foregroundStyle(c)
            .lineLimit(1)
            .frame(height: 15 * k, alignment: .leading)
    }
}

// MARK: - Musik (lydafspiller)

/// Titel og kunstner er det, siden selv melder, når overgangen er færdig. Før det står standardlyden,
/// og en sang på vej ses kun som "Næste: …" på kunstnerens linje.
struct MusicFace: View {
    let date: Date
    let peek: UrPeek
    let size: CGSize

    static let accent = Color(red: 0.98, green: 0.24, blue: 0.35)

    private var title: String { peek.song.isEmpty ? "Afspiller ikke" : peek.song }
    private var subtitle: String {
        if !peek.songNext.isEmpty { return "Næste: " + peek.songNext }
        if peek.song.isEmpty { return "iPhone" }
        return peek.artist.isEmpty ? "Afslapning" : peek.artist
    }

    var body: some View {
        let w = size.width, h = size.height
        let k = w / 162          // samme mål som de andre skiver (40 mm: 162 × 197 pt)
        let t = FaceText.parts(date)
        let progress = peek.songProgress(now: date.timeIntervalSince1970 * 1000)
        ZStack(alignment: .topLeading) {
            Image(systemName: "chevron.left")
                .font(.system(size: 13 * k, weight: .semibold))
                .foregroundStyle(.white)
                .position(x: 15 * k, y: 17 * k)
            Text("\(t.h).\(FaceText.two(t.m))")
                .font(.system(size: 15 * k, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(width: 60 * k, alignment: .trailing)
                .position(x: 120 * k, y: 17 * k)

            VStack(alignment: .leading, spacing: 1 * k) {
                Text(title)
                    .font(.system(size: 17 * k, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.65)
                Text(subtitle)
                    .font(.system(size: 13.5 * k))
                    .foregroundStyle(Color(white: 0.62))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(width: w - 20 * k, height: 62 * k, alignment: .leading)
            .position(x: w / 2, y: 62 * k)

            Image(systemName: "backward.fill")
                .font(.system(size: 20 * k))
                .foregroundStyle(.white)
                .position(x: 28 * k, y: 125 * k)
            ZStack {
                Circle().fill(Color(white: 0.14))
                Circle().stroke(Color(white: 0.28), lineWidth: 3 * k)
                Circle().trim(from: 0, to: max(0.004, progress))
                    .stroke(Self.accent, style: StrokeStyle(lineWidth: 3 * k, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: peek.songPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 24 * k))
                    .foregroundStyle(.white)
            }
            .frame(width: 56 * k, height: 56 * k)
            .position(x: w / 2, y: 125 * k)
            Image(systemName: "forward.fill")
                .font(.system(size: 20 * k))
                .foregroundStyle(.white)
                .position(x: 134 * k, y: 125 * k)

            Group {
                Image(systemName: "airplayaudio").position(x: 28 * k, y: min(h - 17 * k, 178 * k))
                Image(systemName: "speaker.wave.2.fill").position(x: w / 2, y: min(h - 17 * k, 178 * k))
                Image(systemName: "list.bullet").position(x: 134 * k, y: min(h - 17 * k, 178 * k))
            }
            .font(.system(size: 14 * k, weight: .medium))
            .foregroundStyle(Color(white: 0.7))
        }
        .frame(width: w, height: h)
    }
}
