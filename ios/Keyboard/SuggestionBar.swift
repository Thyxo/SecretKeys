import UIKit

struct Suggestion: Equatable {
    enum Kind { case keepTyped, replace, predict }
    var text: String          // det der indsættes
    var shown: String         // det der vises (fx med citationstegn)
    var kind: Kind
    var highlighted = false   // autokorrektur-kandidat (grå pille)
}

/// Forslagsbjælken øverst (tre felter som iOS). Bruges også til korte statusbeskeder og til redigering i den hemmelige menu.
final class SuggestionBar: UIView {
    enum Zone { case left, center, right }

    var onTap: ((Suggestion) -> Void)?
    var onHold: ((Zone) -> Void)?
    var onEditDone: ((Bool) -> Void)?      // true = gem, false = annullér

    var theme = Theme(dark: false) { didSet { apply() } }
    private(set) var items: [Suggestion] = []

    private let slots = (0..<3).map { _ in UILabel() }
    private let seps = (0..<2).map { _ in UIView() }
    private let pill = UIView()
    private let message = UILabel()
    private let cancelBtn = UIButton(type: .system)
    private let saveBtn = UIButton(type: .system)
    private var messageTimer: Timer?
    private var editing = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        pill.layer.cornerRadius = 15
        pill.layer.cornerCurve = .continuous
        pill.isHidden = true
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
        message.isHidden = true
        addSubview(message)
        for (b, t, ok) in [(cancelBtn, "Annullér", false), (saveBtn, "Gem", true)] {
            b.setTitle(t, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 16, weight: ok ? .semibold : .regular)
            b.isHidden = true
            b.addAction(UIAction { [weak self] _ in self?.onEditDone?(ok) }, for: .touchUpInside)
            addSubview(b)
        }
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap(_:))))
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(hold(_:)))
        hold.minimumPressDuration = 0.8
        addGestureRecognizer(hold)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width / 3, cy = CGFloat(L.barTextY)
        for (i, s) in slots.enumerated() {
            s.frame = CGRect(x: CGFloat(i) * w + 6, y: cy - 14, width: w - 12, height: 28)
        }
        for (i, v) in seps.enumerated() {
            v.frame = CGRect(x: CGFloat(i + 1) * w - 0.5, y: cy - 11.5, width: 1 / UIScreen.main.scale + 0.34, height: 23)
        }
        message.frame = CGRect(x: 12, y: cy - 14, width: bounds.width - 24, height: 28)
        cancelBtn.frame = CGRect(x: 4, y: cy - 16, width: 90, height: 32)
        saveBtn.frame = CGRect(x: bounds.width - 70, y: cy - 16, width: 66, height: 32)
        if editing { message.frame = CGRect(x: 96, y: cy - 14, width: bounds.width - 170, height: 28) }
        layoutPill()
    }

    private func layoutPill() {
        guard let i = items.firstIndex(where: { $0.highlighted }), i < 3 else { pill.isHidden = true; return }
        let w = bounds.width / 3
        let tw = min(w - 8, (slots[i].intrinsicContentSize.width) + 28)
        pill.frame = CGRect(x: CGFloat(i) * w + (w - tw) / 2, y: CGFloat(L.barTextY) - 15, width: tw, height: 30)
        pill.isHidden = editing || !message.isHidden
    }

    func set(_ new: [Suggestion]) {
        guard !editing else { return }
        items = Array(new.prefix(3))
        while items.count < 3 { items.append(Suggestion(text: "", shown: "", kind: .predict)) }
        for (i, s) in slots.enumerated() { s.text = items[i].shown }
        apply()
        setNeedsLayout()
    }

    func apply() {
        for (i, s) in slots.enumerated() {
            s.textColor = items.indices.contains(i) && items[i].highlighted && theme.dark ? .white : theme.barText
            s.isHidden = editing || !message.isHidden
        }
        // Skillestreger skjules ved siden af pillen (som iOS)
        let hi = items.firstIndex { $0.highlighted }
        for (i, v) in seps.enumerated() {
            v.backgroundColor = theme.separator
            v.isHidden = editing || !message.isHidden || hi == i || hi == i + 1
        }
        pill.backgroundColor = theme.pill
        message.textColor = theme.barText
        saveBtn.tintColor = theme.blue
        cancelBtn.tintColor = theme.barText
        layoutPill()
    }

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

    /// Redigering fra den hemmelige menu: viser bufferen med Annullér/Gem
    func showEditing(_ text: String?) {
        editing = text != nil
        messageTimer?.invalidate()
        message.isHidden = !editing
        message.text = (text ?? "") + "|"
        message.textColor = theme.barText
        cancelBtn.isHidden = !editing
        saveBtn.isHidden = !editing
        apply()
        setNeedsLayout()
    }

    private func zone(_ x: CGFloat) -> Zone {
        x < bounds.width / 3 ? .left : (x > bounds.width * 2 / 3 ? .right : .center)
    }

    @objc private func tap(_ g: UITapGestureRecognizer) {
        guard !editing, message.isHidden else { return }
        let i = min(2, max(0, Int(g.location(in: self).x / (bounds.width / 3))))
        guard items.indices.contains(i), !items[i].text.isEmpty || items[i].kind == .keepTyped else { return }
        let s = slots[i]
        UIView.animate(withDuration: 0.08, animations: { s.alpha = 0.4 }) { _ in UIView.animate(withDuration: 0.15) { s.alpha = 1 } }
        onTap?(items[i])
    }

    @objc private func hold(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, !editing else { return }
        onHold?(zone(g.location(in: self).x))
    }
}
