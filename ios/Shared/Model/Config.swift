import Foundation

/// Alle indstillinger. Deles mellem app og tastatur (App Group, synk-kode eller tastaturets egen menu).
/// Nye felter: tilføj med standardværdi i `init(from:)`, så gamle gemte data stadig kan læses.
struct KeysConfig: Codable, Equatable {
    var relay = "https://relay-production-03f5.up.railway.app"
    var room = KeysConfig.defaultRoom
    var peek = true                 // send det skrevne til relæet
    var peekOnClose = true          // send som "færdig" når tastaturet lukkes
    var forceWords: [String] = ["Elefant", "Hjerter dame", "Paris"]
    var forceIndex = 0
    var liveForce = ""              // sendt live via relæet: går forud for listen
    var forceArmed = false
    var forceOneShot = true         // slå force fra, når ordet er skrevet
    var forceSpace = true           // mellemrumstasten tæller også som et tryk
    var ghostText = "Jeg tænker på et kort"
    var ghostSpeed = 1.0
    var shortcutName = ""
    var shortcutOnReturn = false    // kør genvejen med teksten, når der trykkes retur
    var injectAction = "force"      // force | ghost | insert | ignore
    var injectOut = "off"           // send tilskuerens færdige ord til Fake Google: off | return | close (retur eller luk)
    var popups = true
    var haptics = true
    var clicks = true
    var showLang = true             // "DA" på mellemrumstasten
    var autocorrect = true
    var predictions = true
    var solidBackground = false     // false = systemets baggrund (anbefalet)
    var topTrim = 16.0              // iOS 26 lægger ~16 pt luft over tredjepartstastaturer; vi trækker den fra
    var cursorPeek = false          // send linjen/ordet ved markøren (note-liste)
    var cursorWord = false          // false = hele linjen, true = kun ordet
    var gestures: [String: String] = Dictionary(uniqueKeysWithValues: GestureAction.defaults.map { ($0.key.rawValue, $0.value.rawValue) })
    var notify = false              // send færdig tekst som push-notifikation (ntfy)
    var ntfyServer = "https://ntfy.sh"
    var ntfyTopic = ""              // hemmeligt emne; appen laver et tilfældigt ved første start
    var notifyTitle = ""            // tom = ingen titel (diskret)
    var signalHaptics = true        // hemmelige vibrationer (1 tik = til, 2 = fra) ved greb og modtaget force
    var peekHaptics = true          // vibration når et peek sendes (retur) og modtages (app + ntfy på uret)
    var swipeTyping = true          // swipe hen over bogstaverne for at skrive et ord (som iOS)
    var fastTyping = true           // skriv bogstavet, når fingeren rammer (hurtigst); fra = ved slip
    var smartTouch = true           // tryk på kanten mellem to taster vælger det mest sandsynlige bogstav
    var letterSlots: [LetterSlot] = [LetterSlot(pos: 3, letter: "K"), LetterSlot(pos: 7, letter: "A")]
    var lettersArmed = false        // bogstav-rutinen er klar
    var lettersSpaces = false       // mellemrum tæller med som en plads
    var lettersOneShot = true       // slå rutinen fra, når sidste bogstav er skrevet
    var lettersMode = "acrostic"    // "acrostic" = ordet lodret, ét bogstav pr. linje · "slots" = faste pladser
    var acroPos = 3                 // akrostikon: pladsen i hver linje (tilskuerens tal)
    var acroSkipFirst = true        // akrostikon: første linje er din demo
    var rev: Double = 0             // ms; den nyeste kopi vinder

    init() {}

    var forceWord: String {
        let live = liveForce.trimmingCharacters(in: .whitespacesAndNewlines)
        if !live.isEmpty { return live }
        let list = forceWords.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !list.isEmpty else { return "" }
        return list[max(0, min(forceIndex, list.count - 1))]
    }

    /// Bogstav-rutinen som opslag: plads (1, 2, 3 …) → bogstav. Tomme og ugyldige pladser springes over.
    var letterMap: [Int: String] {
        var m: [Int: String] = [:]
        for s in letterSlots where s.pos > 0 {
            let l = s.letter.trimmingCharacters(in: .whitespaces)
            if let f = l.first { m[s.pos] = String(f) }
        }
        return m
    }

    var acrostic: Bool { lettersMode != "slots" }

    func action(for g: BarGesture) -> GestureAction {
        GestureAction(rawValue: gestures[g.rawValue] ?? "") ?? GestureAction.defaults[g] ?? .none
    }

    /// Den fulde adresse, tastaturet sender til (vises i appen og i tastaturets info-menu)
    var endpoint: String {
        var r = relay.trimmingCharacters(in: .whitespaces)
        while r.hasSuffix("/") { r.removeLast() }
        return r + "/r/" + (hasRoom ? roomClean : "<rum>")
    }

    var topicClean: String { Self.clean(ntfyTopic) }
    var hasTopic: Bool { topicClean.count >= 6 }

    /// Adressen til push-notifikationen: POST teksten som body. Titel og prioritet i query (understøtter æøå).
    var notifyURL: String? {
        guard hasTopic else { return nil }
        var r = ntfyServer.trimmingCharacters(in: .whitespaces)
        while r.hasSuffix("/") { r.removeLast() }
        guard r.hasPrefix("https://") || r.hasPrefix("http://") else { return nil }
        // ntfy: 4 = vibrerer på telefon 2/uret, 2 = lydløs (når "Vibration ved peek" er slået fra)
        var q = peekHaptics ? "?priority=4" : "?priority=2"
        let t = notifyTitle.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty, let e = t.addingPercentEncoding(withAllowedCharacters: .alphanumerics) { q += "&title=" + e }
        return r + "/" + topicClean + q
    }

    /// Standardrummet ("keys", ejerens rum til alle SecretKeys-tricks). Bruges, når intet (gyldigt) rum er valgt,
    /// så tastaturet altid har et rum, også uden App Group og synk-kode.
    static let defaultRoom = "keys"

    /// Det rum, der faktisk bruges: det rensede navn, eller standardrummet hvis det er tomt/for kort.
    static func roomOrDefault(_ s: String) -> String {
        let c = clean(s)
        return c.count >= 3 ? c : defaultRoom
    }

    var roomClean: String { Self.roomOrDefault(room) }
    var hasRoom: Bool { true }      // der er altid et rum (standardrummet)

    static func clean(_ s: String) -> String {
        String(s.lowercased().filter { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "-" }.prefix(40))
    }

    // MARK: Synk-kode: "SK1:" + base64url(JSON). Indsættes i et tekstfelt, som tastaturet læser.
    static let syncPrefix = "SK1:"

    var syncCode: String {
        guard let d = try? JSONEncoder().encode(self) else { return Self.syncPrefix }
        let b = d.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return Self.syncPrefix + b
    }

    /// Finder og læser en synk-kode et sted i en tekst
    static func fromSyncText(_ text: String) -> KeysConfig? {
        guard let r = text.range(of: syncPrefix) else { return nil }
        let tail = text[r.upperBound...].prefix { !$0.isWhitespace }
        var b = tail.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let d = Data(base64Encoded: b) else { return nil }
        return try? JSONDecoder().decode(KeysConfig.self, from: d)
    }

    // MARK: Codable med standardværdier for manglende felter
    private enum K: String, CodingKey {
        case relay, room, peek, peekOnClose, forceWords, forceIndex, liveForce, forceArmed, forceOneShot, forceSpace
        case ghostText, ghostSpeed, shortcutName, shortcutOnReturn, injectAction, injectOut
        case popups, haptics, clicks, showLang, autocorrect, predictions, solidBackground, rev
        case topTrim, cursorPeek, cursorWord, gestures
        case notify, ntfyServer, ntfyTopic, notifyTitle
        case signalHaptics, peekHaptics, fastTyping, swipeTyping, smartTouch, letterSlots, lettersArmed, lettersSpaces, lettersOneShot
        case lettersMode, acroPos, acroSkipFirst
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        let d = KeysConfig()
        func v<T: Decodable>(_ k: K, _ def: T) -> T { ((try? c.decodeIfPresent(T.self, forKey: k)) ?? nil) ?? def }
        relay = v(.relay, d.relay); room = v(.room, d.room); peek = v(.peek, d.peek)
        peekOnClose = v(.peekOnClose, d.peekOnClose); forceWords = v(.forceWords, d.forceWords)
        forceIndex = v(.forceIndex, d.forceIndex); liveForce = v(.liveForce, d.liveForce)
        forceArmed = v(.forceArmed, d.forceArmed); forceOneShot = v(.forceOneShot, d.forceOneShot)
        forceSpace = v(.forceSpace, d.forceSpace); ghostText = v(.ghostText, d.ghostText)
        ghostSpeed = v(.ghostSpeed, d.ghostSpeed); shortcutName = v(.shortcutName, d.shortcutName)
        shortcutOnReturn = v(.shortcutOnReturn, d.shortcutOnReturn); injectAction = v(.injectAction, d.injectAction); injectOut = v(.injectOut, d.injectOut)
        popups = v(.popups, d.popups); haptics = v(.haptics, d.haptics); clicks = v(.clicks, d.clicks)
        showLang = v(.showLang, d.showLang); autocorrect = v(.autocorrect, d.autocorrect)
        predictions = v(.predictions, d.predictions); solidBackground = v(.solidBackground, d.solidBackground)
        rev = v(.rev, d.rev)
        topTrim = v(.topTrim, d.topTrim); cursorPeek = v(.cursorPeek, d.cursorPeek)
        cursorWord = v(.cursorWord, d.cursorWord); gestures = v(.gestures, d.gestures)
        notify = v(.notify, d.notify); ntfyServer = v(.ntfyServer, d.ntfyServer)
        ntfyTopic = v(.ntfyTopic, d.ntfyTopic); notifyTitle = v(.notifyTitle, d.notifyTitle)
        signalHaptics = v(.signalHaptics, d.signalHaptics); peekHaptics = v(.peekHaptics, d.peekHaptics); fastTyping = v(.fastTyping, d.fastTyping); swipeTyping = v(.swipeTyping, d.swipeTyping)
        smartTouch = v(.smartTouch, d.smartTouch); letterSlots = v(.letterSlots, d.letterSlots)
        lettersArmed = v(.lettersArmed, d.lettersArmed); lettersSpaces = v(.lettersSpaces, d.lettersSpaces)
        lettersOneShot = v(.lettersOneShot, d.lettersOneShot)
        lettersMode = v(.lettersMode, d.lettersMode); acroPos = v(.acroPos, d.acroPos)
        acroSkipFirst = v(.acroSkipFirst, d.acroSkipFirst)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: K.self)
        try c.encode(relay, forKey: .relay); try c.encode(room, forKey: .room); try c.encode(peek, forKey: .peek)
        try c.encode(peekOnClose, forKey: .peekOnClose); try c.encode(forceWords, forKey: .forceWords)
        try c.encode(forceIndex, forKey: .forceIndex); try c.encode(liveForce, forKey: .liveForce)
        try c.encode(forceArmed, forKey: .forceArmed); try c.encode(forceOneShot, forKey: .forceOneShot)
        try c.encode(forceSpace, forKey: .forceSpace); try c.encode(ghostText, forKey: .ghostText)
        try c.encode(ghostSpeed, forKey: .ghostSpeed); try c.encode(shortcutName, forKey: .shortcutName)
        try c.encode(shortcutOnReturn, forKey: .shortcutOnReturn); try c.encode(injectAction, forKey: .injectAction); try c.encode(injectOut, forKey: .injectOut)
        try c.encode(popups, forKey: .popups); try c.encode(haptics, forKey: .haptics); try c.encode(clicks, forKey: .clicks)
        try c.encode(showLang, forKey: .showLang); try c.encode(autocorrect, forKey: .autocorrect)
        try c.encode(predictions, forKey: .predictions); try c.encode(solidBackground, forKey: .solidBackground)
        try c.encode(rev, forKey: .rev)
        try c.encode(topTrim, forKey: .topTrim); try c.encode(cursorPeek, forKey: .cursorPeek)
        try c.encode(cursorWord, forKey: .cursorWord); try c.encode(gestures, forKey: .gestures)
        try c.encode(notify, forKey: .notify); try c.encode(ntfyServer, forKey: .ntfyServer)
        try c.encode(ntfyTopic, forKey: .ntfyTopic); try c.encode(notifyTitle, forKey: .notifyTitle)
        try c.encode(signalHaptics, forKey: .signalHaptics); try c.encode(peekHaptics, forKey: .peekHaptics); try c.encode(fastTyping, forKey: .fastTyping); try c.encode(swipeTyping, forKey: .swipeTyping)
        try c.encode(smartTouch, forKey: .smartTouch); try c.encode(letterSlots, forKey: .letterSlots)
        try c.encode(lettersArmed, forKey: .lettersArmed); try c.encode(lettersSpaces, forKey: .lettersSpaces)
        try c.encode(lettersOneShot, forKey: .lettersOneShot)
        try c.encode(lettersMode, forKey: .lettersMode); try c.encode(acroPos, forKey: .acroPos)
        try c.encode(acroSkipFirst, forKey: .acroSkipFirst)
    }
}

/// Én plads i bogstav-rutinen: på plads `pos` (1 = første tegn) skrives `letter` i stedet for det tastede.
struct LetterSlot: Codable, Equatable, Identifiable {
    var id = UUID()
    var pos: Int
    var letter: String

    init(pos: Int, letter: String) { self.pos = pos; self.letter = letter }

    private enum K: String, CodingKey { case pos, letter }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        pos = (try? c.decode(Int.self, forKey: .pos)) ?? 1
        letter = (try? c.decode(String.self, forKey: .letter)) ?? ""
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: K.self)
        try c.encode(pos, forKey: .pos); try c.encode(letter, forKey: .letter)
    }
    static func == (a: LetterSlot, b: LetterSlot) -> Bool { a.pos == b.pos && a.letter == b.letter }
}
