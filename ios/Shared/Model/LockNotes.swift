import Foundation

// Notifikationerne på den falske låseskærm: indhold, hvornår de kommer, og hvad der står i dem.
// En tekst kan flette tilskuerens ord ind ({ord}, {kode} …), så notifikationen er afsløringen. Testes i Tests/main.swift.

struct LockNote: Codable, Equatable, Identifiable {
    var id = LockNote.newID()
    /// "app:<id>" = et af de tegnede ikoner (`NoteApps`), "img:<navn>" = eget billede
    var icon = "app:message"
    var title = ""
    var subtitle = ""
    var text = ""
    /// Egen tid ("nu", "i går, 21.39"). Tom = regnes ud.
    var time = ""
    /// Så mange minutter gammel er den, når Perform begynder (kun "start")
    var minutes = 12
    /// Flere fra samme app: tal på ikonet og kort bagved
    var count = 1
    /// Rundt kontaktbillede med app-ikonet i hjørnet, og et lille billede til højre
    var avatar = ""
    var thumb = ""
    /// Hvornår den kommer, se `LockNotes.triggers`
    var when = "start"
    /// Sekunder efter hændelsen
    var delay = 0
    /// Ligger kun i Notifikationscenter (stryg op midt på skærmen)
    var old = false
    /// "TIDSFØLSOM" over titlen
    var urgent = false

    init() {}

    static func newID() -> String { RelayCodec.newID() }

    enum CodingKeys: String, CodingKey { case id, icon, title, subtitle, text, time, minutes, count, avatar, thumb, when, delay, old, urgent }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = LockNote()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { ((try? c.decodeIfPresent(T.self, forKey: k)) ?? nil) ?? def }
        id = v(.id, d.id); icon = v(.icon, d.icon); title = v(.title, d.title); subtitle = v(.subtitle, d.subtitle)
        text = v(.text, d.text); time = v(.time, d.time); minutes = v(.minutes, d.minutes); count = v(.count, d.count)
        avatar = v(.avatar, d.avatar); thumb = v(.thumb, d.thumb); when = v(.when, d.when); delay = v(.delay, d.delay); old = v(.old, d.old)
        urgent = v(.urgent, d.urgent)
    }

    /// Navnene på de billeder, notifikationen bruger
    var images: [String] { [icon.hasPrefix("img:") ? String(icon.dropFirst(4)) : "", avatar, thumb].filter { !$0.isEmpty } }
}

/// Tegnede app-ikoner. Andre apps: et ikon fra den falske hjemmeskærm eller et billede.
struct NoteApp: Equatable {
    let id: String, name: String, symbol: String, top: String, bottom: String
    var ink = "#FFFFFF"

    static let all: [NoteApp] = [
        .init(id: "message", name: "Beskeder", symbol: "message.fill", top: "#5FF777", bottom: "#0BBD2B"),
        .init(id: "phone", name: "Telefon", symbol: "phone.fill", top: "#5FF777", bottom: "#0BBD2B"),
        .init(id: "mail", name: "Mail", symbol: "envelope.fill", top: "#1E9BF8", bottom: "#1A62F0"),
        .init(id: "calendar", name: "Kalender", symbol: "calendar", top: "#FFFFFF", bottom: "#F1F1F3", ink: "#FF3B30"),
        .init(id: "reminder", name: "Påmindelser", symbol: "list.bullet", top: "#FFFFFF", bottom: "#F1F1F3", ink: "#FF9500"),
        .init(id: "note", name: "Noter", symbol: "note.text", top: "#FFE27A", bottom: "#FFCC00", ink: "#6B4E00"),
        .init(id: "photo", name: "Fotos", symbol: "photo.fill", top: "#FFFFFF", bottom: "#ECECEF", ink: "#FF6B3D"),
        .init(id: "music", name: "Musik", symbol: "music.note", top: "#FB5C74", bottom: "#FA233B"),
        .init(id: "weather", name: "Vejr", symbol: "cloud.sun.fill", top: "#4AA8F0", bottom: "#1C5FC4"),
        .init(id: "clock", name: "Ur", symbol: "alarm.fill", top: "#3A3A3C", bottom: "#111113", ink: "#FF9F0A"),
        .init(id: "wallet", name: "Wallet", symbol: "creditcard.fill", top: "#3A3A3C", bottom: "#111113", ink: "#FFD60A"),
        .init(id: "health", name: "Sundhed", symbol: "heart.fill", top: "#FFFFFF", bottom: "#F1F1F3", ink: "#FF2D55"),
        .init(id: "find", name: "Find", symbol: "location.fill", top: "#FFFFFF", bottom: "#F1F1F3", ink: "#34C759"),
        .init(id: "home", name: "Hjem", symbol: "house.fill", top: "#FFFFFF", bottom: "#F1F1F3", ink: "#FF9F0A"),
        .init(id: "shortcut", name: "Genveje", symbol: "square.stack.3d.up.fill", top: "#3A3A3C", bottom: "#1C1C1E", ink: "#EF6BA5"),
        .init(id: "news", name: "Nyheder", symbol: "newspaper.fill", top: "#FF5468", bottom: "#E3203A"),
        .init(id: "bank", name: "Bank", symbol: "building.columns.fill", top: "#2B6BE4", bottom: "#123C93"),
        .init(id: "star", name: "Stjerne", symbol: "star.fill", top: "#B06BF5", bottom: "#6C2BD9"),
    ]

    static func by(_ icon: String) -> NoteApp? { all.first { "app:" + $0.id == icon } }
}

/// En notifikation, som den står på skærmen lige nu
struct ShownNote: Equatable, Identifiable {
    var note: LockNote
    var title: String, subtitle: String, text: String, time: String
    /// Hvornår den kom (ms)
    var at: Double
    var id: String { note.id }
}

enum LockNotes {
    static let triggers: [(id: String, name: String, help: String)] = [
        ("start", "Ligger der fra start", "Er der, når Perform begynder. Mangler ordet endnu, står der \"Notifikation\", som når iPhonen skjuler beskeder. Teksten kommer, så snart ordet er der."),
        ("delay", "Efter lidt tid", "Kommer så længe efter, at Perform er begyndt."),
        ("typed", "Når tilskueren har skrevet", "Kommer, når ordet, koden eller sangen i teksten er nyt. Uden fletteord: når der er skrevet et ord."),
        ("code", "Efter en kode", "Kommer, når der er tastet en hel kode på låseskærmen."),
        ("tap", "Når du trykker", "Kommer, når du dobbelttrykker på datoen."),
    ]

    static let styles: [(id: String, name: String)] = [("list", "Liste"), ("stack", "Stak"), ("count", "Antal")]

    /// Fletteord, som de står i teksten
    static let tokens: [(id: String, name: String)] = [
        ("{ord}", "Ordet"), ("{navn}", "Fuldt navn"), ("{kode}", "Koden"), ("{dato}", "Koden omregnet"), ("{tal}", "Noter+ tal"),
        ("{sang}", "Sangen"), ("{kunstner}", "Kunstneren"), ("{kort}", "Kortet"), ("{resultat}", "Calc+ resultat"),
    ]

    static func used(_ n: LockNote) -> [String] {
        let all = [n.title, n.subtitle, n.text].joined(separator: " ")
        return tokens.map(\.id).filter { all.contains($0) }
    }

    /// Fletteordets værdi, og hvornår den kom. nil = tilskueren har ikke givet den endnu.
    static func value(_ token: String, _ p: UrPeek) -> (text: String, at: Double)? {
        let v: (String, Double)
        switch token {
        case "{ord}": v = (p.final, p.finalAt)
        case "{navn}": v = (p.person.isEmpty ? p.final : p.person, p.finalAt)
        case "{kode}": v = p.codeOwn ? ("", 0) : (p.code, p.codeAt)
        case "{dato}": v = p.codeOwn ? ("", 0) : (p.codeText.isEmpty ? p.code : p.codeText, p.codeAt)
        case "{sang}": v = p.songNext.isEmpty ? (p.songTyped ? p.song : "", p.songSince) : (p.songNext, p.songAt)
        case "{kunstner}": v = (p.songTyped ? p.artist : "", p.songSince)
        case "{tal}": v = (p.other["noterTal"]?.text ?? "", p.other["noterTal"]?.at ?? 0)
        case "{kort}": v = (p.other["card"]?.text ?? "", p.other["card"]?.at ?? 0)
        case "{resultat}": v = (p.other["calc"]?.text ?? "", p.other["calc"]?.at ?? 0)
        default: return nil
        }
        return v.0.isEmpty ? nil : v
    }

    static func fill(_ s: String, _ p: UrPeek) -> String {
        guard s.contains("{") else { return s }
        return tokens.reduce(s) { r, t in r.contains(t.id) ? r.replacingOccurrences(of: t.id, with: value(t.id, p)?.text ?? "") : r }
    }

    /// Det, der er sket i denne Perform. Alle tider er ms.
    struct Context {
        var start = 0.0
        var now = 0.0
        /// Klokken, låseskærmen viser (ClockPlus)
        var shown = 0.0
        var peek = UrPeek()
        /// Seneste hele kode tastet på låseskærmen, og seneste hemmelige dobbelttryk
        var codeAt = 0.0
        var tapAt = 0.0
        /// Editoren og forhåndsvisningen: vis alle med det samme
        var preview = false
    }

    /// Ord ældre end dette (før Perform) er fra en tidligere tilskuer
    private static let before = 30 * 60_000.0

    /// Hvornår notifikationen kom. nil = ikke endnu.
    static func arrival(_ n: LockNote, _ c: Context) -> Double? {
        let age = Double(max(0, n.minutes)) * 60_000, wait = Double(max(0, n.delay)) * 1000
        if c.preview { return c.now - (n.when == "start" ? age : 0) }
        // Den, der ligger der fra start, er der altid. Mangler et ord, er teksten skjult (`hidden`), til det kommer.
        if n.when == "start" { return c.start - age }
        // Teksten på de andre kan ikke stå der, før fletteordene er kommet
        var ready = 0.0
        for t in used(n) {
            guard let v = value(t, c.peek), v.at >= c.start - before else { return nil }
            ready = max(ready, v.at)
        }
        var at: Double
        switch n.when {
        case "delay": at = c.start + wait
        case "typed":
            let t = ready > 0 ? ready : c.peek.finalAt
            guard t > c.start else { return nil }
            at = t + wait
        case "code":
            guard c.codeAt > c.start else { return nil }
            at = c.codeAt + wait
        case "tap":
            guard c.tapAt > c.start else { return nil }
            at = c.tapAt + wait
        default: return nil
        }
        at = max(at, ready)
        return at <= c.now ? at : nil
    }

    /// Fletteordene er ikke kommet endnu
    private static func hidden(_ n: LockNote, _ c: Context) -> Bool {
        !c.preview && used(n).contains { t in (value(t, c.peek)?.at ?? 0) < max(1, c.start - before) }
    }

    /// Som iPhonen skriver, når beskeder er skjult
    static let hiddenText = "Notifikation"

    /// Notifikationerne på skærmen, nyeste først
    static func shown(_ notes: [LockNote], _ c: Context, calendar: Calendar = .current) -> [ShownNote] {
        let all: [(i: Int, s: ShownNote)] = notes.enumerated().compactMap { i, n in
            guard let at = arrival(n, c) else { return nil }
            let time = n.time.isEmpty ? timeText(at: c.shown - (c.now - at), now: c.shown, calendar: calendar) : n.time
            if hidden(n, c) {
                let named = tokens.contains { n.title.contains($0.id) }
                return (i, ShownNote(note: n, title: named ? NoteApp.by(n.icon)?.name ?? "Ny besked" : n.title, subtitle: "", text: hiddenText, time: time, at: at))
            }
            return (i, ShownNote(note: n, title: fill(n.title, c.peek), subtitle: fill(n.subtitle, c.peek), text: fill(n.text, c.peek), time: time, at: at))
        }
        return all.sorted { $0.s.at != $1.s.at ? $0.s.at > $1.s.at : $0.i < $1.i }.map(\.s)
    }

    /// "nu", "12 min siden", "2 t. siden", "16.31", "i går, 21.39", "man. 21.39" (som iOS 26 på dansk)
    static func timeText(at: Double, now: Double, calendar: Calendar = .current) -> String {
        let min = Int(max(0, now - at) / 60_000)
        if min < 1 { return "nu" }
        if min < 60 { return "\(min) min siden" }
        let d = Date(timeIntervalSince1970: at / 1000), n = Date(timeIntervalSince1970: now / 1000)
        let c = calendar.dateComponents([.hour, .minute, .weekday], from: d)
        let clock = LockLogic.time(hour: c.hour ?? 0, minute: c.minute ?? 0, sep: ".")
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: d), to: calendar.startOfDay(for: n)).day ?? 0
        if days == 0 { return min < 4 * 60 ? "\(min / 60) t. siden" : clock }
        if days == 1 { return "i går, " + clock }
        return ["søn.", "man.", "tirs.", "ons.", "tors.", "fre.", "lør."][((c.weekday ?? 1) + 6) % 7] + " " + clock
    }

    /// "1 notifikation", "3 notifikationer"
    static func countText(_ notes: [ShownNote]) -> String {
        let n = notes.reduce(0) { $0 + max(1, $1.note.count) }
        return n == 1 ? "1 notifikation" : "\(n) notifikationer"
    }

    static let templates: [(name: String, make: () -> LockNote)] = [
        ("Besked", { var n = LockNote(); n.title = "Mor"; n.text = "Husk mælk på vejen hjem 😊"; return n }),
        ("Afsløring", { var n = LockNote(); n.title = "Mor"; n.text = "Hvorfor drømte jeg om {ord} i nat?"; n.when = "typed"; n.delay = 5; return n }),
        ("Mail", { var n = LockNote(); n.icon = "app:mail"; n.title = "PostNord"; n.subtitle = "Din pakke er på vej"; n.text = "Vi leverer i morgen mellem 9 og 14."; n.minutes = 43; return n }),
        ("Kalender", { var n = LockNote(); n.icon = "app:calendar"; n.title = "Tandlæge"; n.text = "I morgen kl. 9.15"; n.minutes = 130; return n }),
        ("Genvej", { var n = LockNote(); n.icon = "app:shortcut"; n.title = "Genveje"; n.subtitle = "Når jeg kommer hjem"; n.text = "Tryk for at køre."; n.minutes = 25; return n }),
        ("Tom", { LockNote() }),
    ]
}
