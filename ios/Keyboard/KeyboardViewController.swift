import UIKit

/// SecretKeys-tastaturet. Ligner det danske iOS 26-tastatur og har skjulte funktioner:
///  • Peek: det skrevne sendes live til relæet (Peek-appen / SecretKeys-appen på en anden telefon).
///  • Markør-peek: linjen/ordet, som markøren står i (fx i en note-liste), sendes.
///  • Force: hvert tastetryk skriver næste bogstav i force-ordet.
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
    private var lastCursor = ""
    private var lastSent = ""
    private var lastImportRev: Double = -1
    private var touchFixDone = false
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
        emoji.onEmoji = { [weak self] e in self?.feedback(); self?.proxy.insertText(e); self?.afterEdit() }
        emoji.onABC = { [weak self] in self?.emoji.isHidden = true; self?.keys.isHidden = false }
        emoji.onDelete = { [weak self] in self?.feedback(); self?.deleteOne() }

        let h = view.heightAnchor.constraint(equalToConstant: CGFloat(L.height) - trim)
        h.priority = UILayoutPriority(999)
        h.isActive = true
        heightC = h
        impact.prepare()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds
        let t = trim
        // Alt tegnes `trim` pt højere oppe: iOS 26 lægger selv luft over tredjepartstastaturer.
        bg.frame = CGRect(x: 0, y: -t, width: b.width, height: b.height + t)
        bar.frame = CGRect(x: 0, y: -t, width: b.width, height: CGFloat(L.barH))
        keys.frame = CGRect(x: 0, y: -t, width: b.width, height: CGFloat(L.height))
        keys.topLimit = t
        let lowerY = CGFloat(L.barH) - t
        let lower = CGRect(x: 0, y: lowerY, width: b.width, height: max(0, b.height - lowerY))
        emoji.frame = lower
        info.frame = CGRect(x: 4, y: max(0, lowerY - 8), width: b.width - 8, height: max(0, b.height - lowerY + 6))
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadConfig()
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
        importSyncCode()
        applyAppearance()
        refresh()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if cfg.peekOnClose { sendPeek(done: true) }
        stopGhost()
        holdTimer?.invalidate(); repeatTimer?.invalidate()
        keys.cancelAll()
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
        }
        refresh()
        scheduleCursorPeek()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        updateAutoShift()
        scheduleSuggestions()
        scheduleCursorPeek()
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        applyAppearance()
    }

    /// iOS forsinker tryk nær skærmkanten (systemets kant-greb). Det gør hurtig skrivning træg på Q/A/P/Å/Ø.
    /// Slå forsinkelsen fra på vinduets og forældrenes greb (kendt løsning fra tredjepartstastaturer).
    private func removeTouchDelays() {
        guard !touchFixDone, let w = view.window else { return }
        touchFixDone = true
        var v: UIView? = view
        while let x = v {
            x.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false; $0.delaysTouchesEnded = false }
            v = x.superview
        }
        w.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false; $0.delaysTouchesEnded = false }
    }

    private func reloadConfig() {
        cfg = Store.load()
        heightC?.constant = CGFloat(L.height) - trim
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
        bg.backgroundColor = cfg.solidBackground ? t.background : .clear
        keys.popupsEnabled = cfg.popups
        keys.showLang = cfg.showLang
        let auto = proxy.enablesReturnKeyAutomatically ?? false
        keys.returnLook = ReturnLook.from(proxy.returnKeyType ?? .default, enabled: !auto || proxy.hasText)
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
        if proxy.enablesReturnKeyAutomatically == true {
            keys.returnLook = ReturnLook.from(proxy.returnKeyType ?? .default, enabled: proxy.hasText)
        }
        scheduleSuggestions()
        if peek { schedulePeek() }
    }

    private func scheduleSuggestions() {
        suggestWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.updateSuggestions() }
        suggestWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: w)
    }

    private func feedback() {
        if cfg.haptics && hasFullAccess { impact.impactOccurred(); impact.prepare() }
        if cfg.clicks { UIDevice.current.playInputClick() }
    }

    /// Hemmeligt signal til performeren: 1 tik = til, 2 tik = fra (kræver fuld adgang)
    private func signal(_ on: Bool) {
        guard hasFullAccess else { return }
        signalImpact.impactOccurred()
        if !on {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in self?.signalImpact.impactOccurred() }
        }
    }

    private func save() { cfg = Store.save(cfg) }

    // MARK: KeyboardViewDelegate

    func keyDown(_ k: KeyDef) {
        stopGhost()
        feedback()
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
            emoji.isHidden = false
            keys.isHidden = true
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

    private func typeText(_ s: String) {
        if editTarget != nil {
            editBuffer += (keys.mode == .letters && shift != .off) ? s.uppercased() : s
            if shift == .on { shift = .off }
            bar.showEditing(editBuffer)
            return
        }
        realTyped += s
        ensureForce()
        if var f = force, cfg.forceArmed, !f.isDone {
            if let out = f.next(upper: shift != .off) { proxy.insertText(out) }
            force = f
            if practicing { bar.flashMessage("Force \(f.index)/\(f.text.count)\(f.isDone ? " ✓ færdig" : "")", seconds: 1.2) }
            if f.isDone { forceFinished() }
        } else {
            proxy.insertText((keys.mode == .letters && shift != .off) ? s.uppercased() : s)
        }
        if shift == .on { shift = .off }
    }

    private func space() {
        if editTarget != nil { typeText(" "); return }
        ensureForce()
        if let t = lastSpace, Date().timeIntervalSince(t) < 0.45, !forcing, TextRules.doubleSpacePeriod(before) {
            proxy.deleteBackward()
            proxy.insertText(". ")
            lastSpace = nil
            afterEdit()
            return
        }
        if forcing && cfg.forceSpace {
            typeText(" ")
        } else {
            if cfg.autocorrect, !forcing, let c = candidate, TextRules.currentWord(before).count > 1 { replaceCurrentWord(with: c) }
            proxy.insertText(" ")
            realTyped += " "
        }
        candidate = nil
        lastSpace = Date()
        if keys.mode != .letters { keys.mode = .letters }
        afterEdit()
    }

    private func deleteOne() {
        if editTarget != nil {
            if !editBuffer.isEmpty { editBuffer.removeLast() }
            bar.showEditing(editBuffer)
            return
        }
        if var f = force, cfg.forceArmed, f.index > 0 { f.back(); force = f }
        proxy.deleteBackward()
        if !realTyped.isEmpty { realTyped.removeLast() }
        candidate = nil
        afterEdit()
    }

    private func returnKey() {
        if editTarget != nil { finishEdit(save: true); return }
        let text = fullText
        sendPeek(done: true)
        proxy.insertText("\n")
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
        if w.isEmpty {
            let cap = TextRules.shouldCapitalize(b, autoCap)
            bar.set(TextRules.predictions(after: TextRules.previousWord(b), capitalize: cap)
                .map { Suggestion(text: $0, shown: $0, kind: .predict) })
            return
        }
        let r = NSRange(location: 0, length: (w as NSString).length)
        var list = [Suggestion(text: w, shown: TextRules.quoted(w), kind: .keepTyped)]
        var others: [String] = []
        let miss = checker.rangeOfMisspelledWord(in: w, range: r, startingAt: 0, wrap: false, language: lang)
        if miss.location != NSNotFound, w.count > 1 {
            let g = (checker.guesses(forWordRange: r, in: w, language: lang) ?? []).map { TextRules.matchCase($0, like: w) }
            if let first = g.first, cfg.autocorrect, !forcing {
                candidate = first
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
        bar.set(list)
    }

    private func pick(_ s: Suggestion) {
        feedback()
        switch s.kind {
        case .keepTyped: proxy.insertText(" ")
        case .replace: replaceCurrentWord(with: s.text); proxy.insertText(" ")
        case .predict: proxy.insertText(s.text + " ")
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
        }
        if bar.toolbarOpen { openToolbar() }    // opdatér farverne
    }

    private func toolStates() -> [ToolItem: Bool] {
        [.force: cfg.forceArmed, .peek: cfg.peek && canNetwork, .cursor: cfg.cursorPeek, .info: false]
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

    private func panic() {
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
            if self.cfg.haptics && self.hasFullAccess { self.impact.impactOccurred() }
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

    private func sendPeek(done: Bool) {
        let t = fullText.trimmingCharacters(in: .whitespacesAndNewlines)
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
        relay.send(RelayCodec.peekPatch(text: t, real: realTyped, done: done, now: RelayCodec.nowMs()))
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
        lastImportRev = c.rev
        cfg = Store.save(c, bump: false)
        heightC?.constant = CGFloat(L.height) - trim
        view.setNeedsLayout()
        force = nil
        relayKey = ""
        startRelay()
        applyAppearance()
        bar.flashMessage(hasFullAccess ? "✓ SecretKeys: indstillinger hentet" : "✓ Hentet · slå Fuld adgang til for peek")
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
        emoji.isHidden = true
        keys.isHidden = false
        info.render(cfg, theme: keys.theme,
                    relay: hasFullAccess ? (cfg.hasRoom ? statusText(relayStatus) : "intet rum") : "kræver fuld adgang",
                    online: relayStatus == .online,
                    fullAccess: hasFullAccess, sharedGroup: Store.hasSharedGroup, lastSent: lastSent)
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
        case .sendTest:
            guard canNetwork else { bar.flashMessage(hasFullAccess ? "Intet rum valgt" : "Kræver fuld adgang"); return }
            let t = "Test fra SecretKeys"
            lastSent = t
            relay.send(RelayCodec.cursorPatch(t, now: RelayCodec.nowMs()))
            if cfg.notify, cfg.hasTopic { KeysRelay.notify(cfg, text: t) }
            bar.flashMessage("Sendt til \(cfg.roomClean)", seconds: 1.5)
        case .reset:
            cfg.forceArmed = false; cfg.liveForce = ""; force = nil; stopGhost()
        case .close:
            save()
            info.isHidden = true
            bar.hideToolbar()
            return
        }
        save()
        openInfo()
    }

    private func startEdit(_ t: EditTarget, initial: String) {
        editTarget = t
        editBuffer = initial
        info.isHidden = true
        bar.hideToolbar()
        keys.mode = .letters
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
}
