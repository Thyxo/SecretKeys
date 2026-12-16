import UIKit

/// SecretKeys-tastaturet. Ligner det danske iOS 26-tastatur og har skjulte funktioner:
///  • Peek: det skrevne sendes live til relæet (Peek-appen / SecretKeys-appen på en anden telefon).
///  • Markør-peek: linjen/ordet, som markøren står i (fx i en note-liste), sendes.
///  • Force: hvert tastetryk skriver næste bogstav i force-ordet.
///  • Bogstav-rutine: på bestemte pladser (fx 3. og 7. tegn) skrives et forudvalgt bogstav.
///  • Spøgelse: tastaturet skriver selv en tekst med lysende taster.
///  • Genvej: kør en iOS-genvej (evt. med det skrevne som input).
///
/// Hemmelig styring sker KUN på forslagsbjælken (swipe ned på et af de tre ord, eller hen over bjælken).
/// Hvad hvert greb gør, vælges i appen (`KeysConfig.gestures`). Standard:
///  ↓ 1. ord = force til/fra · ↓ 2. ord = værktøjslinje · ↓ 3. ord = spøgelse · → = næste force-ord · ← = panik
final class KeyboardViewController: UIInputViewController, KeyboardViewDelegate {
    private var cfg = KeysConfig()
    private let bg = UIView()
    private let bar = SuggestionBar()
    private let keys = KeyboardView()
    private let info = InfoPanel()
    private let emoji = EmojiPanel()
    private var heightC: NSLayoutConstraint?

    private let relay = KeysRelay()
    private var relayStatus: KeysRelay.Status = .off
    private var relayKey = ""

    private var force: ForceEngine?
    /// Bogstav-rutinen: faste pladser (`letters`) eller akrostikon (`acro`). Nulstilles `letters`, nulstilles begge.
    private var letters: LetterEngine? { didSet { if letters == nil { acro = nil } } }
    private var acro: AcrosticEngine?
    private enum EmojiMode { case off, grid, search }
    private var emojiMode: EmojiMode = .off
    /// Det sidste ord skrevet med swipe (og alternativerne), så slet fjerner hele ordet og bjælken kan bytte det
    private var swipeWord: String?
    private var swipeAlts: [String] = []
    private var lexicon: [String] = []
    private var realTyped = ""
    private var shift: ShiftState = .off { didSet { if shift != oldValue { keys.shift = shift } } }
    private var lastShiftTap: Date?
    private var lastSpace: Date?
    private var holdTimer: Timer?
    private var holdFired = false
    private var repeatTimer: Timer?
    private var lastDx: CGFloat = 0
    private var trackpadLast: CGFloat = 0
    private var ghostSteps: [Ghost.Step] = []
    private var ghostTimer: Timer?
    private var peekWork: DispatchWorkItem?
    private var suggestWork: DispatchWorkItem?
    private var cursorWork: DispatchWorkItem?
    private var lastPeek = ""
    private var lastDone = ""
    private var lastInject = ""
    private var lastKeyAt = Date.distantPast
    /// Tekst som appen selv har skrevet i feltet (tilskueren valgte et af appens forslag i stedet for at trykke retur)
    private var hostText = ""
    private var lastCursor = ""
    private var lastSent = ""
    private var lastImportRev: Double = -1
    private var undelayedWindow: UIWindow?
    /// Plads over viewet i vores eget vindue (0 = iOS' kant ligger uden for os, og vi kan ikke tegne i den)
    private var drawableAbove: CGFloat = 0
    private var styledDark: Bool?

    private enum EditTarget { case forceWord, room }
    private var editTarget: EditTarget?
    private var editBuffer = ""

    private let checker = UITextChecker()
    private lazy var lang: String = UITextChecker.availableLanguages.first(where: { $0.hasPrefix("da") }) ?? "da_DK"
    private var candidate: String?
    private let impact = UIImpactFeedbackGenerator(style: .light)
    private let signalImpact = UIImpactFeedbackGenerator(style: .rigid)

    private var proxy: UITextDocumentProxy { textDocumentProxy }
    private var before: String { proxy.documentContextBeforeInput ?? "" }
    private var after: String { proxy.documentContextAfterInput ?? "" }
    private var fullText: String { Practice.strip(before + (proxy.selectedText ?? "") + after) }
    /// Øvetilstand: kun i appens øvefelt (usynlig markør i teksten). Viser hvad tastaturet genkender.
    private var practicing: Bool { Practice.active(before + after) }
    private var canNetwork: Bool { hasFullAccess && cfg.hasRoom }
    private var forcing: Bool { cfg.forceArmed && force.map { !$0.isDone } == true }
    private var lettering: Bool {
        cfg.lettersArmed && (letters.map { !$0.isDone } == true || acro.map { !$0.isDone } == true)
    }
    private var extra: CGFloat { emojiMode == .off ? 0 : EmojiPanel.extra }
    private var trim: CGFloat { CGFloat(max(0, min(30, cfg.topTrim))) }

    private var autoCap: TextRules.AutoCap {
        switch proxy.autocapitalizationType {
        case .some(UITextAutocapitalizationType.none): return .none
        case .some(.words): return .words
        case .some(.allCharacters): return .all
        default: return .sentences
        }
    }

    // MARK: Livscyklus

    override func viewDidLoad() {
        super.viewDidLoad()
        cfg = Store.load()
        view.addSubview(bg)
        view.addSubview(bar)
        view.addSubview(keys)
        view.addSubview(emoji)
        view.addSubview(info)
        emoji.isHidden = true
        info.isHidden = true
        bg.isUserInteractionEnabled = false
        bg.layer.cornerRadius = 26
        bg.layer.cornerCurve = .continuous
        bg.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]

        keys.delegate = self
        bar.onTap = { [weak self] s in self?.pick(s) }
        bar.onGesture = { [weak self] g in self?.gesture(g) }
        bar.onTool = { [weak self] t in self?.tool(t) }
        bar.onMiss = { [weak self] dx, dy in
            guard let self, self.practicing else { return }
            self.bar.flashMessage(Practice.miss(dx: dx, dy: dy), seconds: 2.5)
        }
        bar.onEditDone = { [weak self] ok in self?.finishEdit(save: ok) }
        info.onAction = { [weak self] a in self?.infoAction(a) }
        emoji.onEmoji = { [weak self] e in
            guard let self else { return }
            self.feedback()
            self.proxy.insertText(e)
            self.afterEdit()
            if self.emojiMode == .search { self.setEmoji(.grid) }
        }
        emoji.onABC = { [weak self] in self?.setEmoji(.off) }
        emoji.onDelete = { [weak self] in self?.feedback(); self?.deleteOne() }
        emoji.onSearch = { [weak self] in self?.feedback(); self?.setEmoji(.search) }
        requestSupplementaryLexicon { [weak self] lex in
            // Kontakter og egne tekst-erstatninger: så navne kan swipes
            let words = lex.entries.flatMap { $0.documentText.split(separator: " ").map(String.init) }
            self?.lexicon = Array(Set(words.filter { $0.count > 1 && $0.allSatisfy { $0.isLetter } })).sorted()
        }

        let h = view.heightAnchor.constraint(equalToConstant: CGFloat(L.height) - trim + extra)
        h.priority = UILayoutPriority(999)
        h.isActive = true
        heightC = h
        impact.prepare()
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        if let w = view.window, w !== undelayedWindow { undelayedWindow = w; removeTouchDelays() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        unclip()
        let b = view.bounds
        let t = trim
        let e = extra
        // Alt tegnes `trim` pt højere oppe: iOS 26 lægger selv luft over tredjepartstastaturer.
        // Emoji-tastaturet er `extra` pt højere (søgefeltet øverst); bjælke og taster rykker ned.
        bg.frame = CGRect(x: 0, y: -t, width: b.width, height: b.height + t)
        bar.frame = CGRect(x: 0, y: -t + e, width: b.width, height: CGFloat(L.barH))
        keys.frame = CGRect(x: 0, y: -t + e, width: b.width, height: CGFloat(L.height))
        keys.topLimit = t
        emoji.frame = CGRect(x: 0, y: -t, width: b.width, height: b.height + t)
        let lowerY = CGFloat(L.barH) - t + e
        info.frame = CGRect(x: 4, y: max(0, lowerY - 8), width: b.width - 8, height: max(0, b.height - lowerY + 6))
        // Hvor meget af bjælken kan ses? Alt over viewet, som ikke ligger i vores vindue, klippes af iOS.
        drawableAbove = view.window.map { max(0, view.convert(CGPoint.zero, to: $0).y) } ?? 0
        bar.visibleTop = max(0, t - e - drawableAbove)
    }

    /// Lad bjælken (forslags-pillen) tegne over viewets top, hvis der er plads i vores vindue
    private func unclip() {
        var v: UIView? = view
        while let x = v, !(x is UIWindow) {
            if x.clipsToBounds { x.clipsToBounds = false }
            v = x.superview
        }
    }

    /// Mål til info-menuen (så topafstanden kan tjekkes i forskellige apps)
    private var diagnostics: String {
        let sw = view.window?.windowScene?.screen.bounds.width ?? view.bounds.width
        // Ekstra mål til at finde iOS' skiftende kant: vindue, forældre-views og sikre marginer
        let win = view.window.map { "\(Int($0.bounds.height))" } ?? "-"
        let sup = view.superview.map { "\(Int($0.bounds.height))" } ?? "-"
        let sa = view.safeAreaInsets
        let y = view.window.map { Int(view.convert(CGPoint.zero, to: $0.screen.coordinateSpace).y) } ?? -1
        return "Skærm \(Int(sw)) · tastatur \(Int(view.bounds.width))×\(Int(view.bounds.height)) · plads over \(Int(drawableAbove)) · top \(Int(trim)) · vindue \(win) · far \(sup) · y \(y) · sikker \(Int(sa.top))/\(Int(sa.bottom))"
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        hostText = ""
        lastPeek = ""
        reloadConfig()
        ensureForce()
        ensureLetters()
        realTyped = ""
        lastCursor = ""
        importSyncCode()
        applyAppearance()
        refresh()
        Store.reportKeyboard(fullAccess: hasFullAccess)
        startRelay()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        removeTouchDelays()
        for d in [0.3, 1.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + d) { [weak self] in self?.removeTouchDelays() }
        }
        importSyncCode()
        applyAppearance()
        refresh()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if cfg.peekOnClose || !hostText.isEmpty { sendPeek(done: true, urgent: true) }
        // Retur sendes i returnKey. Lukker tastaturet, fordi tilskueren valgte et af appens forslag, er de også færdige.
        if cfg.injectOut == "close" || (cfg.injectOut == "return" && !hostText.isEmpty) { sendInject(fallback: hostText.isEmpty ? lastPeek : hostText, urgent: true) }
        hostText = ""
        stopGhost()
        holdTimer?.invalidate(); repeatTimer?.invalidate()
        keys.cancelAll()
        setEmoji(.off)
        bar.hideToolbar()
        info.isHidden = true
        relay.stop()
        relayKey = ""
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        importSyncCode()
        applyAppearance()
        if before.isEmpty && after.isEmpty {
            realTyped = ""
            if var f = force, f.index > 0, !f.isDone { f.reset(); force = f }   // nyt/tømt felt: start forfra
            if var l = letters, l.count > 0, !l.isDone { l.reset(); letters = l }
            if let a = acro, a.line > 0 || a.col > 0, !a.isDone { acro = nil; ensureLetters() }
            swipeWord = nil
        }
        // Ændret af appen, ikke af en tast eller spøgelset: tilskueren har valgt et forslag i appen → de er færdige
        if Date().timeIntervalSince(lastKeyAt) > 0.4, ghostTimer == nil {
            let t = fullText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { hostText = t }
        }
        refresh()
        scheduleCursorPeek()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        updateAutoShift()
        updateTouchContext()
        scheduleSuggestions()
        scheduleCursorPeek()
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        applyAppearance()
    }

    /// iOS forsinker tryk nær skærmkanten (systemets kant-greb). Det gør hurtig skrivning træg på Q/A/P/Å/Ø.
    /// Slå forsinkelsen fra på vinduets og forældrenes greb (kendt løsning fra tredjepartstastaturer).
    /// Køres hver gang tastaturet vises, når vinduet skifter, og lidt efter (iOS lægger greb på efter visning).
    private func removeTouchDelays() {
        removeSystemTouchDelays(from: keys)
        removeSystemTouchDelays(from: view)
    }

    private func reloadConfig() {
        cfg = Store.load()
        heightC?.constant = CGFloat(L.height) - trim + extra
        view.setNeedsLayout()
    }

    // MARK: Udseende og tilstand

    private func applyAppearance() {
        let app = proxy.keyboardAppearance
        let dark = app == .dark || (app != .light && traitCollection.userInterfaceStyle == .dark)
        let t = Theme(dark: dark)
        if styledDark != dark {
            styledDark = dark
            keys.theme = t
            bar.theme = t
            emoji.style(t)
        }
        bg.backgroundColor = cfg.solidBackground ? t.background : Theme.touchable
        keys.popupsEnabled = cfg.popups
        keys.showLang = cfg.showLang
        keys.smartTouch = cfg.smartTouch
        keys.commitOnDown = cfg.fastTyping
        keys.isPrefix = { [weak self] w in
            // kendt ordbegyndelse: egen ordliste først (hurtig), ellers iOS' ordbog
            if DanishWords.isPrefix(w) { return true }
            guard let self, w.count > 1 else { return false }
            let r = NSRange(location: 0, length: (w as NSString).length)
            return !(self.checker.completions(forPartialWordRange: r, in: w, language: self.lang) ?? []).isEmpty
        }
        updateReturnLook()
        updateTouchContext()
    }

    private func updateReturnLook() {
        if emojiMode == .search { keys.returnLook = ReturnLook(title: nil, blue: true, enabled: true, check: true); return }
        let auto = proxy.enablesReturnKeyAutomatically ?? false
        keys.returnLook = ReturnLook.from(proxy.returnKeyType ?? .default, enabled: !auto || proxy.hasText)
    }

    /// Præcis skrivning og swipe skal kende tegnet før markøren og hvad der er slået til
    private func updateTouchContext() {
        keys.prevChar = emojiMode == .search ? nil : before.last
        keys.wordBefore = emojiMode == .search ? "" : TextRules.currentWord(before)
        keys.swipeEnabled = cfg.swipeTyping && editTarget == nil && emojiMode == .off && !forcing && !lettering
            && !cfg.forceArmed && !cfg.lettersArmed
    }

    private func refresh() {
        updateAutoShift()
        updateSuggestions()
    }

    private func updateAutoShift() {
        guard shift != .locked, editTarget == nil else { return }
        shift = keys.mode == .letters && TextRules.shouldCapitalize(before, autoCap) ? .on : .off
    }

    /// Efter hver tast: kun det billige med det samme (shift, returtast). Forslag og peek kommer lidt efter,
    /// så hurtig skrivning ikke venter på stavekontrollen.
    private func afterEdit(peek: Bool = true) {
        updateAutoShift()
        if proxy.enablesReturnKeyAutomatically == true, emojiMode != .search {
            keys.returnLook = ReturnLook.from(proxy.returnKeyType ?? .default, enabled: proxy.hasText)
        }
        updateTouchContext()
        scheduleSuggestions()
        if peek { schedulePeek() }
    }

    private func scheduleSuggestions() {
        suggestWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.updateSuggestions() }
        suggestWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: w)
    }

    private func feedback(haptic: Bool = true) {
        if haptic && cfg.haptics && hasFullAccess { impact.impactOccurred(); impact.prepare() }
        if cfg.clicks { UIDevice.current.playInputClick() }
    }

    /// Hemmeligt signal til performeren: 1 tik = til, 2 tik = fra (kræver fuld adgang)
    private func signal(_ on: Bool) {
        guard hasFullAccess, cfg.signalHaptics else { return }
        signalImpact.impactOccurred()
        if !on {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in self?.signalImpact.impactOccurred() }
        }
    }

    private func save() { cfg = Store.save(cfg) }

    // MARK: KeyboardViewDelegate

    func keyDown(_ k: KeyDef) {
        lastKeyAt = Date()
        stopGhost()
        // Retur sender peeket: ingen vibration her, hvis "Vibration ved peek" er slået fra
        feedback(haptic: k.kind != .ret || cfg.peekHaptics)
        holdFired = false
        holdTimer?.invalidate()
        lastDx = 0
        switch k.kind {
        case .delete:
            deleteOne()
            startRepeat()
        case .shift:
            shiftTap()
        case .space:
            startHold(0.45) { [weak self] in
                guard let self else { return }
                self.trackpadLast = self.lastDx
                self.keys.trackpad = true
            }
        default:
            break
        }
    }

    func keyUp(_ k: KeyDef) {
        holdTimer?.invalidate()
        stopRepeat()
        if keys.trackpad { keys.trackpad = false; afterEdit(peek: false); return }
        if holdFired { holdFired = false; return }
        switch k.kind {
        case .char(let s):
            typeText(s)
            if keys.mode != .letters, s == "'" { keys.mode = .letters }
            afterEdit()
        case .space:
            space()
        case .ret:
            returnKey()
        case .toNumbers:
            keys.mode = .numbers; updateAutoShift()
        case .toSymbols:
            keys.mode = .symbols
        case .toLetters:
            keys.mode = .letters; updateAutoShift()
        case .emoji:
            setEmoji(emojiMode == .off ? .grid : .off)
        case .shift, .delete:
            break
        }
    }

    func keyCancelled(_ k: KeyDef) {
        holdTimer?.invalidate()
        stopRepeat()
        keys.trackpad = false
    }

    func keyMoved(_ k: KeyDef, dx: CGFloat) {
        lastDx = dx
        guard k.kind == .space, keys.trackpad else { return }
        let step: CGFloat = 9
        let n = Int((dx - trackpadLast) / step)
        if n != 0 {
            proxy.adjustTextPosition(byCharacterOffset: n)
            trackpadLast += CGFloat(n) * step
        }
    }

    private func startHold(_ seconds: TimeInterval, _ action: @escaping () -> Void) {
        holdTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            self?.holdFired = true
            action()
        }
    }

    private func startRepeat() {
        repeatTimer?.invalidate()
        repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
            self?.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { [weak self] _ in
                self?.deleteOne()
                self?.feedback()
            }
        }
    }

    private func stopRepeat() { repeatTimer?.invalidate(); repeatTimer = nil }

    // MARK: Skrivning

    private func ensureForce() {
        guard cfg.forceArmed else { force = nil; return }
        let w = cfg.forceWord
        if w.isEmpty { force = nil; return }
        if force == nil || force?.text != w { force = ForceEngine(w) }
    }

    private func ensureLetters() {
        if cfg.lettersArmed, cfg.acrostic {
            let w = cfg.forceWord.filter { !$0.isWhitespace }
            guard !w.isEmpty else { letters = nil; return }
            if letters != nil { letters = nil }
            if acro == nil || acro?.word != Array(w) || acro?.pos != max(1, cfg.acroPos)
                || acro?.skipFirst != cfg.acroSkipFirst || acro?.countSpaces != cfg.lettersSpaces {
                acro = AcrosticEngine(w, pos: cfg.acroPos, skipFirst: cfg.acroSkipFirst, countSpaces: cfg.lettersSpaces)
            }
            return
        }
        let m = cfg.letterMap
        guard cfg.lettersArmed, !m.isEmpty else { letters = nil; return }
        if letters == nil || letters?.slots != m || letters?.countSpaces != cfg.lettersSpaces {
            letters = LetterEngine(m, countSpaces: cfg.lettersSpaces)
        }
    }

    private func typeText(_ s: String) {
        if emojiMode == .search {
            emoji.query += s.lowercased()
            return
        }
        swipeWord = nil
        if editTarget != nil {
            editBuffer += (keys.mode == .letters && shift != .off) ? s.uppercased() : s
            if shift == .on { shift = .off }
            bar.showEditing(editBuffer)
            return
        }
        realTyped += s
        ensureForce()
        ensureLetters()
        if var f = force, cfg.forceArmed, !f.isDone {
            if let out = f.next(upper: shift != .off) { proxy.insertText(out) }
            force = f
            if practicing { bar.flashMessage("Force \(f.index)/\(f.text.count)\(f.isDone ? " ✓ færdig" : "")", seconds: 1.2) }
            if f.isDone { forceFinished() }
        } else if cfg.lettersArmed, var e = letters, !e.isDone {
            let n0 = e.count
            let out = e.type(s, upper: keys.mode == .letters && shift != .off)
            proxy.insertText(out)
            letters = e
            if practicing, e.count != n0, let l = e.slots[e.count] {
                bar.flashMessage("Plads \(e.count) → \(l.uppercased())\(e.isDone ? " ✓ færdig" : "")", seconds: 1.2)
            }
            if e.isDone { lettersFinished() }
        } else if cfg.lettersArmed, var a = acro, !a.isDone {
            let n0 = a.placed
            proxy.insertText(a.type(s, upper: keys.mode == .letters && shift != .off))
            acro = a
            if practicing, a.placed != n0 {
                bar.flashMessage("Linje \(a.placed): \(String(a.word[a.placed - 1]).uppercased()) på plads \(a.pos)", seconds: 1.2)
            }
        } else {
            proxy.insertText((keys.mode == .letters && shift != .off) ? s.uppercased() : s)
        }
        if shift == .on { shift = .off }
    }

    private func space() {
        if editTarget != nil || emojiMode == .search { typeText(" "); return }
        ensureForce()
        ensureLetters()
        let swiped = swipeWord
        swipeWord = nil
        if lettering && cfg.lettersSpaces {
            typeText(" ")
            candidate = nil
            lastSpace = Date()
            afterEdit()
            return
        }
        if let t = lastSpace, Date().timeIntervalSince(t) < 0.45, !forcing, !lettering, TextRules.doubleSpacePeriod(before) {
            proxy.deleteBackward()
            proxy.insertText(". ")
            lastSpace = nil
            afterEdit()
            return
        }
        if forcing && cfg.forceSpace {
            typeText(" ")
        } else {
            let cw = TextRules.currentWord(before)
            if cfg.autocorrect, !forcing, !lettering, cw.count > 1, swiped != cw {
                // Kom mellemrum før baggrunds-stavekontrollen, regnes rettelsen her (én gang pr. ord)
                let c = candidateFor == cw ? candidate
                    : Self.spell(cw, checker: checker, lang: lang, check: true, correct: true).candidate
                if let c { replaceCurrentWord(with: c) }
            }
            proxy.insertText(" ")
            realTyped += " "
        }
        candidate = nil
        lastSpace = Date()
        if keys.mode != .letters { keys.mode = .letters }
        afterEdit()
    }

    private func deleteOne() {
        if emojiMode == .search {
            if !emoji.query.isEmpty { emoji.query.removeLast() }
            return
        }
        if editTarget != nil {
            if !editBuffer.isEmpty { editBuffer.removeLast() }
            bar.showEditing(editBuffer)
            return
        }
        // Et swipet ord slettes helt med ét tryk (som iOS)
        if let w = swipeWord, TextRules.currentWord(before) == w {
            swipeWord = nil
            for _ in 0..<w.count { proxy.deleteBackward() }
            realTyped = String(realTyped.dropLast(min(realTyped.count, w.count)))
            candidate = nil
            afterEdit()
            return
        }
        swipeWord = nil
        if var f = force, cfg.forceArmed, f.index > 0 { f.back(); force = f }
        if var l = letters, cfg.lettersArmed, l.count > 0 { l.back(deleted: before.last); letters = l }
        if var a = acro, cfg.lettersArmed { a.back(deleted: before.last); acro = a }
        proxy.deleteBackward()
        if !realTyped.isEmpty { realTyped.removeLast() }
        candidate = nil
        afterEdit()
    }

    private func returnKey() {
        if emojiMode == .search { setEmoji(.grid); return }
        if editTarget != nil { finishEdit(save: true); return }
        swipeWord = nil
        let text = fullText
        sendPeek(done: true)
        if cfg.injectOut != "off" { sendInject() }
        hostText = ""
        lastKeyAt = Date().addingTimeInterval(3)   // appens egne ændringer lige efter retur (fx ny adresse) er ikke et valgt forslag
        proxy.insertText("\n")
        if cfg.lettersArmed, var a = acro, !a.isDone {
            a.newline()
            acro = a
            if a.isDone { lettersFinished() }
        }
        if cfg.shortcutOnReturn { runShortcut(input: text) }
        realTyped = ""
        candidate = nil
        afterEdit(peek: false)
    }

    private func shiftTap() {
        let now = Date()
        if let t = lastShiftTap, now.timeIntervalSince(t) < 0.35, shift != .off {
            shift = .locked
            lastShiftTap = nil
            return
        }
        lastShiftTap = now
        shift = shift == .off ? .on : .off
    }

    private func replaceCurrentWord(with s: String) {
        let w = TextRules.currentWord(before)
        for _ in 0..<w.count { proxy.deleteBackward() }
        proxy.insertText(s)
    }

    // MARK: Forslag

    private func updateSuggestions() {
        guard editTarget == nil else { return }
        candidate = nil
        guard cfg.predictions else { bar.set([]); return }
        let b = before
        let w = TextRules.currentWord(b)
        if let sw = swipeWord, sw == w, !swipeAlts.isEmpty {
            bar.set(swipeAlts.map { Suggestion(text: $0, shown: $0, kind: .swipeAlt) })
            return
        }
        if w.isEmpty {
            let cap = TextRules.shouldCapitalize(b, autoCap)
            bar.set(TextRules.predictions(after: TextRules.previousWord(b), capitalize: cap)
                .map { Suggestion(text: $0, shown: $0, kind: .predict) })
            return
        }
        // Stavekontrollen kan tage 10–30 ms. Den kører i baggrunden, så tasterne aldrig venter på den.
        let check = !lettering, correct = cfg.autocorrect && !forcing, lang = self.lang
        suggestGen += 1
        let gen = suggestGen
        spellQueue.async { [weak self] in
            guard let self else { return }
            let r = Self.spell(w, checker: self.bgChecker, lang: lang, check: check, correct: correct)
            DispatchQueue.main.async {
                guard gen == self.suggestGen, self.editTarget == nil else { return }
                self.candidate = r.candidate
                self.candidateFor = w
                self.bar.set(r.list)
            }
        }
    }

    private let spellQueue = DispatchQueue(label: "dk.thyxo.secretkeys.spell", qos: .userInitiated)
    private let bgChecker = UITextChecker()     // bruges kun på spellQueue
    private var suggestGen = 0
    private var candidateFor: String?           // ordet, som `candidate` hører til

    /// Forslag og autokorrektur for ét ord (ingen UI, så det kan køre i baggrunden)
    private static func spell(_ w: String, checker: UITextChecker, lang: String, check: Bool, correct: Bool)
        -> (list: [Suggestion], candidate: String?) {
        let r = NSRange(location: 0, length: (w as NSString).length)
        var list = [Suggestion(text: w, shown: TextRules.quoted(w), kind: .keepTyped)]
        var others: [String] = []
        var cand: String?
        let miss = checker.rangeOfMisspelledWord(in: w, range: r, startingAt: 0, wrap: false, language: lang)
        if miss.location != NSNotFound, w.count > 1, check {
            let g = (checker.guesses(forWordRange: r, in: w, language: lang) ?? []).map { TextRules.matchCase($0, like: w) }
            if let first = g.first, correct {
                cand = first
                list.append(Suggestion(text: first, shown: first, kind: .replace, highlighted: true))
                others = Array(g.dropFirst())
            } else {
                others = g
            }
        }
        let comps = (checker.completions(forPartialWordRange: r, in: w, language: lang) ?? []).map { TextRules.matchCase($0, like: w) }
        for c in others + comps where list.count < 3 {
            if c.lowercased() != w.lowercased() && !list.contains(where: { $0.text == c }) {
                list.append(Suggestion(text: c, shown: c, kind: .replace))
            }
        }
        return (list, cand)
    }

    private func pick(_ s: Suggestion) {
        feedback()
        switch s.kind {
        case .keepTyped: proxy.insertText(" ")
        case .replace: replaceCurrentWord(with: s.text); proxy.insertText(" ")
        case .predict: proxy.insertText(s.text + " ")
        case .swipeAlt:
            // Byt det swipede ord ud med et af alternativerne (ingen mellemrum: næste swipe sætter det selv)
            replaceCurrentWord(with: s.text)
            swipeWord = s.text
            swipeAlts = swipeAlts.filter { $0 != s.text }
            swipeAlts.insert(s.text, at: 0)
            candidate = nil
            afterEdit()
            return
        }
        realTyped += " "
        candidate = nil
        afterEdit()
    }

    // MARK: Hemmelige greb og værktøjslinje

    private func gesture(_ g: BarGesture) {
        let a = cfg.action(for: g)
        runAction(a)
        if practicing && !bar.toolbarOpen {
            bar.flashMessage("\(g.label): \(a.label)\(stateText(a))", seconds: 2.5)
        }
    }

    private func stateText(_ a: GestureAction) -> String {
        func onOff(_ b: Bool) -> String { b ? " · TIL" : " · FRA" }
        switch a {
        case .force: return cfg.forceArmed ? " · TIL (\(cfg.forceWord))" : " · FRA"
        case .peek: return onOff(cfg.peek)
        case .cursor: return onOff(cfg.cursorPeek)
        case .letters: return cfg.lettersArmed ? " · TIL (\(letterSummary))" : " · FRA"
        case .nextWord: return " · \(cfg.forceWord)"
        case .none: return " (greb uden handling)"
        default: return ""
        }
    }

    private func runAction(_ a: GestureAction) {
        switch a {
        case .none: break
        case .force: toggleForce()
        case .nextWord: nextForceWord()
        case .peek: cfg.peek.toggle(); save(); signal(cfg.peek)
        case .cursor: cfg.cursorPeek.toggle(); lastCursor = ""; save(); signal(cfg.cursorPeek)
        case .ghost: startGhost(cfg.ghostText)
        case .toolbar: openToolbar()
        case .info: openInfo()
        case .shortcut: runShortcut(input: fullText)
        case .panic: panic()
        case .letters: toggleLetters()
        }
        updateTouchContext()
        if bar.toolbarOpen { openToolbar() }    // opdatér farverne
    }

    private func toolStates() -> [ToolItem: Bool] {
        [.force: cfg.forceArmed, .letters: cfg.lettersArmed, .peek: cfg.peek && canNetwork, .cursor: cfg.cursorPeek, .info: false]
    }

    private func openToolbar() {
        stopGhost()
        bar.showToolbar(toolStates())
    }

    private func tool(_ t: ToolItem) {
        feedback()
        switch t {
        case .close: bar.hideToolbar(); info.isHidden = true
        case .force: runAction(.force)
        case .letters: runAction(.letters)
        case .nextWord: runAction(.nextWord); bar.flashMessage("→ \(cfg.forceWord)", seconds: 1.2); bar.hideToolbar()
        case .peek: runAction(.peek)
        case .cursor: runAction(.cursor)
        case .ghost: bar.hideToolbar(); runAction(.ghost)
        case .shortcut: bar.hideToolbar(); runAction(.shortcut)
        case .info: if info.isHidden { openInfo() } else { info.isHidden = true }
        }
    }

    // MARK: Force

    private func toggleForce() {
        cfg.forceArmed.toggle()
        force = nil
        ensureForce()
        save()
        signal(cfg.forceArmed)
    }

    private func nextForceWord() {
        let list = cfg.forceWords.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !list.isEmpty else { return }
        cfg.liveForce = ""
        cfg.forceIndex = (cfg.forceIndex + 1) % list.count
        force = nil
        ensureForce()
        save()
        signal(true)
    }

    private func forceFinished() {
        guard cfg.forceOneShot else { return }
        cfg.forceArmed = false
        cfg.liveForce = ""
        force = nil
        save()
    }

    // MARK: Bogstav-rutine

    private var letterSummary: String {
        if cfg.acrostic { return "\(cfg.forceWord) · plads \(cfg.acroPos)" }
        return cfg.letterMap.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value.uppercased())" }.joined(separator: " ")
    }

    private func toggleLetters() {
        cfg.lettersArmed.toggle()
        letters = nil
        ensureLetters()
        save()
        signal(cfg.lettersArmed)
    }

    private func lettersFinished() {
        guard cfg.lettersOneShot else { return }
        cfg.lettersArmed = false
        letters = nil
        save()
    }

    private func panic() {
        cfg.lettersArmed = false
        letters = nil
        cfg.forceArmed = false
        cfg.liveForce = ""
        cfg.cursorPeek = false
        force = nil
        stopGhost()
        info.isHidden = true
        bar.hideToolbar()
        if editTarget != nil { finishEdit(save: false) }
        save()
        shift = .off
        updateAutoShift()
        signal(false)
    }

    // MARK: Spøgelse

    private func startGhost(_ text: String) {
        stopGhost()
        guard !text.isEmpty else { return }
        info.isHidden = true
        bar.hideToolbar()
        setEmoji(.off)
        if keys.mode != .letters { keys.mode = .letters }
        ghostSteps = Ghost.schedule(text, speed: cfg.ghostSpeed)
        nextGhost()
    }

    private func nextGhost() {
        guard !ghostSteps.isEmpty else { return }
        let st = ghostSteps.removeFirst()
        ghostTimer = Timer.scheduledTimer(withTimeInterval: st.delay, repeats: false) { [weak self] _ in
            guard let self else { return }
            if let ch = st.text.first, let k = Keyboard.key(for: ch, in: self.keys.defs) {
                if ch.isUppercase { self.shift = .on }
                self.keys.flash(k)
            }
            if self.cfg.clicks { UIDevice.current.playInputClick() }
            if self.cfg.haptics && self.hasFullAccess { self.impact.impactOccurred(); self.impact.prepare() }
            self.proxy.insertText(st.text)
            self.afterEdit()
            self.nextGhost()
        }
    }

    private func stopGhost() {
        ghostTimer?.invalidate()
        ghostTimer = nil
        ghostSteps = []
    }

    // MARK: Peek / relæ

    private func schedulePeek() {
        guard canNetwork, cfg.peek else { return }
        peekWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.sendPeek(done: false) }
        peekWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: w)
    }

    /// Inject videre: tilskuerens færdige tekst (retur, eller luk hvis valgt) → Fake Google i samme rum.
    private func sendInject(fallback: String = "", urgent: Bool = false) {
        var t = fullText.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { t = fallback }   // appen kan have tømt feltet, når den skifter side
        guard !t.isEmpty, t != lastInject, editTarget == nil else { return }
        lastInject = t
        if practicing { bar.flashMessage(canNetwork ? "Sendt til Google ✓" : "Ingen forbindelse", seconds: 1.5) }
        guard canNetwork else { return }
        let id = RelayCodec.newID()
        var h = Store.handled
        h.insert("inj:" + id)      // vores egen inject må ikke blive til force her
        Store.handled = h
        relay.send(RelayCodec.injectPatch(t, id: id, now: RelayCodec.nowMs()), urgent: urgent)
    }

    private func sendPeek(done: Bool, urgent: Bool = false) {
        var t = fullText.trimmingCharacters(in: .whitespacesAndNewlines)
        // Appen kan have tømt feltet, før tastaturet lukker (fx Safari, når et forslag vælges): brug det sidst sete
        if done, t.isEmpty { t = hostText.isEmpty ? lastPeek : hostText }
        if done { peekWork?.cancel() }
        if done {
            guard !t.isEmpty, t != lastDone else { return }
            lastDone = t
            if practicing { bar.flashMessage(canNetwork && cfg.peek ? "Peek sendt ✓" : "Peek er slået fra", seconds: 1.5) }
            notify(t)
        } else {
            guard t != lastPeek else { return }
        }
        guard canNetwork, cfg.peek else { return }
        lastPeek = t
        if !t.isEmpty { lastSent = t }
        relay.send(RelayCodec.peekPatch(text: t, real: realTyped, done: done, now: RelayCodec.nowMs()), urgent: urgent)
    }

    /// Push til din anden telefon/ur (ntfy). Kun færdig tekst. Fejl er tavse, undtagen i øvetilstand.
    private func notify(_ t: String) {
        guard cfg.notify, hasFullAccess, cfg.hasTopic else { return }
        let show = practicing
        KeysRelay.notify(cfg, text: t) { [weak self] ok in
            if show { self?.bar.flashMessage(ok ? "Notifikation sendt ✓" : "Notifikation fejlede", seconds: 1.5) }
        }
    }

    /// Markør-peek: når markøren har stået stille 0,6 s på en linje (fx i en note-liste), sendes linjen/ordet.
    private func scheduleCursorPeek() {
        guard cfg.cursorPeek, hasFullAccess || practicing else { return }
        cursorWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let b = Practice.strip(self.before), a = Practice.strip(self.after)
            let v = self.cfg.cursorWord ? TextRules.word(before: b, after: a) : TextRules.line(before: b, after: a)
            guard !v.isEmpty, v != self.lastCursor, !v.contains(KeysConfig.syncPrefix) else { return }
            self.lastCursor = v
            self.lastSent = v
            if self.practicing { self.bar.flashMessage("Note-liste → \(v)", seconds: 1.8) }
            if self.canNetwork { self.relay.send(RelayCodec.cursorPatch(v, now: RelayCodec.nowMs())) }
            self.notify(v)
        }
        cursorWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: w)
    }

    private func startRelay() {
        guard canNetwork else { relay.stop(); relayKey = ""; relayStatus = .off; return }
        let key = cfg.relay + "|" + cfg.roomClean
        guard key != relayKey else { return }
        relayKey = key
        relay.configure(relay: cfg.relay, room: cfg.room)
        relay.send(RelayCodec.seenPatch(now: RelayCodec.nowMs()))   // appens "Klar"-tjek
        relay.onStatus = { [weak self] s in self?.relayStatus = s }
        relay.onState = { [weak self] st in self?.handleState(st) }
        relay.listen()
    }

    private func handleState(_ st: [String: Any]) {
        importRelayConfig(st)
        let now = RelayCodec.nowMs()
        var handled = Store.handled
        for c in RelayCodec.commands(st, injectAction: cfg.injectAction)
        where RelayCodec.shouldRun(c, handled: handled, now: now, maxAge: 15 * 60 * 1000) {
            handled.insert(c.id)
            run(c)
            if c.id.hasPrefix("inj:") {
                relay.send(["injectAck": ["id": String(c.id.dropFirst(4)), "at": now] as [String: Any]])
            }
        }
        Store.handled = handled
    }

    private func run(_ c: RelayCodec.Command) {
        switch c.kind {
        case .force where cfg.lettersArmed && cfg.acrostic:
            // Akrostikon kører: ordet fra Peek bliver akrostikonets ord (force slås ikke til)
            cfg.liveForce = c.text
            acro = nil
            ensureLetters()
            save()
            signal(true)
        case .force:
            cfg.liveForce = c.text
            cfg.forceArmed = true
            force = ForceEngine(c.text)
            save()
            signal(true)
        case .ghost:
            startGhost(c.text)
        case .insert:
            proxy.insertText(c.text)
            afterEdit()
        case .arm:
            if !cfg.forceArmed { toggleForce() }
        case .disarm:
            if cfg.forceArmed { toggleForce() }
        }
    }

    // MARK: Synk-kode fra appen

    private func importSyncCode() {
        let t = before + after
        guard t.contains(KeysConfig.syncPrefix), let c = KeysConfig.fromSyncText(t), c.rev != lastImportRev else { return }
        apply(imported: c, restart: true)
        bar.flashMessage(hasFullAccess ? "✓ SecretKeys: indstillinger hentet" : "✓ Hentet · slå Fuld adgang til for peek")
    }

    /// Indstillinger fra appen via relæet (`keysSync`). Kun en nyere kopi end tastaturets egen tages,
    /// så ændringer lavet i tastaturet (force, rum …) ikke overskrives af en gammel kopi.
    private func importRelayConfig(_ st: [String: Any]) {
        guard let c = RelayCodec.syncedConfig(st), c.rev > cfg.rev, c.rev != lastImportRev else { return }
        apply(imported: c, restart: false)
        refresh()
        if practicing { bar.flashMessage("✓ Indstillinger hentet", seconds: 1.5) }
    }

    /// `restart`: forbind til relæet forfra. Ellers kun hvis relæ eller rum er ændret.
    private func apply(imported c: KeysConfig, restart: Bool) {
        lastImportRev = c.rev
        cfg = Store.save(c, bump: false)
        heightC?.constant = CGFloat(L.height) - trim + extra
        view.setNeedsLayout()
        force = nil
        letters = nil
        if restart { relayKey = "" }
        startRelay()
        applyAppearance()
    }

    // MARK: Genvej

    private func runShortcut(input: String) {
        let name = cfg.shortcutName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        var u = URLComponents()
        u.scheme = "shortcuts"
        u.host = "run-shortcut"
        u.queryItems = [
            URLQueryItem(name: "name", value: name),
            URLQueryItem(name: "input", value: "text"),
            URLQueryItem(name: "text", value: input),
        ]
        if let url = u.url { openURL(url) }
    }

    /// Tastaturer må ikke åbne URL'er direkte. UIApplication-objektet findes dog i responder-kæden,
    /// og `openURL:options:completionHandler:` kaldes via runtime (API'en er spærret for udvidelser ved compile-tid).
    private func openURL(_ url: URL) {
        let sel = NSSelectorFromString("openURL:options:completionHandler:")
        var r: UIResponder? = self
        while let x = r {
            if NSStringFromClass(type(of: x)).contains("Application"), x.responds(to: sel) {
                typealias Fn = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
                let f = unsafeBitCast(x.method(for: sel), to: Fn.self)
                f(x, sel, url as NSURL, NSDictionary(), nil)
                return
            }
            r = x.next
        }
        extensionContext?.open(url, completionHandler: nil)
    }

    // MARK: Info-menu

    private func openInfo() {
        stopGhost()
        setEmoji(.off)
        info.render(cfg, theme: keys.theme,
                    relay: hasFullAccess ? statusText(relayStatus) : "kræver fuld adgang",
                    online: relayStatus == .online,
                    fullAccess: hasFullAccess, sharedGroup: Store.hasSharedGroup, lastSent: lastSent,
                    diag: diagnostics)
        info.isHidden = false
        if !bar.toolbarOpen { openToolbar() }
    }

    private func statusText(_ s: KeysRelay.Status) -> String {
        switch s {
        case .online: return "forbundet"
        case .connecting: return "forbinder …"
        case .offline: return "offline"
        case .off: return "slukket"
        }
    }

    private func infoAction(_ a: InfoPanel.Action) {
        feedback()
        switch a {
        case .toggleForce:
            cfg.forceArmed.toggle(); force = nil; ensureForce()
        case .toggleLetters:
            cfg.lettersArmed.toggle(); letters = nil; ensureLetters()
        case .setPos(let n):
            cfg.acroPos = n; letters = nil; ensureLetters()
        case .toggleVibration:
            // Kun vibrationen, når et peek sendes/modtages. Tastetryk styres i appen.
            cfg.peekHaptics.toggle()
        case .togglePeek:
            cfg.peek.toggle()
        case .toggleCursor:
            cfg.cursorPeek.toggle(); lastCursor = ""
        case .selectWord(let i):
            cfg.forceIndex = i; cfg.liveForce = ""; force = nil; ensureForce()
        case .newWord:
            startEdit(.forceWord, initial: "")
            return
        case .editRoom:
            startEdit(.room, initial: cfg.room)
            return
        case .loadConfig:
            // Hent appens gemte indstillinger fra relæet nu (også hvis tastaturets egen kopi er nyere)
            guard canNetwork else { bar.flashMessage("Kræver fuld adgang"); return }
            bar.flashMessage("Henter …", seconds: 1)
            relay.fetchState { [weak self] st in
                guard let self else { return }
                guard let st else { self.bar.flashMessage("Intet svar fra relæet", seconds: 1.8); return }
                guard let c = RelayCodec.syncedConfig(st) else {
                    self.bar.flashMessage("Ingen indstillinger i \(self.cfg.roomClean) · åbn appen", seconds: 2); return
                }
                self.apply(imported: c, restart: false)
                self.refresh()
                self.openInfo()
                self.bar.flashMessage("✓ Indstillinger hentet", seconds: 1.5)
            }
            return
        case .sendTest:
            guard canNetwork else { bar.flashMessage("Kræver fuld adgang"); return }
            let t = "Test fra SecretKeys"
            lastSent = t
            relay.send(RelayCodec.cursorPatch(t, now: RelayCodec.nowMs()))
            if cfg.notify, cfg.hasTopic { KeysRelay.notify(cfg, text: t) }
            bar.flashMessage("Sendt til \(cfg.roomClean)", seconds: 1.5)
        case .reset:
            cfg.forceArmed = false; cfg.liveForce = ""; force = nil; stopGhost()
            cfg.lettersArmed = false; letters = nil
        case .close:
            save()
            info.isHidden = true
            bar.hideToolbar()
            return
        }
        save()
        updateTouchContext()
        openInfo()
    }

    private func startEdit(_ t: EditTarget, initial: String) {
        editTarget = t
        editBuffer = initial
        info.isHidden = true
        bar.hideToolbar()
        keys.mode = .letters
        updateTouchContext()
        shift = t == .forceWord ? .on : .off
        bar.showEditing(editBuffer)
    }

    private func finishEdit(save ok: Bool) {
        guard let t = editTarget else { return }
        let v = editBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
        editTarget = nil
        editBuffer = ""
        bar.showEditing(nil)
        if ok, !v.isEmpty {
            switch t {
            case .forceWord:
                cfg.forceWords.insert(v, at: 0)
                cfg.forceIndex = 0
                cfg.liveForce = ""
                force = nil
            case .room:
                cfg.room = v
                relayKey = ""
            }
            save()
            startRelay()
        }
        refresh()
        openInfo()
    }

    // MARK: Emoji

    private func setEmoji(_ m: EmojiMode) {
        guard m != emojiMode else { return }
        let old = emojiMode
        emojiMode = m
        if m == .grid && old == .off { emoji.reloadSections() }
        if m != .search { emoji.query = "" }
        emoji.mode = m == .search ? .search : .grid
        emoji.isHidden = m == .off
        keys.isHidden = m == .grid
        bar.isHidden = m != .off
        if m == .search {
            keys.mode = .letters
            shift = .off
        } else if m == .off {
            updateAutoShift()
        }
        updateReturnLook()
        updateTouchContext()
        heightC?.constant = CGFloat(L.height) - trim + extra
        view.setNeedsLayout()
    }

    // MARK: Swipe-skrivning

    func swipeBegan(retracting k: KeyDef) {
        // Bogstavet blev skrevet ved tryk ned, men fingeren swiper: fjern det, swipet skriver hele ordet
        guard k.char != nil, emojiMode == .off, editTarget == nil else { return }
        proxy.deleteBackward()
        if !realTyped.isEmpty { realTyped.removeLast() }
        candidate = nil
        updateAutoShift()
        updateTouchContext()
    }

    func swiped(_ pts: [CGPoint]) {
        guard pts.count >= 2 else { return }
        let path = pts.map { Swipe.P(x: Double($0.x), y: Double($0.y)) }
        let defs = keys.defs
        let starts = Swipe.letters(near: path[0], keys: defs, radius: 16)
        let ends = Swipe.letters(near: path[path.count - 1], keys: defs, radius: 16)
        guard !starts.isEmpty, !ends.isEmpty else { return }
        let along = Swipe.keysAlong(path, keys: defs)

        // Kandidater: hyppige danske ord, kontakter og iOS' ordbog (fuldførelser af de første bogstaver langs sporet)
        var cands: [(word: String, rank: Int?)] = []
        func ok(_ w: String) -> Bool {
            guard let f = w.lowercased().first, let l = w.lowercased().last else { return false }
            return starts.contains(f) && ends.contains(l) && w.count <= 18
        }
        for w in DanishWords.common where ok(w) { cands.append((w, DanishWords.rank[w])) }
        for w in lexicon where ok(w) { cands.append((w, 60)) }
        var prefixes: [String] = []
        for s in starts.prefix(2) {
            prefixes.append(String(s))
            let rest = along.drop { $0 != s }.dropFirst()
            for t in rest.prefix(7) { prefixes.append(String(s) + String(t)) }
        }
        for p in prefixes {
            let r = NSRange(location: 0, length: (p as NSString).length)
            let list = checker.completions(forPartialWordRange: r, in: p, language: lang) ?? []
            for (i, w) in list.prefix(p.count == 1 ? 60 : 40).enumerated() where ok(w) && !w.contains(" ") {
                cands.append((w, 120 + i * 6))
            }
        }
        let found = Swipe.decode(path, keys: defs, candidates: cands, limit: 4)
        guard var best = found.first?.word else {
            if practicing { bar.flashMessage("Swipe: intet ord fundet", seconds: 1.5) }
            return
        }
        feedback()
        // Egennavne (fx Daniel, København) får stort begyndelsesbogstav
        func proper(_ w: String) -> String {
            let r = NSRange(location: 0, length: (w as NSString).length)
            let lowerOK = checker.rangeOfMisspelledWord(in: w.lowercased(), range: r, startingAt: 0, wrap: false, language: lang).location == NSNotFound
            let capOK = checker.rangeOfMisspelledWord(in: TextRules.capitalizedFirst(w), range: r, startingAt: 0, wrap: false, language: lang).location == NSNotFound
            return !lowerOK && capOK ? TextRules.capitalizedFirst(w) : w
        }
        func cased(_ w: String) -> String {
            if shift == .locked { return w.uppercased() }
            if shift == .on { return TextRules.capitalizedFirst(w) }
            return proper(w)
        }
        best = cased(best)
        // Mellemrum før ordet, hvis det står lige efter et andet ord eller tegn (som iOS)
        if let l = before.last, l != " ", l != "\n" { proxy.insertText(" "); realTyped += " " }
        proxy.insertText(best)
        realTyped += best
        if shift == .on { shift = .off }
        swipeWord = best
        swipeAlts = [best] + found.dropFirst().map { cased($0.word) }.filter { $0 != best }
        if practicing { bar.flashMessage("Swipe → \(best)", seconds: 1.0) }
        candidate = nil
        afterEdit()
    }
}
