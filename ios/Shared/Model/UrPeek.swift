import Foundation

/// Det uret (og "SecretKeys Ur" på iPhonen) viser ud fra relæ-rummet. Kun Foundation, så det kan testes.
///
/// Læser (ændrer intet i rummet):
///   keys       {text, at, done}   fra SecretKeys-tastaturet
///   googleLive {q, at, done?}     mens der skrives (tastaturet og Fake Google)
///   google     {q, at}            færdig søgning (tastaturet og Fake Google)
struct UrPeek: Equatable {
    /// Det tilskueren er i gang med at skrive ("" når de er færdige)
    var live = ""
    /// Seneste færdige tekst
    var final = ""
    /// Hvornår den færdige tekst kom (ms, relæets tid). 0 = ingen.
    var finalAt = 0.0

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
        return p
    }

    /// Skal uret vibrere? Kun for en ny færdig tekst, der kom efter at appen startede.
    static func isNew(_ p: UrPeek, lastFinalAt: Double, startedAt: Double) -> Bool {
        !p.final.isEmpty && p.finalAt > lastFinalAt && p.finalAt > startedAt
    }
}
