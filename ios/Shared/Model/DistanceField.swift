import Foundation

// Afstanden til cifrenes kant, punkt for punkt. Glasset i låseskærmens ur (App/ClockGlass) bruger den til at bryde lyset
// ved kanten, lægge lysstriben og runde hjørnerne. Kun Foundation, testes i Tests/main.swift.

enum DistanceField {
    private static let far: Float = 1e12

    /// `mask`: dækning 0–255 pr. pixel. Svaret er afstanden til kanten i pixels: plus inde i formen, minus udenfor.
    /// `round`: hjørner, der stikker ud, rundes med så stor en radius (pixels), som glasset på iOS 26 gør det.
    static func make(_ mask: [UInt8], width w: Int, height h: Int, round: Float = 0) -> [Float] {
        precondition(mask.count == w * h)
        var d = signed(w, h) { i in Float(mask[i]) / 255 }
        guard round > 0.2, let deep = d.max() else { return smooth(d, w, h) }
        // Tynde streger må ikke forsvinde: rund højst med en del af stregens halve bredde
        let r = min(round, deep * 0.45)
        guard r > 0.2 else { return smooth(d, w, h) }
        // Skrump med r, og voks med r igen: det, der er smallere end r (spidserne), kommer ikke med tilbage
        let inner = signed(w, h) { i in min(1, max(0, d[i] - r + 0.5)) }
        for i in d.indices { d[i] = min(d[i], inner[i] + r) }
        return smooth(d, w, h)
    }

    /// Udjævn trinene langs skrå kanter (1-2-1 to gange), ellers bliver lysstriben takket
    private static func smooth(_ d: [Float], _ w: Int, _ h: Int) -> [Float] {
        var a = d, b = d
        a.withUnsafeMutableBufferPointer { a in
            b.withUnsafeMutableBufferPointer { b in
                for _ in 0..<2 {
                    for y in 0..<h {
                        let r = y * w
                        for x in 0..<w { b[r + x] = (a[r + max(0, x - 1)] + 2 * a[r + x] + a[r + min(w - 1, x + 1)]) / 4 }
                    }
                    for y in 0..<h {
                        let r = y * w, up = max(0, y - 1) * w, down = min(h - 1, y + 1) * w
                        for x in 0..<w { a[r + x] = (b[up + x] + 2 * b[r + x] + b[down + x]) / 4 }
                    }
                }
            }
        }
        return a
    }

    /// Afstand med plus og minus ud fra dækningen (0–1). Halvt dækkede pixels giver kanten en brøkdel af en pixel.
    private static func signed(_ w: Int, _ h: Int, _ cover: (Int) -> Float) -> [Float] {
        let n = w * h
        var out = [Float](repeating: far, count: n), ins = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let a = cover(i)
            if a >= 1 { out[i] = 0; ins[i] = far }
            else if a > 0 {
                let e = 0.5 - a
                out[i] = e > 0 ? e * e : 0
                ins[i] = e < 0 ? e * e : 0
            }
        }
        transform(&out, w, h)
        transform(&ins, w, h)
        for i in 0..<n { out[i] = ins[i].squareRoot() - out[i].squareRoot() }
        return out
    }

    /// Kvadreret afstand (Felzenszwalb og Huttenlocher): først kolonner, så rækker
    private static func transform(_ g: inout [Float], _ w: Int, _ h: Int) {
        let m = max(w, h)
        var f = [Float](repeating: 0, count: m), z = [Float](repeating: 0, count: m + 1), v = [Int](repeating: 0, count: m)
        g.withUnsafeMutableBufferPointer { g in
            f.withUnsafeMutableBufferPointer { f in
                z.withUnsafeMutableBufferPointer { z in
                    v.withUnsafeMutableBufferPointer { v in
                        func line(_ start: Int, _ step: Int, _ n: Int) {
                            var any = false
                            for q in 0..<n {
                                f[q] = g[start + q * step]
                                if f[q] != 0 { any = true }
                            }
                            if !any { return }
                            var k = 0
                            v[0] = 0; z[0] = -far; z[1] = far
                            for q in 1..<n {
                                let fq = f[q] + Float(q * q)
                                var s: Float = 0
                                while true {
                                    let r = v[k]
                                    s = (fq - f[r] - Float(r * r)) / Float(2 * (q - r))
                                    if s > z[k] || k == 0 { break }
                                    k -= 1
                                }
                                if s <= z[k] { v[k] = q } else { k += 1; v[k] = q; z[k] = s }
                                z[k + 1] = far
                            }
                            k = 0
                            for q in 0..<n {
                                while z[k + 1] < Float(q) { k += 1 }
                                let r = v[k]
                                g[start + q * step] = min(far, f[r] + Float((q - r) * (q - r)))
                            }
                        }
                        for x in 0..<w { line(x, w, h) }
                        for y in 0..<h { line(y * w, 1, w) }
                    }
                }
            }
        }
    }
}
