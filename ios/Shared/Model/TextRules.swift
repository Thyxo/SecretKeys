import Foundation

/// Regler for tekst: automatisk stort bogstav, dobbelt mellemrum → punktum, ord ved markøren, forslag.
enum TextRules {
    enum AutoCap { case none, words, sentences, all }

    static func isWordChar(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "-" || c == "'" }

    /// Ordet lige før markøren ("" hvis markøren står efter mellemrum/tegn)
    static func currentWord(_ before: String) -> String {
        var out: [Character] = []
        for c in before.reversed() {
            if isWordChar(c) { out.append(c) } else { break }
        }
        return String(out.reversed())
    }

    /// Det sidste hele ord før markøren, når markøren står efter mellemrum
    static func previousWord(_ before: String) -> String? {
        var s = Substring(before)
        while let l = s.last, l == " " { s = s.dropLast() }
        guard s.count < before.count else { return nil }   // ikke efter mellemrum
        if let l = s.last, ".!?\n".contains(l) { return nil }
        let w = currentWord(String(s))
        return w.isEmpty ? nil : w
    }

    static func shouldCapitalize(_ before: String, _ mode: AutoCap) -> Bool {
        switch mode {
        case .none: return false
        case .all: return true
        case .words:
            guard let l = before.last else { return true }
            return l == " " || l == "\n"
        case .sentences:
            if before.isEmpty { return true }
            if before.last == "\n" { return true }
            guard before.last == " " else { return false }
            var s = Substring(before)
            while let l = s.last, l == " " { s = s.dropLast() }
            guard let l = s.last else { return true }
            return ".!?\n".contains(l)
        }
    }

    /// Dobbelt mellemrum efter et ord → ". " (før det andet mellemrum indsættes)
    static func doubleSpacePeriod(_ before: String) -> Bool {
        guard before.hasSuffix(" ") else { return false }
        let s = before.dropLast()
        guard let l = s.last else { return false }
        return l.isLetter || l.isNumber || l == ")" || l == "\""
    }

    static func capitalizedFirst(_ s: String) -> String {
        guard let f = s.first else { return s }
        return String(f).uppercased() + s.dropFirst()
    }

    // Næste-ord-forslag (lille dansk tabel, så bjælken aldrig er tom)
    static let start = ["Det", "Jeg", "Men"]
    static let fallback = ["og", "det", "er"]
    static let bigrams: [String: [String]] = [
        "det": ["er", "var", "kan"], "jeg": ["er", "har", "vil"], "du": ["er", "har", "kan"],
        "er": ["det", "du", "der"], "har": ["du", "det", "jeg"], "kan": ["du", "jeg", "vi"],
        "vil": ["du", "gerne", "have"], "skal": ["vi", "du", "jeg"], "hej": ["med", "skat", "alle"],
        "tak": ["for", "skal", "i"], "god": ["morgen", "dag", "weekend"], "godt": ["nytår", "at", "det"],
        "hvad": ["er", "laver", "med"], "hvor": ["er", "skal", "mange"], "hvordan": ["går", "har", "det"],
        "vi": ["ses", "skal", "er"], "ses": ["i", "vi", "snart"], "i": ["morgen", "dag", "aften"],
        "på": ["vej", "arbejde", "fredag"], "til": ["at", "dig", "jer"], "med": ["dig", "det", "mig"],
        "og": ["det", "jeg", "så"], "men": ["det", "jeg", "du"], "så": ["er", "kan", "vi"],
        "at": ["det", "jeg", "du"], "en": ["god", "lille", "stor"], "et": ["godt", "lille", "stort"],
        "ikke": ["det", "noget", "så"], "min": ["mor", "far", "ven"], "mig": ["og", "i", "til"],
        "hvem": ["er", "skal", "har"], "kommer": ["du", "i", "hjem"], "glæder": ["mig", "dig", "os"],
        "elsker": ["dig", "det", "jer"], "var": ["det", "der", "du"], "der": ["er", "var", "kommer"],
        "ja": ["det", "tak", "jeg"], "nej": ["tak", "det", "jeg"], "okay": ["det", "jeg", "vi"],
    ]

    static func predictions(after prev: String?, capitalize: Bool) -> [String] {
        let list: [String]
        if let p = prev { list = bigrams[p.lowercased()] ?? fallback } else { list = start }
        return list.map { capitalize ? capitalizedFirst($0) : ($0 == "Det" || $0 == "Jeg" || $0 == "Men" ? $0.lowercased() : $0) }
    }

    /// Forslag skrives med samme store forbogstav som det, der er skrevet
    static func matchCase(_ s: String, like word: String) -> String {
        guard let f = word.first else { return s }
        if word.count > 1, word == word.uppercased(), word != word.lowercased() { return s.uppercased() }
        return f.isUppercase ? capitalizedFirst(s) : s
    }

    static func quoted(_ w: String) -> String { "“" + w + "”" }

    /// Linjen som markøren står i, uden listetegn ("- ", "• ", "1. ", afkrydsning)
    static func line(before: String, after: String) -> String {
        let a = before.split(separator: "\n", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        let b = after.split(separator: "\n", omittingEmptySubsequences: false).first.map(String.init) ?? ""
        return stripBullet(a + b)
    }

    /// Ordet som markøren står i (eller lige efter)
    static func word(before: String, after: String) -> String {
        let left = currentWord(before)
        let right = String(after.prefix { isWordChar($0) })
        return left + right
    }

    static func stripBullet(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespaces)
        let marks: [String] = ["- ", "– ", "• ", "* ", "◦ ", "○ ", "● ", "☐ ", "☑ ", "✓ ", "✔ ", "\u{FFFC}"]
        var changed = true
        while changed {
            changed = false
            for m in marks where t.hasPrefix(m) { t = String(t.dropFirst(m.count)).trimmingCharacters(in: .whitespaces); changed = true }
            // "1. " / "12) "
            let digits = t.prefix { $0.isNumber }
            if !digits.isEmpty, digits.count <= 3 {
                let rest = t.dropFirst(digits.count)
                if rest.hasPrefix(". ") || rest.hasPrefix(") ") { t = String(rest.dropFirst(2)).trimmingCharacters(in: .whitespaces); changed = true }
            }
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
    }
}
