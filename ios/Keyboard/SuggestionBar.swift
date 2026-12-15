import UIKit

struct Suggestion: Equatable {
    enum Kind { case keepTyped, replace, predict, swipeAlt }
    var text: String          // det der indsættes
    var shown: String         // det der vises (fx med citationstegn)
    var kind: Kind
    var highlighted = false   // autokorrektur-kandidat (grå pille)
}

/// Knapper i den hemmelige værktøjslinje (åbnes med et swipe på bjælken)
enum ToolItem: CaseIterable {
    case close, force, letters, nextWord, peek, cursor, ghost, shortcut, info

    var symbol: String {
        switch self {
        case .close: return "xmark"
        case .force: return "character.cursor.ibeam"
        case .letters: return "textformat.abc"
        case .nextWord: return "lightbulb.fill"
        case .peek: return "paperplane.fill"
        case .cursor: return "list.bullet"
        case .ghost: return "scribble"
        case .shortcut: return "command"
        case .info: return "info.circle"
        }
    }
}

/// Forslagsbjælken øverst (tre felter som iOS). Har også:
///  • hemmelige swipes på de tre ord (ned) og hen over bjælken (højre/venstre)
///  • en hemmelig ikon-værktøjslinje (KeyFX-agtig)
///  • korte statusbeskeder og redigering fra info-menuen
final class SuggestionBar: UIView {
    var onTap: ((Suggestion) -> Void)?
    var onGesture: ((BarGesture) -> Void)?
    var onTool: ((ToolItem) -> Void)?
    var onMiss: ((Double, Double) -> Void)?   // bevægelse, der hverken var tryk eller greb (øvetilstand)
    var onEditDone: ((Bool) -> Void)?      // true = gem, false = annullér

    var theme = Theme(dark: false) { didSet { if theme.dark != oldValue.dark { apply() } } }
    private(set) var items: [Suggestion] = []
    private(set) var toolbarOpen = false

    /// Første synlige y i bjælken. iOS 26 lægger en kant over tredjepartstastaturer i Apples egne apps,
    /// som vi ikke kan tegne i (forum: developer.apple.com/forums/thread/800838). 0 = hele bjælken er synlig.
    var visibleTop: CGFloat = 0 { didSet { if visibleTop != oldValue { setNeedsLayout() } } }

    // Apples forslags-pille (målt på iOS 26, 393 pt): hele feltets bredde, 37,7 pt høj, centreret om teksten.
    private static let pillH: CGFloat = 37.7
    /// Pillens top og bund (bjælkens koordinater). Teksten står ALTID hvor Apples står (målt i Safari: midt mellem
    /// glassets top og første tasterække). Kan Apples pille ikke ses helt, bliver den lavere, men næsten centreret om teksten.
    private var pillBand: (top: CGFloat, bottom: CGFloat) {
        let cy = CGFloat(L.barTextY)
        let top = cy - Self.pillH / 2, bottom = cy + Self.pillH / 2
        if visibleTop <= top { return (top, bottom) }
        return (visibleTop + 1, bottom)     // samme bund som Apples; det fremhævede ord centreres i pillen
    }
    /// Midten af forslagsteksten (fast, som hos Apple)
    private var textCY: CGFloat { CGFloat(L.barTextY) }

    private let slots = (0..<3).map { _ in UILabel() }
    private let seps = (0..<2).map { _ in UIView() }
    private let pill = UIView()
    private let message = UILabel()
    private let cancelBtn = UIButton(type: .system)
    private let saveBtn = UIButton(type: .system)
    private let tools = UIView()
    private var toolButtons: [ToolItem: UIButton] = [:]
    private var toolStates: [ToolItem: Bool] = [:]
    private var messageTimer: Timer?
    private var editing = false
    private var touchStart: CGPoint?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Theme.touchable
        isMultipleTouchEnabled = false
        pill.layer.cornerRadius = 15
        pill.layer.cornerCurve = .continuous
        pill.isHidden = true
        pill.isUserInteractionEnabled = false
        addSubview(pill)
        for s in slots {
            s.textAlignment = .center
            s.font = .systemFont(ofSize: CGFloat(L.barFont))
            s.lineBreakMode = .byTruncatingMiddle
            addSubview(s)
        }
        seps.forEach { addSubview($0) }
        message.textAlignment = .center
        message.font = .systemFont(ofSize: 15, weight: .medium)
        message.adjustsFontSizeToFitWidth = true
        message.minimumScaleFactor = 0.6
        message.isHidden = true
        addSubview(message)
        for (b, t, ok) in [(cancelBtn, "Annullér", false), (saveBtn, "Gem", true)] {
            b.setTitle(t, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 16, weight: ok ? .semibold : .regular)
            b.isHidden = true
            b.addAction(UIAction { [weak self] _ in self?.onEditDone?(ok) }, for: .touchUpInside)
            addSubview(b)
        }
        tools.isHidden = true
        addSubview(tools)
        for t in ToolItem.allCases {
            let b = UIButton(type: .custom)
            b.setImage(UIImage(systemName: t.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: t == .close ? 13 : 18, weight: t == .close ? .bold : .regular)), for: .normal)
            b.addAction(UIAction { [weak self] _ in self?.onTool?(t) }, for: .touchUpInside)
            if t == .close { b.layer.cornerRadius = 15 }
            tools.addSubview(b)
            toolButtons[t] = b
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width / 3, cy = textCY
        let band = pillBand, pc = (band.top + band.bottom) / 2
        for (i, s) in slots.enumerated() {
            // Ordet i pillen står midt i den (pillen kan være rykket ned under iOS' kant); de andre som Apples
            let y = items.indices.contains(i) && items[i].highlighted && !editing && !toolbarOpen ? pc : cy
            s.frame = CGRect(x: CGFloat(i) * w + 6, y: y - 14, width: w - 12, height: 28)
        }
        let hair = 1 / max(1, traitCollection.displayScale) + 0.34
        for (i, v) in seps.enumerated() {
            v.frame = CGRect(x: CGFloat(i + 1) * w - 0.5, y: cy - 11.5, width: hair, height: 23)
        }
        message.frame = CGRect(x: 12, y: cy - 14, width: bounds.width - 24, height: 28)
        cancelBtn.frame = CGRect(x: 4, y: cy - 16, width: 90, height: 32)
        saveBtn.frame = CGRect(x: bounds.width - 70, y: cy - 16, width: 66, height: 32)
        if editing { message.frame = CGRect(x: 96, y: cy - 14, width: bounds.width - 170, height: 28) }
        tools.frame = CGRect(x: 0, y: cy - 20, width: bounds.width, height: 40)
        let order = ToolItem.allCases
        let step = (bounds.width - 16) / CGFloat(order.count)
        for (i, t) in order.enumerated() {
            guard let b = toolButtons[t] else { continue }
            if t == .close {
                b.frame = CGRect(x: 8 + (step - 30) / 2, y: 5, width: 30, height: 30)
            } else {
                b.frame = CGRect(x: 8 + CGFloat(i) * step, y: 0, width: step, height: 40)
            }
        }
        layoutPill()
    }

    private func layoutPill() {
        guard let i = items.firstIndex(where: { $0.highlighted }), i < 3 else { pill.isHidden = true; return }
        let w = bounds.width / 3
        let b = pillBand
        pill.frame = CGRect(x: CGFloat(i) * w, y: b.top, width: w, height: b.bottom - b.top)
        pill.layer.cornerRadius = (b.bottom - b.top) / 2
        pill.isHidden = editing || toolbarOpen || !message.isHidden
    }

    func set(_ new: [Suggestion]) {
        var n = Array(new.prefix(3))
        while n.count < 3 { n.append(Suggestion(text: "", shown: "", kind: .predict)) }
        guard n != items else { return }
        items = n
        for (i, s) in slots.enumerated() { s.text = items[i].shown }
        apply()
        setNeedsLayout()
    }

    func apply() {
        let hide = editing || toolbarOpen || !message.isHidden
        for (i, s) in slots.enumerated() {
            s.textColor = items.indices.contains(i) && items[i].highlighted && theme.dark ? .white : theme.barText
            s.isHidden = hide
        }
        // Skillestreger skjules ved siden af pillen (som iOS)
        let hi = items.firstIndex { $0.highlighted }
        for (i, v) in seps.enumerated() {
            v.backgroundColor = theme.separator
            v.isHidden = hide || hi == i || hi == i + 1
        }
        pill.backgroundColor = theme.pill
        message.textColor = theme.barText
        saveBtn.tintColor = theme.blue
        cancelBtn.tintColor = theme.barText
        tools.isHidden = !toolbarOpen || editing
        for (t, b) in toolButtons {
            let on = toolStates[t] == true
            b.tintColor = t == .close ? theme.text : (on ? theme.orange : theme.barText)
            b.backgroundColor = t == .close ? theme.pill : .clear
        }
        layoutPill()
    }

    // MARK: Værktøjslinje

    func showToolbar(_ states: [ToolItem: Bool]) {
        toolStates = states
        let wasOpen = toolbarOpen
        toolbarOpen = true
        message.isHidden = true
        apply()
        if !wasOpen {
            tools.alpha = 0
            tools.transform = CGAffineTransform(translationX: -24, y: 0)
            UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut]) {
                self.tools.alpha = 1
                self.tools.transform = .identity
            }
        }
    }

    func hideToolbar() {
        guard toolbarOpen else { return }
        toolbarOpen = false
        apply()
    }

    // MARK: Beskeder og redigering

    /// Kort besked i bjælken (fx "✓ Indstillinger hentet"). Forsvinder af sig selv.
    func flashMessage(_ text: String, seconds: TimeInterval = 2) {
        messageTimer?.invalidate()
        message.text = text
        message.isHidden = false
        apply()
        messageTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            guard let self, !self.editing else { return }
            self.message.isHidden = true
            self.apply()
        }
    }

    /// Redigering fra info-menuen: viser bufferen med Annullér/Gem
    func showEditing(_ text: String?) {
        editing = text != nil
        messageTimer?.invalidate()
        message.isHidden = !editing
        message.text = (text ?? "") + "|"
        cancelBtn.isHidden = !editing
        saveBtn.isHidden = !editing
        apply()
        setNeedsLayout()
    }

    // MARK: Berøring: tryk = forslag, swipe = hemmeligt greb

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchStart = touches.first?.location(in: self)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { touchStart = nil }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let s = touchStart, let e = touches.first?.location(in: self) else { return }
        touchStart = nil
        guard !editing else { return }
        let slot = min(2, max(0, Int(s.x / (bounds.width / 3))))
        if let g = BarGesture.classify(dx: Double(e.x - s.x), dy: Double(e.y - s.y), slot: slot) {
            onGesture?(g)
            return
        }
        guard abs(e.x - s.x) < 14, abs(e.y - s.y) < 14 else { onMiss?(Double(e.x - s.x), Double(e.y - s.y)); return }
        guard !toolbarOpen, message.isHidden else { return }
        guard items.indices.contains(slot), !items[slot].text.isEmpty else { return }
        let l = slots[slot]
        UIView.animate(withDuration: 0.08, animations: { l.alpha = 0.4 }) { _ in UIView.animate(withDuration: 0.15) { l.alpha = 1 } }
        onTap?(items[slot])
    }
}
