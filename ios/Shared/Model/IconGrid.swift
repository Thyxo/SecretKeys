import Foundation

// Finder app-ikonerne på et almindeligt screenshot af hjemmeskærmen, også med et foto som baggrund.
// iOS har altid 4 kolonner omkring midten, så nettet findes på kanterne: ikonernes sider ligger over hinanden,
// og deres top og bund ligger på linje. Kun Foundation, testes i Tests/main.swift.

/// Et billede, 4 bytes pr. pixel (RGBA)
struct Pixels {
    var w: Int, h: Int
    var px: [UInt8]
}

enum IconGrid {
    struct Box: Equatable { var x: Int, y: Int, size: Int }

    /// Ikonerne i læserækkefølge (docken sidst), i billedets pixels. Tom = intet net.
    static func find(_ img: Pixels) -> [Box] {
        guard img.w >= 300, img.h > img.w, img.px.count == img.w * img.h * 4 else { return [] }
        // 1 punkt = 1/393 af bredden er nok til at finde nettet
        let W = 393, k = Double(img.w) / Double(W), H = Int(Double(img.h) / k)
        let small = shrink(img, W, H, k)
        let (gx, gy) = edges(small, W, H)

        // Kolonnerne: 8 lodrette kanter, spejlet om midten
        var col = [Float](repeating: 0, count: W)
        for y in 60..<(H - 20) { for x in 0..<W { col[x] += gx[y * W + x] } }
        let cols = flat(col)
        var best = (score: Float(0), size: 0, step: 0.0)
        for size in 50...82 {
            var step = Double(size) + 10
            while step <= 101 {
                var v: Float = 0, low = Float.greatestFiniteMagnitude
                for i in 0..<4 {
                    let c = 196.5 + (Double(i) - 1.5) * step
                    let a = at(cols, c - Double(size) / 2), b = at(cols, c + Double(size) / 2)
                    v += a + b
                    low = min(low, a + b)
                }
                // Alle fire kolonner skal være med
                v += 2 * low
                if v > best.score { best = (v, size, step) }
                step += 0.5
            }
        }
        guard best.size > 0 else { return [] }
        let size = best.size, left = (0..<4).map { 196.5 + (Double($0) - 1.5) * best.step - Double(size) / 2 }

        // Rækkerne: vandrette kanter, `size` fra hinanden, over ikonernes midterste halvdel
        var row = [Float](repeating: 0, count: H)
        for y in 0..<H {
            for l in left { for x in Int(l) + size / 4..<Int(l) + size * 3 / 4 where x >= 0 && x < W { row[y] += gy[y * W + x] } }
        }
        let rows = flat(row)
        func pair(_ y: Double) -> Float { min(at(rows, y), at(rows, y + Double(size))) + 0.3 * (at(rows, y) + at(rows, y + Double(size))) }
        let dockFrom = Double(H) - Double(size) - 62
        var net = (score: Float(0), y: 0.0, step: 0.0)
        var step = Double(size) + 10
        while step <= 122 {
            for y0 in 50..<(50 + Int(step)) {
                var v: Float = 0, n: Float = 0, y = Double(y0)
                while y < dockFrom - 10 { v += pair(y); n += 1; y += step }
                guard n >= 4 else { continue }
                v /= n.squareRoot()
                if v > net.score { net = (v, Double(y0), step) }
            }
            step += 0.5
        }
        var tops: [Double] = []
        var y = net.y
        while net.step > 0, y < dockFrom - 10 { tops.append(y); y += net.step }
        // Docken har sine egne afstande, så den findes for sig
        let dock = dockRow(gx, gy, W, H, size, Int(dockFrom) - 30)
        if let d = dock.first { tops.removeAll { $0 > d.y - Double(size) } }

        // Et felt er et ikon, når alle fire sider har en kant
        let spots = tops.flatMap { t in left.map { (x: $0, y: t) } }.filter { solid(gx, gy, W, H, $0.x, $0.y, size) != nil } + dock
        let out = spots.map { Box(x: Int(($0.x * k).rounded()), y: Int(($0.y * k).rounded()), size: Int((Double(size) * k).rounded())) }
        return refine(out, img)
    }

    /// Det røde tal i hjørnet kan ikke være med på en notifikation: læg det øverste venstre hjørne spejlet henover.
    static func cleanBadge(_ icon: Pixels) -> Pixels {
        let s = icon.w
        guard s == icon.h, s > 20 else { return icon }
        func red(_ x: Int, _ y: Int) -> Bool {
            let i = (y * s + x) * 4, r = Int(icon.px[i]), g = Int(icon.px[i + 1]), b = Int(icon.px[i + 2])
            return r > 180 && g < 112 && b < 112 && abs(g - b) < 50
        }
        // Tallets midte sidder 7 % inde fra hjørnet, og cirklen er 37 % af ikonet
        let cx = Double(s) * 0.965, cy = Double(s) * 0.03, r = Double(s) * 0.175
        var seeds: [Int] = [], all = 0
        for y in 0..<Int(cy + r * 0.8) {
            for x in Int(cx - r * 0.8)..<s where hypot(Double(x) - cx, Double(y) - cy) < r * 0.9 && hypot(Double(x) - cx, Double(y) - cy) > r * 0.6 {
                all += 1
                if red(x, y) { seeds.append(y * s + x) }
            }
        }
        guard all > 0, seeds.count * 2 > all else { return icon }

        // Alt det røde, der hænger sammen med tallet. Brede tal når længere mod venstre, men aldrig længere ned.
        let low = min(s - 1, Int(Double(s) * 0.25)), wide = s * 35 / 100
        var seen = [Bool](repeating: false, count: s * s)
        for i in seeds { seen[i] = true }
        while let i = seeds.popLast() {
            let x = i % s, y = i / s
            for (u, v) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] where u >= wide && u < s && v >= 0 && v <= low {
                if !seen[v * s + u], red(u, v) { seen[v * s + u] = true; seeds.append(v * s + u) }
            }
        }
        // Fra tallets venstre kant til ikonets højre, og lidt til for den bløde kant
        let soft = max(3, Int((Double(s) * 0.03).rounded()))
        let edge = (0...low).map { y in (wide..<s).first { seen[y * s + $0] } ?? s }
        var from = [Int](repeating: s, count: s)
        for y in edge.indices where edge[y] < s {
            for o in -soft...soft where y + o >= 0 && y + o < s {
                let reach = Int(Double(soft * soft - o * o).squareRoot().rounded(.up))
                from[y + o] = min(from[y + o], edge[y] - reach)
            }
        }
        func masked(_ x: Int, _ y: Int) -> Bool { x >= from[y] }
        /// Ikonets yderste kant: 1 er selve kanten
        func rim(_ x: Int, _ y: Int) -> Double {
            let u = abs((Double(x) + 0.5) / Double(s) * 2 - 1), v = abs((Double(y) + 0.5) / Double(s) * 2 - 1)
            return pow(u, 5) + pow(v, 5)
        }
        // Passer spejlbilledet med det, der ses lige uden for tallet? Ellers (fx en prik i venstre side) udglattes der i stedet.
        var off = 0, band = 0
        for y in 0..<s {
            for x in max(0, from[y] - 4)..<s where !masked(x, y) && rim(x, y) < 0.8 {
                guard masked(min(s - 1, x + 4), y) || (y >= 4 && masked(x, y - 4)) else { continue }
                let a = (y * s + x) * 4, b = (y * s + s - 1 - x) * 4
                band += 1
                if (0..<3).contains(where: { abs(Int(icon.px[a + $0]) - Int(icon.px[b + $0])) > 24 }) { off += 1 }
            }
        }
        let mirrored = off * 50 <= band

        var out = icon, inner: [Int] = []
        for y in 0..<s {
            for x in max(0, from[y])..<max(s, from[y]) {
                // Når tallet forbi midten, er spejlbilledet selv dækket: tag det første synlige lige under
                var u = s - 1 - x, v = y
                let smooth = !mirrored && rim(x, y) < 0.8
                if u >= from[y] || smooth { u = x; while v < s - 1, x >= from[v] { v += 1 } }
                if smooth { inner.append(y * s + x) }
                let a = (y * s + x) * 4, b = (v * s + u) * 4
                for c in 0..<4 { out.px[a + c] = icon.px[b + c] }
            }
        }
        // Udglat indefter fra det, der ses rundt om
        if !inner.isEmpty {
            var f = out.px.map(Float.init)
            // Kantens lysstribe må ikke løbe ind i ikonet, så de naboer tæller ikke med
            let near: [[Int]] = inner.map { i in
                [i - s, i + s, i - 1, i + 1].filter { j in j >= 0 && j < s * s && rim(j % s, j / s) < 0.8 }.map { $0 * 4 }
            }
            for _ in 0..<240 {
                for (n, i) in inner.enumerated() where !near[n].isEmpty {
                    for c in 0..<3 {
                        var sum: Float = 0
                        for j in near[n] { sum += f[j + c] }
                        f[i * 4 + c] = sum / Float(near[n].count)
                    }
                }
            }
            for i in inner { for c in 0..<3 { out.px[i * 4 + c] = UInt8(max(0, min(255, f[i * 4 + c].rounded()))) } }
        }
        return out
    }

    static func crop(_ img: Pixels, _ b: Box) -> Pixels {
        var out = Pixels(w: b.size, h: b.size, px: [UInt8](repeating: 0, count: b.size * b.size * 4))
        for y in 0..<b.size where b.y + y >= 0 && b.y + y < img.h {
            for x in 0..<b.size where b.x + x >= 0 && b.x + x < img.w {
                let i = ((b.y + y) * img.w + b.x + x) * 4, o = (y * b.size + x) * 4
                for c in 0..<4 { out.px[o + c] = img.px[i + c] }
            }
        }
        return out
    }

    /// Et lille fingeraftryk (6 × 6 farver), så det samme ikon ikke gemmes to gange
    static func print(_ icon: Pixels) -> [UInt8] {
        let n = 6
        var out: [UInt8] = []
        for gy in 0..<n {
            for gx in 0..<n {
                var sum = [0, 0, 0], c = 0
                let y0 = icon.h * (gy + 1) / (n + 2), y1 = icon.h * (gy + 2) / (n + 2), x0 = icon.w * (gx + 1) / (n + 2), x1 = icon.w * (gx + 2) / (n + 2)
                for y in y0..<max(y1, y0 + 1) { for x in x0..<max(x1, x0 + 1) {
                    let i = (y * icon.w + x) * 4
                    for q in 0..<3 { sum[q] += Int(icon.px[i + q]) }
                    c += 1
                } }
                for q in 0..<3 { out.append(UInt8(sum[q] / max(1, c))) }
            }
        }
        return out
    }

    static func same(_ a: [UInt8], _ b: [UInt8]) -> Bool {
        guard a.count == b.count, !a.isEmpty else { return false }
        return zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) } < a.count * 5
    }

    // MARK: Hjælpere

    private static func shrink(_ img: Pixels, _ W: Int, _ H: Int, _ k: Double) -> [Float] {
        var out = [Float](repeating: 0, count: W * H * 3)
        img.px.withUnsafeBufferPointer { p in
            for y in 0..<H {
                let y0 = Int(Double(y) * k), y1 = min(img.h, max(y0 + 1, Int(Double(y + 1) * k)))
                for x in 0..<W {
                    let x0 = Int(Double(x) * k), x1 = min(img.w, max(x0 + 1, Int(Double(x + 1) * k)))
                    var r = 0, g = 0, b = 0
                    for yy in y0..<y1 { for xx in x0..<x1 {
                        let i = (yy * img.w + xx) * 4
                        r += Int(p[i]); g += Int(p[i + 1]); b += Int(p[i + 2])
                    } }
                    let n = Float((y1 - y0) * (x1 - x0)), o = (y * W + x) * 3
                    out[o] = Float(r) / n; out[o + 1] = Float(g) / n; out[o + 2] = Float(b) / n
                }
            }
        }
        return out
    }

    /// Kanternes styrke, loftet så et enkelt skarpt motiv ikke overdøver nettet. Værdien i x er kanten mellem x−1 og x.
    private static func edges(_ s: [Float], _ W: Int, _ H: Int) -> ([Float], [Float]) {
        var gx = [Float](repeating: 0, count: W * H), gy = gx
        for y in 1..<H {
            for x in 1..<W {
                let i = (y * W + x) * 3
                var a: Float = 0, b: Float = 0
                for c in 0..<3 {
                    a = max(a, abs(s[i + c] - s[i - 3 + c]))
                    b = max(b, abs(s[i + c] - s[i - W * 3 + c]))
                }
                gx[y * W + x] = min(a, 24)
                gy[y * W + x] = min(b, 24)
            }
        }
        return (gx, gy)
    }

    /// Kun det, der stikker op over omgivelserne
    private static func flat(_ v: [Float]) -> [Float] {
        let n = v.count, r = 8
        return (0..<n).map { i in
            let part = v[max(0, i - r)...min(n - 1, i + r)].sorted()
            return max(0, v[i] - part[part.count / 2])
        }
    }

    private static func at(_ v: [Float], _ x: Double) -> Float {
        let i = Int(x.rounded())
        guard i > 0, i < v.count - 1 else { return 0 }
        return max(v[i], 0.7 * max(v[i - 1], v[i + 1]))
    }

    /// Hvor stor en del af én side der har en kant (0 top, 1 bund, 2 venstre, 3 højre), midterste halvdel, ±1 punkt
    private static func side(_ g: [Float], _ W: Int, _ H: Int, _ l: Double, _ t: Double, _ size: Int, _ q: Int, _ which: Int) -> Float {
        var best: Float = 0
        for o in -1...1 {
            var sum: Float = 0
            for i in q..<(size - q) {
                let x, y: Int
                switch which {
                case 0: x = Int(l.rounded()) + i; y = Int(t.rounded()) + o
                case 1: x = Int(l.rounded()) + i; y = Int(t.rounded()) + size + o
                case 2: x = Int(l.rounded()) + o; y = Int(t.rounded()) + i
                default: x = Int(l.rounded()) + size + o; y = Int(t.rounded()) + i
                }
                if x >= 0, x < W, y >= 0, y < H { sum += g[y * W + x] > 3.5 ? 1 : 0 }
            }
            best = max(best, sum / Float(size - 2 * q))
        }
        return best
    }

    /// Hvor tydeligt der er et ikon (summen af de fire sider), eller nil
    private static func solid(_ gx: [Float], _ gy: [Float], _ W: Int, _ H: Int, _ l: Double, _ t: Double, _ size: Int) -> Float? {
        let q = size / 4, s = [side(gy, W, H, l, t, size, q, 0), side(gy, W, H, l, t, size, q, 1),
                               side(gx, W, H, l, t, size, q, 2), side(gx, W, H, l, t, size, q, 3)]
        let sum = s.reduce(0, +)
        return sum > 2.4 && s.sorted()[1] > 0.55 ? sum : nil
    }

    /// Dockens ikoner: 1–4 på række omkring midten, samme størrelse som resten, men tættere eller længere fra hinanden
    private static func dockRow(_ gx: [Float], _ gy: [Float], _ W: Int, _ H: Int, _ size: Int, _ from: Int) -> [(x: Double, y: Double)] {
        var best: (score: Float, spots: [(x: Double, y: Double)]) = (0, [])
        for y in max(1, from)...max(1, from, H - size - 8) {
            let row = (0..<W - size).map { solid(gx, gy, W, H, Double($0), Double(y), size) ?? 0 }
            guard row.contains(where: { $0 > 0 }) else { continue }
            for n in 1...4 {
                var step = Double(size) + 8
                while step <= 101 {
                    let first: Double = 196.5 - Double(n - 1) / 2 * step - Double(size) / 2
                    var hit: [Double] = [], score: Float = 0
                    for i in 0..<n {
                        let x: Double = first + Double(i) * step, c = Int(x.rounded())
                        let v: Float = c >= 4 && c < W - size - 4 ? row[c] : 0
                        score += v > 0 ? v : -1.5
                        if v > 0 { hit.append(x) }
                    }
                    if score > best.score { best = (score, hit.map { ($0, Double(y)) }) }
                    step += 0.5
                }
            }
        }
        return best.spots
    }

    /// Præcis på pixlen: alle ikoner i en kolonne (og i en række) flyttes og ændrer størrelse sammen
    private static func refine(_ boxes: [Box], _ img: Pixels) -> [Box] {
        guard let first = boxes.first else { return [] }
        let r = max(2, img.w / 260)
        func diff(_ x: Int, _ y: Int, _ dx: Int, _ dy: Int) -> Int {
            guard x - dx >= 0, y - dy >= 0, x < img.w, y < img.h, x >= 0, y >= 0 else { return 0 }
            let i = (y * img.w + x) * 4, j = ((y - dy) * img.w + x - dx) * 4
            return min(30, max(abs(Int(img.px[i]) - Int(img.px[j])), abs(Int(img.px[i + 1]) - Int(img.px[j + 1])), abs(Int(img.px[i + 2]) - Int(img.px[j + 2]))))
        }
        /// Kantens styrke for hver flytning −r…r af en side
        func sweep(_ list: [Box], vertical: Bool, far: Bool) -> [Int] {
            (-2 * r...2 * r).map { o in
                list.reduce(0) { sum, b in
                    var s = 0
                    for i in stride(from: b.size / 4, to: b.size * 3 / 4, by: 2) {
                        s += vertical ? diff(b.x + (far ? b.size : 0) + o, b.y + i, 1, 0) : diff(b.x + i, b.y + (far ? b.size : 0) + o, 0, 1)
                    }
                    return sum + s
                }
            }
        }
        let xs = Set(boxes.map(\.x)).sorted(), ys = Set(boxes.map(\.y)).sorted()
        let cx = xs.map { x in boxes.filter { $0.x == x } }, cy = ys.map { y in boxes.filter { $0.y == y } }
        let near = cx.map { sweep($0, vertical: true, far: false) } + cy.map { sweep($0, vertical: false, far: false) }
        let far = cx.map { sweep($0, vertical: true, far: true) } + cy.map { sweep($0, vertical: false, far: true) }
        // Samme størrelse til alle, hver kolonne og række har sin egen flytning
        var best = (score: -1, d: 0, shift: [Int]())
        for d in -r...r {
            var score = 0, shift: [Int] = []
            for i in near.indices {
                var top = -1, at = 0
                for o in -r...r {
                    let v = near[i][o + 2 * r] + far[i][o + d + 2 * r]
                    if v > top { top = v; at = o }
                }
                shift.append(at)
                score += top
            }
            if score > best.score { best = (score, d, shift) }
        }
        return boxes.map { b in
            Box(x: b.x + best.shift[xs.firstIndex(of: b.x)!], y: b.y + best.shift[xs.count + ys.firstIndex(of: b.y)!], size: first.size + best.d)
        }
    }
}
