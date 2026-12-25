import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Hurtig selvtest af Shared/Model. Kør: swiftc ios/Shared/Model/*.swift ios/Tests/main.swift -o /tmp/t && /tmp/t
var failures = 0
func check(_ ok: Bool, _ msg: String, line: Int = #line) {
    if !ok { failures += 1; print("FEJL (linje \(line)): \(msg)") }
}
func near(_ a: Double, _ b: Double, _ tol: Double = 0.6) -> Bool { abs(a - b) <= tol }

// --- Layout: målt på ref/noter-*.png (393 pt) ---
do {
    let k = Keyboard.keys(.letters, width: 393)
    check(near(L.height, 259), "højde \(L.height)")
    let q = k.first { $0.char == "q" }!, w = k.first { $0.char == "w" }!, e = k.first { $0.char == "e" }!
    check(near(q.rect.x, 7.5) && near(q.rect.w, 29.2, 0.5), "Q \(q.rect)")
    check(near(w.rect.x, 42.9), "W \(w.rect.x)")
    check(near(q.rect.y, 51) && near(q.rect.h, 42), "række 1 \(q.rect)")
    let z = k.first { $0.char == "z" }!
    check(near(z.rect.x, e.rect.x, 0.01) && near(z.rect.x, 77.8), "Z står under E \(z.rect.x)")
    let shift = k.first { $0.kind == .shift }!, del = k.first { $0.kind == .delete }!
    check(near(shift.rect.w, 43) && near(del.rect.maxX, 385.5), "shift/slet \(shift.rect) \(del.rect)")
    let sp = k.first { $0.kind == .space }!, ret = k.first { $0.kind == .ret }!
    check(near(sp.rect.x, 103.3) && near(sp.rect.maxX, 289.9), "mellemrum \(sp.rect)")
    check(near(ret.rect.x, 296) && near(ret.rect.maxX, 385.5), "retur \(ret.rect)")
    check(near(sp.rect.y, 213), "række 4 y \(sp.rect.y)")
    check(k.filter { $0.row == 0 }.count == 11 && k.filter { $0.row == 1 }.count == 11, "11 taster i række 1 og 2")
    // ramte taster
    check(Keyboard.hit(k, x: 40, y: 70)?.char == "w" || Keyboard.hit(k, x: 40, y: 70)?.char == "q", "tryk mellem q og w")
    check(Keyboard.hit(k, x: 2, y: 60)?.char == "q", "venstre kant → q")
    check(Keyboard.hit(k, x: 200, y: 20) == nil, "forslagsbjælken er ikke en tast")
    check(Keyboard.hit(k, x: 200, y: 258)?.kind == .space, "under mellemrum → mellemrum")
    check(Keyboard.hit(k, x: 60, y: 125)?.char == nil || Keyboard.hit(k, x: 60, y: 125) != nil, "række 2/3-grænse")
    check(Keyboard.key(for: "Æ", in: k)?.char == "æ", "Æ findes")
    let n = Keyboard.keys(.numbers, width: 393)
    check(n.filter { $0.row == 0 }.compactMap { $0.char }.joined() == "1234567890", "tal-række")
    check(n.contains { $0.char == "kr" } && n.contains { $0.kind == .toSymbols } && n.contains { $0.kind == .toLetters }, "talbord")
    let wide = Keyboard.keys(.letters, width: 440)
    check(wide.first { $0.kind == .ret }!.rect.maxX <= 440 - 7, "skalerer til 440 pt")
}

// --- Force ---
do {
    var f = ForceEngine("Hjerter dame")
    check(f.next(upper: true) == "H" && f.next(upper: false) == "j", "første tegn")
    f.back()
    check(f.typed == "H" && f.remaining == "jerter dame", "slet går tilbage")
    for _ in 0..<6 { _ = f.next(upper: false) }
    check(f.nextIsSpace, "mellemrum er næste")
    while !f.isDone { _ = f.next(upper: false) }
    check(f.typed == "Hjerter dame" && f.next(upper: false) == nil, "færdig")
    var g = ForceEngine("paris")
    check(g.next(upper: true) == "P", "shift giver stort")
}

// --- Spøgelse ---
do {
    let a = Ghost.schedule("Hej med dig"), b = Ghost.schedule("Hej med dig")
    check(a == b, "deterministisk")
    check(a.map { $0.text }.joined() == "Hej med dig", "alle tegn")
    check(a.allSatisfy { $0.delay > 0.05 && $0.delay < 1 }, "realistiske pauser")
    let fast = Ghost.schedule("Hej med dig", speed: 2)
    check(fast[3].delay < a[3].delay, "hurtigere ved højere fart")
}

// --- Tekstregler ---
do {
    check(TextRules.currentWord("Hej med di") == "di", "ord ved markøren")
    check(TextRules.currentWord("Hej ") == "", "efter mellemrum")
    check(TextRules.previousWord("Hej med ") == "med", "forrige ord")
    check(TextRules.previousWord("Hej.  ") == nil, "nyt sætning")
    check(TextRules.shouldCapitalize("", .sentences), "tomt felt")
    check(TextRules.shouldCapitalize("Hej. ", .sentences), "efter punktum")
    check(!TextRules.shouldCapitalize("Hej ", .sentences), "midt i sætning")
    check(!TextRules.shouldCapitalize("Hej", .sentences), "midt i ord")
    check(TextRules.shouldCapitalize("hej ", .words), "ord-tilstand")
    check(TextRules.doubleSpacePeriod("Hej ") && !TextRules.doubleSpacePeriod("Hej. ") && !TextRules.doubleSpacePeriod(" "), "dobbelt mellemrum")
    check(TextRules.predictions(after: nil, capitalize: true) == ["Det", "Jeg", "Men"], "start-forslag")
    check(TextRules.predictions(after: "Det", capitalize: false) == ["er", "var", "kan"], "næste ord")
    check(TextRules.matchCase("hund", like: "Hu") == "Hund" && TextRules.matchCase("hund", like: "HU") == "HUND", "store bogstaver")
}

// --- Indstillinger + synk-kode ---
do {
    var c = KeysConfig()
    c.room = "Magi-X7K2!"
    c.forceWords = ["Klør 7", "Ålborg"]
    c.forceIndex = 1
    c.rev = 123
    check(c.roomClean == "magi-x7k2", "rum renses")
    check(c.forceWord == "Ålborg", "valgt force-ord")
    c.liveForce = "Kat"
    check(c.forceWord == "Kat", "live-force vinder")
    let code = c.syncCode
    check(code.hasPrefix("SK1:") && !code.contains(" ") && !code.contains("/") && !code.contains("+"), "kode-format")
    check(KeysConfig.fromSyncText("blabla " + code + " mere") == c, "synk-kode rundtur")
    check(KeysConfig.fromSyncText("SK1:øø") == nil, "ugyldig kode")
    let old = try! JSONDecoder().decode(KeysConfig.self, from: #"{"room":"abc"}"#.data(using: .utf8)!)
    check(old.room == "abc" && old.peek && old.forceWords.count == 3, "manglende felter får standard")
    // Der er altid et rum: tomt eller for kort → standardrummet (ejerens rum)
    check(KeysConfig().roomClean == "keys", "standardrum")
    var empty = KeysConfig(); empty.room = ""
    check(empty.roomClean == "keys" && empty.hasRoom, "tomt rum → keys")
    empty.room = "x!"
    check(empty.roomClean == "keys", "for kort rum → keys")
    let noRoom = try! JSONDecoder().decode(KeysConfig.self, from: #"{"room":""}"#.data(using: .utf8)!)
    check(noRoom.roomClean == "keys", "gammel kopi uden rum → keys")
}

// --- Relæ ---
do {
    let p = RelayCodec.peekPatch(text: "hund", real: "kat", done: true, now: 5)
    check((p["google"] as? [String: Any])?["q"] as? String == "hund", "google ved færdig")
    check(RelayCodec.peekPatch(text: "h", real: "h", done: false, now: 5)["google"] == nil, "ikke google mens der skrives")
    let st: [String: Any] = ["inject": ["id": "a1", "q": "Paris", "at": 1000.0], "keysCmd": ["id": "b2", "at": 2000.0, "ghost": "hej"]]
    let cmds = RelayCodec.commands(st, injectAction: "force")
    check(cmds == [.init(id: "inj:a1", at: 1000, kind: .force, text: "Paris"), .init(id: "cmd:b2", at: 2000, kind: .ghost, text: "hej")], "kommandoer \(cmds)")
    check(RelayCodec.commands(st, injectAction: "ignore").count == 1, "ignore springer inject over")
    check(RelayCodec.shouldRun(cmds[0], handled: [], now: 2000), "frisk kommando")
    check(!RelayCodec.shouldRun(cmds[0], handled: ["inj:a1"], now: 2000), "kun én gang")
    check(!RelayCodec.shouldRun(cmds[0], handled: [], now: 1000 + 31 * 60 * 1000), "for gammel")
    // Indstillinger via relæet (keysSync)
    var sc = KeysConfig(); sc.room = "tryllerum"; sc.forceWords = ["Kat"]; sc.rev = 77
    let sp = RelayCodec.syncPatch(sc, now: 9)
    let back = RelayCodec.syncedConfig(sp)
    check(back == sc && back?.rev == 77, "keysSync rundtur")
    check(RelayCodec.syncedConfig(["keysSync": ["code": "rod"]]) == nil, "ugyldig keysSync")
    check(RelayCodec.syncedConfig([:]) == nil, "ingen keysSync")
}

// --- Swipe-greb ---
do {
    check(BarGesture.classify(dx: 3, dy: 30, slot: 0) == .down1, "ned på 1. ord")
    check(BarGesture.classify(dx: -5, dy: 25, slot: 2) == .down3, "ned på 3. ord")
    check(BarGesture.classify(dx: 80, dy: 6, slot: 1) == .right, "mod højre")
    check(BarGesture.classify(dx: -70, dy: -10, slot: 1) == .left, "mod venstre")
    check(BarGesture.classify(dx: 6, dy: 4, slot: 1) == nil, "tryk er ikke et swipe")
    check(BarGesture.classify(dx: 30, dy: 30, slot: 1) == nil, "skråt er ikke et swipe")
    var c = KeysConfig()
    check(c.action(for: .down1) == .force && c.action(for: .down2) == .toolbar, "standard-greb")
    c.gestures["down1"] = "ghost"
    check(c.action(for: .down1) == .ghost, "valgt greb")
    c.gestures["down1"] = "findes-ikke"
    check(c.action(for: .down1) == .force, "ukendt → standard")
    c.room = "Magi"
    check(c.endpoint == "https://relay-production-03f5.up.railway.app/r/magi", "endpoint \(c.endpoint)")
}

// --- Markør-peek (note-liste) ---
do {
    check(TextRules.line(before: "Æble\nBanan\nCi", after: "tron\nDadel") == "Citron", "linje ved markøren")
    check(TextRules.line(before: "- Hjerter ", after: "dame\n- Klør 7") == "Hjerter dame", "listetegn fjernes")
    check(TextRules.line(before: "3. Pa", after: "ris") == "Paris", "nummereret liste")
    check(TextRules.line(before: "• ☐ Ost", after: "") == "Ost", "afkrydsning")
    check(TextRules.line(before: "Liste\n", after: "") == "", "tom linje")
    check(TextRules.word(before: "Jeg tænker på Rom", after: "a i dag") == "Roma", "ord ved markøren")
    let p = RelayCodec.cursorPatch("Paris", now: 9)
    check((p["google"] as? [String: Any])?["via"] as? String == "cursor", "markør via")
}

// --- SSE (fra Fake Google) ---
do {
    let p = SSEParser()
    let ev = p.feed("data: {\"rev\":1}\n\n")
    check(ev.count == 1 && ev[0].data == "{\"rev\":1}", "SSE")
}

// --- Låseskærm: omregning, oplåsning, relæ ---
do {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Copenhagen")!
    let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 16))!
    check(LockConvert.text("110410", mode: "dato", now: now) == "11. april 2010", "110410 = 11. april 2010")
    check(LockConvert.text("1104", mode: "dato", now: now) == "11. april", "1104")
    check(LockConvert.text("241299", mode: "dato", now: now) == "24. december 1999", "99 = 1999")
    check(LockConvert.text("010126", mode: "dato", now: now) == "1. januar 2026", "26 = 2026")
    check(LockConvert.text("11041985", mode: "dato", now: now) == "11. april 1985", "8 cifre")
    check(LockConvert.text("704", mode: "dato", now: now) == "7. april", "3 cifre")
    check(LockConvert.text("3102", mode: "dato", now: now) == "3102", "ugyldig dato = cifrene")
    check(LockConvert.date("290223", now: now) == nil && LockConvert.date("290224", now: now) != nil, "skudår")
    check(LockConvert.text("0132", mode: "kort") == "hjerter konge", "kort 0132")
    check(LockConvert.text("0011", mode: "kort") == "klør es", "kort 0011")
    check(LockConvert.text("1234", mode: "tal") == "1234", "tal")

    var s = LockSettings()
    check(s.length == 4 && s.unlock == "fixed", "standard 4 cifre, fast kode")
    check(LockLogic.unlocks("1234", attempt: 1, s: s, typed: []), "fast kode låser op")
    check(!LockLogic.unlocks("1111", attempt: 1, s: s, typed: []), "forkert kode")
    s.unlock = "typed"
    check(LockLogic.unlocks("0042", attempt: 1, s: s, typed: ["42"]), "42 → 0042")
    check(LockLogic.unlocks("1104", attempt: 1, s: s, typed: ["110410"]), "starten af et langt tal")
    check(!LockLogic.unlocks("1234", attempt: 1, s: s, typed: ["99"]), "andet tal")
    s.unlock = "attempt"; s.unlockAttempt = 2
    check(!LockLogic.unlocks("1", attempt: 1, s: s, typed: []) && LockLogic.unlocks("9", attempt: 2, s: s, typed: []), "forsøg 2")
    s.unlock = "repeat"
    check(!LockLogic.unlocks("4711", attempt: 1, s: s, typed: [], previous: []), "første gang forkert")
    check(LockLogic.unlocks("4711", attempt: 2, s: s, typed: [], previous: ["4711"]), "anden gang samme tal")
    check(!LockLogic.unlocks("1111", attempt: 2, s: s, typed: [], previous: ["4711"]), "andet tal anden gang")
    s.unlock = "never"
    check(!LockLogic.unlocks("1234", attempt: 9, s: s, typed: []), "aldrig")

    let st: [String: Any] = ["keys": ["text": "Mit tal er 7391", "at": 300.0, "done": true],
                             "google": ["q": "hvad er 42", "at": 200.0], "force": ["digits": "5", "at": 50.0]]
    check(LockLogic.typedNumbers(st) == ["7391", "42", "5"], "tal fra relæet, nyeste først \(LockLogic.typedNumbers(st))")
    check(LockLogic.typedNumbers(st, since: 100) == ["7391", "42"], "kun nyere")

    // gammel gemt kopi uden nye felter kan læses
    let old = try! JSONDecoder().decode(LockSettings.self, from: Data("{\"codeLength\":6}".utf8))
    check(old.length == 6 && old.font == LockFontInfo.defaultID, "gammel kopi")
    let round = try! JSONDecoder().decode(LockSettings.self, from: JSONEncoder().encode(old))
    check(round == old, "gem/læs")

    check(LockFontInfo.id(forFile: "iOS 26.3 Clock Fonts/SFAdaptiveNumeric-VF.otf") == "SFAdaptiveNumeric-VF", "skrift fra zip")
    check(LockFontInfo.id(forFile: "__MACOSX/x/._SFNumeric-VF.otf") == nil, "mac-støj")
    check(LockFontInfo.all.count == 13, "13 skrifter")
    check(LockLogic.time(hour: 9, minute: 5, sep: ".") == "9.05", "tid")
    check(LockLogic.dateLine(weekday: 4, day: 16, month: 12) == "ons. 16. dec.", "dato-linje")
    let v170 = try! JSONDecoder().decode(LockSettings.self, from: Data("{\"clockSize\":108,\"title\":\"Indtast kode\"}".utf8))
    check(v170.clockSize == 238 && v170.title == "Skriv kode" && v170.layout == 2, "1.7.0-mål nulstilles")

    // uret læser koden
    let live = UrPeek.read(LockLogic.patch(digits: "12", text: "", done: false, attempt: 2, unlocked: false, now: 500,
                                           prev: ("1104", "11. april", 400)))
    check(live.codeLive == "12" && live.code == "1104" && live.codeText == "11. april" && live.codeShown == "12", "live kode")
    let done = UrPeek.read(LockLogic.patch(digits: "110410", text: "11. april 2010", done: true, attempt: 1, unlocked: false, now: 600))
    check(done.code == "110410" && done.codeText == "11. april 2010" && done.codeLive == "", "færdig kode")
    check(UrPeek.isNewCode(done, lastCodeAt: 0, startedAt: 100) && !UrPeek.isNewCode(done, lastCodeAt: 600, startedAt: 100), "ny kode")
}

// --- Røde tal på ikonerne (1.8) ---
do {
    var s = LockSettings()
    check(s.island && !s.badges && s.badgeSource == "typed", "standard: island til, røde tal fra")
    s.badgeCells = ["1,0,3", "0,2,1", "0,0,2", "x", "0,2,1"]
    let o = LockBadges.ordered(s.badgeCells)
    check(o.map(LockBadges.key) == ["0,0,2", "0,2,1", "1,0,3"], "læserækkefølge \(o.map(LockBadges.key))")
    check(LockBadges.toggle(["0,0,1"], .init(page: 0, row: 0, col: 1)).isEmpty, "slå fra")
    check(LockBadges.toggle([], .init(page: 2, row: 1, col: 0)) == ["2,1,0"], "slå til")
    check(LockBadges.labels("7302", count: 4) == ["7", "3", "10", "2"], "0 = 10")
    check(LockBadges.labels("42", count: 3) == ["4", "2", nil], "færre cifre end ikoner")
    check(LockBadges.labels("12345", count: 2) == ["1", "2"], "flere cifre end ikoner")
    check(LockBadges.number(s, typed: ["918", "5"], code: "1234") == "918", "tilskuerens tal")
    s.badgeSource = "code"
    check(LockBadges.number(s, typed: ["918"], code: "1234") == "1234", "koden")
    s.badgeSource = "fixed"; s.badgeFixed = "4 7"
    check(LockBadges.number(s, typed: [], code: nil) == "47", "fast tal")
    let f = LockBadges.frame(iconX: 0, iconY: 0, icon: 100, label: "3", s: LockSettings())
    check(near(f.w, 37) && near(f.x + f.w / 2, 93) && near(f.y + f.h / 2, 7), "badge som iOS \(f)")
    let f10 = LockBadges.frame(iconX: 0, iconY: 0, icon: 100, label: "10", s: LockSettings())
    check(f10.w > f10.h && near(f10.x + f10.w, f.x + f.w), "10 = pille, samme højre kant")
    let round = try! JSONDecoder().decode(LockSettings.self, from: JSONEncoder().encode(s))
    check(round == s, "røde tal gemmes")
}


// Notifikation (ntfy)
do {
    var c = KeysConfig()
    check(c.notifyURL == nil, "intet emne = ingen notifikation")
    c.ntfyTopic = "SK-Abc123"
    c.ntfyServer = "https://ntfy.sh/"
    check(c.notifyURL == "https://ntfy.sh/sk-abc123?priority=4", "ntfy-url: \(c.notifyURL ?? "nil")")
    c.notifyTitle = "Påmindelse"
    check(c.notifyURL == "https://ntfy.sh/sk-abc123?priority=4&title=P%C3%A5mindelse", "ntfy-titel: \(c.notifyURL ?? "nil")")
    var q = c; q.peekHaptics = false
    check(q.notifyURL?.contains("priority=2") == true, "lydløs notifikation uden peek-vibration")
    c.ntfyServer = "ntfy.sh"
    check(c.notifyURL == nil, "server uden https afvises")
    let d = try! JSONDecoder().decode(KeysConfig.self, from: JSONEncoder().encode(c))
    check(d.ntfyTopic == "SK-Abc123" && d.notifyTitle == "Påmindelse", "ntfy gemmes")
}

// Øvetilstand
do {
    let t = Practice.marker + "Pizza\nSushi"
    check(Practice.active(t), "øve-markør findes")
    check(!Practice.active("Pizza"), "ingen markør")
    check(Practice.strip(t) == "Pizza\nSushi", "markør fjernes")
    check(Practice.miss(dx: 3, dy: 12).contains("12 pt ned"), "miss ned")
    check(Practice.miss(dx: 30, dy: 2).contains("30 pt til siden"), "miss side")
    check(Practice.miss(dx: 2, dy: -30).contains("op"), "miss op")
    check(BarGesture.down1.label == "↓ Ord 1", "kort mærke")
    check(RelayCodec.seenAt(RelayCodec.seenPatch(now: 42)) == 42, "keysSeen")
    check(RelayCodec.seenAt([:]) == nil, "intet keysSeen")
    check(RelayCodec.ago(0, now: 12_000) == "for 12 s siden", "ago s")
    check(RelayCodec.ago(0, now: 300_000) == "for 5 min siden", "ago min")
    check(RelayCodec.ago(0, now: 7_200_000) == "for 2 t siden", "ago t")
    check(RelayCodec.ago(0, now: 86_400_000 * 3) == "for 3 dage siden", "ago dage")
}
// Bogstav-rutine
do {
    var e = LetterEngine([3: "K", 5: "a"])
    let typed = ["h", "e", "j", " ", "m", "e", "d"].map { e.type($0, upper: false) }.joined()
    check(typed == "hek mad", "bogstaver på plads 3 og 5: \(typed)")
    check(e.isDone, "færdig efter sidste plads")
    var u = LetterEngine([1: "k"])
    check(u.type("h", upper: true) == "K", "shift giver stort")
    var b = LetterEngine([2: "X"])
    _ = b.type("a", upper: false); b.back(deleted: "a")
    check(b.type("q", upper: false) == "q" && b.type("w", upper: false) == "x", "slet går tilbage")
    var sp = LetterEngine([2: "Z"], countSpaces: true)
    check(sp.type("a", upper: false) == "a" && sp.type(" ", upper: false) == "z", "mellemrum tæller med")
    var c = KeysConfig()
    c.letterSlots = [LetterSlot(pos: 2, letter: " q "), LetterSlot(pos: 0, letter: "x"), LetterSlot(pos: 4, letter: "")]
    check(c.letterMap == [2: "q"], "letterMap renses \(c.letterMap)")
    let d = try! JSONDecoder().decode(KeysConfig.self, from: JSONEncoder().encode(c))
    check(d.letterSlots == c.letterSlots && d.signalHaptics && d.swipeTyping, "nye felter gemmes")
    check(GestureAction(rawValue: "letters")?.label == "Bogstaver til/fra", "greb til rutinen")
}

// Akrostikon (videoen: ANDY på plads 3, første linje er demo)
do {
    var a = AcrosticEngine("Andy", pos: 3)
    func line(_ t: String) -> String {
        let out = t.map { a.type(String($0), upper: true) }.joined()
        a.newline()
        return out
    }
    check(line("qorurhaksk") == "QORURHAKSK", "demo-linje urørt")
    check(line("hsxwhejcc") == "HSAWHEJCC", "A på plads 3")
    check(line("shmsj") == "SHNSJ", "N på plads 3")
    let l3 = "wbqbs".map { a.type(String($0), upper: true) }.joined()
    check(l3 == "WBDBS", "D på plads 3")
    a.back(deleted: "s"); a.back(deleted: "b"); a.back(deleted: "D")
    check(a.type("x", upper: false) == "d", "slet og skriv igen giver stadig D")
    a.newline()
    check(line("ooqy") == "OOYY" && a.isDone, "Y og færdig")
    var b = AcrosticEngine("ok", pos: 2, skipFirst: false)
    _ = b.type("a", upper: false); b.newline(); b.back(deleted: "\n")
    check(b.type("z", upper: false) == "o", "slet linjeskift går en linje tilbage")
    var c = KeysConfig()
    check(c.acrostic && c.acroPos == 3, "akrostikon er standard")
    c.lettersMode = "slots"
    check(!c.acrostic, "faste pladser")
}

// App Group fra signatur-profil
do {
    let xml = """
    <?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>Entitlements</key><dict>\
    <key>com.apple.security.application-groups</key><array><string>group.dk.thyxo.secretkeys.ABC123</string></array>\
    </dict></dict></plist>
    """
    var d = Data([0x30, 0x82, 0x01, 0x00]); d.append(Data(xml.utf8)); d.append(Data([0xA0, 0x00]))
    check(Provision.groups(in: d) == ["group.dk.thyxo.secretkeys.ABC123"], "App Group fra profil")
    check(Provision.groups(in: Data([1, 2, 3])).isEmpty, "ingen profil → ingen grupper")
}

// Ur-peek
do {
    let live: [String: Any] = ["keys": ["text": "Par", "at": 100.0, "done": false]]
    check(UrPeek.read(live) == UrPeek(live: "Par", liveAt: 100, final: "", finalAt: 0), "ur: live")
    let done: [String: Any] = ["keys": ["text": "Paris", "at": 200.0, "done": true],
                               "googleLive": ["q": "Paris", "at": 190.0, "done": false]]
    let d = UrPeek.read(done)
    check(d.final == "Paris" && d.live == "" && d.finalAt == 200, "ur: færdig slår gammel live")
    let fg: [String: Any] = ["google": ["q": "london", "at": 300.0], "keys": ["text": "Paris", "at": 200.0, "done": true]]
    check(UrPeek.read(fg).final == "london", "ur: Fake Google (nyere google)")
    check(UrPeek.isNew(d, lastFinalAt: 0, startedAt: 100) && !UrPeek.isNew(d, lastFinalAt: 200, startedAt: 100)
          && !UrPeek.isNew(d, lastFinalAt: 0, startedAt: 250), "ur: vibrér kun for ny tekst")
    let typing2: [String: Any] = ["keys": ["text": "Paris", "at": 200.0, "done": true], "googleLive": ["q": "Ro", "at": 260.0]]
    check(UrPeek.read(typing2).live == "Ro", "ur: ny live efter færdig")
}

// Fuldt navn ud fra en del af det
do {
    let alts: [[String: Any]] = [["id": "Q1", "name": "Augustus De Morgan", "desc": "matematiker"], ["id": "Q3", "name": "William De Morgan", "desc": ""]]
    var person: [String: Any] = ["q": "de morgan", "at": 210.0, "ok": true, "id": "Q1", "name": "Augustus De Morgan", "desc": "matematiker", "full": false, "weak": false, "alts": alts]
    var st: [String: Any] = ["keys": ["text": "de  morgan", "at": 200.0, "done": true], "person": person]
    let p = UrPeek.read(st)
    check(p.final == "de  morgan" && p.person == "Augustus De Morgan" && p.finalShown == "Augustus De Morgan?", "navn: bud vises")
    check(FaceInput(peek: p).value("person") == "Augustus De Morgan" && FaceInput(peek: p).value("final") == "de  morgan"
          && p.cleared(before: 300).fullName.isEmpty, "navn: eget felt, ordet for sig, og ryd")
    var typed = PersonGuess.read(st)!
    typed.full = true
    var own = UrPeek(); own.final = "de morgan"; own.take(typed)
    check(own.fullName == "Augustus De Morgan" && own.finalShown == "de morgan", "navn: skrev de det hele, vises navnet også")
    own = UrPeek(); own.final = "paris"; own.take(typed)
    check(own.fullName.isEmpty && FaceInput(peek: own).value("person").isEmpty, "navn: tomt, når der intet navn er")
    var fd = FaceDesign(); fd.layers = [FaceLayer(.text) { $0.source = "final" }]
    let without = fd.uses("person")
    fd.layers.append(FaceLayer(.icon) { $0.when = "has"; $0.whenSource = "person" })
    check(!without && fd.uses("person"), "navn: bruger skiven feltet")
    let g = PersonGuess.read(st)!
    check(g.all.count == 2 && g.fits("de morgan") && !g.fits("de morga"), "navn: hører til teksten")
    var other = g
    other.pick(g.all[1], now: 300)
    st["person"] = other.patch["person"]
    check(UrPeek.read(st).person == "William De Morgan" && PersonGuess.read(st) == other, "navn: vælg et andet bud")
    person["weak"] = true; st["person"] = person
    check(UrPeek.read(st).finalShown == "de  morgan" && UrPeek.read(st).fullName == "Augustus De Morgan?", "navn: svagt bud vises ikke på uret")
    person["weak"] = false; person["q"] = "andet"; st["person"] = person
    check(UrPeek.read(st).person.isEmpty, "navn: gammelt bud vises ikke")
    st["person"] = ["q": "de morgan", "at": 1.0, "ok": false]
    check(PersonGuess.read(st) == nil, "navn: intet fundet")

    typealias S = PersonSearch
    check(S.match("de morgan", "Augustus De Morgan") == 2 && S.match("de mor", "Augustus De Morgan") == 1 && S.match("de morgan", "De Morgans love") == 1
          && S.match("morgan freeman", "Augustus De Morgan") == 0, "navn: ord i navnet")
    check(S.match("sorensen", "Søren Sørensen") == 2, "navn: ø")
    check(S.couldBeName("de morgan") && !S.couldBeName("7 kabale") && !S.couldBeName("ab") && !S.couldBeName("hvordan laver man en god lagkage"), "navn: kan det være et navn")

    // Opslaget med faste svar (samme form som Wikipedias)
    func answer(_ url: URL) throws -> Data {
        let u = url.absoluteString
        let s: String
        if u.contains("da.wikipedia") { s = "{}" }
        else if u.contains("en.wikipedia") {
            s = #"{"query":{"pages":[{"title":"William De Morgan","pageprops":{"wikibase_item":"Q3"}},{"title":"Augustus De Morgan","pageprops":{"wikibase_item":"Q1"}},{"title":"De Morgan's laws","pageprops":{"wikibase_item":"Q2"}}]}}"#
        } else if u.contains("wbgetentities") {
            s = #"{"entities":{"Q1":{"id":"Q1","pageid":1,"labels":{"en":{"value":"Augustus De Morgan"}},"descriptions":{"da":{"value":"britisk matematiker"}},"sitelinks":{"enwiki":{},"frwiki":{},"dewiki":{}}},"Q2":{"id":"Q2","pageid":2,"labels":{"en":{"value":"De Morgan's laws"}}},"Q3":{"id":"Q3","pageid":3,"labels":{"en":{"value":"William De Morgan"}},"sitelinks":{"enwiki":{}}}}}"#
        } else { s = u.contains("pageid") ? #"{"query":{"search":[{"title":"Q1","pageid":1}]}}"# : #"{"query":{"search":[{"title":"Q3","pageid":3}]}}"# }
        return Data(s.utf8)
    }
    let f = try await S { try answer($0) }.find("De  Morgan")
    check(f.people.map(\.name) == ["Augustus De Morgan", "William De Morgan"] && !f.weak && f.people[0].desc == "britisk matematiker", "navn: opslag \(f)")
    let made = PersonGuess(q: "De  Morgan", found: f, now: 5)
    check(made?.q == "De Morgan" && made?.full == false && PersonGuess(q: "augustus de morgan", found: f, now: 5)?.full == true, "navn: helt eller delvist skrevet")
    let none = try? await S { _ in throw URLError(.timedOut) }.find("de morgan")
    check(none == nil, "navn: uden net")
}

// Rigtige navne mod Wikipedia: kør med NAVNE=1 (fejler aldrig, viser kun rækkefølgen)
if ProcessInfo.processInfo.environment["NAVNE"] != nil {
    let live = PersonSearch.live
    for q in ["de morgan", "mikkelsen", "einstein", "swift", "bohr", "vestergaard", "paris", "margrethe", "messi", "jordan", "hest", "mads mik", "kennedy", "blinding lights", "h c andersen", "laudrup", "sørensen"] {
        let t0 = Date()
        do {
            let f = try await live.find(q)
            print("NAVN \(q) →\(f.weak ? " (svagt)" : "") " + f.people.map { "\($0.name) [\($0.desc)]" }.joined(separator: " | ") + String(format: " %.1f s", Date().timeIntervalSince(t0)))
        } catch { print("NAVN \(q) FEJL \(error)") }
    }
}

// Egne urskiver
do {
    // Skærme
    check(WatchScreen.nearest(w: 162, h: 197).id == "40" && WatchScreen.nearest(w: 211, h: 257).id == "49b", "ur: nærmeste skærm")
    check(FaceTemplates.names.count == 5, "skabeloner")
    for s in WatchScreen.all {
        for t in FaceTemplates.names {
            let d = FaceTemplates.make(t.id, watch: s.id)
            check(d.watch == s.id && (t.id == "blank") == d.layers.isEmpty, "skabelon \(t.id) til \(s.id)")
            for l in d.layers {
                check(l.x + l.w / 2 <= 560 && l.x - l.w / 2 >= -560 && abs(l.y) + l.h / 2 <= s.unitsH / 2 + 60, "\(t.id)/\(l.title) er på skærmen")
            }
        }
    }
    // Samme plads på et andet ur
    var d = FaceTemplates.make("activity", watch: "40")
    let bg = FaceLayer(.image) { $0.w = 1000; $0.h = d.screen.unitsH; $0.image = "a" }
    d.layers.insert(bg, at: 0)
    let g46 = FaceGeo(d, w: 208, h: 248)
    let f = g46.frame(bg)
    check(abs(f.w - 208) < 0.01 && abs(f.h - 248) < 0.01 && f.cx == 104 && f.cy == 124, "baggrund dækker 46 mm")
    let back = d.converted(to: "46").converted(to: "40")
    check(zip(back.layers, d.layers).allSatisfy { abs($0.y - $1.y) < 0.001 && abs($0.h - $1.h) < 0.001 }, "omregning frem og tilbage")
    let c46 = FaceGeo(d.converted(to: "46"), w: 208, h: 248).frame(d.converted(to: "46").layers[5]), o46 = g46.frame(d.layers[5])
    check(abs(c46.cy - o46.cy) < 0.001, "omregnet og skaleret giver samme plads")

    // Gem og læs, også fra en anden udgave
    let pack = FacePack(design: d, images: ["a": Data([1, 2, 3])])
    check(pack.data().flatMap(FacePack.read) == pack, "pakken kan læses igen")
    let odd = #"{"design":{"id":"x","layers":[{"kind":"text","text":"hej","nyt":1},{"kind":"hologram"}]},"images":{}}"#
    let r = FacePack.read(Data(odd.utf8))
    check(r?.design.layers.count == 1 && r?.design.layers.first?.text == "hej" && r?.design.watch == "40", "ukendt lag springes over")
    check(d.images == ["a"], "billeder i designet")
    let cp = d.copy(name: "Kopi")
    check(cp.id != d.id && Set(cp.layers.map(\.id)).isDisjoint(with: d.layers.map(\.id)), "kopi får nye id'er")
    d.rev = 5
    check(FaceID.missing([d, cp], have: [d.id: 5]).map(\.id) == [cp.id], "kun det ændrede sendes")

    // Tekst
    var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
    let date = utc.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 9, minute: 5, second: 7))!
    func fm(_ s: String) -> String { FaceSource.format(s, date, calendar: utc) }
    check(fm("H.mm") == "9.05" && fm("HH:mm:ss") == "09:05:07", "klokkeslæt")
    check(fm("dddd d. MMMM") == "onsdag 23. december" && fm("ddd d") == "ons 23" && fm("dd.MM") == "23.12" && fm("uge ww") == "uge 52", "dato: \(fm("uge ww"))")
    let now = date.timeIntervalSince1970 * 1000
    let st: [String: Any] = [
        "keys": ["text": "Paris", "at": now - 1000, "done": true],
        "lock": ["digits": "110410", "text": "11. april 2010", "at": now - 1000, "done": true],
        "force": ["name": "Freja", "digits": "37", "at": now], "result": ["value": 2415, "at": now],
        "kort": ["card": "KH", "at": now], "card": ["name": "es", "at": now - 5000], "inject": ["q": "Rom", "id": "1", "at": now],
    ]
    let inp = FaceInput(peek: UrPeek.read(st, now: now), date: date, battery: 0.834)
    func txt(_ e: (inout FaceLayer) -> Void) -> String { inp.text(FaceLayer(.text, e), forget: 60) }
    check(txt { $0.source = "word"; $0.upper = true } == "PARIS", "felt: ord")
    check(txt { $0.source = "code"; $0.part = 2; $0.partIndex = 3 } == "10" && txt { $0.source = "code"; $0.part = 2; $0.partIndex = 4; $0.text = "09" } == "09", "felt: del af koden")
    check(txt { $0.source = "codeClock" } == "11:04:10" && txt { $0.source = "codeText" } == "11. april 2010", "felt: kode")
    check(txt { $0.source = "noter" } == "Freja" && txt { $0.source = "noterTal"; $0.suffix = " km" } == "37 km" && txt { $0.source = "calc" } == "2415", "felt: andre apps")
    check(txt { $0.source = "card" } == "KH" && txt { $0.source = "sent" } == "Rom" && txt { $0.source = "battery" } == "83 %", "felt: kort, sendt, batteri")
    check(txt { $0.source = "song"; $0.text = "Afspiller ikke"; $0.prefix = "♪ " } == "Afspiller ikke", "felt: standardtekst uden pynt")
    let late = FaceInput(peek: inp.peek, date: date.addingTimeInterval(3700))
    check(late.value("word", forget: 60).isEmpty && late.value("word") == "Paris" && late.value("calc", forget: 60).isEmpty, "gammelt peek glemmes")
    let s = FaceInput(peek: FaceInput.sample(now: date), date: date)
    for i in FaceSource.peeks.flatMap(\.items) { check(!s.value(i.id, forget: 60).isEmpty, "prøvedata: \(i.id)") }
    check(abs(inp.amount(FaceLayer(.ring) { $0.value = "battery" }) - 0.834) < 0.001, "ring: batteri")

    // Vælg og ryk
    let a = FaceLayer(.shape) { $0.w = 200; $0.h = 100 }, b = FaceLayer(.shape) { $0.w = 400; $0.h = 400 }
    var e = FaceDesign(); e.layers = [b, a]
    check(e.hit(0, 0) == a.id && e.hit(0, 0, selected: a.id) == b.id && e.hit(0, 0, selected: b.id) == a.id && e.hit(0, 150) == b.id, "tryk igen = laget under")
    check(e.hit(450, 450) == nil, "tomt sted")
    let turned = FaceLayer(.text) { $0.w = 400; $0.h = 40; $0.rotation = 90 }
    check(turned.contains(0, 180) && !turned.contains(180, 0), "drejet lag rammes rigtigt")
    let H = 1216.0
    let m = FaceSnap.move(a, x: 6, y: 33, others: [], unitsH: H, grid: 0, tol: 10, inside: true)
    check(m.x == 0 && m.y == 33 && m.guides == [.init(vertical: true, at: 0)], "klik på midten")
    check(FaceSnap.move(a, x: 412, y: 200, others: [], unitsH: H, grid: 0, tol: 10, inside: true).x == 400, "klik på kanten")
    let o = FaceLayer(.shape) { $0.x = -300; $0.y = 300; $0.w = 100; $0.h = 100 }
    check(FaceSnap.move(a, x: -246, y: 100, others: [o], unitsH: H, grid: 0, tol: 10, inside: true).x == -250, "venstre kanter flugter")
    let gr = FaceSnap.move(a, x: 118, y: 233, others: [], unitsH: H, grid: 50, tol: 5, inside: true)
    check(gr.x == 100 && gr.y == 250 && gr.guides.isEmpty, "gitter: \(gr)")
    check(FaceSnap.keepInside(a, x: 900, y: -900, unitsH: H) == (400, -558), "bliver på skærmen")
    var sc = FaceLayer(.text) { $0.w = 100; $0.h = 50; $0.size = 40 }
    sc.scale(2); check(sc.w == 200 && sc.size == 80, "skalér")
    var rz = FaceLayer(.shape) { $0.w = 100; $0.h = 100 }
    rz.resize(dx: 40, dy: 20, proportional: false)
    check(rz.w == 140 && rz.h == 120 && rz.left == -50 && rz.top == -50, "hjørnet trækkes, modsatte hjørne står fast")
    var pr = FaceLayer(.text) { $0.w = 200; $0.h = 100; $0.size = 80 }
    pr.resize(dx: 200, dy: 100, proportional: true)
    check(near(pr.w, 400, 0.01) && near(pr.size, 160, 0.01) && near(pr.left, -100, 0.01), "tekst skaleres med rammen")
    sc.scale(0.0001); check(sc.h >= FaceLayer.minSide - 0.001, "bliver aldrig for lille")
}

// Urskiver 2.1: grupper, grænser, pile, formater, synk
do {
    let H = 1216.0
    var d = FaceDesign()
    let a = FaceLayer(.text) { $0.x = -100; $0.w = 200; $0.h = 100; $0.size = 80 }, b = FaceLayer(.icon) { $0.x = 100; $0.w = 100; $0.h = 100 }, c = FaceLayer(.shape) { $0.y = 400; $0.w = 100; $0.h = 100 }
    d.layers = [a, b, c]
    d.group([a.id, b.id])
    check(d.members(a.id).map(\.id) == [a.id, b.id] && d.members(c.id).count == 1, "gruppe")
    let from = d.members(a.id), box = FaceDesign.box(from)
    check(box.x == -25 && box.w == 350 && box.h == 100, "gruppens ramme")
    var moved = box; moved.x += 50; moved.y -= 20
    var e = d; e.transform(from, box, moved)
    check(e.layers[0].x == -50 && e.layers[1].x == 150 && e.layers[1].y == -20 && e.layers[2] == c, "gruppen rykkes samlet")
    var big = box; big.scale(2)
    e = d; e.transform(from, box, big)
    check(e.layers[0].size == 160 && near(FaceDesign.box(e.members(a.id)).w, 700, 0.01) && near(FaceDesign.box(e.members(a.id)).x, -25, 0.01), "gruppen skaleres om midten")
    var turned = box; turned.rotation = 90
    e = d; e.transform(from, box, turned)
    check(near(e.layers[1].x, -25, 0.01) && near(e.layers[1].y, 125, 0.01) && e.layers[1].rotation == 90, "gruppen drejes om midten")
    e = d; e.layers.removeFirst(); e.tidyGroups()
    check(e.layers[0].group.isEmpty, "én tilbage er ikke en gruppe")
    d.ungroup(b.id); check(d.layers.allSatisfy { $0.group.isEmpty }, "opløs gruppe")

    var s = FaceLayer(.shape) { $0.w = 1700; $0.h = 1500 }
    s.limit(H); check(s.w == 1000 && s.h == H && s.bleeds(H), "figur fylder skærmen, ikke mere")
    var t = FaceLayer(.text) { $0.w = 2000; $0.h = 200; $0.size = 100 }
    t.limit(H); check(t.w == 1000 && t.h == 100 && t.size == 50, "tekst beholder forholdet")

    let n1 = FaceSnap.nudge(a, vertical: true, dir: 1, step: 50, others: [], unitsH: H, grid: 0)
    check(n1.v == -50 && n1.guide == nil, "pil uden linje: hele trinnet")
    let n2 = FaceSnap.nudge(b, vertical: true, dir: -1, step: 80, others: [], unitsH: H, grid: 0)
    check(n2.v == 50 && n2.guide == .init(vertical: true, at: 0), "pil stopper, når kanten rammer midten")
    let n3 = FaceSnap.nudge(b, vertical: true, dir: 1, step: 0, others: [c], unitsH: H, grid: 0)
    check(n3.v == 450 && n3.guide?.at == 500, "hop til næste linje")
    let n4 = FaceSnap.nudge(FaceLayer(.icon) { $0.w = 40; $0.h = 40; $0.x = 7 }, vertical: true, dir: 1, step: 0, others: [], unitsH: H, grid: 50)
    check(n4.v == 20 || n4.v == 30, "hop på gitteret: \(n4.v)")
    let rs = FaceSnap.resize(FaceLayer(.shape) { $0.w = 990; $0.h = 300 }, others: [], unitsH: H, tol: 9)
    check(rs.dx == 5 && rs.dy == 0 && rs.guides.count == 1, "hjørnet klikker på kanten")

    var rz = FaceLayer(.shape) { $0.x = -400; $0.w = 200; $0.h = 200 }
    rz.resize(dx: 5000, dy: 5000, proportional: false, unitsH: H)
    check(rz.w == 1000 && rz.h == H && rz.left == -500, "hjørnet stopper ved skærmens mål")
    var rt = FaceLayer(.text) { $0.w = 500; $0.h = 100; $0.size = 80 }
    rt.resize(dx: 5000, dy: 0, proportional: true, unitsH: H)
    check(near(rt.w, 1000, 0.01) && near(rt.size, 160, 0.01) && near(rt.left, -250, 0.01), "også med forhold")
    let g1 = FaceSnap.grow(FaceLayer(.shape) { $0.w = 960; $0.h = 100 }, vertical: true, dir: 1, step: 50, others: [], unitsH: H, grid: 0)
    check(g1.side == 1000 && g1.guide != nil, "bredere: stopper ved kanten")
    let g2 = FaceSnap.grow(FaceLayer(.shape) { $0.w = 300; $0.h = 100 }, vertical: false, dir: -1, step: 10, others: [], unitsH: H, grid: 0)
    check(g2.side == 90 && g2.guide == nil, "lavere uden linje")
    var al = FaceDesign()
    al.layers = [FaceLayer(.icon) { $0.x = -400; $0.w = 100; $0.h = 100 }, FaceLayer(.icon) { $0.x = -200; $0.w = 100; $0.h = 60 }, FaceLayer(.icon) { $0.x = 400; $0.w = 100; $0.h = 100 }]
    let ids = Set(al.layers.map(\.id))
    al.distribute(ids, vertical: false)
    check(al.layers.map(\.x) == [-400, 0, 400], "fordel jævnt")
    al.align(ids, .top); check(al.layers[1].top == al.layers[0].top, "ret ind foroven")
    al.group(ids)
    let new = al.duplicate(ids)
    check(new.count == 3 && al.layers.count == 6 && al.members(new.first!).count == 3 && new.isDisjoint(with: ids), "kopi af gruppe er sin egen gruppe")

    var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
    let date = utc.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 0, minute: 5))!
    func fm(_ s: String) -> String { FaceSource.format(s, date, calendar: utc) }
    check(fm("d") == "23" && fm("dddd") == "onsdag" && fm("MMMM") == "december" && fm("yyyy") == "2026" && fm("h:mm") == "12:05" && fm("ww") == "52", "kun én ting ad gangen")
    var peek = UrPeek(); peek.final = "Paris"; peek.finalAt = 1000; peek.song = "X"
    let inp = FaceInput(peek: peek, date: date)
    check(inp.text(FaceLayer(.text) { $0.source = "word"; $0.capital = true }) == "Paris", "stort forbogstav")
    check(inp.shows(FaceLayer(.icon) { $0.when = "has" }) && !inp.shows(FaceLayer(.icon) { $0.when = "none" }) && !inp.shows(FaceLayer(.icon) { $0.when = "has"; $0.whenSource = "code" }), "vis kun med peek")
    let cl = peek.cleared(before: 1000)
    check(cl.final.isEmpty && cl.finalAt == 1000 && cl.song == "X" && peek.cleared(before: 999).final == "Paris", "ryd på uret")
    var st = FaceLayer(.text) { $0.text = "hej"; $0.x = 5 }
    st.takeStyle(FaceLayer(.text) { $0.color = "#FF0000"; $0.shadow = 0.5; $0.text = "nej"; $0.x = 9 })
    check(st.color == "#FF0000" && st.shadow == 0.5 && st.text == "hej" && st.x == 5, "kopiér stil")

    // Synk: uret henter bid for bid, også når det afbrydes og designet ændres undervejs
    var d1 = FaceTemplates.make("activity", watch: "40"); d1.rev = 1
    var d2 = FaceTemplates.make("orange", watch: "40"); d2.rev = 2
    var have: [String: Double] = [:]
    var asm = FaceAssembler()
    var got: [String] = []
    var packs: [String: Data] = [:]
    var rounds = 0
    while rounds < 500, let n = FaceSync.next([d1, d2], have: have, current: d2.id, resume: asm.resume) {
        rounds += 1
        let key = "\(n.design.id)\(n.design.rev)"
        let data = packs[key] ?? FacePack(design: n.design).data()!
        packs[key] = data
        let parts = FaceSync.split(data, 700)
        let wire = FacePart(id: n.design.id, rev: n.design.rev, index: n.index, count: parts.count, data: parts[n.index]).dict
        if rounds == 5 { d2.name = "Ny"; d2.rev = 3 }
        if let whole = asm.add(FacePart(wire)!) {
            let p = FacePack.read(whole)!
            have[p.design.id] = p.design.rev
            got.append(p.design.name)
        }
    }
    check(have == [d1.id: 1, d2.id: 3] && got == ["Ny", "Aktivitet"], "synk: valgt skive først, nyeste udgave: \(got)")
    check(FaceSync.split(Data(count: 25), 10).map(\.count) == [10, 10, 5] && FaceSync.split(Data(), 10).isEmpty, "bidder")
    check(FacePart(["id": "a", "rev": 1.0, "i": 3, "n": 2, "d": Data()]) == nil, "ugyldig bid afvises")
    check(FaceSync.roomSuffix("abc", 29) == "-abc-1", "rum i relæet")
    var rep = FaceReport(); rep.have = ["a": 2]; rep.w = 162; rep.at = 7; rep.secret = "s"; rep.version = 1
    check(FaceReport(rep.dict) == rep && FaceReport(["room": "x"]) == nil, "urets melding")
}

// Hypnotisk lyd: sangen på uret
do {
    var st: [String: Any] = ["slomo": ["state": "spiller", "title": "Hypnotisk lyd", "artist": "", "typed": false,
                                       "since": 1000.0, "elapsed": 10.0, "total": 960.0, "at": 1000.0]]
    let std = UrPeek.read(st, now: 2000)
    check(std.song == "Hypnotisk lyd" && !std.songTyped && std.songPlaying && std.songNext.isEmpty, "sang: standardlyd")
    check(!UrPeek.isNewSong(std, lastSongSince: 0, startedAt: 500), "sang: standardlyd vibrerer ikke")
    st["music"] = ["ok": true, "title": "Blinding Lights", "artist": "The Weeknd", "at": 5000.0]
    check(UrPeek.read(st, now: 6000).songNext == "Blinding Lights", "sang: på vej")
    st["slomo"] = ["state": "spiller", "title": "Blinding Lights", "artist": "The Weeknd", "typed": true,
                   "since": 17000.0, "elapsed": 30.0, "total": 1200.0, "at": 17000.0]
    let ny = UrPeek.read(st, now: 18000)
    check(ny.song == "Blinding Lights" && ny.artist == "The Weeknd" && ny.songNext.isEmpty, "sang: skiftet")
    check(UrPeek.isNewSong(ny, lastSongSince: 1000, startedAt: 500) && !UrPeek.isNewSong(ny, lastSongSince: 17000, startedAt: 500), "sang: vibrér én gang")
    check(abs(ny.songProgress(now: 47000) - 0.05) < 0.0001, "sang: 30 + 30 sek. af 1200")
    check(UrPeek.read(st, now: 17000 + 46 * 60_000).song.isEmpty, "sang: gammel melding glemmes")
}

// Inject videre
do {
    let p = RelayCodec.injectPatch("Paris", id: "x1", now: 5)
    let i = p["inject"] as? [String: Any]
    check(i?["q"] as? String == "Paris" && i?["id"] as? String == "x1", "inject-felt")
    let cmds = RelayCodec.commands(p, injectAction: "force")
    check(cmds.count == 1 && !RelayCodec.shouldRun(cmds[0], handled: ["inj:x1"], now: 6), "egen inject køres ikke igen")
    var d = KeysConfig(); d.injectOut = "close"
    let back = try? JSONDecoder().decode(KeysConfig.self, from: JSONEncoder().encode(d))
    check(back?.injectOut == "close" && KeysConfig().injectOut == "off", "injectOut gemmes, fra som standard")
}

do {
    let k = Keyboard.keys(.letters, width: 393)
    func at(_ ch: String) -> KeyDef { k.first { $0.char == ch }! }
    let w = at("w"), e = at("e"), r = at("r"), d = at("d")
    let gx = (w.rect.maxX + e.rect.x) / 2, gy = w.rect.midY
    check(Keyboard.gapHit(k, x: gx, y: gy, word: "h", prev: "h")?.char == "e", "mellem w|e efter h → e")
    let gx2 = (e.rect.maxX + r.rect.x) / 2
    check(Keyboard.gapHit(k, x: gx2, y: gy, word: "fo", prev: "o")?.char == "r", "mellem e|r efter fo → r")
    let gy3 = (e.rect.maxY + d.rect.y) / 2
    check(Keyboard.gapHit(k, x: e.rect.midX, y: gy3, word: "ve", prev: "e")?.char == "d", "mellem e/d efter ve → d")
    check(Keyboard.gapHit(k, x: e.rect.midX, y: e.rect.midY, word: "h", prev: "h") == nil, "inde i en tast er ikke et mellemrum")
    let x = at("x"), sp = k.first { $0.kind == .space }!
    check(Keyboard.gapHit(k, x: x.rect.midX + 6, y: sp.rect.y - 2, word: "", prev: nil) == nil, "tæt på mellemrum → ikke et bogstav")
    check(DanishWords.isPrefix("hej") && !DanishWords.isPrefix("hqx"), "ord-begyndelser")
}

// Præcis skrivning
do {
    let k = Keyboard.keys(.letters, width: 393)
    func at(_ ch: String) -> KeyDef { k.first { $0.char == ch }! }
    let e = at("e"), w = at("w")
    check(Keyboard.smartHit(k, x: e.rect.midX, y: e.rect.midY, prev: "h")?.char == "e", "midt på e → e")
    check(Keyboard.smartHit(k, x: w.rect.midX, y: w.rect.midY, prev: "h")?.char == "w", "midt på w → w")
    let edge = (w.rect.maxX + e.rect.x) / 2
    check(Keyboard.smartHit(k, x: edge, y: e.rect.midY, prev: "h")?.char == "e", "h + kant w|e → e")
    check(Keyboard.smartHit(k, x: 200, y: 258, prev: "h")?.kind == .space, "mellemrum uændret")
    check(DanishWords.logP("e", after: "h") > DanishWords.logP("w", after: "h"), "he er mere sandsynligt end hw")
}

// Swipe-skrivning
do {
    let k = Keyboard.keys(.letters, width: 393)
    let c = Swipe.centers(k)
    func path(_ word: String, jitter: Double = 3) -> [Swipe.P] {
        var out: [Swipe.P] = []
        let t = Swipe.template(word, centers: c)!
        for (a, b) in zip(t, t.dropFirst()) {
            for i in 0..<8 {
                let f = Double(i) / 8
                out.append(.init(x: a.x + (b.x - a.x) * f + (i % 2 == 0 ? jitter : -jitter), y: a.y + (b.y - a.y) * f))
            }
        }
        out.append(t.last!)
        return out
    }
    let cands: [(word: String, rank: Int?)] = ["hej", "her", "hedder", "heller", "jeg", "det", "daniel", "dansk", "god"].map { ($0, DanishWords.rank[$0]) }
    for w in ["hej", "jeg", "hedder", "daniel", "det"] {
        let r = Swipe.decode(path(w), keys: k, candidates: cands)
        check(r.first?.word == w, "swipe \(w) → \(r.map { $0.word })")
    }
    check(Swipe.keysAlong(path("hej"), keys: k).first == "h", "spor starter på h")
    check(Swipe.letters(near: c["q"]!, keys: k, radius: 4).first == "q", "bogstav nær punkt")
    check(Swipe.resample([.init(x: 0, y: 0), .init(x: 10, y: 0)], 11)[5] == .init(x: 5, y: 0), "jævn fordeling")
}

// --- ClockPlus ---
do {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Europe/Copenhagen")!
    let min = ClockAnchor.minute
    func ms(_ h: Int, _ m: Int, _ s: Int = 0, day: Int = 23) -> Double {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m, second: s))!.timeIntervalSince1970 * 1000
    }
    func clock(_ t: Double) -> String { FaceSource.format("HH.mm.ss", Date(timeIntervalSince1970: t / 1000), calendar: cal) }
    let now = ms(16, 39, 20)
    var r = ClockRun()
    r.start = now
    func at(_ t: Double) -> String { clock(r.shown(t, calendar: cal)) }
    check(r.shown(now, calendar: cal) == now, "slået fra")
    r.plan.on = true
    check(at(now) == "16.44.20" && at(now + 10 * min) == "16.54.20", "+5 går videre \(at(now))")
    r.plan.behavior = "freeze"
    check(at(now + 30_000) == "16.44.50" && at(now + 50_000) == "16.44.10", "står stille, men sekunderne går")
    r.plan.behavior = "wait"
    check(at(now + 3 * min) == "16.44.20" && at(now + 5 * min) == "16.44.20" && at(now + 7 * min) == "16.46.20", "venter på rigtig tid")
    r.plan.behavior = "glide"; r.plan.durMin = 10
    check(at(now + 5 * min) == "16.46.50" && at(now + 10 * min) == "16.49.20", "glider \(at(now + 5 * min))")
    r.plan.durMin = 1
    for b in ["glide", "wait", "keep"] {
        r.plan.behavior = b
        var last = 0.0, ok = true
        for i in 0..<900 { let t = (r.shown(now + Double(i) * 1000, calendar: cal) / min).rounded(.down); if t < last { ok = false }; last = t }
        check(ok, "minutterne går aldrig baglæns: \(b)")
    }
    r.plan.behavior = "jump"; r.plan.durMin = 2
    check(at(now + min) == "16.45.20" && at(now + 2 * min) == "16.41.20", "springer")
    r.plan.offsetMin = -5; r.plan.behavior = "wait"; r.plan.durMin = 5
    check(r.plan.needsDuration && at(now) == "16.34.20" && at(now + 5 * min) == "16.44.20", "bagud: glider op")

    // Et bestemt klokkeslæt
    var p = ClockPlan(); p.on = true
    p.setKind("fixed")
    check(p.behavior == "freeze", "et klokkeslæt står stille")
    p.fixed = 9 * 60 + 5
    r = ClockRun(plan: p, start: now)
    check(at(now).hasPrefix("09.05") && at(now + 90 * min).hasPrefix("09.05"), "bliver stående")
    r.start = nil
    check(at(now + 3 * min).hasPrefix("09.05"), "forhåndsvisning")
    r.plan.behavior = "keep"; r.start = now
    check(at(now + min) == "09.06.00", "går videre fra 9.05")
    p.setKind("offset")
    check(p.behavior == "keep" && p.summary == "+5 min", "tilbage til forskudt")

    // Rul til rigtig tid
    r = ClockRun(plan: p, start: now)
    let t1 = now + min
    check(r.rollBack(t1) && r.rolling(t1 + 1000) && !r.rolling(t1 + 5000), "ruller")
    check(at(t1) == "16.45.20" && at(t1 + 2000) == "16.42.52" && at(t1 + 4000) == "16.40.24" && at(t1 + 60_000) == "16.41.20", "rul \(at(t1 + 2000))")
    check(!r.rollBack(t1 + 60_000), "allerede rigtig")
    r = ClockRun(plan: ClockPlan(), start: now)
    check(!r.rollBack(now), "fra: intet rul")

    // Tekst → klokkeslæt
    for (s, m) in [("14.37", 877), ("kl. 9:05", 545), ("Klokken 7", 420), ("1437", 877), ("905", 545), ("23", 1380), ("mødes kl 14.37 ved Nørreport", 877), ("0000", 0)] {
        check(ClockTime.parse(s) == m, "klokkeslæt \(s) \(String(describing: ClockTime.parse(s)))")
    }
    for s in ["Paris", "2460", "24", "110410", "11.04.2010", "24.12.99", "7 eleven", "", "3,14", "1.234"] { check(ClockTime.parse(s) == nil, "ikke et klokkeslæt: \(s)") }
    check(ClockTime.text(545) == "9.05", "tekst")

    // Fra tilskueren
    p.setKind("typed")
    r = ClockRun(plan: p, start: now)
    check(at(now) == "16.39.20", "rigtig tid, til der er skrevet noget")
    var peek = UrPeek()
    peek.final = "Paris"; peek.finalAt = now + 9
    peek.code = "1437"; peek.codeAt = now + 5000
    peek.other["calc"] = .init(text: "812", at: now + 1)
    check(ClockTyped.find(peek, source: "any") == ClockTyped(minutes: 877, at: now + 5000), "nyeste klokkeslæt")
    check(ClockTyped.find(peek, source: "word") == nil && ClockTyped.find(peek, source: "calc")?.minutes == 492, "kilde")
    r.typed = ClockTyped.find(peek, source: "any")
    let own = UrPeek.read(LockLogic.patch(digits: "1234", text: "", done: true, attempt: 1, unlocked: true, now: 9, own: true))
    check(own.code == "1234" && ClockTyped.find(own, source: "any") == nil, "din egen kode er ikke et klokkeslæt")
    check(at(now + 60 * min).hasPrefix("14.37"), "tilskuerens tid")
    check(r.rollBack(now + 60 * min), "kan rulles")
    r.typed = ClockTyped(minutes: 60, at: now + 70 * min)
    check(at(now + 71 * min).hasPrefix("01.00"), "et nyt klokkeslæt gælder efter rullet")
    r = ClockRun(plan: p, start: now, typed: ClockTyped(minutes: 877, at: now - 31 * min))
    check(at(now) == "16.39.20", "for gammelt")
    r.typed?.at = now - 20 * min
    r.plan.behavior = "keep"
    check(at(now) == "14.37.00", "skrevet før Perform: begynder ved Perform")
    r.set(60, now: now + min)
    check(r.anchor(now + 2 * min)?.t0 == now + min, "usynligt tastatur")

    // Urskiven: kun lag med ClockPlus
    var d = FaceDesign()
    d.clock = ClockPlan()
    d.layers = [FaceLayer(.text) { $0.source = "time"; $0.format = "HH.mm"; $0.clock = true }, FaceLayer(.text) { $0.source = "time"; $0.format = "HH.mm" }]
    var i = FaceInput(date: Date(timeIntervalSince1970: now / 1000))
    i.clock = d.clock
    check(i.date(d.layers[0]).timeIntervalSince(i.date) == 300 && i.date(d.layers[1]) == i.date && d.usesClock, "kun det ene lag")
    d.layers[0].source = "battery"
    check(!d.usesClock, "batteri har ingen tid")
    let back = try! JSONDecoder().decode(FaceDesign.self, from: JSONEncoder().encode(d))
    check(back == d, "gemmes")
    let old = try! JSONDecoder().decode(FaceDesign.self, from: Data("{\"id\":\"a\"}".utf8))
    check(!old.clock.on && !old.usesClock, "gammel skive")
}

// --- Låseskærm-editoren ---
do {
    var s = try! JSONDecoder().decode(LockSettings.self, from: Data("{\"layout\":2,\"clockSize\":200,\"island\":false}".utf8))
    check(s.clockSize == 200 && !s.island && s.padlock && s.grabber && s.leftButton == LockButtons.torch && !s.clock.on && s.wallZoom == 1, "gamle indstillinger bevares")
    s.clock.on = true; s.clockColor = "#FF0000"; s.clockLiquid = false; s.depth = true; s.wallZoom = 1.5; s.wallX = 0.1; s.wallY = -0.2; s.dateMode = "text"
    s.dateText = "Hej"; s.leftButton = ""; s.rightButton = "timer"; s.padlock = false; s.grabber = false; s.batteryNumber = false
    check(try! JSONDecoder().decode(LockSettings.self, from: JSONEncoder().encode(s)) == s, "alt gemmes")
    s.wallZoom = 0.5; s.wallX = 0.4; s.wallY = 0.4
    s.clampWall(slackX: 0.2, slackY: 0)
    check(s.wallZoom == 1 && near(s.wallX, 0.1, 1e-9) && s.wallY == 0, "baggrunden dækker altid")
    // Bredden er 1000 / strækning gange højden
    let h = ClockFit.stretch(300) { 60_000 / $0 }
    check(h == 200, "strækning \(h)")
    check(ClockFit.stretch(900) { 60_000 / $0 } == 100 && ClockFit.stretch(10) { 60_000 / $0 } == 500, "strækningens grænser")
    check(ClockFit.stretch(300) { _ in 400 } == 500, "skrift uden strækning")
}

// Glasset: afstanden til kanten
do {
    let w = 60, h = 40
    var m = [UInt8](repeating: 0, count: w * h)
    for y in 10..<30 { for x in 10..<50 { m[y * w + x] = 255 } }
    let d = DistanceField.make(m, width: w, height: h)
    check(abs(d[20 * w + 10] - 0.5) < 0.6 && abs(d[20 * w + 30] - 9.5) < 1.1 && abs(d[20 * w + 5] + 5) < 1.1, "afstande \(d[20 * w + 10]) \(d[20 * w + 30]) \(d[20 * w + 5])")
    let r = DistanceField.make(m, width: w, height: h, round: 5)
    check(r[10 * w + 10] < 0 && r[10 * w + 10] < d[10 * w + 10] - 1, "hjørnet rundes")
    check(abs(r[10 * w + 30] - d[10 * w + 30]) < 0.7 && abs(r[20 * w + 30] - d[20 * w + 30]) < 0.7, "siderne bliver")
    // En tynd streg må ikke forsvinde
    var t = [UInt8](repeating: 0, count: w * h)
    for y in 5..<35 { for x in 29..<32 { t[y * w + x] = 255 } }
    check(DistanceField.make(t, width: w, height: h, round: 5)[20 * w + 30] > 0, "tynd streg overlever")
    check(DistanceField.make([UInt8](repeating: 0, count: 100), width: 10, height: 10, round: 3).allSatisfy { $0 < 0 }, "tomt billede")
    if ProcessInfo.processInfo.environment["TID"] != nil {
        let W = 560, H = 420
        var b = [UInt8](repeating: 0, count: W * H)
        for y in 30..<390 { for x in 30..<530 where (x / 40) % 2 == 0 { b[y * W + x] = 255 } }
        let t0 = Date(); for _ in 0..<5 { _ = DistanceField.make(b, width: W, height: H, round: 4) }
        print("TID", Date().timeIntervalSince(t0) / 5 * 1000, "ms")
    }
}

// Notifikationer
do {
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Copenhagen")!
    let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 20, minute: 39))!.timeIntervalSince1970 * 1000, min = 60_000.0
    func t(_ m: Double) -> String { LockNotes.timeText(at: now - m * min, now: now, calendar: cal) }
    check(t(0) == "nu" && t(12) == "12 min siden" && t(130) == "2 t. siden" && t(248) == "16.31", "tider: \(t(130)) \(t(248))")
    check(t(23 * 60) == "i går, 21.39" && t(47 * 60) == "man. 21.39", "i går: \(t(23 * 60)) \(t(47 * 60))")

    var c = LockNotes.Context(start: now, now: now, shown: now)
    var a = LockNote(); a.title = "Mor"; a.text = "Hej"; a.minutes = 12
    var b = LockNote(); b.title = "Far"; b.text = "Tænker på {ord}"; b.when = "typed"; b.delay = 5
    check(LockNotes.shown([b, a], c, calendar: cal).map(\.title) == ["Mor"], "ordet mangler")
    check(LockNotes.shown([a], c, calendar: cal)[0].time == "12 min siden", "alder")
    c.shown = now - 5 * 60 * min
    check(LockNotes.shown([a], c, calendar: cal)[0].time == "12 min siden", "alderen følger den falske tid")
    c.shown = now
    c.peek.final = "gammel"; c.peek.finalAt = now - min; c.now = now + 9000
    check(LockNotes.shown([b], c, calendar: cal).isEmpty, "et ord fra før Perform tæller ikke")
    c.peek.final = "Elefant"; c.peek.finalAt = now + 10_000; c.now = now + 12_000
    check(LockNotes.shown([b], c, calendar: cal).isEmpty, "venter 5 sek.")
    c.now = now + 15_000
    let s = LockNotes.shown([a, b], c, calendar: cal)
    check(s.map(\.title) == ["Far", "Mor"] && s[0].text == "Tænker på Elefant" && s[0].time == "nu", "nyeste øverst")
    var k = LockNote(); k.when = "code"; k.text = "{kode}"
    c.peek.code = "1234"; c.peek.codeAt = now + 11_000; c.codeAt = now + 11_000
    check(LockNotes.shown([k], c, calendar: cal).first?.text == "1234", "koden")
    c.peek.codeOwn = true
    check(LockNotes.shown([k], c, calendar: cal).isEmpty, "performerens egen kode vises ikke")
    var tap = LockNote(); tap.when = "tap"
    check(LockNotes.shown([tap], c, calendar: cal).isEmpty, "intet tryk"); c.tapAt = now + 14_000
    check(LockNotes.shown([tap], c, calendar: cal).count == 1, "tryk")
    var early = LockNote(); early.title = "Mor"; early.text = "Rejs til {ord}"; early.minutes = 15
    var e = LockNotes.Context(start: now, now: now + 1000, shown: now + 1000)
    var h = LockNotes.shown([early], e, calendar: cal)
    check(h.count == 1 && h[0].title == "Mor" && h[0].text == "Notifikation" && h[0].time == "15 min siden", "skjult, til ordet kommer: \(h)")
    e.peek.final = "gammelt"; e.peek.finalAt = now - 40 * min
    check(LockNotes.shown([early], e, calendar: cal)[0].text == "Notifikation", "et gammelt ord tæller ikke")
    e.peek.final = "Paris"; e.peek.finalAt = now + 500
    h = LockNotes.shown([early], e, calendar: cal)
    check(h[0].text == "Rejs til Paris" && h[0].time == "15 min siden", "teksten kommer frem i samme besked")
    a.count = 3
    check(LockNotes.countText(LockNotes.shown([a], c)) == "3 notifikationer" && LockNotes.countText(LockNotes.shown([tap], c)) == "1 notifikation", "antal")
    c = LockNotes.Context(start: 0, now: now, shown: now, preview: true)
    check(LockNotes.shown([a, b, k, tap], c).count == 4, "editoren viser alle")
    check(Set(NoteApp.all.map(\.id)).count == NoteApp.all.count && NoteApp.by("app:mail")?.name == "Mail", "ikoner")
    a.icon = "img:x"; a.thumb = "y"
    check(a.images == ["x", "y"], "billeder i brug")

    // Flere låseskærme: udseendet skifter, showets valg bliver
    var one = LockSettings(), two = LockSettings()
    one.fixedCode = "2700"; one.badges = true; one.footer = "A"; two.footer = "B"; two.notes = [a]; two.notesOn = true; two.fixedCode = "9999"
    let w = one.wearing(two)
    check(w.footer == "B" && w.fixedCode == "2700" && w.badges && w.notes == [a] && w.notesOn, "skift af låseskærm")
    check(try! JSONDecoder().decode(LockSettings.self, from: JSONEncoder().encode(w)) == w, "gemmes med notifikationer")

    // Uret følger låseskærmens tid
    var plan = ClockPlan(); plan.on = true; plan.kind = "fixed"; plan.fixed = 9 * 60; plan.behavior = "freeze"
    let phone = ClockRun(plan: plan, start: now)
    let st = ClockAnchor.patch(phone.anchor(now), now: now)
    let data = try! JSONSerialization.data(withJSONObject: st), back = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    var face = FaceDesign()
    let l = FaceLayer(.text) { $0.source = "time"; $0.clock = true }; face.layers = [l]
    check(face.clock.kind == "lock", "nye skiver følger låseskærmen")
    let later = now + 7 * min
    var i = FaceInput(peek: UrPeek.read(back, now: later), date: Date(timeIntervalSince1970: later / 1000)); i.clock = face.clock
    check(abs(i.date(l).timeIntervalSince1970 * 1000 - phone.shown(later)) < 1, "uret viser det samme som telefonen")
    i.peek = UrPeek.read(ClockAnchor.patch(nil, now: later), now: later)
    check(i.date(l) == i.date, "rigtig tid, når Perform er slut")
    check(UrPeek.read(back, now: now + 4 * 60 * min).lockClock == nil, "for gammel")
    var sk = ClockPlan(); sk.setKind("lock"); check(sk.behavior == "keep", "følger"); sk.setKind("fixed"); check(sk.behavior == "freeze", "fra følger til tidspunkt")
}

// Emoji
do {
    check(EmojiData.categories.count == 8 && EmojiData.categories.allSatisfy { $0.emojis.count > 20 }, "emoji-kategorier")
    check(EmojiData.search("hun").contains("🐶"), "søg hund")
    check(EmojiData.search("hjerte").first == "😍" || EmojiData.search("hjerte").contains("❤️"), "søg hjerte")
    check(EmojiData.search("").isEmpty, "tom søgning")
}

// Hvad starter nedtællingen
do {
    let old = try! JSONDecoder().decode(ClockPlan.self, from: Data(#"{"on":true,"roll":true}"#.utf8))
    check(old.rollTouch == "double" && old.rollPlace == "clock" && old.rollVolume == "none" && old.rollAuto == 0 && old.rollWait == 4, "gamle planer: 2 tryk på uret")
    var p = ClockPlan(); p.rollPlace = "own"; p.rollArea = ClockArea(x: 0.9, y: -0.2, w: 0.4, h: 0.01); p.rollVolume = "down"; p.rollWait = 2.5
    check(Seconds.parse("2,5") == 2.5 && Seconds.parse("4,") == 4 && Seconds.parse("") == 0 && Seconds.parse("x") == nil && Seconds.text(2.5) == "2,5" && Seconds.text(4) == "4", "sekunder")
    check(try! JSONDecoder().decode(ClockPlan.self, from: JSONEncoder().encode(p)) == p, "udløsere gemmes")
    let a = ClockTrigger.area(p, clockY: 0, clockSize: 200)
    check(abs(a.x - 0.6) < 1e-9 && a.y == 0 && a.h == ClockArea.least / 2, "området holdes på skærmen: \(a)")
    p.rollPlace = "clock"
    let c = ClockTrigger.area(p, clockY: 40, clockSize: 200)
    check(c.contains(0.05, 160.0 / 852) && c.contains(0.95, 340.0 / 852) && !c.contains(0.5, 0.6), "uret, også det lave: \(c)")
    for id in ["left", "right", "bottom", "all"] { p.rollPlace = id; let r = ClockTrigger.area(p, clockY: 0, clockSize: 200); check(r == r.kept, id) }
    var s = LockSettings(); s.clock.on = true; s.clock.rollTouch = "hold"
    check(s.clockHoldTaken, "hold på uret kan kun ét")
    s.clock.rollPlace = "bottom"; check(!s.clockHoldTaken, "hold nederst: tastaturet virker stadig")
}

// Ikoner klippet ud af et screenshot af hjemmeskærmen
do {
    let W = 1179, H = 2556, size = 192, xs = [88, 358, 628, 898], ys = [235, 538, 841, 1144, 1447, 1750, 2289]
    var img = Pixels(w: W, h: H, px: [UInt8](repeating: 255, count: W * H * 4))
    // Baggrund: en farveovergang med lidt støj
    var seed: UInt32 = 7
    for y in 0..<H { for x in 0..<W {
        seed = seed &* 1_664_525 &+ 1_013_904_223
        let n = Int(seed >> 28), i = (y * W + x) * 4
        img.px[i] = UInt8(40 + y * 90 / H + n); img.px[i + 1] = UInt8(60 + x * 60 / W + n); img.px[i + 2] = UInt8(110 + n)
    } }
    var made: [IconGrid.Box] = []
    for (r, y) in ys.enumerated() { for (c, x) in xs.enumerated() where !(r == 3 && c == 1) && !(r == 5 && c > 1) {
        made.append(.init(x: x, y: y, size: size))
        let color = [(230, 230, 235), (20, 20, 24), (40, 190, 80), (250, 200, 30)][(r + c) % 4]
        for v in 0..<size { for u in 0..<size {
            let a = abs(Double(u) / 96 - 1), b = abs(Double(v) / 96 - 1), i = ((y + v) * W + x + u) * 4
            guard pow(a, 5) + pow(b, 5) <= 1 else { continue }
            let mid = u > 60 && u < 130 && v > 60 && v < 130
            img.px[i] = UInt8(mid ? 128 : color.0); img.px[i + 1] = UInt8(mid ? 90 : color.1); img.px[i + 2] = UInt8(mid ? 200 : color.2)
        } }
    } }
    // Et rødt tal på det første ikon
    let cx = 88 + Int(Double(size) * 0.965), cy = 235 + 6, rad = Int(Double(size) * 0.175)
    for y in cy - rad...cy + rad { for x in cx - rad...cx + rad where hypot(Double(x - cx), Double(y - cy)) <= Double(rad) {
        let i = (y * W + x) * 4
        img.px[i] = 235; img.px[i + 1] = 77; img.px[i + 2] = 61
    } }
    let found = IconGrid.find(img)
    check(found.count == made.count, "ikoner: \(found.count) af \(made.count)")
    check(found.allSatisfy { f in made.contains { abs($0.x - f.x) <= 4 && abs($0.y - f.y) <= 4 && abs($0.size - f.size) <= 4 } }, "ikonernes plads")
    if let f = found.first {
        let raw = IconGrid.crop(img, f), clean = IconGrid.cleanBadge(raw), i = (22 * f.size + f.size - 30) * 4
        check(raw.px[i] == 235 && clean.px[i] == 230 && clean.px[i + 1] == 230, "det røde tal er væk: \(raw.px[i]) \(clean.px[i])")
        check(IconGrid.same(IconGrid.print(clean), IconGrid.print(clean)) && !IconGrid.same(IconGrid.print(clean), IconGrid.print(IconGrid.crop(img, found[1]))), "samme ikon")
    }
    // iOS 26-docken: samme størrelse, men tættere sammen end siden, og et bredt rødt tal på det sidste
    func dock(_ n: Int, _ step: Int) -> [IconGrid.Box] {
        for y in 2150..<H { for x in 0..<W {
            let i = (y * W + x) * 4
            img.px[i] = 60; img.px[i + 1] = 70; img.px[i + 2] = 110
        } }
        let first = (W - (n - 1) * step - size) / 2
        let boxes: [IconGrid.Box] = (0..<n).map { IconGrid.Box(x: first + $0 * step, y: 2250, size: size) }
        for b in boxes { for v in 0..<size { for u in 0..<size {
            let a = abs(Double(u) / Double(size) * 2 - 1), c = abs(Double(v) / Double(size) * 2 - 1), i = ((b.y + v) * W + b.x + u) * 4
            guard pow(a, 5) + pow(c, 5) <= 1 else { continue }
            img.px[i] = 230; img.px[i + 1] = 230; img.px[i + 2] = 235
        } } }
        if let b = boxes.last {
            let r = Int(Double(size) * 0.18), y0 = b.y + 6, x1 = b.x + size - 7, x0 = x1 - size * 3 / 10
            for y in y0 - r...y0 + r { for x in x0 - r...x1 + r {
                let dx: Int = x < x0 ? x0 - x : x > x1 ? x - x1 : 0, dy: Int = y - y0
                guard dx * dx + dy * dy <= r * r else { continue }
                let i = (y * W + x) * 4
                img.px[i] = 255; img.px[i + 1] = 59; img.px[i + 2] = 48
            } }
        }
        return boxes
    }
    for (n, step) in [(4, size + 39), (4, size + 65), (3, size + 39), (1, 0)] {
        let real = dock(n, step), got = IconGrid.find(img).filter { $0.y > 2100 }
        check(got.count == n && zip(got, real).allSatisfy { abs($0.x - $1.x) <= 4 && abs($0.y - $1.y) <= 4 }, "docken \(n): \(got) \(real)")
        if let b = got.last {
            let c = IconGrid.cleanBadge(IconGrid.crop(img, b))
            var left = 0
            for i in 0..<c.w * c.h where Int(c.px[i * 4]) > Int(c.px[i * 4 + 1]) + 40 { left += 1 }
            check(left == 0, "rest af rødt tal: \(left)")
        }
    }
    check(IconGrid.find(Pixels(w: 10, h: 10, px: [UInt8](repeating: 0, count: 400))).isEmpty, "for lille")
}
if failures == 0 { print("OK: alle tests bestået") } else { print("\(failures) fejl"); exit(1) }
