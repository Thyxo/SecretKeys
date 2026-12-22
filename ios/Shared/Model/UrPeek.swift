import Foundation

/// Det uret (og "SecretKeys Ur" på iPhonen) viser ud fra relæ-rummet. Kun Foundation, så det kan testes.
///
/// Læser (ændrer intet i rummet):
///   keys       {text, at, done}   fra SecretKeys-tastaturet
///   googleLive {q, at, done?}     mens der skrives (tastaturet og Fake Google)
///   google     {q, at}            færdig søgning (tastaturet og Fake Google)
///   lock       {digits, text, at, done}  koden på den falske låseskærm (Perform i appen)
///   slomo      {state, title, artist, typed, since, elapsed, total, at}  sangen, der høres på "Hypnotisk lyd"
///   music      {title, artist, ok, at}  sangen, relæet fandt ud fra teksten (på vej, til siden melder den)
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

    /// Hypnotisk lyd: det, der høres lige nu (meldt af siden selv, når overgangen er færdig)
    var song = ""
    var artist = ""
    /// false = standardlyden, true = en sang, tilskueren har skrevet
    var songTyped = false
    var songPlaying = false
    /// Hvornår sangen blev den, der høres (ms). 0 = siden har ikke meldt noget.
    var songSince = 0.0
    /// Afspilningen: sekunder inde og i alt på skærmen, målt kl. songAt
    var songElapsed = 0.0
    var songTotal = 0.0
    var songAt = 0.0
    /// Sangen er fundet, men høres ikke endnu ("" når den gør)
    var songNext = ""

    /// Hvor langt afspilleren er (0–1) kl. now (ms). Uret på siden går i almindelige sekunder ved alle hastigheder.
    func songProgress(now: Double) -> Double {
        guard songTotal > 0 else { return 0 }
        let s = songElapsed + (songPlaying ? max(0, now - songAt) / 1000 : 0)
        return s.truncatingRemainder(dividingBy: songTotal) / songTotal
    }

    /// Så længe gælder en melding fra siden (den kan være lukket uden at sige farvel)
    static let songMaxAge = 45.0 * 60_000

    /// Koden, som urskiverne viser: den der tastes lige nu, ellers den sidste
    var codeShown: String { codeLive.isEmpty ? code : codeLive }

    static func read(_ st: [String: Any], now: Double = Date().timeIntervalSince1970 * 1000) -> UrPeek {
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
        readSong(st, into: &p, now: now)
        return p
    }

    private static func readSong(_ st: [String: Any], into p: inout UrPeek, now: Double) {
        func trimmed(_ v: Any?) -> String { (v as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        if let s = st["slomo"] as? [String: Any], let at = RelayCodec.num(s["at"]), now - at < songMaxAge, !trimmed(s["title"]).isEmpty {
            p.song = trimmed(s["title"])
            p.artist = trimmed(s["artist"])
            p.songTyped = s["typed"] as? Bool ?? false
            p.songPlaying = s["state"] as? String == "spiller"
            p.songSince = RelayCodec.num(s["since"]) ?? at
            p.songElapsed = RelayCodec.num(s["elapsed"]) ?? 0
            p.songTotal = RelayCodec.num(s["total"]) ?? 0
            p.songAt = at
        }
        if let m = st["music"] as? [String: Any], m["ok"] as? Bool ?? false, let at = RelayCodec.num(m["at"]),
           now - at < songMaxAge, at > p.songSince {
            let t = trimmed(m["title"])
            if !(p.songTyped && t == p.song && trimmed(m["artist"]) == p.artist) { p.songNext = t }
        }
    }

    /// En ny skrevet sang høres nu på siden (standardlyden og pause tæller ikke)
    static func isNewSong(_ p: UrPeek, lastSongSince: Double, startedAt: Double) -> Bool {
        p.songTyped && p.songPlaying && p.songSince > lastSongSince && p.songSince > startedAt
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
