import Foundation

/// Buddet på, hvem tilskueren tænker på, når kun en del af navnet blev skrevet ("de morgan" → Augustus De Morgan).
/// Appens Peek slår op (`PersonSearch`, indstillingen "Fuldt navn") og skriver feltet i rummet, så uret kan vise det:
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

    /// Hører buddet til denne tekst? (mellemrum samles)
    func fits(_ text: String) -> Bool {
        !q.isEmpty && q == Self.clean(text)
    }

    static func clean(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    /// Resultatet af et opslag, eller nil hvis ingen passer
    init?(q: String, found f: PersonSearch.Found, now: Double) {
        guard let b = f.people.first else { return nil }
        self.init(q: Self.clean(q), at: now, best: b, all: f.people,
                  full: PersonSearch.fold(b.name) == PersonSearch.fold(q), weak: f.weak)
    }

    init(q: String = "", at: Double = 0, best: Person = Person(id: "", name: "", desc: ""), all: [Person] = [], full: Bool = false, weak: Bool = false) {
        self.q = q; self.at = at; self.best = best; self.all = all; self.full = full; self.weak = weak
    }

    /// Magikeren vælger et bud
    mutating func pick(_ p: Person, now: Double) {
        best = p; full = false; weak = false; at = max(now, at)
    }

    var patch: [String: Any] {
        func dict(_ x: Person) -> [String: Any] { ["id": x.id, "name": x.name, "desc": x.desc] }
        var o = dict(best)
        o["q"] = q; o["at"] = at; o["ok"] = true; o["full"] = full; o["weak"] = weak
        o["alts"] = all.map(dict)
        return ["person": o]
    }
}
