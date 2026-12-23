import Foundation

/// Relæets bud på, hvem tilskueren tænker på, når kun en del af navnet blev skrevet ("de morgan" → Augustus De Morgan).
/// Relæet slår op og skriver feltet; appen skriver det kun, når magikeren vælger et andet bud.
///   person {q, at, ok, id, name, desc, full, weak, alts:[{id, name, desc}]}
struct PersonGuess: Equatable {
    struct Person: Equatable, Identifiable {
        var id: String, name: String, desc: String
    }

    /// Teksten, buddet hører til
    var q = ""
    var at = 0.0
    var best = Person(id: "", name: "", desc: "")
    var all: [Person] = []
    /// Tilskueren skrev selv hele navnet
    var full = false
    /// Usikkert: ordet er mere kendt som noget andet (Paris), eller det sidste ord er kun begyndt
    var weak = false

    static func read(_ st: [String: Any]) -> PersonGuess? {
        guard let p = st["person"] as? [String: Any], p["ok"] as? Bool ?? false,
              let q = p["q"] as? String, let best = person(p) else { return nil }
        return PersonGuess(q: q, at: RelayCodec.num(p["at"]) ?? 0, best: best,
                           all: (p["alts"] as? [[String: Any]] ?? []).compactMap(person),
                           full: p["full"] as? Bool ?? false, weak: p["weak"] as? Bool ?? false)
    }

    private static func person(_ o: [String: Any]) -> Person? {
        guard let n = o["name"] as? String, !n.isEmpty else { return nil }
        return Person(id: o["id"] as? String ?? n, name: n, desc: o["desc"] as? String ?? "")
    }

    /// Hører buddet til denne tekst? (relæet samler mellemrum)
    func fits(_ text: String) -> Bool {
        !q.isEmpty && q == text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Magikeren vælger et bud: resten af rummet (fx uret) følger med
    func pickPatch(_ p: Person, now: Double) -> [String: Any] {
        func dict(_ x: Person) -> [String: Any] { ["id": x.id, "name": x.name, "desc": x.desc] }
        var o = dict(p)
        o["q"] = q; o["at"] = max(now, at); o["ok"] = true; o["full"] = false; o["weak"] = false
        o["alts"] = all.map(dict)
        return ["person": o]
    }
}
