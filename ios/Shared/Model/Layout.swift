import Foundation

// Tastaturets geometri. Alle tal er MÅLT på ref/noter-*.png (iPhone 393 pt, iOS 26, dansk, 3x).
// Ret kun tallene efter nye målinger. Kun Foundation, så det kan testes med swiftc.

enum L {
    static let refWidth = 393.0
    static let barH = 51.0          // forslagsbjælke (tastaturets top → første tasterække)
    static let barTextY = 24.0      // midten af forslagsteksten
    static let side = 7.5           // margen venstre/højre
    static let gap = 5.7            // vandret afstand mellem taster
    static let rowPitch = 54.0      // række til række
    static let keyH = 42.0
    static let bottomPad = 4.0      // under nederste række (systemets globus/mikrofon-række ligger under)
    static let radius = 8.5
    static let shiftW = 43.0        // shift og slet
    static let numW = 41.8          // 123 / ABC
    static let emojiW = 42.0
    static let returnW = 89.5
    static let row4Gap = 6.0
    static let letterFont = 22.0
    static let smallFont = 18.0     // 123, ABC, #+= (målt: "123" 27×13 pt)
    static let barFont = 17.0
    static var height: Double { barH + 3 * rowPitch + keyH + bottomPad }   // 259
}

struct Rect: Equatable {
    var x, y, w, h: Double
    var maxX: Double { x + w }
    var maxY: Double { y + h }
    var midX: Double { x + w / 2 }
    var midY: Double { y + h / 2 }
    func contains(_ px: Double, _ py: Double) -> Bool { px >= x && px <= maxX && py >= y && py <= maxY }
}

enum Layer: String { case letters, numbers, symbols }

enum KeyKind: Equatable {
    case char(String)       // indsætter tekst: bogstav, tal, tegn, "kr"
    case shift
    case delete
    case toNumbers          // "123"
    case toSymbols          // "#+="
    case toLetters          // "ABC"
    case emoji
    case space
    case ret
}

struct KeyDef: Equatable {
    var kind: KeyKind
    var row: Int
    var rect: Rect

    var isChar: Bool { if case .char = kind { return true } else { return false } }
    var char: String? { if case .char(let s) = kind { return s } else { return nil } }
}

enum Keyboard {
    static let letterRows = ["qwertyuiopå", "asdfghjklæø", "zxcvbnm"]
    static let numberRows: [[String]] = [
        ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"],
        ["-", "/", ":", ";", "(", ")", "kr", "&", "@", "\""],
    ]
    static let symbolRows: [[String]] = [
        ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="],
        ["_", "\\", "|", "~", "<", ">", "€", "$", "£", "•"],
    ]
    static let punctRow = [".", ",", "?", "!", "'"]

    static func rowTop(_ i: Int) -> Double { L.barH + Double(i) * L.rowPitch }

    /// Alle taster for et lag ved en given bredde (pt).
    static func keys(_ layer: Layer, width W: Double) -> [KeyDef] {
        var out: [KeyDef] = []
        let p11 = (W - 2 * L.side + L.gap) / 11
        let s = p11 / ((L.refWidth - 2 * L.side + L.gap) / 11)   // skalering ift. 393 pt
        let h = L.keyH

        func row(_ items: [String], _ r: Int, pitch: Double, start: Double) {
            for (i, c) in items.enumerated() {
                out.append(KeyDef(kind: .char(c), row: r,
                                  rect: Rect(x: start + Double(i) * pitch, y: rowTop(r), w: pitch - L.gap, h: h)))
            }
        }

        let shiftW = L.shiftW * s
        switch layer {
        case .letters:
            row(letterRows[0].map(String.init), 0, pitch: p11, start: L.side)
            row(letterRows[1].map(String.init), 1, pitch: p11, start: L.side)
            out.append(KeyDef(kind: .shift, row: 2, rect: Rect(x: L.side, y: rowTop(2), w: shiftW, h: h)))
            row(letterRows[2].map(String.init), 2, pitch: p11, start: L.side + 2 * p11)
            out.append(KeyDef(kind: .delete, row: 2, rect: Rect(x: W - L.side - shiftW, y: rowTop(2), w: shiftW, h: h)))
        case .numbers, .symbols:
            let rows = layer == .numbers ? numberRows : symbolRows
            let p10 = (W - 2 * L.side + L.gap) / 10
            row(rows[0], 0, pitch: p10, start: L.side)
            row(rows[1], 1, pitch: p10, start: L.side)
            out.append(KeyDef(kind: layer == .numbers ? .toSymbols : .toNumbers, row: 2,
                              rect: Rect(x: L.side, y: rowTop(2), w: shiftW, h: h)))
            let a = L.side + shiftW + 2 * L.gap
            let b = W - L.side - shiftW - 2 * L.gap
            let pw = (b - a + L.gap) / Double(punctRow.count)
            row(punctRow, 2, pitch: pw, start: a)
            out.append(KeyDef(kind: .delete, row: 2, rect: Rect(x: W - L.side - shiftW, y: rowTop(2), w: shiftW, h: h)))
        }

        // Nederste række: 123/ABC · emoji · mellemrum · retur
        let y3 = rowTop(3)
        let nW = L.numW * s, eW = L.emojiW * s, rW = L.returnW * s, g = L.row4Gap
        out.append(KeyDef(kind: layer == .letters ? .toNumbers : .toLetters, row: 3, rect: Rect(x: L.side, y: y3, w: nW, h: h)))
        let ex = L.side + nW + g
        out.append(KeyDef(kind: .emoji, row: 3, rect: Rect(x: ex, y: y3, w: eW, h: h)))
        let rx = W - L.side - rW
        let sx = ex + eW + g
        out.append(KeyDef(kind: .space, row: 3, rect: Rect(x: sx, y: y3, w: rx - g - sx, h: h)))
        out.append(KeyDef(kind: .ret, row: 3, rect: Rect(x: rx, y: y3, w: rW, h: h)))
        return out
    }

    /// Den tast et tryk rammer: rækken findes ud fra y, og den vandret nærmeste tast i rækken vælges,
    /// så tryk i mellemrummene også rammer (som på det ægte tastatur). nil = forslagsbjælken.
    static func hit(_ keys: [KeyDef], x: Double, y: Double) -> KeyDef? {
        guard y >= L.barH - 8 else { return nil }
        let gapY = L.rowPitch - L.keyH
        let r = max(0, min(3, Int(floor((y - L.barH + gapY / 2) / L.rowPitch))))
        var best: KeyDef?
        var bestD = Double.infinity
        for k in keys where k.row == r {
            let d = x < k.rect.x ? k.rect.x - x : (x > k.rect.maxX ? x - k.rect.maxX : 0)
            if d < bestD { bestD = d; best = k }
        }
        return best
    }

    /// Bogstavtasten for et tegn (til spøgelses-skrivning, så den rigtige tast lyser).
    static func key(for ch: Character, in keys: [KeyDef]) -> KeyDef? {
        let s = String(ch).lowercased()
        if s == " " { return keys.first { $0.kind == .space } }
        return keys.first { $0.char == s }
    }
}
