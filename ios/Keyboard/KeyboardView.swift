import UIKit

enum ShiftState { case off, on, locked }

/// Hvordan returtasten ser ud (afhænger af tekstfeltets returnKeyType)
struct ReturnLook: Equatable {
    var title: String?       // nil = ikon ⏎
    var blue = false
    var enabled = true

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
        shape.fillColor = theme.key.cgColor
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
    private var active: [UITouch: (key: KeyDef, start: CGPoint)] = [:]
    private var builtWidth: CGFloat = 0

    var enableInputClicksWhenVisible: Bool { true }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        isExclusiveTouch = false
        backgroundColor = .clear
        addSubview(popup)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        if abs(bounds.width - builtWidth) > 0.5 { rebuild() }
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
                if let t = returnLook.title {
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
        if !active.values.contains(where: { $0.key.isChar && $0.key != k }) { popup.hide() }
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
    }

    // MARK: Berøring
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self)
            guard let k = Keyboard.hit(defs, x: Double(p.x), y: Double(p.y)) else { continue }
            // Hurtig skrivning: et nyt tryk afslutter de taster, der stadig holdes nede (som iOS).
            // Slet og shift har allerede virket ved tryk ned; mellemrum i trackpad-tilstand slippes ikke.
            for (ot, v) in active where v.key.kind != .delete && v.key.kind != .shift && !(v.key.kind == .space && trackpad) {
                active[ot] = nil
                release(v.key)
                delegate?.keyUp(v.key)
            }
            active[t] = (k, p)
            press(k)
            delegate?.keyDown(k)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let v = active[t] else { continue }
            let p = t.location(in: self)
            if v.key.isChar, !trackpad {
                if let n = Keyboard.hit(defs, x: Double(p.x), y: Double(p.y)), n != v.key, n.isChar {
                    release(v.key)
                    active[t] = (n, v.start)
                    press(n)
                }
            } else {
                delegate?.keyMoved(v.key, dx: p.x - v.start.x)
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let v = active[t] else { continue }
            active[t] = nil
            release(v.key)
            delegate?.keyUp(v.key)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let v = active[t] else { continue }
            active[t] = nil
            release(v.key)
            delegate?.keyCancelled(v.key)
        }
    }
}
