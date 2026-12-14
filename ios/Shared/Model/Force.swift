import Foundation

/// Force: hvert tastetryk skriver næste tegn i force-ordet, uanset hvilken tast der rammes.
/// Slet går et tegn tilbage. Store/små bogstaver følger ordet, men shift gør tegnet stort.
struct ForceEngine: Equatable {
    let text: String
    private let chars: [Character]
    private(set) var index = 0

    init(_ text: String) {
        self.text = text
        self.chars = Array(text)
    }

    var isDone: Bool { index >= chars.count }
    var typed: String { String(chars[0..<min(index, chars.count)]) }
    var remaining: String { isDone ? "" : String(chars[index...]) }
    /// Næste tegn er et mellemrum (bruges når mellemrumstasten ikke tæller med)
    var nextIsSpace: Bool { !isDone && chars[index] == " " }

    mutating func next(upper: Bool) -> String? {
        guard !isDone else { return nil }
        let c = String(chars[index])
        index += 1
        return upper ? c.uppercased() : c
    }

    mutating func back() { if index > 0 { index -= 1 } }

    mutating func reset() { index = 0 }
}

/// Bogstav-rutinen: tilskueren skriver frit, men på bestemte pladser (fx 3. og 7. tegn) skriver tastaturet
/// et forudvalgt bogstav i stedet for det tastede. Store/små bogstaver følger tilskuerens tryk (shift).
struct LetterEngine: Equatable {
    let slots: [Int: String]
    let countSpaces: Bool
    private(set) var count = 0

    init(_ slots: [Int: String], countSpaces: Bool = false) {
        self.slots = slots
        self.countSpaces = countSpaces
    }

    var last: Int { slots.keys.max() ?? 0 }
    var isDone: Bool { count >= last }

    /// Det, der skal indsættes, når tilskueren taster `s`. Mellemrum tæller kun med, hvis `countSpaces`.
    mutating func type(_ s: String, upper: Bool) -> String {
        if s == " " && !countSpaces { return s }
        guard !isDone else { return upper ? s.uppercased() : s }
        count += 1
        if let l = slots[count] { return upper ? l.uppercased() : l.lowercased() }
        return upper ? s.uppercased() : s
    }

    /// Slet: gå en plads tilbage, hvis det slettede tegn talte med
    mutating func back(deleted: Character?) {
        guard count > 0 else { return }
        if deleted == " " && !countSpaces { return }
        count -= 1
    }

    mutating func reset() { count = 0 }
}

/// Akrostikon (som KeyFX' "Acrostic"): tilskuerne "maser" tilfældige bogstaver, én linje ad gangen.
/// På plads `pos` i hver linje skrives næste bogstav i ordet, så ordet kan læses lodret (fx ANDY på plads 3).
/// `skipFirst`: første linje er performerens egen demo og får intet bogstav.
struct AcrosticEngine: Equatable {
    let word: [Character]
    let pos: Int
    let skipFirst: Bool
    let countSpaces: Bool
    private(set) var line = 0          // linjer skrevet siden start (retur = ny linje)
    private(set) var col = 0           // tegn på den aktuelle linje
    private var colStack: [Int] = []   // længden af tidligere linjer (til slet over linjeskift)

    init(_ word: String, pos: Int, skipFirst: Bool = true, countSpaces: Bool = false) {
        self.word = Array(word.filter { !$0.isWhitespace })
        self.pos = max(1, pos)
        self.skipFirst = skipFirst
        self.countSpaces = countSpaces
    }

    /// Hvilket bogstav i ordet den aktuelle linje skal have (nil = ingen)
    private var letterIndex: Int? {
        let i = line - (skipFirst ? 1 : 0)
        return i >= 0 && i < word.count ? i : nil
    }

    var isDone: Bool { line - (skipFirst ? 1 : 0) >= word.count || word.isEmpty }
    /// Bogstaver sat indtil nu
    var placed: Int { max(0, min(word.count, line - (skipFirst ? 1 : 0) + (col >= pos ? 1 : 0))) }

    mutating func type(_ s: String, upper: Bool) -> String {
        if s == " " && !countSpaces { return s }
        col += 1
        if col == pos, let i = letterIndex {
            let l = String(word[i])
            return upper ? l.uppercased() : l.lowercased()
        }
        return upper ? s.uppercased() : s
    }

    mutating func newline() {
        colStack.append(col)
        line += 1
        col = 0
    }

    mutating func back(deleted: Character?) {
        if deleted == "\n" {
            guard line > 0 else { return }
            line -= 1
            col = colStack.popLast() ?? 0
            return
        }
        if deleted == " " && !countSpaces { return }
        if col > 0 { col -= 1 }
    }
}

/// Deterministisk PRNG (SplitMix64): samme tekst og seed giver altid samme rytme.
struct SeededRNG {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// 0..<1
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}

/// Spøgelses-skrivning: tegn + ventetid før tegnet (sek.), så det ligner en hurtig, menneskelig skriver.
enum Ghost {
    struct Step: Equatable { var text: String; var delay: Double }

    static func seed(_ s: String) -> UInt64 {
        var h: UInt64 = 1469598103934665603          // FNV-1a
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return h
    }

    static func schedule(_ text: String, speed: Double = 1) -> [Step] {
        var rng = SeededRNG(seed: seed(text))
        let sp = max(0.25, min(4, speed))
        var out: [Step] = []
        var prev: Character?
        for ch in text {
            var d = 0.11 + rng.unit() * 0.09                   // 110–200 ms
            if prev == nil { d = 0.35 }
            else if prev == " " { d += 0.06 + rng.unit() * 0.08 }
            else if let p = prev, ".,!?".contains(p) { d += 0.25 }
            if rng.unit() < 0.06 { d += 0.25 }                   // lille tænkepause en gang imellem
            out.append(Step(text: String(ch), delay: d / sp))
            prev = ch
        }
        return out
    }
}
