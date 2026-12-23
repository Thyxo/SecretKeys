import Foundation

// Den falske låseskærm (Perform i appen): indstillinger, omregning af koden og relæ-feltet `lock`.
// Kun Foundation, så det testes i Tests/main.swift og kan bruges af uret.

/// Indstillinger for låseskærmen. Gemmes i appen (ikke i tastaturets KeysConfig).
/// Alle felter har en standard, så en ældre gemt kopi altid kan læses.
struct LockSettings: Codable, Equatable {
    /// Antal cifre i koden (4 eller 6)
    var codeLength = 4
    /// Hvad låser op: "fixed" = din kode, "typed" = tallet tilskueren skrev (relæet), "repeat" = koden fra et tidligere
    /// forsøg (første gang er forkert, næste gang med samme tal virker), "attempt" = forsøg nr. N, "never"
    var unlock = "fixed"
    var fixedCode = "1234"
    /// Ved "attempt": det forsøg, der låser op (uanset kode)
    var unlockAttempt = 2
    /// Omregning: "tal", "dato", "kort"
    var convert = "tal"
    /// Send hvert ciffer live til relæet (ellers kun når koden er tastet)
    var sendLive = true
    /// Den falske hjemmeskærm vises efter oplåsning (hvis den er sat op)
    var showHome = true

    // Tekster
    var title = "Skriv kode"
    var faceIDText = false
    var carrier = ""

    // Uret
    var font = LockFontInfo.defaultID
    var clockSize = 238.0        // cifrenes højde (pt), målt på iOS 26 (iPhone 15 Pro)
    var clockWeight = 700.0
    var clockHeight = 230.0      // HGHT-aksen (iOS 26 høje ur), 100–500
    var clockWidth = 95.0        // wdth-aksen
    var clockY = 0.0             // flyt uret op/ned (pt)
    var clockSep = "."           // 10.47 (dansk) eller 10:47
    var clockGlass = true        // glas (iOS 26) eller ensfarvet hvid
    var clockOpacity = 0.92

    // Baggrund
    var dim = 0.0                // mørkere baggrund (0–0,5)
    var passcodeBlur = 1.0       // sløring bag kode-skærmen (0–1)

    /// Urskiven før 2.0 (nu i FaceStore). Læses kun for at flytte valget med.
    var watchFace = "activity"
    /// Tekst nederst på låseskærmen (fx dit navn), tom = ingen
    var footer = ""
    /// Udgave af målene. 1 = 1.7.0 (uret var for lille): urets mål nulstilles ved læsning.
    var layout = 2

    /// Den sorte Dynamic Island-pille med låsen (fra = kun iPhonens egen island, låsen står under den)
    var island = true

    // Røde tal på hjemmeskærmens ikoner (1.8)
    var badges = false
    /// Hvor tallet kommer fra: "typed" = tilskuerens tal fra relæet, "code" = koden tastet på låseskærmen, "fixed"
    var badgeSource = "typed"
    var badgeFixed = ""
    /// Valgte ikoner "side,række,kolonne" (læses i skærmens rækkefølge, ikke i valgets)
    var badgeCells: [String] = []
    /// Flyt alle badges (brøkdel af ikonets størrelse) og størrelse (1 = som iOS)
    var badgeDX = 0.0
    var badgeDY = 0.0
    var badgeScale = 1.0

    // Editoren (2.3)
    /// ClockPlus: klokken viser noget andet end den rigtige tid
    var clock = ClockPlan()
    /// Urets farve, "" = automatisk (hvid)
    var clockColor = ""
    /// Bruges ikke mere (2.3: valg mellem to slags glas). Læses kun, så gamle filer passer.
    var clockLiquid = true
    /// Motivet i billedet står foran uret
    var depth = false
    /// Baggrundens udsnit: zoom (1 = fylder skærmen) og flytning som del af skærmens bredde og højde
    var wallZoom = 1.0
    var wallX = 0.0
    var wallY = 0.0
    /// Linjen over uret: "date", "text" (egen tekst) eller "none"
    var dateMode = "date"
    var dateText = ""
    /// Runde knapper (SF Symbol), "" = ingen
    var leftButton = LockButtons.torch
    var rightButton = LockButtons.camera
    /// Hængelåsen og stregen under batteriet
    var padlock = true
    var grabber = true
    /// Batteriet i den tegnede statuslinje viser tallet
    var batteryNumber = true

    // Glasset i uret, notifikationer og stregen nederst (2.4)
    /// Så meget runder glasset cifrenes hjørner (pt). Målt på iOS 26: 2,8.
    var clockRound = 2.8
    /// Lysstriben i glasset følger, hvordan telefonen holdes
    var clockShine = true
    /// Hjemmestregen nederst
    var homeBar = true
    var notesOn = false
    var notes: [LockNote] = []
    /// "list", "stack" eller "count" (iPhonens Vis som)
    var noteStyle = "list"
    /// Telefonen vibrerer, når en notifikation kommer
    var noteBuzz = true
    /// iOS slører baggrunden let bag uret, så det er nemmere at læse (2.5)
    var softTop = true

    init() {}

    enum K: String, CodingKey {
        case codeLength, unlock, fixedCode, unlockAttempt, convert, sendLive, showHome, title, faceIDText, carrier
        case font, clockSize, clockWeight, clockHeight, clockWidth, clockY, clockSep, clockGlass, clockOpacity
        case dim, passcodeBlur, watchFace, footer, layout
        case island, badges, badgeSource, badgeFixed, badgeCells, badgeDX, badgeDY, badgeScale
        case clock, clockColor, clockLiquid, depth, wallZoom, wallX, wallY, dateMode, dateText, leftButton, rightButton, padlock, grabber, batteryNumber
        case clockRound, clockShine, homeBar, notesOn, notes, noteStyle, noteBuzz, softTop
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        let d = LockSettings()
        func v<T: Decodable>(_ k: K, _ def: T) -> T { ((try? c.decodeIfPresent(T.self, forKey: k)) ?? nil) ?? def }
        codeLength = v(.codeLength, d.codeLength)
        unlock = v(.unlock, d.unlock)
        fixedCode = v(.fixedCode, d.fixedCode)
        unlockAttempt = v(.unlockAttempt, d.unlockAttempt)
        convert = v(.convert, d.convert)
        sendLive = v(.sendLive, d.sendLive)
        showHome = v(.showHome, d.showHome)
        title = v(.title, d.title)
        faceIDText = v(.faceIDText, d.faceIDText)
        carrier = v(.carrier, d.carrier)
        font = v(.font, d.font)
        clockSize = v(.clockSize, d.clockSize)
        clockWeight = v(.clockWeight, d.clockWeight)
        clockHeight = v(.clockHeight, d.clockHeight)
        clockWidth = v(.clockWidth, d.clockWidth)
        clockY = v(.clockY, d.clockY)
        clockSep = v(.clockSep, d.clockSep)
        clockGlass = v(.clockGlass, d.clockGlass)
        clockOpacity = v(.clockOpacity, d.clockOpacity)
        dim = v(.dim, d.dim)
        passcodeBlur = v(.passcodeBlur, d.passcodeBlur)
        watchFace = v(.watchFace, d.watchFace)
        footer = v(.footer, d.footer)
        layout = v(.layout, 1)
        island = v(.island, d.island)
        badges = v(.badges, d.badges)
        badgeSource = v(.badgeSource, d.badgeSource)
        badgeFixed = v(.badgeFixed, d.badgeFixed)
        badgeCells = v(.badgeCells, d.badgeCells)
        badgeDX = v(.badgeDX, d.badgeDX)
        badgeDY = v(.badgeDY, d.badgeDY)
        badgeScale = v(.badgeScale, d.badgeScale)
        clock = v(.clock, d.clock)
        clockColor = v(.clockColor, d.clockColor)
        clockLiquid = v(.clockLiquid, d.clockLiquid)
        depth = v(.depth, d.depth)
        wallZoom = v(.wallZoom, d.wallZoom)
        wallX = v(.wallX, d.wallX)
        wallY = v(.wallY, d.wallY)
        dateMode = v(.dateMode, d.dateMode)
        dateText = v(.dateText, d.dateText)
        leftButton = v(.leftButton, d.leftButton)
        rightButton = v(.rightButton, d.rightButton)
        padlock = v(.padlock, d.padlock)
        grabber = v(.grabber, d.grabber)
        batteryNumber = v(.batteryNumber, d.batteryNumber)
        clockRound = v(.clockRound, d.clockRound)
        clockShine = v(.clockShine, d.clockShine)
        homeBar = v(.homeBar, d.homeBar)
        notesOn = v(.notesOn, d.notesOn)
        notes = v(.notes, d.notes)
        noteStyle = v(.noteStyle, d.noteStyle)
        noteBuzz = v(.noteBuzz, d.noteBuzz)
        softTop = v(.softTop, d.softTop)
        if layout < 2 {
            // 1.7.0 havde forkerte mål: ur og overskrift følger nu den ægte låseskærm
            clockSize = d.clockSize; clockWeight = d.clockWeight; clockHeight = d.clockHeight
            clockWidth = d.clockWidth; clockY = d.clockY
            if title == "Indtast kode" { title = d.title }
            layout = 2
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: K.self)
        try c.encode(codeLength, forKey: .codeLength)
        try c.encode(unlock, forKey: .unlock)
        try c.encode(fixedCode, forKey: .fixedCode)
        try c.encode(unlockAttempt, forKey: .unlockAttempt)
        try c.encode(convert, forKey: .convert)
        try c.encode(sendLive, forKey: .sendLive)
        try c.encode(showHome, forKey: .showHome)
        try c.encode(title, forKey: .title)
        try c.encode(faceIDText, forKey: .faceIDText)
        try c.encode(carrier, forKey: .carrier)
        try c.encode(font, forKey: .font)
        try c.encode(clockSize, forKey: .clockSize)
        try c.encode(clockWeight, forKey: .clockWeight)
        try c.encode(clockHeight, forKey: .clockHeight)
        try c.encode(clockWidth, forKey: .clockWidth)
        try c.encode(clockY, forKey: .clockY)
        try c.encode(clockSep, forKey: .clockSep)
        try c.encode(clockGlass, forKey: .clockGlass)
        try c.encode(clockOpacity, forKey: .clockOpacity)
        try c.encode(dim, forKey: .dim)
        try c.encode(passcodeBlur, forKey: .passcodeBlur)
        try c.encode(watchFace, forKey: .watchFace)
        try c.encode(footer, forKey: .footer)
        try c.encode(layout, forKey: .layout)
        try c.encode(island, forKey: .island)
        try c.encode(badges, forKey: .badges)
        try c.encode(badgeSource, forKey: .badgeSource)
        try c.encode(badgeFixed, forKey: .badgeFixed)
        try c.encode(badgeCells, forKey: .badgeCells)
        try c.encode(badgeDX, forKey: .badgeDX)
        try c.encode(badgeDY, forKey: .badgeDY)
        try c.encode(badgeScale, forKey: .badgeScale)
        try c.encode(clock, forKey: .clock)
        try c.encode(clockColor, forKey: .clockColor)
        try c.encode(clockLiquid, forKey: .clockLiquid)
        try c.encode(depth, forKey: .depth)
        try c.encode(wallZoom, forKey: .wallZoom)
        try c.encode(wallX, forKey: .wallX)
        try c.encode(wallY, forKey: .wallY)
        try c.encode(dateMode, forKey: .dateMode)
        try c.encode(dateText, forKey: .dateText)
        try c.encode(leftButton, forKey: .leftButton)
        try c.encode(rightButton, forKey: .rightButton)
        try c.encode(padlock, forKey: .padlock)
        try c.encode(grabber, forKey: .grabber)
        try c.encode(batteryNumber, forKey: .batteryNumber)
        try c.encode(clockRound, forKey: .clockRound)
        try c.encode(clockShine, forKey: .clockShine)
        try c.encode(homeBar, forKey: .homeBar)
        try c.encode(notesOn, forKey: .notesOn)
        try c.encode(notes, forKey: .notes)
        try c.encode(noteStyle, forKey: .noteStyle)
        try c.encode(noteBuzz, forKey: .noteBuzz)
        try c.encode(softTop, forKey: .softTop)
    }

    /// En anden gemt låseskærm: udseende, ClockPlus og notifikationer skifter.
    /// Koden, oplåsningen og de røde tal hører til showet og bliver.
    func wearing(_ look: LockSettings) -> LockSettings {
        var n = look
        n.codeLength = codeLength; n.unlock = unlock; n.fixedCode = fixedCode; n.unlockAttempt = unlockAttempt
        n.convert = convert; n.sendLive = sendLive; n.showHome = showHome; n.title = title; n.faceIDText = faceIDText
        n.watchFace = watchFace; n.carrier = carrier; n.batteryNumber = batteryNumber
        n.badges = badges; n.badgeSource = badgeSource; n.badgeFixed = badgeFixed; n.badgeCells = badgeCells
        n.badgeDX = badgeDX; n.badgeDY = badgeDY; n.badgeScale = badgeScale
        return n
    }

    /// Med ClockPlus tegnes statuslinjen, for iPhonens egen viser den rigtige tid
    var drawsStatus: Bool { clock.on }

    /// Baggrunden må aldrig slippe skærmens kanter: hold flytningen inden for det, zoomet giver plads til.
    /// `slackX/Y` = hvor meget billedet i forvejen er større end skærmen (del af skærmen, 0 = passer præcis).
    mutating func clampWall(slackX: Double, slackY: Double) {
        wallZoom = max(1, min(5, wallZoom))
        let x = max(0, (1 + slackX) * wallZoom - 1) / 2, y = max(0, (1 + slackY) * wallZoom - 1) / 2
        wallX = max(-x, min(x, wallX))
        wallY = max(-y, min(y, wallY))
    }

    var length: Int { codeLength == 6 ? 6 : 4 }

    /// Din faste kode, kun cifre og i den valgte længde
    var cleanFixed: String { String(fixedCode.filter(\.isNumber).prefix(length)) }
}

/// De runde knapper nederst på låseskærmen
enum LockButtons {
    static let torch = "flashlight.off.fill", camera = "camera.fill"
    static let all: [(id: String, name: String)] = [
        (torch, "Lommelygte"), (camera, "Kamera"), ("calculator.fill", "Lommeregner"), ("timer", "Timer"),
        ("alarm.fill", "Alarm"), ("qrcode.viewfinder", "Kodescanner"), ("moon.fill", "Fokus"), ("airplane", "Flyfunktion"),
        ("shazam.logo.fill", "Shazam"), ("house.fill", "Hjem"), ("wallet.bifold.fill", "Wallet"), ("square.and.pencil", "Ny note"),
    ]
}

/// Uret holder bredden, når det trækkes højere (som iOS 26): find den strækning, der giver den ønskede bredde.
enum ClockFit {
    /// `width(h)` = cifrenes bredde ved strækning `h`, når de er skaleret til den ønskede højde. Falder, når `h` stiger.
    static func stretch(_ want: Double, range: ClosedRange<Double> = 100...500, width: (Double) -> Double) -> Double {
        var lo = range.lowerBound, hi = range.upperBound
        if width(lo) <= want { return lo }
        if width(hi) >= want { return hi }
        for _ in 0..<11 {
            let m = (lo + hi) / 2
            if width(m) > want { lo = m } else { hi = m }
        }
        return ((lo + hi) / 2).rounded()
    }
}

/// Skrifterne fra iOS 26.3 (Ur-skrifter). Filerne vælges i appen (de må ikke ligge i repoet).
struct LockFontInfo: Equatable {
    let id: String        // filnavn uden .otf
    let name: String      // vist navn

    static let defaultID = "SFAdaptiveNumeric-VF"

    static let all: [LockFontInfo] = [
        .init(id: "SFAdaptiveNumeric-VF", name: "SF Adaptive"),
        .init(id: "SFAdaptiveSoftNumeric-VF", name: "SF Adaptive Soft"),
        .init(id: "SFNumeric-VF", name: "SF"),
        .init(id: "SFSoftNumeric-VF", name: "SF Soft"),
        .init(id: "SFRoundedNumeric-VF", name: "SF Rounded"),
        .init(id: "SFCompactSoft-VF", name: "SF Compact Soft"),
        .init(id: "SFStencilNumeric-VF", name: "SF Stencil"),
        .init(id: "SFRailNumeric-VF", name: "SF Rail"),
        .init(id: "SFRailRoundedNumeric-VF", name: "SF Rail Rounded"),
        .init(id: "NewYorkNumeric-VF", name: "New York"),
        .init(id: "NewYorkSoftNumeric-VF", name: "New York Soft"),
        .init(id: "ADTSlabNumeric-VF", name: "Slab"),
        .init(id: "ADTSlabSoftNumeric-VF", name: "Slab Soft"),
    ]

    static func name(_ id: String) -> String { all.first { $0.id == id }?.name ?? id }

    /// Et filnavn fra zip-filen eller Filer → skriftens id (nil = ikke en af ur-skrifterne)
    static func id(forFile path: String) -> String? {
        let file = path.split(separator: "/").last.map(String.init) ?? path
        guard !file.hasPrefix("._"), file.lowercased().hasSuffix(".otf") || file.lowercased().hasSuffix(".ttf") else { return nil }
        let base = String(file.dropLast(4))
        return all.first { $0.id.lowercased() == base.lowercased() }?.id
    }
}

// MARK: - Omregning

enum LockConvert {
    static let modes: [(id: String, label: String, help: String)] = [
        ("tal", "Tal", "Cifrene som de er: 1234"),
        ("dato", "Dato", "DDMM, DDMMÅÅ eller DDMMÅÅÅÅ: 110410 = 11. april 2010"),
        ("kort", "Kort", "Værdi + kulør (1 klør, 2 hjerter, 3 spar, 4 ruder): 132 = hjerter konge. Nuller er fyld."),
    ]

    static let months = ["januar", "februar", "marts", "april", "maj", "juni", "juli",
                         "august", "september", "oktober", "november", "december"]

    /// Cifrene som tekst efter omregningen. Kan de ikke omregnes, er det cifrene selv.
    static func text(_ raw: String, mode: String, now: Date = Date()) -> String {
        let d = raw.filter(\.isNumber)
        switch mode {
        case "dato": return date(d, now: now).map(dateText) ?? d
        case "kort": return card(d) ?? d
        default: return d
        }
    }

    struct Day: Equatable { var day: Int, month: Int, year: Int? }

    /// 4 cifre = DDMM, 6 = DDMMÅÅ, 8 = DDMMÅÅÅÅ (3, 5, 7 cifre: et nul foran). To-cifret år: op til i år = 20ÅÅ, ellers 19ÅÅ.
    static func date(_ raw: String, now: Date = Date()) -> Day? {
        var d = raw.filter(\.isNumber)
        if d.count == 3 || d.count == 5 || d.count == 7 { d = "0" + d }
        guard [4, 6, 8].contains(d.count) else { return nil }
        let a = Array(d)
        func n(_ r: Range<Int>) -> Int { Int(String(a[r])) ?? -1 }
        let day = n(0..<2), month = n(2..<4)
        var year: Int?
        if d.count == 6 {
            let yy = n(4..<6)
            let cal = Calendar(identifier: .gregorian)
            let thisYY = cal.component(.year, from: now) % 100
            year = (yy <= thisYY ? 2000 : 1900) + yy
        } else if d.count == 8 {
            year = n(4..<8)
        }
        guard (1...12).contains(month), day >= 1, day <= daysIn(month: month, year: year) else { return nil }
        return Day(day: day, month: month, year: year)
    }

    static func daysIn(month: Int, year: Int?) -> Int {
        switch month {
        case 2:
            guard let y = year else { return 29 }
            return (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    static func dateText(_ d: Day) -> String {
        let s = "\(d.day). \(months[d.month - 1])"
        return d.year.map { s + " \($0)" } ?? s
    }

    /// Værdi + kulør (CHaSeD). Nuller foran og bagved er fyld (0132, 1320, 000132).
    static func card(_ raw: String) -> String? {
        let t = String(raw.drop { $0 == "0" }.reversed().drop { $0 == "0" }.reversed())
        guard t.count >= 2, t.count <= 3, let s = Int(String(t.last!)), (1...4).contains(s),
              let r = Int(String(t.dropLast())), (1...13).contains(r) else { return nil }
        let suits = ["klør", "hjerter", "spar", "ruder"]
        let ranks = ["es", "2", "3", "4", "5", "6", "7", "8", "9", "10", "knægt", "dame", "konge"]
        return suits[s - 1] + " " + ranks[r - 1]
    }
}

// MARK: - Låse op og relæ

enum LockLogic {
    /// Låser den tastede kode op? `attempt` tæller fra 1. `typed` = tal fra relæet (tilskuerens eget tal).
    /// `previous` = koder tastet tidligere i denne Perform.
    static func unlocks(_ code: String, attempt: Int, s: LockSettings, typed: [String], previous: [String] = []) -> Bool {
        switch s.unlock {
        case "repeat": return previous.contains(code)
        case "fixed": return !s.cleanFixed.isEmpty && code == s.cleanFixed
        case "typed": return typed.contains { matches(code, $0) }
        case "attempt": return attempt >= max(1, s.unlockAttempt)
        default: return false
        }
    }

    /// Koden passer til et tal: de samme cifre, tallet fyldt ud med nuller foran (42 → 0042),
    /// eller de første cifre af et længere tal (110410 → 1104).
    static func matches(_ code: String, _ number: String) -> Bool {
        let n = number.filter(\.isNumber)
        guard !n.isEmpty, !code.isEmpty else { return false }
        if n == code { return true }
        if n.count < code.count { return String(repeating: "0", count: code.count - n.count) + n == code }
        return n.hasPrefix(code)
    }

    /// Tal tilskueren har skrevet et andet sted (nyeste først): SecretKeys-tastaturet, Fake Google, Noter+, Calc+.
    /// Kun tekst med mindst ét ciffer, og kun nyere end `since` (ms).
    static func typedNumbers(_ st: [String: Any], since: Double = 0) -> [String] {
        var found: [(at: Double, n: String)] = []
        func add(_ obj: Any?, _ keys: [String]) {
            guard let o = obj as? [String: Any] else { return }
            let at = RelayCodec.num(o["at"]) ?? 0
            guard at >= since else { return }
            for k in keys {
                let v: String
                if let s = o[k] as? String { v = s } else if let d = RelayCodec.num(o[k]) { v = String(Int(d)) } else { continue }
                let digits = v.filter(\.isNumber)
                if !digits.isEmpty { found.append((at, digits)) }
            }
        }
        add(st["keys"], ["text"])
        add(st["google"], ["q"])
        add(st["googleLive"], ["q"])
        add(st["force"], ["digits"])
        add(st["result"], ["value"])
        return found.sorted { $0.at > $1.at }.map(\.n)
    }

    /// Relæ-feltet `lock`: {digits, text, at, done, attempt, unlocked, own?, prev?}
    /// `own` = performerens egen faste kode (ikke noget, tilskueren har valgt).
    /// `prev` = den sidste færdige kode {digits, text, at}, så den ikke forsvinder, mens næste kode tastes.
    static func patch(digits: String, text: String, done: Bool, attempt: Int, unlocked: Bool, now: Double, own: Bool = false,
                      prev: (digits: String, text: String, at: Double)? = nil) -> [String: Any] {
        var l: [String: Any] = ["digits": digits, "text": text, "at": now, "done": done, "attempt": attempt, "unlocked": unlocked]
        if own { l["own"] = true }
        if let prev { l["prev"] = ["digits": prev.digits, "text": prev.text, "at": prev.at] as [String: Any] }
        return ["lock": l]
    }

    /// Tiden som på låseskærmen: 9.41 (ingen nul foran timen), minutter med to cifre
    static func time(hour: Int, minute: Int, sep: String) -> String {
        "\(hour)\(sep)" + (minute < 10 ? "0" : "") + "\(minute)"
    }

    /// "ons. 16. dec." (iOS 26's dato over uret på dansk)
    static func dateLine(weekday: Int, day: Int, month: Int) -> String {
        let days = ["søn.", "man.", "tirs.", "ons.", "tors.", "fre.", "lør."]
        let months = ["jan.", "feb.", "mar.", "apr.", "maj", "jun.", "jul.", "aug.", "sep.", "okt.", "nov.", "dec."]
        return "\(days[(weekday - 1 + 7) % 7]) \(day). \(months[month - 1])"
    }
}

// MARK: - Røde tal på ikonerne

/// Notifikationstal på den falske hjemmeskærm: læst fra venstre (side for side, række for række) danner de et tal.
enum LockBadges {
    struct Cell: Equatable, Hashable { var page: Int, row: Int, col: Int }

    static func key(_ c: Cell) -> String { "\(c.page),\(c.row),\(c.col)" }

    static func cell(_ key: String) -> Cell? {
        let p = key.split(separator: ",").compactMap { Int($0) }
        guard p.count == 3, p.allSatisfy({ $0 >= 0 }) else { return nil }
        return Cell(page: p[0], row: p[1], col: p[2])
    }

    /// De valgte ikoner i læserækkefølge: side 1 først, så oppefra og ned, venstre mod højre
    static func ordered(_ keys: [String]) -> [Cell] {
        Array(Set(keys.compactMap(cell))).sorted { ($0.page, $0.row, $0.col) < ($1.page, $1.row, $1.col) }
    }

    /// Slå et ikon til/fra
    static func toggle(_ keys: [String], _ c: Cell) -> [String] {
        let k = key(c)
        return keys.contains(k) ? keys.filter { $0 != k } : keys + [k]
    }

    /// Ét ciffer pr. ikon. iOS viser aldrig 0, så 0 står som 10. Ikoner ud over tallets længde får intet tal.
    static func labels(_ number: String, count: Int) -> [String?] {
        let d = Array(number.filter(\.isNumber))
        return (0..<max(0, count)).map { i in i < d.count ? (d[i] == "0" ? "10" : String(d[i])) : nil }
    }

    /// Tallet der skal stå: tilskuerens tal (nyeste i relæet), koden fra låseskærmen eller dit faste tal
    static func number(_ s: LockSettings, typed: [String], code: String?) -> String {
        switch s.badgeSource {
        case "code": return (code ?? "").filter(\.isNumber)
        case "fixed": return s.badgeFixed.filter(\.isNumber)
        default: return typed.first ?? ""
        }
    }

    /// Badgets ramme (samme enhed som ikonet). Som iOS 26: rund, ca. 37 % af ikonet, midten lidt inde fra ikonets
    /// øverste højre hjørne. Med to cifre bliver den en pille.
    static func frame(iconX: Double, iconY: Double, icon: Double, label: String, s: LockSettings)
        -> (x: Double, y: Double, w: Double, h: Double) {
        let d = icon * 0.37 * max(0.3, s.badgeScale)
        let w = label.count > 1 ? d * (1 + 0.42 * Double(label.count - 1)) : d
        let cx = iconX + icon * (0.93 + s.badgeDX) - (w - d) / 2
        let cy = iconY + icon * (0.07 + s.badgeDY)
        return (cx - w / 2, cy - d / 2, w, d)
    }
}
