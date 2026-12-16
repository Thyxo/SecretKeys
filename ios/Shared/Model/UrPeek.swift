import Foundation

/// Det uret (og "SecretKeys Ur" på iPhonen) viser ud fra relæ-rummet. Kun Foundation, så det kan testes.
///
/// Læser (ændrer intet i rummet):
///   keys       {text, at, done}   fra SecretKeys-tastaturet
///   googleLive {q, at, done?}     mens der skrives (tastaturet og Fake Google)
///   google     {q, at}            færdig søgning (tastaturet og Fake Google)
///   lock       {digits, text, at, done}  koden på den falske låseskærm (Perform i appen)
struct UrPeek: Equatable {
    /// Det tilskueren er i gang med at skrive ("" når de er færdige)
    var live = ""
    /// Seneste færdige tekst
    var final = ""
    /// Hvornår den færdige tekst kom (ms, relæets tid). 0 = ingen.
    var finalAt = 0.0

    /// Låseskærmen: cifrene mens de tastes ("" når der ikke tastes)
    var codeLive = ""
    /// Seneste færdige kode og dens omregning (fx "11. april 2010")
    var code = ""
    var codeText = ""
    var codeAt = 0.0

    /// Koden, som urskiverne viser: den der tastes lige nu, ellers den sidste
    var codeShown: String { codeLive.isEmpty ? code : codeLive }

    static func read(_ st: [String: Any]) -> UrPeek {
        var p = UrPeek()
        var liveAt = 0.0
        if let k = st["keys"] as? [String: Any] {
            let text = (k["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let at = RelayCodec.num(k["at"]) ?? 0
            if k["done"] as? Bool ?? false {
                if !text.isEmpty { p.final = text; p.finalAt = at }
            } else {
                p.live = text; liveAt = at
            }
        }
        // Fake Google (og ældre tastaturer) skriver kun google/googleLive
        if let g = st["google"] as? [String: Any], let q = g["q"] as? String {
            let at = RelayCodec.num(g["at"]) ?? 0
            let t = q.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty, at > p.finalAt { p.final = t; p.finalAt = at }
        }
        if let g = st["googleLive"] as? [String: Any], let q = g["q"] as? String {
            let at = RelayCodec.num(g["at"]) ?? 0
            if at > liveAt { p.live = (g["done"] as? Bool ?? false) ? "" : q; liveAt = at }
        }
        // Live-tekst, der er ældre end den færdige, er forbi
        if liveAt <= p.finalAt { p.live = "" }
        if let l = st["lock"] as? [String: Any] {
            let digits = (l["digits"] as? String ?? "").filter(\.isNumber)
            let at = RelayCodec.num(l["at"]) ?? 0
            if l["done"] as? Bool ?? false {
                if !digits.isEmpty {
                    p.code = digits
                    p.codeText = (l["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    p.codeAt = at
                }
            } else {
                p.codeLive = digits
                if let pr = l["prev"] as? [String: Any] {
                    p.code = (pr["digits"] as? String ?? "").filter(\.isNumber)
                    p.codeText = (pr["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    p.codeAt = RelayCodec.num(pr["at"]) ?? 0
                }
            }
        }
        return p
    }

    /// Skal uret vibrere? Kun for en ny færdig tekst, der kom efter at appen startede.
    static func isNew(_ p: UrPeek, lastFinalAt: Double, startedAt: Double) -> Bool {
        !p.final.isEmpty && p.finalAt > lastFinalAt && p.finalAt > startedAt
    }

    /// Ny færdig kode fra låseskærmen (samme regel)
    static func isNewCode(_ p: UrPeek, lastCodeAt: Double, startedAt: Double) -> Bool {
        !p.code.isEmpty && p.codeAt > lastCodeAt && p.codeAt > startedAt
    }
}
