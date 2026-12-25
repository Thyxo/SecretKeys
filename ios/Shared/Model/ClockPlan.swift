import Foundation

// ClockPlus: klokken viser i hemmelighed noget andet end den rigtige tid. Samme regler som src/clock.js i Thyxo/ClockPlus.
// Bruges af låseskærmen (LockSettings.clock) og af klokkeslæt-lag på egne urskiver (FaceDesign.clock).
// Alle tider er ms siden 1970. Kun Foundation, testes i Tests/main.swift.

/// Hvad performeren har valgt
struct ClockPlan: Codable, Equatable {
    var on = false
    /// "offset" = minutter frem eller tilbage, "fixed" = et bestemt klokkeslæt, "typed" = det, tilskueren skriver,
    /// "lock" = det samme som den falske låseskærm (kun urskiver)
    var kind = "offset"
    var offsetMin = 5
    /// Minutter efter midnat
    var fixed = 9 * 60
    /// "typed": hvor klokkeslættet kommer fra, se `sources`
    var source = "any"
    /// Hvad tiden gør bagefter, se `behaviors`
    var behavior = "keep"
    /// Varighed i minutter for "glide" og "jump"
    var durMin = 5
    /// Nedtællingen: rul synligt til rigtig tid på så mange sekunder. På uret altid med dobbelttryk.
    var roll = true
    var rollSecs = 4.0
    /// Låseskærmen: hold på uret = usynligt tastatur
    var pad = true
    /// Låseskærmen: hvad der starter nedtællingen, se `ClockTrigger`
    var rollTouch = "double"
    var rollPlace = "clock"
    var rollArea = ClockArea()
    var rollVolume = "none"
    var rollAction = true
    /// Af sig selv efter så mange sekunder (0 = fra)
    var rollAuto = 0
    /// Ventetid efter tryk: sekunder fra berøring eller knap, til nedtællingen går i gang
    var rollWait = 4.0

    init() {}

    enum CodingKeys: String, CodingKey { case on, kind, offsetMin, fixed, source, behavior, durMin, roll, rollSecs, pad, rollTouch, rollPlace, rollArea, rollVolume, rollAction, rollAuto, rollWait }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ClockPlan()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { ((try? c.decodeIfPresent(T.self, forKey: k)) ?? nil) ?? def }
        on = v(.on, d.on); kind = v(.kind, d.kind); offsetMin = v(.offsetMin, d.offsetMin); fixed = v(.fixed, d.fixed)
        source = v(.source, d.source); behavior = v(.behavior, d.behavior); durMin = v(.durMin, d.durMin)
        roll = v(.roll, d.roll); rollSecs = v(.rollSecs, d.rollSecs); pad = v(.pad, d.pad)
        rollTouch = v(.rollTouch, d.rollTouch); rollPlace = v(.rollPlace, d.rollPlace); rollArea = v(.rollArea, d.rollArea)
        rollVolume = v(.rollVolume, d.rollVolume); rollAction = v(.rollAction, d.rollAction); rollAuto = v(.rollAuto, d.rollAuto)
        rollWait = v(.rollWait, d.rollWait)
    }

    static let behaviors: [(id: String, name: String, help: String)] = [
        ("freeze", "Står stille", "Minutterne ændrer sig ikke."),
        ("keep", "Går videre", "Går som et ur, bare forkert."),
        ("wait", "Venter på rigtig tid", "Står stille, til den rigtige tid når op."),
        ("glide", "Glider til rigtig tid", "Går lidt for langsomt eller hurtigt, til den passer."),
        ("jump", "Springer til rigtig tid", "Skifter på én gang, når tiden er gået."),
    ]

    static let sources: [(id: String, name: String)] = [
        ("any", "Det nyeste"), ("word", "Ordet (tastatur, Google)"), ("code", "Koden på låseskærmen"),
        ("noterTal", "Noter+ tal"), ("calc", "Calc+ resultat"),
    ]

    /// Skift slags. Et bestemt klokkeslæt står stille, et forskudt ur går videre, til du vælger andet.
    mutating func setKind(_ k: String) {
        guard k != kind else { return }
        let still = ["fixed", "typed"]
        if !still.contains(k), behavior == "freeze" { behavior = "keep" }
        if still.contains(k), !still.contains(kind) { behavior = "freeze" }
        kind = k
    }

    /// Kan "Venter på rigtig tid" lade sig gøre? Er klokken bagud, kan den ikke vente.
    var needsDuration: Bool { behavior == "glide" || behavior == "jump" || behavior == "wait" && (kind != "offset" || offsetMin < 0) }

    /// "+5 min", "9.00" eller "Fra tilskueren"
    var summary: String {
        guard on else { return "Fra" }
        switch kind {
        case "fixed": return "Viser " + ClockTime.text(fixed)
        case "typed": return "Fra tilskueren"
        case "lock": return "Følger låseskærmen"
        default: return offsetMin == 0 ? "Rigtig tid" : (offsetMin > 0 ? "+" : "−") + "\(abs(offsetMin)) min"
        }
    }
}

enum ClockTime {
    static func text(_ minutes: Int) -> String { LockLogic.time(hour: minutes / 60 % 24, minute: minutes % 60, sep: ".") }

    /// Cifre → minutter efter midnat. 4 = TTMM, 3 = TMM, 1–2 = hel time.
    static func digits(_ s: String) -> Int? {
        guard (1...4).contains(s.count), s.allSatisfy({ $0.isASCII && $0.isNumber }), let n = Int(s) else { return nil }
        let h = s.count <= 2 ? n : n / 100, m = s.count <= 2 ? 0 : n % 100
        return h < 24 && m < 60 ? h * 60 + m : nil
    }

    /// Et klokkeslæt i en tekst: "14.37", "kl. 9:05", "1437", "9". Et tal inde i en sætning tæller kun med skilletegn.
    static func parse(_ s: String) -> Int? {
        var t = s.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        for p in ["klokken", "kl.", "kl"] where t.hasPrefix(p) { t = String(t.dropFirst(p.count)).trimmingCharacters(in: .whitespaces); break }
        if let n = digits(t) { return n }
        let a = Array(t)
        func digit(_ i: Int) -> Bool { a.indices.contains(i) && a[i].isASCII && a[i].isNumber }
        for i in a.indices where ".:".contains(a[i]) {
            guard digit(i - 1), digit(i + 1), digit(i + 2), !digit(i + 3) else { continue }
            let from = digit(i - 2) ? i - 2 : i - 1
            // 11.04.2010 og 1.10.45 er ikke klokkeslæt
            guard !digit(from - 1), !(from > 0 && ".:,".contains(a[from - 1])),
                  !(a.indices.contains(i + 3) && ".:".contains(a[i + 3]) && digit(i + 4)) else { continue }
            let h = Int(String(a[from..<i]))!, m = Int(String(a[(i + 1)...(i + 2)]))!
            if h < 24, m < 60 { return h * 60 + m }
        }
        return nil
    }
}

/// Et klokkeslæt, tilskueren har skrevet
struct ClockTyped: Equatable {
    var minutes: Int
    var at: Double

    /// Det nyeste klokkeslæt i peeket fra den valgte kilde
    static func find(_ p: UrPeek, source: String) -> ClockTyped? {
        var all: [ClockTyped] = []
        func add(_ id: String, _ text: String, _ at: Double) {
            guard source == "any" || source == id, let m = ClockTime.parse(text) else { return }
            all.append(ClockTyped(minutes: m, at: at))
        }
        add("word", p.final, p.finalAt)
        if !p.codeOwn { add("code", p.code, p.codeAt) }
        for id in ["noterTal", "calc"] { if let o = p.other[id] { add(id, o.text, o.at) } }
        return all.max { $0.at < $1.at }
    }
}

/// Forskydningen, fra den begyndte
struct ClockAnchor: Equatable {
    var t0: Double
    var offset: Double
    var behavior = "keep"
    /// ms
    var dur = 0.0

    static let minute = 60_000.0

    /// Relæ-feltet `lockClock`: {on, at, t0, offset, behavior, dur}. Uret regner selv tiden ud af det.
    static func patch(_ a: ClockAnchor?, now: Double) -> [String: Any] {
        var o: [String: Any] = ["on": a != nil, "at": now]
        if let a { o["t0"] = a.t0; o["offset"] = a.offset; o["behavior"] = a.behavior; o["dur"] = a.dur }
        return ["lockClock": o]
    }

    /// Så længe gælder låseskærmens tid, hvis appen er lukket uden at sige farvel
    static let lockMaxAge = 3 * 60 * minute

    static func read(_ st: [String: Any], now: Double) -> ClockAnchor? {
        guard let o = st["lockClock"] as? [String: Any], o["on"] as? Bool ?? false, let at = RelayCodec.num(o["at"]), now - at < lockMaxAge,
              let t0 = RelayCodec.num(o["t0"]), let offset = RelayCodec.num(o["offset"]) else { return nil }
        return ClockAnchor(t0: t0, offset: offset, behavior: o["behavior"] as? String ?? "keep", dur: RelayCodec.num(o["dur"]) ?? 0)
    }

    private static func floorMinute(_ t: Double) -> Double { (t / minute).rounded(.down) * minute }

    /// Det viste klokkeslæt
    func shown(_ now: Double) -> Double {
        let e = max(0, now - t0)
        // Minutterne står, men sekunderne går, så en sekundviser ikke afslører det
        func still() -> Double { Self.floorMinute(t0 + offset) + now - Self.floorMinute(now) }
        func glide(_ d: Double) -> Double { d > 0 ? now + offset * max(0, 1 - e / d) : now }
        switch behavior {
        case "freeze": return still()
        case "wait": return offset > 0 ? max(now, still()) : offset == 0 ? now : glide(dur)
        // Så langsomt, at klokken aldrig går baglæns
        case "glide": return glide(max(dur, offset))
        case "roll": return glide(dur)
        case "jump": return e < dur ? now + offset : now
        default: return now + offset
        }
    }
}

/// En plan, der kører: hvornår den begyndte, hvad tilskueren har skrevet, og hvad performeren har gjort undervejs
struct ClockRun: Equatable {
    var plan = ClockPlan()
    /// Hvornår Perform begyndte. nil = nu (forhåndsvisningen viser altid begyndelsen).
    var start: Double?
    var typed: ClockTyped?
    /// Sat undervejs: rul til rigtig tid eller det usynlige tastatur. Gælder, til tilskueren skriver noget nyere.
    var override: ClockAnchor?
    /// Låseskærmens tid fra relæet (plan.kind == "lock")
    var follow: ClockAnchor?

    /// Så gammelt må tilskuerens klokkeslæt være, når Perform begynder
    static let typedBefore = 30 * ClockAnchor.minute

    func anchor(_ now: Double, calendar: Calendar = .current) -> ClockAnchor? {
        guard plan.on else { return nil }
        let begin = start ?? now
        let dur = Double(max(1, plan.durMin)) * ClockAnchor.minute
        var base: ClockAnchor?
        switch plan.kind {
        case "fixed":
            base = ClockRun.fixed(plan.fixed, at: begin, behavior: plan.behavior, dur: dur, calendar: calendar)
        case "typed":
            if let t = typed, t.at >= begin - Self.typedBefore {
                base = ClockRun.fixed(t.minutes, at: max(begin, t.at), behavior: plan.behavior, dur: dur, calendar: calendar)
            }
        case "lock":
            base = follow
        default:
            base = ClockAnchor(t0: begin, offset: Double(plan.offsetMin) * ClockAnchor.minute, behavior: plan.behavior, dur: dur)
        }
        if let o = override, o.t0 >= (base?.t0 ?? 0) { return o }
        return base
    }

    /// Klokken h:m samme dag, sekunderne begynder på 0
    static func fixed(_ minutes: Int, at t: Double, behavior: String, dur: Double, calendar: Calendar = .current) -> ClockAnchor {
        let day = Date(timeIntervalSince1970: t / 1000)
        let d = calendar.date(bySettingHour: minutes / 60 % 24, minute: minutes % 60, second: 0, of: day) ?? day
        return ClockAnchor(t0: t, offset: d.timeIntervalSince1970 * 1000 - t, behavior: behavior, dur: dur)
    }

    func shown(_ now: Double, calendar: Calendar = .current) -> Double { anchor(now, calendar: calendar)?.shown(now) ?? now }

    func shown(_ date: Date) -> Date {
        plan.on ? Date(timeIntervalSince1970: shown(date.timeIntervalSince1970 * 1000) / 1000) : date
    }

    /// Rul synligt til den rigtige tid. false = den er der allerede.
    mutating func rollBack(_ now: Double) -> Bool {
        let off = shown(now) - now
        guard plan.on, plan.roll, !rolling(now), abs(off) >= 1000 else { return false }
        override = ClockAnchor(t0: now, offset: off, behavior: "roll", dur: max(0.5, plan.rollSecs) * 1000)
        return true
    }

    /// Fra det usynlige tastatur
    mutating func set(_ minutes: Int, now: Double) {
        override = ClockRun.fixed(minutes, at: now, behavior: plan.behavior, dur: Double(max(1, plan.durMin)) * ClockAnchor.minute)
    }

    /// Tæller klokken synligt lige nu? (så skal den tegnes oftere)
    func rolling(_ now: Double) -> Bool {
        guard let o = override, o.behavior == "roll" else { return false }
        return now - o.t0 < o.dur + 100
    }
}
