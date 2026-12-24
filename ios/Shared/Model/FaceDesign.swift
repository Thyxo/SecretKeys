import Foundation

// Egne urskiver (designeren i appen → uret): lag, mål for hver urstørrelse, gitter, tekst-felter og pakken, der sendes.
// Kun Foundation, så det testes i Tests/main.swift. Tegnes af Face/FaceDesignView.swift, både i appen og på uret.
//
// Mål: 1000 enheder = skærmens bredde. x/y er lagets midte, målt fra skærmens midte (0, 0). Højden følger uret.

// MARK: - Urets skærm

/// Skærmene på de ure, der kan køre appen (watchOS 10+). `corner` = hjørnernes radius som del af bredden (skønnet).
struct WatchScreen: Equatable, Identifiable {
    let id: String
    let name: String
    let w: Double
    let h: Double
    let corner: Double

    /// Skærmens højde i enheder
    var unitsH: Double { 1000 * h / w }

    static let all: [WatchScreen] = [
        .init(id: "40", name: "40 mm (SE, Series 4–6)", w: 162, h: 197, corner: 0.175),
        .init(id: "44", name: "44 mm (SE, Series 4–6)", w: 184, h: 224, corner: 0.175),
        .init(id: "41", name: "41 mm (Series 7–9)", w: 176, h: 215, corner: 0.21),
        .init(id: "45", name: "45 mm (Series 7–9)", w: 198, h: 242, corner: 0.21),
        .init(id: "42", name: "42 mm (Series 10+)", w: 187, h: 223, corner: 0.25),
        .init(id: "46", name: "46 mm (Series 10+)", w: 208, h: 248, corner: 0.25),
        .init(id: "49", name: "49 mm (Ultra 1–2)", w: 205, h: 251, corner: 0.25),
        .init(id: "49b", name: "49 mm (Ultra 3)", w: 211, h: 257, corner: 0.25),
    ]

    static func by(_ id: String) -> WatchScreen { all.first { $0.id == id } ?? all[0] }

    /// Uret med den skærm, der ligger tættest på målene (uret melder dem selv)
    static func nearest(w: Double, h: Double) -> WatchScreen {
        all.min { abs($0.w - w) + abs($0.h - h) < abs($1.w - w) + abs($1.h - h) } ?? all[0]
    }
}

// MARK: - Lag

struct FaceLayer: Codable, Equatable, Identifiable {
    enum Kind: String, Codable, CaseIterable { case text, ring, shape, icon, image, dial, hands }

    var id = FaceDesign.newID()
    var kind = Kind.text
    /// Eget navn i lag-listen ("" = navnet laves ud fra indholdet)
    var name = ""

    var x = 0.0, y = 0.0
    var w = 500.0, h = 150.0
    var rotation = 0.0
    var opacity = 1.0
    var color = "#FFFFFF"
    /// Sekundviser, streger eller ringens spor
    var color2 = "#FF9500"
    var hidden = false
    var locked = false

    // Tekst
    var source = "static"        // se FaceSource
    var text = ""                // den faste tekst, eller det der står, mens peeket er tomt
    var format = "H.mm"          // klokkeslæt og dato
    var prefix = "", suffix = "" // rundt om peeket (ikke om standardteksten)
    /// Vis kun en del: 0 = alt, ellers `part` tegn ad gangen, bid nr. `partIndex` (1 = den første)
    var part = 0, partIndex = 1
    var size = 100.0             // skriftstørrelse i enheder
    var weight = 4               // 1–9 (4 = normal)
    var design = "default"       // default, rounded, serif, mono
    var width = "standard"       // compressed, condensed, standard, expanded
    var align = "center"         // leading, center, trailing
    var lines = 1
    var fit = true               // skrift, der ikke kan være der, gøres mindre
    var upper = false
    var monoDigits = true
    var kerning = 0.0

    // Ring
    var value = "fixed"          // fixed, second, minute, hour, battery, song
    var amount = 0.75
    var track = 0.22             // sporets dækning
    var round = true
    /// Tykkelse: ring, omrids (0 = udfyldt) og visere
    var line = 0.0

    // Form, ikon, billede
    var shape = "rect"           // rect, circle, capsule
    var radius = 0.0
    var symbol = "heart.fill"
    var image = ""               // navnet på billedet i pakken

    // Analog skive og visere
    var ticks = 60
    var numbers = 0              // 0, 4 eller 12 tal
    var seconds = true
    var roman = false            // XII i stedet for 12
    var hourTicks = true         // tykkere streger ved timerne
    var tickLength = 1.0, tickWidth = 1.0
    var hourHand = true, minuteHand = true, dot = true
    var handStyle = "apple"      // apple (smal ved midten), bar (lige), pointed (spids)

    // Tid og dato
    /// Stort begyndelsesbogstav: "Onsdag"
    var capital = false
    /// Forskydning i minutter (et ur i en anden by)
    var offset = 0
    /// ClockPlus: laget viser den hemmelige tid (planen er fælles for skiven, `FaceDesign.clock`)
    var clock = false

    // Ring som måler: hvor den begynder (0 = øverst), og hvor meget af cirklen den fylder (grader)
    var arcStart = 0.0, arcSpan = 360.0

    // Effekter
    var gradient = "none"        // none, linear, radial, angular
    var gradientColor = "#0A84FF"
    var gradientAngle = 90.0     // linear: 0 = mod højre, 90 = nedad
    var outline = 0.0            // kant uden om (enheder)
    var outlineColor = "#000000"
    var shadow = 0.0             // dækning, 0 = ingen
    var shadowBlur = 20.0
    var shadowX = 0.0, shadowY = 12.0
    var shadowColor = "#000000"
    var emboss = "none"          // none, raised, sunken
    var embossSize = 6.0
    /// Billede: sløret, mørkere (0–1) og farvestyrke
    var blur = 0.0, dim = 0.0, saturation = 1.0

    /// Lag med samme gruppe flyttes og skaleres sammen ("" = ingen)
    var group = ""
    /// Vis laget: always, has = kun når `whenSource` har et peek, none = kun når det ikke har
    var when = "always"
    var whenSource = "word"

    init() {}

    init(_ kind: Kind, _ edit: (inout FaceLayer) -> Void = { _ in }) {
        self.kind = kind
        edit(&self)
    }

    enum CodingKeys: String, CodingKey {
        case id, kind, name, x, y, w, h, rotation, opacity, color, color2, hidden, locked
        case source, text, format, prefix, suffix, part, partIndex, size, weight, design, width, align, lines, fit, upper, monoDigits, kerning
        case value, amount, track, round, line, shape, radius, symbol, image, ticks, numbers, seconds
        case roman, hourTicks, tickLength, tickWidth, hourHand, minuteHand, dot, handStyle, capital, offset, clock, arcStart, arcSpan
        case gradient, gradientColor, gradientAngle, outline, outlineColor, shadow, shadowBlur, shadowX, shadowY, shadowColor
        case emboss, embossSize, blur, dim, saturation, group, when, whenSource
    }

    /// Alle felter har en standard, så gamle designs kan læses af nye udgaver (og omvendt)
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = FaceLayer()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { ((try? c.decodeIfPresent(T.self, forKey: k)) ?? nil) ?? def }
        id = v(.id, d.id); kind = try c.decode(Kind.self, forKey: .kind); name = v(.name, d.name)
        x = v(.x, d.x); y = v(.y, d.y); w = v(.w, d.w); h = v(.h, d.h)
        rotation = v(.rotation, d.rotation); opacity = v(.opacity, d.opacity)
        color = v(.color, d.color); color2 = v(.color2, d.color2)
        hidden = v(.hidden, d.hidden); locked = v(.locked, d.locked)
        source = v(.source, d.source); text = v(.text, d.text); format = v(.format, d.format)
        prefix = v(.prefix, d.prefix); suffix = v(.suffix, d.suffix)
        part = v(.part, d.part); partIndex = v(.partIndex, d.partIndex)
        size = v(.size, d.size); weight = v(.weight, d.weight); design = v(.design, d.design); width = v(.width, d.width)
        align = v(.align, d.align); lines = v(.lines, d.lines); fit = v(.fit, d.fit); upper = v(.upper, d.upper)
        monoDigits = v(.monoDigits, d.monoDigits); kerning = v(.kerning, d.kerning)
        value = v(.value, d.value); amount = v(.amount, d.amount); track = v(.track, d.track)
        round = v(.round, d.round); line = v(.line, d.line)
        shape = v(.shape, d.shape); radius = v(.radius, d.radius); symbol = v(.symbol, d.symbol); image = v(.image, d.image)
        ticks = v(.ticks, d.ticks); numbers = v(.numbers, d.numbers); seconds = v(.seconds, d.seconds)
        roman = v(.roman, d.roman); hourTicks = v(.hourTicks, d.hourTicks); tickLength = v(.tickLength, d.tickLength)
        tickWidth = v(.tickWidth, d.tickWidth); hourHand = v(.hourHand, d.hourHand); minuteHand = v(.minuteHand, d.minuteHand)
        dot = v(.dot, d.dot); handStyle = v(.handStyle, d.handStyle); capital = v(.capital, d.capital)
        offset = v(.offset, d.offset); clock = v(.clock, d.clock); arcStart = v(.arcStart, d.arcStart); arcSpan = v(.arcSpan, d.arcSpan)
        gradient = v(.gradient, d.gradient); gradientColor = v(.gradientColor, d.gradientColor); gradientAngle = v(.gradientAngle, d.gradientAngle)
        outline = v(.outline, d.outline); outlineColor = v(.outlineColor, d.outlineColor); shadow = v(.shadow, d.shadow)
        shadowBlur = v(.shadowBlur, d.shadowBlur); shadowX = v(.shadowX, d.shadowX); shadowY = v(.shadowY, d.shadowY)
        shadowColor = v(.shadowColor, d.shadowColor); emboss = v(.emboss, d.emboss); embossSize = v(.embossSize, d.embossSize)
        blur = v(.blur, d.blur); dim = v(.dim, d.dim); saturation = v(.saturation, d.saturation)
        group = v(.group, d.group); when = v(.when, d.when); whenSource = v(.whenSource, d.whenSource)
    }

    /// Viser laget tid, så ClockPlus giver mening?
    var showsTime: Bool {
        switch kind {
        case .text: return source == "time" || source == "date"
        case .ring: return ["second", "minute", "hour"].contains(value)
        case .hands: return true
        default: return false
        }
    }

    var isPeek: Bool { kind == .text && FaceSource.isPeek(source) || kind == .ring && value == "song" }

    /// Navnet i lag-listen
    var title: String {
        if !name.isEmpty { return name }
        switch kind {
        case .text:
            if source == "static" { return text.isEmpty ? "Tekst" : text }
            return FaceSource.name(source) + (part > 0 ? " · del \(partIndex)" : "")
        case .ring: return "Ring"
        case .shape: return shape == "circle" ? "Cirkel" : shape == "capsule" ? "Pille" : "Firkant"
        case .icon: return "Ikon"
        case .image: return "Billede"
        case .dial: return "Analog skive"
        case .hands: return "Visere"
        }
    }

    var left: Double { x - w / 2 }
    var right: Double { x + w / 2 }
    var top: Double { y - h / 2 }
    var bottom: Double { y + h / 2 }

    /// Dækker laget hele skærmen (fx et screenshot som baggrund)? Så følger det skærmens højde på andre ure.
    func bleeds(_ unitsH: Double) -> Bool {
        (kind == .image || kind == .shape) && rotation == 0 && w >= 999 && h >= unitsH - 1 && abs(x) < 1 && abs(y) < 1
    }

    static let minSide = 10.0

    /// Skalér hele laget om midten: ramme, skrift og tykkelse
    mutating func scale(_ f: Double) {
        let g = max(f, Self.minSide / max(1, min(w, h)))
        w *= g; h *= g; size *= g; line *= g; radius *= g; kerning *= g
        outline *= g; shadowBlur *= g; shadowX *= g; shadowY *= g; embossSize *= g
    }

    /// Intet lag kan blive større end skærmen. Former og billeder fylder den bare ud, resten beholder forholdet.
    mutating func limit(_ unitsH: Double) {
        guard w > 1000 || h > unitsH else { return }
        if free {
            w = min(w, 1000)
            h = min(h, unitsH)
        } else {
            scale(min(1000 / w, unitsH / h))
        }
    }

    /// Bredde og højde kan ændres hver for sig med hjørnet
    var free: Bool { kind == .shape || kind == .image }

    /// Kun udseendet fra et andet lag (Kopiér stil): farver, skrift og effekter, ikke indhold eller plads
    mutating func takeStyle(_ o: FaceLayer) {
        color = o.color; color2 = o.color2; opacity = o.opacity
        gradient = o.gradient; gradientColor = o.gradientColor; gradientAngle = o.gradientAngle
        outline = o.outline; outlineColor = o.outlineColor
        shadow = o.shadow; shadowBlur = o.shadowBlur; shadowX = o.shadowX; shadowY = o.shadowY; shadowColor = o.shadowColor
        emboss = o.emboss; embossSize = o.embossSize
        if o.kind == .text || o.kind == .dial {
            size = o.size; weight = o.weight; design = o.design; width = o.width
        }
        if o.kind == .text { upper = o.upper; capital = o.capital; monoDigits = o.monoDigits; kerning = o.kerning; align = o.align }
        if o.kind == kind, kind != .text { line = o.line; radius = o.radius; round = o.round; track = o.track }
    }

    /// Træk i nederste højre hjørne (dx, dy langs lagets egne akser). Det modsatte hjørne står fast.
    /// `unitsH` = skærmens højde: laget vokser ikke ud over skærmens mål.
    mutating func resize(dx: Double, dy: Double, proportional: Bool, unitsH: Double = .infinity) {
        let w0 = w, h0 = h
        var dx = dx, dy = dy
        if unitsH.isFinite {
            if proportional {
                let most = max(1, min(1000 / w, unitsH / h))
                if 1 + (dx * w + dy * h) / (w * w + h * h) > most { dx = (most - 1) * w; dy = (most - 1) * h }
            } else {
                dx = min(dx, max(0, 1000 - w))
                dy = min(dy, max(0, unitsH - h))
            }
        }
        if proportional {
            scale(1 + (dx * w + dy * h) / (w * w + h * h))
        } else {
            w = max(Self.minSide, w + dx)
            h = max(Self.minSide, h + dy)
        }
        let a = rotation * .pi / 180, sx = (w - w0) / 2, sy = (h - h0) / 2
        x += sx * cos(a) - sy * sin(a)
        y += sx * sin(a) + sy * cos(a)
    }

    /// Ligger punktet i laget? (drejning regnes med; `slack` = ekstra plads til fingeren)
    func contains(_ px: Double, _ py: Double, slack: Double = 0) -> Bool {
        let a = -rotation * .pi / 180
        let dx = px - x, dy = py - y
        let rx = dx * cos(a) - dy * sin(a), ry = dx * sin(a) + dy * cos(a)
        return abs(rx) <= w / 2 + slack && abs(ry) <= h / 2 + slack
    }
}

// MARK: - Design

struct FaceDesign: Codable, Equatable, Identifiable {
    var id = FaceDesign.newID()
    var name = "Min urskive"
    /// Ændres ved hver gemt ændring (ms). Uret melder den tilbage, så appen ved, hvad der mangler at blive sendt.
    var rev = 0.0
    /// Uret, der er tegnet til (WatchScreen.id). På andre ure skaleres designet.
    var watch = "40"
    var background = "#000000"
    /// Peeks ældre end dette (minutter) vises ikke, så teksten fra sidste show ikke står der. 0 = glem aldrig.
    var forget = 60
    /// ClockPlus for de lag, der har det slået til. En ny skive følger låseskærmen.
    var clock: ClockPlan = { var p = ClockPlan(); p.kind = "lock"; return p }()
    /// Nederst først
    var layers: [FaceLayer] = []

    init() {}

    enum CodingKeys: String, CodingKey { case id, name, rev, watch, background, forget, clock, layers }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = FaceDesign()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { ((try? c.decodeIfPresent(T.self, forKey: k)) ?? nil) ?? def }
        id = try c.decode(String.self, forKey: .id)
        name = v(.name, d.name); rev = v(.rev, d.rev); watch = v(.watch, d.watch)
        background = v(.background, d.background); forget = v(.forget, d.forget)
        clock = v(.clock, d.clock)
        // Et lag af en type, denne udgave ikke kender, springes over i stedet for at ødelægge hele skiven
        layers = v(.layers, [Lenient<FaceLayer>]()).compactMap(\.value)
    }

    private struct Lenient<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }

    static func newID() -> String { RelayCodec.newID() }

    var screen: WatchScreen { WatchScreen.by(watch) }

    /// Billederne, der bruges i skiven
    var images: Set<String> { Set(layers.filter { $0.kind == .image && !$0.image.isEmpty }.map(\.image)) }

    /// Tegn til et andet ur: højderne følger med, så skiven ser ens ud
    func converted(to id: String) -> FaceDesign {
        guard id != watch else { return self }
        let from = screen.unitsH, to = WatchScreen.by(id).unitsH
        var d = self
        d.watch = WatchScreen.by(id).id
        for i in d.layers.indices {
            if d.layers[i].bleeds(from) { d.layers[i].h *= to / from }
            d.layers[i].y *= to / from
        }
        return d
    }

    /// Kopi med nyt id og nye lag-id'er
    func copy(name: String) -> FaceDesign {
        var d = self
        d.id = Self.newID()
        d.name = name
        for i in d.layers.indices { d.layers[i].id = Self.newID() }     // grupper må gerne hedde det samme i to skiver
        return d
    }

    /// Bruger et synligt lag dette peek (som tekst eller til at vise sig)?
    func uses(_ source: String) -> Bool {
        layers.contains { !$0.hidden && (($0.kind == .text && $0.source == source) || ($0.when != "always" && $0.whenSource == source)) }
    }

    /// Har skiven et lag med ClockPlus?
    var usesClock: Bool { layers.contains { $0.clock && $0.showsTime } }

    // MARK: Grupper

    enum Edge { case left, centerX, right, top, centerY, bottom }

    /// Ret flere lag ind efter hinanden (efter rammen om dem alle)
    mutating func align(_ ids: Set<String>, _ e: Edge) {
        let b = Self.box(layers.filter { ids.contains($0.id) })
        for i in layers.indices where ids.contains(layers[i].id) && !layers[i].locked {
            let s = FaceSnap.bounds(layers[i])
            switch e {
            case .left: layers[i].x = b.left + s.0 / 2
            case .centerX: layers[i].x = b.x
            case .right: layers[i].x = b.right - s.0 / 2
            case .top: layers[i].y = b.top + s.1 / 2
            case .centerY: layers[i].y = b.y
            case .bottom: layers[i].y = b.bottom - s.1 / 2
            }
        }
    }

    /// Lige stor afstand mellem lagene. De to yderste bliver stående.
    mutating func distribute(_ ids: Set<String>, vertical: Bool) {
        let ls = layers.filter { ids.contains($0.id) && !$0.locked }.sorted { vertical ? $0.y < $1.y : $0.x < $1.x }
        guard ls.count > 2 else { return }
        func side(_ l: FaceLayer) -> Double { vertical ? FaceSnap.bounds(l).1 : FaceSnap.bounds(l).0 }
        func mid(_ l: FaceLayer) -> Double { vertical ? l.y : l.x }
        let from = mid(ls[0]) - side(ls[0]) / 2, to = mid(ls[ls.count - 1]) + side(ls[ls.count - 1]) / 2
        let gap = (to - from - ls.reduce(0) { $0 + side($1) }) / Double(ls.count - 1)
        var at = from
        for l in ls {
            let m = at + side(l) / 2
            at += side(l) + gap
            if let i = layers.firstIndex(where: { $0.id == l.id }) { if vertical { layers[i].y = m } else { layers[i].x = m } }
        }
    }

    /// Kopier lagene, lidt forskudt og lige over originalerne. En gruppe bliver til en ny gruppe. Svarer med de nye id'er.
    mutating func duplicate(_ ids: Set<String>) -> Set<String> {
        let ls = layers.filter { ids.contains($0.id) }
        guard let last = layers.lastIndex(where: { ids.contains($0.id) }) else { return [] }
        let b = Self.box(ls)
        let p = FaceSnap.keepInside(b, x: b.x + 40, y: b.y + 40, unitsH: screen.unitsH)
        var groups: [String: String] = [:]
        let new = ls.map { l -> FaceLayer in
            var c = l
            c.id = Self.newID()
            c.locked = false
            c.x += p.x - b.x
            c.y += p.y - b.y
            if !l.group.isEmpty {
                let g = groups[l.group] ?? Self.newID()
                groups[l.group] = g
                c.group = g
            }
            return c
        }
        layers.insert(contentsOf: new, at: last + 1)
        tidyGroups()
        return Set(new.map(\.id))
    }

    /// Laget selv, eller hele dets gruppe
    func members(_ id: String) -> [FaceLayer] {
        guard let l = layers.first(where: { $0.id == id }) else { return [] }
        return l.group.isEmpty ? [l] : layers.filter { $0.group == l.group }
    }

    mutating func group(_ ids: Set<String>) {
        guard ids.count > 1 else { return }
        let g = Self.newID()
        for i in layers.indices where ids.contains(layers[i].id) { layers[i].group = g }
        tidyGroups()
    }

    mutating func ungroup(_ id: String) {
        let ids = Set(members(id).map(\.id))
        for i in layers.indices where ids.contains(layers[i].id) { layers[i].group = "" }
    }

    /// En gruppe med ét lag er ikke en gruppe
    mutating func tidyGroups() {
        let n = Dictionary(grouping: layers.map(\.group), by: { $0 }).mapValues(\.count)
        for i in layers.indices where n[layers[i].group] == 1 { layers[i].group = "" }
    }

    /// Rammen om flere lag, som et lag, så den kan rykkes, klikke på plads og skaleres på samme måde
    static func box(_ ls: [FaceLayer]) -> FaceLayer {
        if ls.count == 1 { return ls[0] }
        var b = FaceLayer(.text)
        b.name = "Gruppe"
        b.locked = ls.contains(where: \.locked)
        guard !ls.isEmpty else { return b }
        let e = ls.map { l -> (Double, Double, Double, Double) in
            let s = FaceSnap.bounds(l)
            return (l.x - s.0 / 2, l.x + s.0 / 2, l.y - s.1 / 2, l.y + s.1 / 2)
        }
        let x0 = e.map(\.0).min()!, x1 = e.map(\.1).max()!, y0 = e.map(\.2).min()!, y1 = e.map(\.3).max()!
        b.x = (x0 + x1) / 2; b.y = (y0 + y1) / 2; b.w = x1 - x0; b.h = y1 - y0
        return b
    }

    /// Rammen `a` om lagene er blevet til `b` (rykket, skaleret, drejet): flyt hvert lag på samme måde.
    /// `from` = lagene, som de var, da rammen var `a`.
    mutating func transform(_ from: [FaceLayer], _ a: FaceLayer, _ b: FaceLayer) {
        if from.count == 1 {
            if let i = layers.firstIndex(where: { $0.id == from[0].id }) { layers[i] = b }
            return
        }
        let f = a.w > 0 ? b.w / a.w : 1, turn = b.rotation - a.rotation, r = turn * .pi / 180
        for l in from {
            guard let i = layers.firstIndex(where: { $0.id == l.id }) else { continue }
            var n = l
            if abs(f - 1) > 1e-9 { n.scale(f) }
            let dx = (l.x - a.x) * f, dy = (l.y - a.y) * f
            n.x = b.x + dx * cos(r) - dy * sin(r)
            n.y = b.y + dx * sin(r) + dy * cos(r)
            n.rotation = (n.rotation + turn).remainder(dividingBy: 360)
            layers[i] = n
        }
    }

    /// Øverste synlige lag i punktet. Er det valgte lag der allerede, vælges det næste under det (tryk igen).
    func hit(_ px: Double, _ py: Double, selected: String? = nil, slack: Double = 12) -> String? {
        let found = layers.reversed().filter { !$0.hidden && !$0.locked && $0.contains(px, py, slack: slack) }.map(\.id)
        guard let s = selected, let i = found.firstIndex(of: s) else { return found.first }
        return found[(i + 1) % found.count]
    }
}

/// Lagets plads på en rigtig skærm (pt), også når skærmen har andre mål end den, der er tegnet til
struct FaceGeo {
    let k: Double
    let ry: Double
    let w: Double
    let h: Double
    private let unitsH: Double

    init(_ d: FaceDesign, w: Double, h: Double) {
        self.w = w
        self.h = h
        k = w / 1000
        unitsH = d.screen.unitsH
        ry = (1000 * h / w) / unitsH
    }

    func frame(_ l: FaceLayer) -> (cx: Double, cy: Double, w: Double, h: Double) {
        (w / 2 + l.x * k, h / 2 + l.y * k * ry, l.w * k, l.h * k * (l.bleeds(unitsH) ? ry : 1))
    }
}

// MARK: - Tekst-felter

enum FaceSource {
    struct Item: Equatable { let id: String, name: String, help: String }
    struct Group { let title: String, items: [Item] }

    /// Alt, der kommer fra relæet
    static let peeks: [Group] = [
        Group(title: "Keys", items: [
            Item(id: "word", name: "Ord", help: "Det tilskueren skriver, bogstav for bogstav, og bagefter det færdige."),
            Item(id: "final", name: "Færdigt ord", help: "Først når tilskueren trykker retur."),
            Item(id: "live", name: "Skrives nu", help: "Kun mens der skrives."),
        ]),
        Group(title: "Fuldt navn", items: [
            Item(id: "person", name: "Fuldt navn", help: "De skriver \"de morgan\", skiven viser Augustus De Morgan. Uret slår selv op. Et spørgsmålstegn betyder et usikkert bud."),
        ]),
        Group(title: "Låseskærm", items: [
            Item(id: "code", name: "Kode", help: "Cifrene, mens de tastes: 110410"),
            Item(id: "codeClock", name: "Kode som ur", help: "To og to: 11:04:10"),
            Item(id: "codeText", name: "Kode som dato/kort", help: "Omregningen fra Låseskærm: 11. april 2010"),
        ]),
        Group(title: "Musik", items: [
            Item(id: "song", name: "Sang", help: "Sangen, der høres på Hypnotisk lyd."),
            Item(id: "artist", name: "Kunstner", help: "Kunstneren til sangen."),
            Item(id: "songLine", name: "Sang og kunstner", help: "Blinding Lights – The Weeknd"),
            Item(id: "songNext", name: "Næste sang", help: "Fundet, men høres ikke endnu."),
        ]),
        Group(title: "Andre apps", items: [
            Item(id: "sent", name: "Sendt fra Peek", help: "Ordet, der sidst blev sendt fra Peek-appen eller til Fake Google."),
            Item(id: "noter", name: "Noter+ navn", help: "Forudsigelsen i Noter+."),
            Item(id: "noterTal", name: "Noter+ tal", help: "Tallet i Noter+."),
            Item(id: "calc", name: "Calc+ resultat", help: "Resultatet i lommeregneren."),
            Item(id: "card", name: "Kort", help: "Kortet fra RePhoto."),
        ]),
    ]

    static let plain: [Item] = [
        Item(id: "static", name: "Fast tekst", help: ""),
        Item(id: "time", name: "Klokkeslæt", help: ""),
        Item(id: "date", name: "Dato", help: ""),
        Item(id: "battery", name: "Batteri", help: "Urets rigtige batteri."),
    ]

    static func isPeek(_ id: String) -> Bool { peeks.contains { $0.items.contains { $0.id == id } } }

    static func item(_ id: String) -> Item? {
        plain.first { $0.id == id } ?? peeks.flatMap(\.items).first { $0.id == id }
    }

    static func name(_ id: String) -> String { item(id)?.name ?? "Tekst" }

    /// Format og hvad det kaldes i vælgeren
    static let timeFormats: [(id: String, name: String)] = [
        ("H.mm", "Time og minut"), ("HH.mm", "Time og minut, to cifre"), ("H:mm", "Med kolon"), ("HH:mm", "Med kolon, to cifre"),
        ("HH.mm.ss", "Med sekunder"), ("HH:mm:ss", "Kolon og sekunder"), ("h:mm", "12-timers ur"),
        ("H", "Kun timer"), ("HH", "Kun timer, to cifre"), ("mm", "Kun minutter"), ("ss", "Kun sekunder"),
    ]
    static let dateFormats: [(id: String, name: String)] = [
        ("d", "Kun tallet"), ("dd", "Kun tallet, to cifre"), ("ddd", "Kun ugedag, kort"), ("ddd.", "Kun ugedag, punktum"), ("dddd", "Kun ugedag"),
        ("MMM", "Kun måned, kort"), ("MMMM", "Kun måned"), ("ww", "Kun ugenummer"), ("yyyy", "Kun år"),
        ("ddd d", "Ugedag og tal"), ("ddd d.", "Ugedag og tal, punktum"), ("d. MMM", "Tal og måned"), ("d. MMMM", "Tal og hele måneden"),
        ("ddd d. MMM", "Kort dato"), ("dddd d. MMMM", "Lang dato"), ("dd.MM", "Dag og måned i tal"), ("d. MMMM yyyy", "Med år"), ("uge ww", "Uge"),
    ]

    private static let days = ["søndag", "mandag", "tirsdag", "onsdag", "torsdag", "fredag", "lørdag"]
    private static let daysShort = ["søn", "man", "tir", "ons", "tor", "fre", "lør"]

    /// Klokkeslæt og dato på dansk, uanset urets sprog
    static func format(_ f: String, _ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute, .second, .weekday, .day, .month, .year], from: date)
        func two(_ n: Int?) -> String { let n = n ?? 0; return n < 10 ? "0\(n)" : "\(n)" }
        let wd = ((c.weekday ?? 1) - 1 + 7) % 7
        let month = LockConvert.months[max(0, min(11, (c.month ?? 1) - 1))]
        // de længste først
        let tokens: [(String, () -> String)] = [
            ("dddd", { days[wd] }), ("ddd", { daysShort[wd] }), ("dd", { two(c.day) }), ("d", { "\(c.day ?? 1)" }),
            ("MMMM", { month }), ("MMM", { String(month.prefix(3)) }), ("MM", { two(c.month) }),
            ("yyyy", { "\(c.year ?? 2000)" }), ("yy", { two((c.year ?? 2000) % 100) }), ("h", { "\(((c.hour ?? 0) + 11) % 12 + 1)" }),
            ("HH", { two(c.hour) }), ("H", { "\(c.hour ?? 0)" }), ("mm", { two(c.minute) }), ("ss", { two(c.second) }),
            ("ww", {
                var iso = Calendar(identifier: .iso8601)
                iso.timeZone = calendar.timeZone
                return "\(iso.component(.weekOfYear, from: date))"
            }),
        ]
        var out = ""
        var rest = Substring(f)
        while let ch = rest.first {
            if let t = tokens.first(where: { rest.hasPrefix($0.0) }) {
                out += t.1()
                rest = rest.dropFirst(t.0.count)
            } else {
                out.append(ch)
                rest = rest.dropFirst()
            }
        }
        return out
    }
}

/// Det, en skive viser lige nu
struct FaceInput {
    var peek = UrPeek()
    var date = Date()
    /// 0–1
    var battery = 1.0
    /// ClockPlus: hvornår Perform begyndte (ms, nil = forhåndsvisning), og hvad der er gjort undervejs
    var clockStart: Double?
    var clockOverride: ClockAnchor?
    /// Tilskuerens seneste klokkeslæt, husket af uret (peeket kan have skiftet til noget andet siden)
    var clockTyped: ClockTyped?
    /// Skivens ClockPlus-plan (FaceDesignView sætter den)
    var clock = ClockPlan()

    /// Tiden, laget viser
    func date(_ l: FaceLayer) -> Date {
        let d = l.clock && l.showsTime ? run.shown(date) : date
        return l.offset == 0 ? d : d.addingTimeInterval(Double(l.offset) * 60)
    }

    var run: ClockRun {
        // Kontakten sidder på laget, så planen er altid til her
        var p = clock
        p.on = true
        return ClockRun(plan: p, start: clockStart, typed: p.kind == "typed" ? newestTyped(p.source) : nil, override: clockOverride,
                        follow: peek.lockClock)
    }

    private func newestTyped(_ source: String) -> ClockTyped? {
        [ClockTyped.find(peek, source: source), clockTyped].compactMap { $0 }.max { $0.at < $1.at }
    }

    private var nowMs: Double { date.timeIntervalSince1970 * 1000 }

    /// Peekets værdi ("" = intet, eller for gammelt)
    func value(_ source: String, forget: Int = 0) -> String {
        let p = peek
        func fresh(_ s: String, _ at: Double) -> String {
            forget > 0 && nowMs - at > Double(forget) * 60_000 ? "" : s
        }
        let live = fresh(p.live, p.liveAt), final = fresh(p.final, p.finalAt)
        let code = p.codeLive.isEmpty ? fresh(p.code, p.codeAt) : fresh(p.codeLive, p.codeLiveAt)
        let codeText = p.codeLive.isEmpty ? fresh(p.codeText, p.codeAt) : ""
        switch source {
        case "word": return live.isEmpty ? final : live
        case "final": return final
        case "live": return live
        case "person": return fresh(p.fullName, p.finalAt)
        case "code": return code
        case "codeClock": return Self.pairs(code).joined(separator: ":")
        case "codeText": return codeText.isEmpty ? code : codeText
        case "song": return p.song
        case "artist": return p.artist
        case "songLine": return p.artist.isEmpty || p.song.isEmpty ? p.song : p.song + " – " + p.artist
        case "songNext": return p.songNext
        default:
            guard let o = p.other[source] else { return "" }
            return fresh(o.text, o.at)
        }
    }

    static func pairs(_ s: String) -> [String] {
        let a = Array(s)
        return stride(from: 0, to: a.count, by: 2).map { String(a[$0..<min(a.count, $0 + 2)]) }
    }

    /// Teksten i et tekst-lag
    func text(_ l: FaceLayer, forget: Int = 0) -> String {
        var s: String
        switch l.source {
        case "static": s = l.text
        case "time", "date": s = FaceSource.format(l.format, date(l))
        case "battery": s = l.prefix + "\(Int((battery * 100).rounded()))" + (l.suffix.isEmpty ? " %" : l.suffix)
        default:
            var v = value(l.source, forget: forget)
            if l.part > 0 {
                let a = Array(v.filter { !$0.isWhitespace })
                let i = (max(1, l.partIndex) - 1) * l.part
                v = i < a.count ? String(a[i..<min(a.count, i + l.part)]) : ""
            }
            s = v.isEmpty ? l.text : l.prefix + v + l.suffix
        }
        if l.upper { return s.uppercased() }
        return l.capital ? s.prefix(1).uppercased() + s.dropFirst() : s
    }

    /// Skal laget ses lige nu?
    func shows(_ l: FaceLayer, forget: Int = 0) -> Bool {
        guard !l.hidden else { return false }
        switch l.when {
        case "has": return !value(l.whenSource, forget: forget).isEmpty
        case "none": return value(l.whenSource, forget: forget).isEmpty
        default: return true
        }
    }

    /// Hvor fuld en ring er (0–1)
    func amount(_ l: FaceLayer) -> Double {
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: date(l))
        let h = Double(c.hour ?? 0), m = Double(c.minute ?? 0), s = Double(c.second ?? 0)
        switch l.value {
        case "second": return s / 60
        case "minute": return (m + s / 60) / 60
        case "hour": return (h.truncatingRemainder(dividingBy: 12) + m / 60) / 12
        case "battery": return max(0, min(1, battery))
        case "song": return peek.songProgress(now: nowMs)
        default: return max(0, min(1, l.amount))
        }
    }

    /// Prøvedata i designeren
    static func sample(now: Date = Date()) -> UrPeek {
        let at = now.timeIntervalSince1970 * 1000
        var p = UrPeek()
        p.final = "Paris"; p.finalAt = at - 1000
        p.fullName = "Augustus De Morgan"
        p.live = "Paris"; p.liveAt = at
        p.code = "110410"; p.codeText = "11. april 2010"; p.codeAt = at
        p.song = "Blinding Lights"; p.artist = "The Weeknd"; p.songTyped = true; p.songPlaying = true
        p.songSince = at; p.songElapsed = 72; p.songTotal = 200; p.songAt = at
        p.songNext = "Dancing Queen"
        p.other = ["sent": .init(text: "Rom", at: at), "noter": .init(text: "Freja", at: at), "noterTal": .init(text: "37", at: at),
                   "calc": .init(text: "2415", at: at), "card": .init(text: "Hjerter dame", at: at)]
        return p
    }
}

// MARK: - Gitter og hjælpelinjer

enum FaceSnap {
    struct Guide: Equatable { let vertical: Bool, at: Double }

    static let steps: [(id: Double, name: String)] = [(1, "1"), (5, "5"), (10, "10"), (50, "50")]
    static let grids: [(id: Double, name: String)] = [(100, "Groft"), (50, "Mellem"), (25, "Fint")]

    /// Ryk laget til (x, y). Midten og kanterne klikker på skærmens midte og kanter og de andre lags midte og kanter,
    /// ellers på gitteret (`grid` = 0: slået fra). `tol` = hvor tæt på, i enheder.
    static func move(_ l: FaceLayer, x: Double, y: Double, others: [FaceLayer], unitsH: Double, grid: Double, tol: Double, inside: Bool)
        -> (x: Double, y: Double, guides: [Guide]) {
        let (sw, sh) = bounds(l)
        let xs = lines(others, vertical: true, unitsH: unitsH), ys = lines(others, vertical: false, unitsH: unitsH)
        let a = axis(x, half: sw / 2, targets: xs, grid: grid, tol: tol)
        let b = axis(y, half: sh / 2, targets: ys, grid: grid, tol: tol)
        var out = (x: a.0, y: b.0)
        if inside { out = keepInside(l, x: out.x, y: out.y, unitsH: unitsH) }
        var guides: [Guide] = []
        if let g = a.1, abs(out.x - a.0) < 0.01 { guides.append(Guide(vertical: true, at: g)) }
        if let g = b.1, abs(out.y - b.0) < 0.01 { guides.append(Guide(vertical: false, at: g)) }
        return (out.x, out.y, guides)
    }

    /// Alle linjer, noget kan flugte med (skærmens midte og kanter, de andre lags midte og kanter)
    private static func lines(_ others: [FaceLayer], vertical: Bool, unitsH: Double) -> [Double] {
        let half = vertical ? 500 : unitsH / 2
        return [0, -half, half] + others.flatMap { o -> [Double] in
            let b = bounds(o), c = vertical ? o.x : o.y, s = (vertical ? b.0 : b.1) / 2
            return [c, c - s, c + s]
        }
    }

    /// Pilene: ryk `step` i retningen `dir` (-1 eller 1), men stop ved den første linje på vejen.
    /// `step` = 0: hop helt hen til næste linje. Svarer med den nye midte og den linje, der blev ramt.
    static func nudge(_ l: FaceLayer, vertical: Bool, dir: Double, step: Double, others: [FaceLayer], unitsH: Double, grid: Double)
        -> (v: Double, guide: Guide?) {
        let v = vertical ? l.x : l.y
        let half = (vertical ? bounds(l).0 : bounds(l).1) / 2
        var best: (d: Double, at: Double)?
        func consider(_ at: Double) {
            for off in [0, -half, half] {
                let d = (at - off - v) * dir
                if d > 0.5, d < (best?.d ?? .infinity) - 0.001 { best = (d, at) }
            }
        }
        lines(others, vertical: vertical, unitsH: unitsH).forEach(consider)
        if grid > 0 {
            let n = Int((vertical ? 500 : unitsH / 2) / grid)
            for i in -n...n { consider(Double(i) * grid) }
        }
        if let b = best, step == 0 || b.d <= step + 0.001 { return (v + b.d * dir, Guide(vertical: vertical, at: b.at)) }
        return (v + step * dir, nil)
    }

    /// Størrelses-tasterne med linjer: bredden (eller højden) ændres `step` om midten, men stopper, når en kant rammer en linje.
    static func grow(_ l: FaceLayer, vertical: Bool, dir: Double, step: Double, others: [FaceLayer], unitsH: Double, grid: Double)
        -> (side: Double, guide: Guide?) {
        let side = vertical ? l.w : l.h, mid = vertical ? l.x : l.y
        var t = lines(others, vertical: vertical, unitsH: unitsH)
        if grid > 0 {
            let n = Int((vertical ? 500 : unitsH / 2) / grid)
            t += (-n...n).map { Double($0) * grid }
        }
        let best = l.rotation != 0 ? nil : t.map { (d: (2 * abs($0 - mid) - side) * dir, at: $0) }
            .filter { $0.d > 0.5 && 2 * abs($0.at - mid) >= FaceLayer.minSide }.min { $0.d < $1.d }
        if let b = best, step == 0 || b.d <= step + 0.001 { return (side + b.d * dir, Guide(vertical: vertical, at: b.at)) }
        return (max(FaceLayer.minSide, side + step * dir), nil)
    }

    /// Træk i hjørnet: højre og nederste kant klikker på linjerne. Kun lag, der ikke er drejet.
    static func resize(_ l: FaceLayer, others: [FaceLayer], unitsH: Double, tol: Double) -> (dx: Double, dy: Double, guides: [Guide]) {
        guard l.rotation == 0 else { return (0, 0, []) }
        func near(_ v: Double, _ t: [Double]) -> Double? { t.filter { abs($0 - v) <= tol }.min { abs($0 - v) < abs($1 - v) } }
        let x = near(l.right, lines(others, vertical: true, unitsH: unitsH)), y = near(l.bottom, lines(others, vertical: false, unitsH: unitsH))
        return (x.map { $0 - l.right } ?? 0, y.map { $0 - l.bottom } ?? 0,
                [x.map { Guide(vertical: true, at: $0) }, y.map { Guide(vertical: false, at: $0) }].compactMap { $0 })
    }

    /// Den ramme, et drejet lag fylder
    static func bounds(_ l: FaceLayer) -> (Double, Double) {
        let a = l.rotation * .pi / 180
        let c = abs(cos(a)), s = abs(sin(a))
        return (l.w * c + l.h * s, l.w * s + l.h * c)
    }

    private static func axis(_ v: Double, half: Double, targets: [Double], grid: Double, tol: Double) -> (Double, Double?) {
        var best: (d: Double, v: Double, at: Double)?
        for t in targets {
            for off in [0, -half, half] {        // midte, venstre/øverste kant, højre/nederste kant
                let d = abs(v + off - t)
                if d <= tol, d < (best?.d ?? .infinity) - 0.001 { best = (d, t - off, t) }
            }
        }
        if let b = best { return (b.v, b.at) }
        guard grid > 0 else { return (v.rounded(), nil) }
        let mid = (v / grid).rounded() * grid
        let edge = ((v - half) / grid).rounded() * grid + half
        return (abs(mid - v) <= abs(edge - v) ? mid : edge, nil)
    }

    /// Hold laget inden for skærmen. Er det større end skærmen, må det kun dække den.
    static func keepInside(_ l: FaceLayer, x: Double, y: Double, unitsH: Double) -> (x: Double, y: Double) {
        let b = bounds(l)
        func clamp(_ v: Double, _ size: Double, _ screen: Double) -> Double {
            let room = abs(screen - size) / 2
            return max(-room, min(room, v))
        }
        return (clamp(x, b.0, 1000), clamp(y, b.1, unitsH))
    }
}

// MARK: - Pakken til uret

/// Ét design med dets billeder, som én fil
struct FacePack: Codable, Equatable {
    var design: FaceDesign
    var images: [String: Data] = [:]

    func data() -> Data? { try? JSONEncoder().encode(self) }
    static func read(_ d: Data) -> FacePack? { try? JSONDecoder().decode(FacePack.self, from: d) }
}

/// Hvilke skiver, der findes, og hvilken der er valgt
enum FaceID {
    static let builtin: [(id: String, name: String)] = [
        ("activity", "Aktivitet"), ("orange", "Orange"), ("modular", "Modulær"), ("music", "Musik"),
    ]

    static func isBuiltin(_ id: String) -> Bool { builtin.contains { $0.id == id } }

    /// De designs, der mangler på uret eller er ændret siden (`have` = id → rev, meldt af uret)
    static func missing(_ designs: [FaceDesign], have: [String: Double]) -> [FaceDesign] {
        designs.filter { have[$0.id] != $0.rev }
    }
}

// MARK: - Skabeloner

enum FaceTemplates {
    static let names: [(id: String, name: String)] = [("blank", "Tom")] + FaceID.builtin.map { ($0.id, $0.name) }

    /// Målt på 40 mm (162 × 197 pt), som de indbyggede skiver, og regnet om til dit ur
    static func make(_ id: String, watch: String) -> FaceDesign {
        var d = FaceDesign()
        d.watch = "40"
        d.name = names.first { $0.id == id }?.name ?? "Min urskive"
        switch id {
        case "activity": d.layers = activity()
        case "orange": d.layers = orange()
        case "modular": d.layers = modular()
        case "music": d.layers = music()
        default: d.name = "Min urskive"
        }
        return d.converted(to: watch)
    }

    private static let u = 1000.0 / 162
    private static let H = 1000.0 * 197 / 162

    /// Lag med midte og størrelse i pt på 40 mm, fra øverste venstre hjørne
    private static func at(_ kind: FaceLayer.Kind, _ cx: Double, _ cy: Double, _ w: Double, _ h: Double,
                           _ edit: (inout FaceLayer) -> Void) -> FaceLayer {
        FaceLayer(kind) {
            $0.x = ((cx - 81) * u).rounded(); $0.y = (cy * u - H / 2).rounded()
            $0.w = (w * u).rounded(); $0.h = (h * u).rounded()
            edit(&$0)
        }
    }

    private static func activity() -> [FaceLayer] {
        let red = "#FA124F", green = "#A6FF00", cyan = "#00EDFA"
        var out = [
            at(.icon, 20.75, 21.5, 18, 14) { $0.symbol = "book.fill" },
            at(.icon, 80, 8, 12, 12) { $0.symbol = "moon.fill"; $0.color = "#8573FF" },
            at(.shape, 142, 20, 30, 30) { $0.shape = "circle"; $0.color = "#242424" },
            at(.text, 142, 13.5, 28, 10) { $0.source = "date"; $0.format = "ddd."; $0.upper = true; $0.size = 8.5 * u; $0.weight = 6; $0.design = "rounded"; $0.color = red },
            at(.text, 142, 24.5, 28, 17) { $0.source = "date"; $0.format = "d"; $0.size = 15 * u; $0.weight = 5; $0.design = "rounded" },
            at(.text, 86, 59, 150, 38) { $0.source = "time"; $0.format = "HH.mm.ss"; $0.size = 34 * u; $0.design = "rounded"; $0.align = "trailing"; $0.color = "#EBEBEB" },
        ]
        for (i, c) in [red, green, cyan].enumerated() {
            let s = 85.5 - Double(i) * 24
            out.append(at(.ring, 44.3, 124.8, s, s) { $0.color = c; $0.color2 = c; $0.line = 10.5 * u; $0.amount = [0.86, 0.74, 0.62][i] })
        }
        for (i, c) in [red, green, cyan].enumerated() {
            out.append(at(.text, 121, 89 + Double(i) * 31, 80, 36) {
                $0.source = "code"; $0.part = 2; $0.partIndex = i + 1; $0.text = ["310", "15", "09"][i]
                $0.size = 36 * u; $0.weight = 5; $0.design = "rounded"; $0.align = "trailing"; $0.color = c
            })
        }
        out.append(at(.text, 81, 182, 152, 16) { $0.source = "word"; $0.text = "3 begivenheder kl. 10.00"; $0.upper = true; $0.size = 12.5 * u; $0.weight = 6; $0.align = "leading"; $0.fit = false })
        return out
    }

    private static func orange() -> [FaceLayer] {
        let o = "#F2541A"
        let cy = 197 * 0.531, R = 162 * 0.48
        func circle(_ f: Double, _ c: String) -> FaceLayer { at(.shape, 81, cy, 2 * R * f, 2 * R * f) { $0.shape = "circle"; $0.color = c } }
        func corner(_ x: Double, _ y: Double, _ r: Double, _ edit: (inout FaceLayer) -> Void) -> FaceLayer {
            at(.text, 162 * x, 197 * y, 50, 14) { $0.size = 11 * u; $0.weight = 5; $0.rotation = r; edit(&$0) }
        }
        return [
            circle(1, "#F2F2F2"),
            at(.dial, 81, cy, 2 * R * 0.975, 2 * R * 0.975) { $0.ticks = 120; $0.numbers = 12; $0.color = "#595959"; $0.color2 = "#000000"; $0.size = 6.8 * u },
            circle(0.715, o),
            circle(0.675, "#000000"),
            at(.dial, 81, cy, 2 * R * 0.66, 2 * R * 0.66) { $0.ticks = 60; $0.color = "#A0A0A0" },
            at(.hands, 81, cy, 2 * R * 0.93, 2 * R * 0.93) { $0.color = o; $0.color2 = o; $0.line = 24 },
            corner(0.20, 0.145, -35) { $0.text = "~15m" },
            at(.text, 129.6, 197 * 0.13, 52, 15) { $0.source = "codeClock"; $0.text = "10:09"; $0.size = 12 * u; $0.weight = 5 },
            corner(0.17, 0.90, 35) { $0.source = "word"; $0.text = "TIR"; $0.upper = true },
            corner(0.84, 0.89, -35) { $0.source = "battery"; $0.suffix = "%" },
        ]
    }

    private static func modular() -> [FaceLayer] {
        let k = 162.0 / 184, grey = "#9E9E9E", disc = "#2B2B2B"
        func plate(_ x: Double, _ y: Double) -> FaceLayer { at(.shape, x * k, y, 43 * k, 43 * k) { $0.shape = "circle"; $0.color = disc } }
        func icon(_ x: Double, _ y: Double, _ s: String) -> FaceLayer { at(.icon, x * k, y, 22 * k, 20 * k) { $0.symbol = s; $0.color = grey } }
        func line(_ y: Double, _ src: String, _ c: String, _ t: String) -> FaceLayer {
            at(.text, 81, y * k, 160 * k, 16 * k) { $0.source = src; $0.text = t; $0.color = c; $0.upper = true; $0.size = 12 * k * u; $0.kerning = 1.2 * k * u; $0.align = "leading"; $0.fit = false }
        }
        let y1 = 45 * k, y2 = 175 * k
        return [
            at(.text, 138 * k, 16 * k, 70 * k, 18 * k) { $0.source = "date"; $0.format = "ddd d"; $0.upper = true; $0.size = 15 * k * u; $0.weight = 6 },
            at(.text, 118 * k, y1, 120 * k, 44 * k) { $0.source = "time"; $0.size = 40 * k * u; $0.align = "trailing" },
            plate(31, y1), icon(31, y1, "banknote.fill"),
            line(88, "final", "#FFFFFF", "Ingen begivenheder"), line(107, "codeText", "#F27340", ""), line(126, "live", "#FFFFFF", ""),
            plate(31, y2), icon(31, y2, "music.note"),
            plate(87, y2), icon(87, y2, "stopwatch"),
            at(.text, 150 * k, y2 - 7 * k, 56 * k, 15 * k) { $0.text = "5.652"; $0.size = 13 * k * u; $0.align = "leading" },
            at(.text, 150 * k, y2 + 8 * k, 56 * k, 15 * k) { $0.text = "3,9 km"; $0.size = 13 * k * u; $0.align = "leading" },
        ]
    }

    private static func music() -> [FaceLayer] {
        [
            at(.icon, 15, 17, 9, 14) { $0.symbol = "chevron.left" },
            at(.text, 120, 17, 60, 18) { $0.source = "time"; $0.size = 15 * u; $0.weight = 5; $0.align = "trailing" },
            at(.text, 81, 52, 142, 22) { $0.source = "song"; $0.text = "Afspiller ikke"; $0.size = 17 * u; $0.weight = 6; $0.align = "leading" },
            at(.text, 81, 73, 142, 17) { $0.source = "artist"; $0.text = "iPhone"; $0.size = 13.5 * u; $0.align = "leading"; $0.color = "#9E9E9E" },
            at(.icon, 28, 125, 24, 16) { $0.symbol = "backward.fill" },
            at(.shape, 81, 125, 56, 56) { $0.shape = "circle"; $0.color = "#242424" },
            at(.ring, 81, 125, 59, 59) { $0.value = "song"; $0.color = "#FA3D59"; $0.color2 = "#FFFFFF"; $0.track = 0.28; $0.line = 3 * u },
            at(.icon, 81, 125, 20, 22) { $0.symbol = "pause.fill" },
            at(.icon, 134, 125, 24, 16) { $0.symbol = "forward.fill" },
            at(.icon, 28, 178, 17, 15) { $0.symbol = "airplayaudio"; $0.color = "#B3B3B3" },
            at(.icon, 81, 178, 20, 15) { $0.symbol = "speaker.wave.2.fill"; $0.color = "#B3B3B3" },
            at(.icon, 134, 178, 17, 12) { $0.symbol = "list.bullet"; $0.color = "#B3B3B3" },
        ]
    }
}
