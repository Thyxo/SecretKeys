import Foundation

// Præcis skrivning og swipe-skrivning. Kun Foundation, så det kan testes med swiftc.

/// Hyppige danske ord (omtrent efter hyppighed). Bruges til
///  • bogstav-sandsynligheder (hvilket bogstav følger typisk efter hvilket) ved præcis skrivning
///  • kandidater til swipe-skrivning (sammen med iOS' egen ordbog i tastaturet)
enum DanishWords {
    static let common: [String] = """
    og i at det er en til på som de med han af for ikke der var mig sig men et har om vi min havde ham hun nu \
    over da fra du ud sin dem os op man hans hvor eller hvad skal selv her alle vil blev kunne ind når være dog \
    noget ville jo deres efter ned skulle denne end dette mit også under have dig anden hende mine alt meget sit \
    sine vor mod disse hvis din nogle hos blive mange ad bliver hendes været jer sådan jeg hej hedder godt tak ja \
    nej kan går kommer hjem dag morgen aften i dag tid år mand kvinde barn børn hus bil by mor far skole arbejde \
    lige bare så hvorfor hvordan hvornår hvem fordi måske altid aldrig igen lidt mere mest først sidst ny nye \
    gammel stor store lille små god gode dårlig rigtig rigtigt meget mange få helt hele halv alene sammen \
    kom gå se sige siger sagde gør gøre gjort får fik fået tager tage tog giver give gav ser så set ved vide vidste \
    tror tænker tænke tænkte synes kender kende hedde hedder elsker elske kan lide vil gerne må måtte skulle \
    spise drikke sove læse skrive tale snakke ringe sende købe betale lave spille vælge vælger valgt finde fandt \
    tal ord navn kort spil farve rød blå grøn gul sort hvid orange lilla brun grå \
    hjerter spar ruder klør dame konge knægt es to tre fire fem seks syv otte ni ti elleve tolv \
    hund kat hest ko gris fugl fisk elefant løve tiger abe bjørn mus kanin \
    danmark københavn aarhus odense aalborg paris london berlin rom madrid new york oslo stockholm \
    mandag tirsdag onsdag torsdag fredag lørdag søndag januar februar marts april maj juni juli august \
    september oktober november december weekend ferie jul påske sommer vinter forår efterår \
    tak for hjælpen undskyld velkommen farvel vi ses hilsen kærlig kys knus \
    mad vand kaffe te øl vin brød ost æble banan pizza burger kage slik is \
    telefon computer billede video musik sang film bog avis nyheder internet google spotify \
    ven venner familie bror søster søn datter kæreste kone mand bedstemor bedstefar onkel tante faster moster \
    penge krone kroner butik byen hjemme ude inde oppe nede foran bagved ved siden \
    klokken nu snart senere tidligere lige nu i morgen i går \
    daniel anna emma sofie ida freja laura mathilde william noah oscar lucas oliver carl victor frederik \
    magi trick tanke tanker hemmelighed vælg et kort tænk på et tal
    """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init)

    /// Rang pr. ord (0 = hyppigst). Dubletter beholder den første (hyppigste) rang.
    static let rank: [String: Int] = {
        var r: [String: Int] = [:]
        for (i, w) in common.enumerated() where r[w] == nil { r[w] = i }
        return r
    }()

    static let alphabet: [Character] = Array("abcdefghijklmnopqrstuvwxyzæøå")

    /// log P(næste bogstav | forrige bogstav), udglattet. Forrige = nil betyder ordets start.
    static let bigram: [Character: [Character: Double]] = {
        var counts: [Character: [Character: Double]] = [:]
        for (i, w) in common.enumerated() {
            let weight = 1 / (Double(i) + 20).squareRoot()
            var prev: Character = " "
            for c in w where alphabet.contains(c) {
                counts[prev, default: [:]][c, default: 0] += weight
                prev = c
            }
        }
        var out: [Character: [Character: Double]] = [:]
        for p in [" "] + alphabet {
            let row = counts[p] ?? [:]
            let total = row.values.reduce(0, +)
            let k = 0.02 + total * 0.01          // udglatning: intet bogstav er umuligt
            var m: [Character: Double] = [:]
            for c in alphabet { m[c] = log(((row[c] ?? 0) + k) / (total + k * Double(alphabet.count))) }
            out[p] = m
        }
        return out
    }()

    /// Alle begyndelser af de hyppige ord ("h", "he", "hej" …)
    static let prefixes: Set<String> = {
        var out = Set<String>()
        for w in common { var p = ""; for c in w.lowercased() { p.append(c); out.insert(p) } }
        return out
    }()

    static func isPrefix(_ s: String) -> Bool { prefixes.contains(s.lowercased()) }

    static func logP(_ c: Character, after prev: Character?) -> Double {
        let p: Character = prev.map { Character($0.lowercased()) }.flatMap { alphabet.contains($0) ? $0 : nil } ?? " "
        return bigram[p]?[Character(c.lowercased())] ?? log(1.0 / 29)
    }
}

extension Keyboard {
    /// Præcis skrivning: et tryk tæt på kanten mellem to bogstaver giver det bogstav, der passer bedst efter det
    /// forrige (fx "h" + tryk mellem w og e → e). Tryk midt på en tast vælger altid den tast.
    /// `prev` = tegnet før markøren (nil/mellemrum = ordets start).
    static func smartHit(_ keys: [KeyDef], x: Double, y: Double, prev: Character?) -> KeyDef? {
        guard let base = hit(keys, x: x, y: y), let bc = base.char, bc.count == 1,
              let b = bc.first, DanishWords.alphabet.contains(b) else { return hit(keys, x: x, y: y) }
        let pitch = base.rect.w + L.gap
        let sx = pitch * 0.42, sy = L.rowPitch * 0.40
        let alpha = 0.45
        func score(_ k: KeyDef) -> Double {
            let dx = (x - k.rect.midX) / sx, dy = (y - k.rect.midY) / sy
            return -(dx * dx + dy * dy) / 2 + alpha * DanishWords.logP(Character(k.char!), after: prev)
        }
        var best = base, bestS = score(base)
        for k in keys where k != base {
            guard let s = k.char, s.count == 1, let c = s.first, DanishWords.alphabet.contains(c) else { continue }
            // kun nabotaster: højst en tast væk vandret og en række lodret
            guard abs(k.rect.midX - x) < pitch * 1.05, abs(k.rect.midY - y) < L.rowPitch * 0.95 else { continue }
            let sc = score(k)
            if sc > bestS { bestS = sc; best = k }
        }
        return best
    }

    /// Tryk i mellemrummet mellem taster (ikke inde i nogen tast): vælg det bogstav, der giver mest mening i ordet.
    /// Kandidater = bogstavtaster højst `reach` pt væk. Et bogstav, der fortsætter et kendt ord, vinder; ellers
    /// bogstav-sandsynligheden efter det forrige tegn; afstanden afgør, når resten står lige. nil = ikke et mellemrum.
    static func gapHit(_ keys: [KeyDef], x: Double, y: Double, word: String, prev: Character?,
                       isPrefix: (String) -> Bool = DanishWords.isPrefix) -> KeyDef? {
        guard y >= L.barH - 8, !keys.contains(where: { $0.rect.contains(x, y) }) else { return nil }
        let reach = 9.0
        func dist(_ k: KeyDef) -> Double {
            let dx = max(k.rect.x - x, 0, x - k.rect.maxX), dy = max(k.rect.y - y, 0, y - k.rect.maxY)
            return (dx * dx + dy * dy).squareRoot()
        }
        func letter(_ k: KeyDef) -> Character? {
            guard let s = k.char, s.count == 1, let c = s.first, DanishWords.alphabet.contains(c) else { return nil }
            return c
        }
        // nærmeste tast skal være et bogstav (mellemrum, shift og slet afgøres som før)
        guard let near = keys.min(by: { dist($0) < dist($1) }), letter(near) != nil else { return nil }
        var cands: [(KeyDef, Character, Double)] = []
        for k in keys {
            guard let c = letter(k) else { continue }
            let d = dist(k)
            if d <= reach { cands.append((k, c, d)) }
        }
        guard cands.count > 1 else { return cands.first?.0 }
        let w = word.lowercased()
        var best: KeyDef?, bestS = -Double.infinity
        for (k, c, d) in cands {
            let known = isPrefix(w + String(c)) ? 3.0 : 0
            let sc = known + 0.45 * DanishWords.logP(c, after: prev) - 0.5 * (d / 4) * (d / 4)
            if sc > bestS { bestS = sc; best = k }
        }
        return best
    }
}

/// Swipe-skrivning (som iOS' QuickPath): fingerens spor sammenlignes med det ideelle spor for hvert kandidatord
/// (linjer mellem bogstavernes midtpunkter). Tættest spor + hyppigt ord vinder.
enum Swipe {
    struct P: Equatable { var x, y: Double }

    static let samples = 40

    /// Sporets længde (pt)
    static func length(_ path: [P]) -> Double {
        zip(path, path.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
    }

    /// Fordel `n` punkter med lige stor afstand langs sporet
    static func resample(_ path: [P], _ n: Int = samples) -> [P] {
        guard let first = path.first else { return [] }
        guard path.count > 1 else { return Array(repeating: first, count: n) }
        let total = length(path)
        guard total > 0.001 else { return Array(repeating: first, count: n) }
        let step = total / Double(n - 1)
        var out = [first]
        var acc = 0.0
        var prev = first
        var i = 1
        while i < path.count, out.count < n {
            let cur = path[i]
            let d = hypot(cur.x - prev.x, cur.y - prev.y)
            if d > 0, acc + d >= step {
                let t = (step - acc) / d
                let q = P(x: prev.x + t * (cur.x - prev.x), y: prev.y + t * (cur.y - prev.y))
                out.append(q)
                prev = q
                acc = 0
            } else {
                acc += d
                prev = cur
                i += 1
            }
        }
        while out.count < n { out.append(path.last!) }
        return out
    }

    /// Midtpunkterne for et ords bogstaver (gentagne bogstaver i træk tæller én gang). nil = ukendt tegn.
    static func template(_ word: String, centers: [Character: P]) -> [P]? {
        var pts: [P] = []
        var last: Character?
        for ch in word.lowercased() {
            guard let p = centers[ch] else { return nil }
            if ch != last { pts.append(p) }
            last = ch
        }
        return pts.isEmpty ? nil : pts
    }

    static func centers(_ keys: [KeyDef]) -> [Character: P] {
        var m: [Character: P] = [:]
        for k in keys {
            if let s = k.char, s.count == 1, let c = s.first, c.isLetter { m[c] = P(x: k.rect.midX, y: k.rect.midY) }
        }
        return m
    }

    /// Bogstaverne nær et punkt (til at finde start- og slutbogstav)
    static func letters(near p: P, keys: [KeyDef], radius: Double) -> [Character] {
        keys.compactMap { k -> (Character, Double)? in
            guard let s = k.char, s.count == 1, let c = s.first, c.isLetter else { return nil }
            let d = hypot(max(0, abs(p.x - k.rect.midX) - k.rect.w / 2), max(0, abs(p.y - k.rect.midY) - k.rect.h / 2))
            return d <= radius ? (c, d) : nil
        }.sorted { $0.1 < $1.1 }.map { $0.0 }
    }

    /// Tasterne sporet går hen over, i rækkefølge (til at finde kandidater med ordbogen)
    static func keysAlong(_ path: [P], keys: [KeyDef]) -> [Character] {
        var out: [Character] = []
        for p in resample(path, 60) {
            guard let k = Keyboard.hit(keys, x: p.x, y: p.y), let s = k.char, s.count == 1, let c = s.first, c.isLetter else { continue }
            if out.last != c { out.append(c) }
        }
        return out
    }

    struct Match: Equatable { var word: String; var score: Double }

    /// Rangér kandidater. `rank` = ordets hyppighed (0 = hyppigst, nil = ukendt/sjælden).
    /// Lavere score er bedre. Ord, hvis første eller sidste bogstav ligger langt fra sporets ender, udelukkes.
    static func decode(_ path: [P], keys: [KeyDef], candidates: [(word: String, rank: Int?)], limit: Int = 4) -> [Match] {
        guard path.count >= 2, let start = path.first, let end = path.last else { return [] }
        let c = centers(keys)
        guard let anyKey = keys.first(where: { $0.isChar }) else { return [] }
        let unit = anyKey.rect.w + L.gap                  // én tastbredde
        let pathN = resample(path, samples)
        let len = length(path)
        var seen = Set<String>()
        var out: [Match] = []
        for (w, r) in candidates {
            let lw = w.lowercased()
            guard lw.count >= 2, !seen.contains(lw), let t = template(lw, centers: c) else { continue }
            seen.insert(lw)
            guard let f = t.first, let l = t.last,
                  hypot(f.x - start.x, f.y - start.y) < unit * 1.6,
                  hypot(l.x - end.x, l.y - end.y) < unit * 1.6 else { continue }
            let tl = length(t)
            // Sporets længde skal passe nogenlunde til ordets
            guard len > tl * 0.45 - unit, len < tl * 2.2 + unit * 2 else { continue }
            let tn = resample(t, samples)
            var d = 0.0
            for i in 0..<samples { d += hypot(pathN[i].x - tn[i].x, pathN[i].y - tn[i].y) }
            d /= Double(samples) * unit
            let freq = r.map { 0.06 * log(Double($0) + 2) } ?? 0.6
            out.append(Match(word: w, score: d + freq))
        }
        return Array(out.sorted { $0.score < $1.score }.prefix(limit))
    }
}
