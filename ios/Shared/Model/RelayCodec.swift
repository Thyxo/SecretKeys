import Foundation

/// Felter i relæ-rummet (fælles kontrakt med Fake Google/Peek, Bio, Mosaik m.fl. – ændr aldrig, tilføj kun).
///
/// Tastaturet SKRIVER:
///   googleLive {q, at, done?}   mens der skrives (Peek-appen viser det live)
///   google     {q, at, via:"keys"}  når der trykkes retur / tastaturet lukkes (Peek giver haptik, Bio kan læse google.q)
///   keys       {text, real, at, done, cursor?}   eget felt: det viste + de tast, der faktisk blev trykket (force)
///   (markør-peek sender google {via:"cursor"} + keys.cursor, når markøren står stille på en linje)
///   keysSeen   {at, full}   når tastaturet åbnes med fuld adgang (appens "Klar"-tjek ser, at tastatur + rum virker)
/// Tastaturet LÆSER:
///   inject   {id, q, at, mode?}   fra Peek-appens Send-fane → force / spøgelse / indsæt (efter indstilling)
///   keysCmd  {id, at, force?, ghost?, insert?, arm?}   fra SecretKeys-appen
///   keysSync {code, rev, at}   appens indstillinger (synk-kode SK1:). Skrives i rummet og i standardrummet,
///                              så tastaturet får dem uden App Group. Nyeste `rev` vinder.
enum RelayCodec {
    struct Command: Equatable {
        enum Kind: String { case force, ghost, insert, arm, disarm }
        var id: String
        var at: Double
        var kind: Kind
        var text: String
    }

    static func seenPatch(now: Double) -> [String: Any] {
        ["keysSeen": ["at": now, "full": true] as [String: Any]]
    }

    /// Hvornår tastaturet sidst meldte sig i rummet (ms), eller nil
    static func seenAt(_ st: [String: Any]) -> Double? {
        (st["keysSeen"] as? [String: Any]).flatMap { num($0["at"]) }
    }

    /// "for 12 s siden", "for 4 min siden", "for 2 t siden", "for 3 dage siden"
    static func ago(_ at: Double, now: Double) -> String {
        let s = max(0, Int((now - at) / 1000))
        if s < 60 { return "for \(s) s siden" }
        if s < 3600 { return "for \(s / 60) min siden" }
        if s < 86400 { return "for \(s / 3600) t siden" }
        return s < 172800 ? "for 1 dag siden" : "for \(s / 86400) dage siden"
    }

    static func peekPatch(text: String, real: String, done: Bool, now: Double) -> [String: Any] {
        var p: [String: Any] = [
            "googleLive": ["q": text, "at": now, "done": done] as [String: Any],
            "keys": ["text": text, "real": real, "at": now, "done": done] as [String: Any],
        ]
        if done { p["google"] = ["q": text, "at": now, "via": "keys"] as [String: Any] }
        return p
    }

    /// Tilskuerens færdige ord sendt videre som inject (Fake Google springer til en ægte søgning).
    /// Afsenderen gemmer selv "inj:"+id som håndteret, så tastaturet ikke kører sin egen kommando.
    static func injectPatch(_ q: String, id: String, now: Double) -> [String: Any] {
        ["inject": ["id": id, "q": q, "at": now] as [String: Any]]
    }

    /// Markør-peek: ordet/linjen tilskueren har sat markøren i (note-liste). Sendes som en færdig "søgning".
    static func cursorPatch(_ text: String, now: Double) -> [String: Any] {
        [
            "google": ["q": text, "at": now, "via": "cursor"] as [String: Any],
            "googleLive": ["q": text, "at": now, "done": true] as [String: Any],
            "keys": ["text": text, "cursor": text, "real": "", "at": now, "done": true] as [String: Any],
        ]
    }

    /// Appens indstillinger til tastaturet via relæet
    static func syncPatch(_ c: KeysConfig, now: Double) -> [String: Any] {
        ["keysSync": ["code": c.syncCode, "rev": c.rev, "at": now] as [String: Any]]
    }

    /// Indstillingerne i en state (fra appen), eller nil
    static func syncedConfig(_ st: [String: Any]) -> KeysConfig? {
        guard let s = st["keysSync"] as? [String: Any], let code = s["code"] as? String else { return nil }
        return KeysConfig.fromSyncText(code)
    }

    static func num(_ v: Any?) -> Double? {
        if let n = v as? NSNumber { return n.doubleValue }
        if let d = v as? Double { return d }
        if let i = v as? Int { return Double(i) }
        if let s = v as? String { return Double(s) }
        return nil
    }

    /// Kommandoer i en state. `injectAction` bestemmer, hvad et Peek-inject betyder.
    static func commands(_ state: [String: Any], injectAction: String) -> [Command] {
        var out: [Command] = []
        if let i = state["inject"] as? [String: Any], let id = i["id"] as? String, let q = i["q"] as? String,
           let kind = Command.Kind(rawValue: injectAction) {
            out.append(Command(id: "inj:" + id, at: num(i["at"]) ?? 0, kind: kind, text: q))
        }
        if let k = state["keysCmd"] as? [String: Any], let id = k["id"] as? String {
            let at = num(k["at"]) ?? 0
            if let s = k["force"] as? String { out.append(Command(id: "cmd:" + id, at: at, kind: .force, text: s)) }
            else if let s = k["ghost"] as? String { out.append(Command(id: "cmd:" + id, at: at, kind: .ghost, text: s)) }
            else if let s = k["insert"] as? String { out.append(Command(id: "cmd:" + id, at: at, kind: .insert, text: s)) }
            else if let b = k["arm"] as? Bool { out.append(Command(id: "cmd:" + id, at: at, kind: b ? .arm : .disarm, text: "")) }
        }
        return out
    }

    /// En kommando udføres kun én gang og kun hvis den er frisk (sendt inden for `maxAge` ms).
    static func shouldRun(_ c: Command, handled: Set<String>, now: Double, maxAge: Double = 30 * 60 * 1000) -> Bool {
        !handled.contains(c.id) && now - c.at < maxAge && c.at > 0
    }

    static func newID() -> String {
        let a = Array("abcdefghijkmnpqrstuvwxyz23456789")
        return String((0..<8).map { _ in a[Int.random(in: 0..<a.count)] })
    }

    static func nowMs() -> Double { (Date().timeIntervalSince1970 * 1000).rounded() }
}
