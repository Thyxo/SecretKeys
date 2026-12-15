import UIKit

enum ShiftState { case off, on, locked }

/// Hvordan returtasten ser ud (afhænger af tekstfeltets returnKeyType)
struct ReturnLook: Equatable {
    var title: String?       // nil = ikon ⏎
    var blue = false
    var enabled = true
    var check = false        // blå ✓ (emoji-søgning)

    static func from(_ t: UIReturnKeyType, enabled: Bool) -> ReturnLook {
        switch t {
        case .go: return ReturnLook(title: "gå", blue: true, enabled: enabled)
        case .search, .google, .yahoo: return ReturnLook(title: "søg", blue: true, enabled: enabled)
        case .send: return ReturnLook(title: "send", blue: true, enabled: enabled)
        case .done: return ReturnLook(title: "OK", blue: true, enabled: enabled)
        case .join: return ReturnLook(title: "tilmeld", blue: true, enabled: enabled)
        case .route: return ReturnLook(title: "rute", blue: true, enabled: enabled)
        case .continue: return ReturnLook(title: "fortsæt", blue: true, enabled: enabled)
        case .next: return ReturnLook(title: "næste", blue: false, enabled: enabled)
        case .emergencyCall: return ReturnLook(title: "nødopkald", blue: true, enabled: enabled)
        default: return ReturnLook(title: nil, blue: false, enabled: enabled)
        }
    }
}

protocol KeyboardViewDelegate: AnyObject {
    func keyDown(_ k: KeyDef)
    func keyUp(_ k: KeyDef)
    func keyCancelled(_ k: KeyDef)
    /// Fingeren flyttes på en tast (bruges til mellemrum-trackpad og slet). dx i pt fra start.
    func keyMoved(_ k: KeyDef, dx: CGFloat)
    /// Et swipe hen over bogstaverne (punkter i denne views koordinater)
    func swiped(_ path: [CGPoint])
    /// Et swipe begyndte på en tast, hvis bogstav allerede er skrevet (skriv ved tryk ned): fjern det igen
    func swipeBegan(retracting k: KeyDef)
}

/// iOS holder tryk tilbage nær skærmens kanter og bunden (systemets kant- og hjemme-greb, `delaysTouchesBegan`
/// og `delaysTouchesEnded`). Det gør tredjepartstastaturer træge. Slå forsinkelsen fra på alle greb fra viewet
/// op til vinduet. Grebene fjernes ikke, så systemet kan stadig overtage et tryk. Skal kaldes igen, når vinduet
/// skifter, for iOS lægger nye greb på (se github.com/imogikk7/sayso/pull/20).
func removeSystemTouchDelays(from view: UIView) {
    var v: UIView? = view
    while let x = v {
        for g in x.gestureRecognizers ?? [] {
            if g.delaysTouchesBegan { g.delaysTouchesBegan = false }
            if g.delaysTouchesEnded { g.delaysTouchesEnded = false }
        }
        v = x.superview
    }
    for g in view.window?.gestureRecognizers ?? [] {
        if g.delaysTouchesBegan { g.delaysTouchesBegan = false }
        if g.delaysTouchesEnded { g.delaysTouchesEnded = false }
    }
}

/// De ægte iOS-ikoner, klippet ud af ref-screenshots (3x, hele tasten, glyfen står præcis hvor iOS tegner den).
/// Bruges som skabeloner og farves med tekstfarven. Emoji er udfyldt i mørk og kontur i lys tilstand.
enum KeyIcons {
    private static var cache: [String: UIImage] = [:]
    static func image(_ base: String, dark: Bool) -> UIImage? {
        let name = dark ? base : base + "-light"
        if let i = cache[name] { return i }
        let b = Bundle(for: KeyCap.self)
        let img = (UIImage(named: name, in: b, with: nil) ?? UIImage(named: base, in: b, with: nil))?
            .withRenderingMode(.alwaysTemplate)
        if let img { cache[name] = img }
        return img
    }
}

/// Én tast
final class KeyCap: UIView {
    let label = UILabel()
    let icon = UIImageView()
    let lang = UILabel()
    var def: KeyDef

    init(_ def: KeyDef) {
        self.def = def
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.cornerRadius = L.radius
        layer.cornerCurve = .continuous
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.5
        icon.contentMode = .center
        lang.textAlignment = .right
        addSubview(label); addSubview(icon); addSubview(lang)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds.insetBy(dx: 2, dy: 0).offsetBy(dx: 0, dy: def.isChar ? -1 : 0)
        icon.frame = bounds
        // "DA": målt 274–284 × 757,7–766,7 pt (højre kant 5,6 pt fra tastens kant, bund 6,3 pt over)
        lang.frame = CGRect(x: 0, y: bounds.height - 6.3 - 12, width: bounds.width - 5.6, height: 12)
    }
}

/// Boblen over en tast, der trykkes (iOS-popup)
final class KeyPopup: UIView {
    private let shape = CAShapeLayer()
    let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.addSublayer(shape)
        shape.shadowColor = UIColor.black.cgColor
        shape.shadowOffset = CGSize(width: 0, height: 1)
        shape.shadowRadius = 3
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 34, weight: .regular)
        addSubview(label)
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(key r: CGRect, text: String, theme: Theme, in bounds: CGRect, top: CGFloat = 0) {
        frame = bounds
        let bw = r.width + 24, bh: CGFloat = 54
        var body = CGRect(x: r.midX - bw / 2, y: r.minY + 6 - bh, width: bw, height: bh)
        body.origin.x = max(1, min(bounds.width - bw - 1, body.minX))
        body.origin.y = max(top, body.minY)
        let p = UIBezierPath(roundedRect: body, cornerRadius: 12)
        p.append(UIBezierPath(roundedRect: r, cornerRadius: L.radius))
        let neck = UIBezierPath()
        neck.move(to: CGPoint(x: body.minX, y: body.maxY - 10))
        neck.addLine(to: CGPoint(x: body.maxX, y: body.maxY - 10))
        neck.addLine(to: CGPoint(x: r.maxX, y: r.minY + 12))
        neck.addLine(to: CGPoint(x: r.minX, y: r.minY + 12))
        neck.close()
        p.append(neck)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        shape.path = p.cgPath
        shape.shadowPath = p.cgPath      // uden shadowPath renderes skyggen offscreen ved hvert tryk (langsomt)
        shape.fillColor = theme.popupFill.cgColor
        shape.shadowOpacity = theme.dark ? 0.5 : 0.28
        CATransaction.commit()
        label.text = text
        label.textColor = theme.text
        label.frame = body.offsetBy(dx: 0, dy: -2)
        isHidden = false
    }

    func hide() { isHidden = true }
}

/// Hele tastområdet (under forslagsbjælken). Tegner tasterne og fordeler tryk til nærmeste tast.
final class KeyboardView: UIView, UIInputViewAudioFeedback {
    weak var delegate: KeyboardViewDelegate?

    var theme = Theme(dark: false) { didSet { if theme.dark != oldValue.dark { updateLabels(); restyle() } } }
    var mode: Layer = .letters { didSet { if mode != oldValue { rebuild() } } }
    var shift: ShiftState = .off { didSet { if shift != oldValue { updateLabels() } } }
    var returnLook = ReturnLook() { didSet { if returnLook != oldValue { updateLabels(); restyle() } } }
    var showLang = true { didSet { if showLang != oldValue { updateLabels() } } }
    var popupsEnabled = true
    /// Øverste y (i denne views koordinater), som popup-boblen må gå op til (tastaturets synlige top)
    var topLimit: CGFloat = 0
    var trackpad = false { didSet { UIView.animate(withDuration: 0.15) { self.caps.forEach { $0.label.alpha = self.trackpad ? 0 : 1; $0.icon.alpha = self.trackpad ? 0 : 1 } } } }

    private(set) var defs: [KeyDef] = []
    private var caps: [KeyCap] = []
    private let popup = KeyPopup()
    private struct Track {
        var key: KeyDef
        var start: CGPoint
        var path: [CGPoint]
        var swiping = false
        var committed = false      // bogstavet er skrevet ved tryk ned
    }
    private var active: [UITouch: Track] = [:]
    private var builtWidth: CGFloat = 0
    private let trail = CAShapeLayer()

    /// Swipe-skrivning (slås fra under force, bogstav-rutine og redigering)
    var swipeEnabled = true
    /// Præcis skrivning: tryk på kanten mellem to bogstaver vælger det mest sandsynlige
    var smartTouch = true
    /// Skriv bogstaver i det øjeblik fingeren rammer (hurtigst). Fra = ved slip (man kan glide til en anden tast).
    var commitOnDown = true
    /// Tegnet før markøren (bruges af præcis skrivning)
    var prevChar: Character?
    /// Ordet før markøren og en ordbogs-test (bruges ved tryk mellem tasterne)
    var wordBefore = ""
    var isPrefix: (String) -> Bool = DanishWords.isPrefix

    var enableInputClicksWhenVisible: Bool { true }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        isExclusiveTouch = false
        backgroundColor = Theme.touchable   // ikke .clear: iOS sender ikke tryk på gennemsigtige punkter til tastaturet
        addSubview(popup)
        trail.fillColor = nil
        trail.lineWidth = 7
        trail.lineCap = .round
        trail.lineJoin = .round
        layer.addSublayer(trail)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        if abs(bounds.width - builtWidth) > 0.5 { rebuild() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { removeSystemTouchDelays(from: self) } else { cancelAll() }
    }

    // Forslagsbjælken ligger UNDER denne view (så popup-boblen tegnes over den), så tryk i bjælken skal gå igennem.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.contains(point) && point.y >= CGFloat(L.barH) - 8
    }

    func rebuild() {
        guard bounds.width > 10 else { return }
        builtWidth = bounds.width
        caps.forEach { $0.removeFromSuperview() }
        defs = Keyboard.keys(mode, width: Double(bounds.width))
        caps = defs.map { d in
            let c = KeyCap(d)
            c.frame = CGRect(x: d.rect.x, y: d.rect.y, width: d.rect.w, height: d.rect.h)
            insertSubview(c, belowSubview: popup)
            return c
        }
        updateLabels()
        restyle()
    }

    private func cap(_ k: KeyDef) -> KeyCap? { caps.first { $0.def == k } }

    func label(for k: KeyDef) -> String {
        guard let c = k.char else { return "" }
        if mode == .letters, shift != .off { return c.uppercased() }
        return c
    }

    private func symbol(_ name: String, _ size: CGFloat, _ w: UIImage.SymbolWeight = .regular) -> UIImage? {
        UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: w))
    }

    func updateLabels() {
        for c in caps {
            c.label.text = nil; c.icon.image = nil; c.lang.text = nil
            switch c.def.kind {
            case .char(let s):
                c.label.text = label(for: c.def)
                c.label.font = .systemFont(ofSize: s.count > 1 ? 19 : CGFloat(L.letterFont), weight: .regular)
            case .shift:
                c.icon.image = shift == .locked ? symbol("capslock.fill", 19.5, .medium)
                    : KeyIcons.image(shift == .on ? "key-shift-on" : "key-shift-off", dark: theme.dark || shift == .off)
            case .delete:
                c.icon.image = KeyIcons.image("key-delete", dark: theme.dark)
            case .toNumbers:
                c.label.text = "123"; c.label.font = .systemFont(ofSize: CGFloat(L.smallFont))
            case .toLetters:
                c.label.text = "ABC"; c.label.font = .systemFont(ofSize: CGFloat(L.smallFont))
            case .toSymbols:
                c.label.text = "#+="; c.label.font = .systemFont(ofSize: CGFloat(L.smallFont))
            case .emoji:
                c.icon.image = KeyIcons.image("key-emoji", dark: theme.dark)
            case .space:
                if showLang {
                    c.lang.text = "DA"
                    c.lang.font = .systemFont(ofSize: 12.5, weight: .semibold, width: .condensed)
                }
            case .ret:
                if returnLook.check {
                    c.icon.image = symbol("checkmark", 20, .semibold)
                } else if let t = returnLook.title {
                    c.label.text = t; c.label.font = .systemFont(ofSize: CGFloat(L.smallFont))
                } else {
                    c.icon.image = KeyIcons.image("key-return", dark: theme.dark)
                }
            }
            c.setNeedsLayout()
        }
    }

    func restyle() {
        for c in caps { paint(c, pressed: false) }
    }

    private func paint(_ c: KeyCap, pressed: Bool) {
        let t = theme
        var bg = t.key, fg = t.text
        if c.def.kind == .ret, returnLook.blue, returnLook.enabled { bg = t.blue; fg = .white }
        if pressed { bg = c.def.isChar ? t.keyPressed : t.specialPressed }
        if c.def.kind == .ret, !returnLook.enabled { fg = t.lang }
        c.backgroundColor = bg
        c.label.textColor = fg
        c.icon.tintColor = fg
        c.lang.textColor = t.lang
    }

    // MARK: Visuelt tryk
    func press(_ k: KeyDef) {
        guard let c = cap(k) else { return }
        if popupsEnabled, k.isChar, k.kind != .space, !trackpad {
            popup.show(key: c.frame, text: label(for: k), theme: theme, in: bounds, top: topLimit)
            c.alpha = 0.001          // boblen dækker tasten
        } else {
            paint(c, pressed: true)
        }
    }

    func release(_ k: KeyDef) {
        guard let c = cap(k) else { return }
        c.alpha = 1
        paint(c, pressed: false)
        if !active.values.contains(where: { $0.key.isChar && $0.key != k && !$0.swiping }) { popup.hide() }
    }

    /// Lyser en tast op et kort øjeblik (spøgelses-skrivning)
    func flash(_ k: KeyDef, duration: TimeInterval = 0.09) {
        press(k)
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in self?.release(k) }
    }

    func cancelAll() {
        for (_, v) in active { release(v.key); delegate?.keyCancelled(v.key) }
        active.removeAll()
        popup.hide()
        trail.path = nil
    }

    private func drawTrail(_ pts: [CGPoint]) {
        let p = UIBezierPath()
        let tail = pts.suffix(36)
        guard let f = tail.first else { trail.path = nil; return }
        p.move(to: f)
        tail.dropFirst().forEach { p.addLine(to: $0) }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        trail.strokeColor = theme.text.withAlphaComponent(theme.dark ? 0.32 : 0.22).cgColor
        trail.opacity = 1
        trail.path = p.cgPath
        CATransaction.commit()
    }

    private func fadeTrail() {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.25)
        CATransaction.setCompletionBlock { [weak self] in self?.trail.path = nil }
        trail.opacity = 0
        CATransaction.commit()
    }

    /// Bogstav-taster (kun dem kan et swipe starte på)
    private func isLetter(_ k: KeyDef) -> Bool {
        guard mode == .letters, let c = k.char, c.count == 1, let f = c.first else { return false }
        return f.isLetter
    }

    // MARK: Berøring
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // Under et swipe ignoreres nye fingre (som iOS)
        if active.values.contains(where: { $0.swiping }) { return }
        for t in touches {
            let p = t.location(in: self)
            let x = Double(p.x), y = Double(p.y)
            // Præcis skrivning: tryk mellem tasterne → det bogstav, der passer i ordet; ellers nærmeste/mest sandsynlige
            let k = smartTouch
                ? (Keyboard.gapHit(defs, x: x, y: y, word: wordBefore, prev: prevChar, isPrefix: isPrefix)
                    ?? Keyboard.smartHit(defs, x: x, y: y, prev: prevChar))
                : Keyboard.hit(defs, x: x, y: y)
            guard let k else { continue }
            // Hurtig skrivning: et nyt tryk afslutter de taster, der stadig holdes nede (som iOS).
            // Slet og shift har allerede virket ved tryk ned; mellemrum i trackpad-tilstand slippes ikke.
            for (ot, v) in active where v.key.kind != .delete && v.key.kind != .shift && !(v.key.kind == .space && trackpad) {
                active[ot] = nil
                release(v.key)
                if !v.committed { delegate?.keyUp(v.key) }
            }
            var tr = Track(key: k, start: p, path: [p])
            press(k)
            delegate?.keyDown(k)
            if commitOnDown, k.isChar, !trackpad {
                tr.committed = true
                delegate?.keyUp(k)
            }
            active[t] = tr
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard var v = active[t] else { continue }
            let p = t.location(in: self)
            if v.key.isChar, !trackpad {
                v.path.append(p)
                if v.swiping {
                    active[t] = v
                    drawTrail(v.path)
                    continue
                }
                // Swipe-skrivning: fingeren er trukket mere end ca. én tast væk fra et bogstav
                let pitch = v.key.rect.w + L.gap
                if swipeEnabled, active.count == 1, isLetter(v.key),
                   hypot(p.x - v.start.x, p.y - v.start.y) > CGFloat(pitch) * 1.15 {
                    v.swiping = true
                    release(v.key)
                    popup.hide()
                    if v.committed { v.committed = false; delegate?.swipeBegan(retracting: v.key) }
                    active[t] = v
                    drawTrail(v.path)
                    continue
                }
                // Glid til en anden tast (som iOS), men kun når fingeren tydeligt er ude af den første tast,
                // så små rystelser ved kanten ikke giver forkerte bogstaver.
                if !v.committed, let n = Keyboard.hit(defs, x: Double(p.x), y: Double(p.y)), n != v.key, n.isChar {
                    let r = v.key.rect
                    let out = max(r.x - Double(p.x), Double(p.x) - r.maxX, r.y - Double(p.y), Double(p.y) - r.maxY)
                    if out > 6 {
                        release(v.key)
                        v.key = n
                        press(n)
                    }
                }
                active[t] = v
            } else {
                delegate?.keyMoved(v.key, dx: p.x - v.start.x)
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let v = active[t] else { continue }
            active[t] = nil
            if v.swiping {
                var path = v.path
                path.append(t.location(in: self))
                fadeTrail()
                delegate?.swiped(path)
                continue
            }
            release(v.key)
            if !v.committed { delegate?.keyUp(v.key) }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let v = active[t] else { continue }
            active[t] = nil
            release(v.key)
            if v.swiping { fadeTrail(); continue }
            if v.committed { continue }
            // iOS afbryder nogle gange et tryk nær skærmens bund (systemets greb). Et bogstav skal stadig skrives.
            if v.key.isChar {
                delegate?.keyUp(v.key)
            } else {
                delegate?.keyCancelled(v.key)
            }
        }
    }
}
