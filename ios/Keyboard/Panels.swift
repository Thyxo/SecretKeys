import UIKit

/// Info-menu inde i tastaturet (åbnes fra den hemmelige værktøjslinje eller et swipe).
/// Viser præcis hvor der sendes hen, status, force-ord og grebene. Dækker tastområdet og kan rulles.
final class InfoPanel: UIView {
    enum Action {
        case toggleForce, togglePeek, toggleCursor, selectWord(Int), newWord, editRoom, sendTest, reset, close
    }
    var onAction: ((Action) -> Void)?

    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private var theme = Theme(dark: false)

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous
        clipsToBounds = true
        scroll.alwaysBounceVertical = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        stack.axis = .vertical
        stack.spacing = 7
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -8),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -16),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    private func button(_ title: String, on: Bool? = nil, action: Action) -> UIButton {
        var c = UIButton.Configuration.filled()
        c.title = title
        c.baseBackgroundColor = on == true ? theme.orange : theme.panelRow
        c.baseForegroundColor = on == true ? .black : theme.text
        c.cornerStyle = .medium
        c.contentInsets = NSDirectionalEdgeInsets(top: 7, leading: 8, bottom: 7, trailing: 8)
        c.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { a in
            var a = a; a.font = .systemFont(ofSize: 14, weight: .medium); return a
        }
        let b = UIButton(configuration: c)
        b.titleLabel?.lineBreakMode = .byTruncatingTail
        b.addAction(UIAction { [weak self] _ in self?.onAction?(action) }, for: .touchUpInside)
        return b
    }

    private func row(_ views: [UIView]) -> UIStackView {
        let r = UIStackView(arrangedSubviews: views)
        r.axis = .horizontal
        r.spacing = 6
        r.distribution = .fillEqually
        return r
    }

    private func text(_ s: String, size: CGFloat = 12.5, mono: Bool = false, color: UIColor? = nil) -> UILabel {
        let l = UILabel()
        l.text = s
        l.numberOfLines = 0
        l.font = mono ? .monospacedSystemFont(ofSize: size, weight: .regular) : .systemFont(ofSize: size)
        l.textColor = color ?? theme.text
        return l
    }

    private func heading(_ s: String) -> UILabel {
        let l = text(s.uppercased(), size: 11)
        l.textColor = theme.lang
        l.font = .systemFont(ofSize: 11, weight: .semibold)
        return l
    }

    func render(_ c: KeysConfig, theme: Theme, relay: String, fullAccess: Bool, sharedGroup: Bool, lastSent: String) {
        self.theme = theme
        backgroundColor = theme.panel
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        stack.addArrangedSubview(row([
            button("Force", on: c.forceArmed, action: .toggleForce),
            button("Peek", on: c.peek, action: .togglePeek),
            button("Markør", on: c.cursorPeek, action: .toggleCursor),
        ]))

        stack.addArrangedSubview(heading("Sender til"))
        stack.addArrangedSubview(text(c.endpoint, size: 12, mono: true))
        let ok = fullAccess ? "✓" : "✗"
        stack.addArrangedSubview(text("\(ok) Fuld adgang · Relæ: \(relay) · App Group: \(sharedGroup ? "ja" : "nej")", size: 12,
                                      color: fullAccess ? theme.text : theme.orange))
        stack.addArrangedSubview(text("Felter: googleLive (mens der skrives) · google (retur/luk/markør) · keys. Læses af Peek-appen og SecretKeys' Peek-fane med samme rum.", size: 11.5, color: theme.lang))
        if c.notify, let n = c.notifyURL {
            stack.addArrangedSubview(text("Notifikation (ntfy): \(n.components(separatedBy: "?").first ?? n)", size: 12, mono: true))
        }
        if !lastSent.isEmpty {
            stack.addArrangedSubview(text("Sidst sendt: \(lastSent)", size: 12))
        }

        stack.addArrangedSubview(heading("Force-ord (nu: \(c.forceWord.isEmpty ? "–" : c.forceWord))"))
        let sc = UIScrollView()
        sc.showsHorizontalScrollIndicator = false
        let chips = UIStackView()
        chips.axis = .horizontal
        chips.spacing = 6
        chips.translatesAutoresizingMaskIntoConstraints = false
        sc.addSubview(chips)
        NSLayoutConstraint.activate([
            chips.leadingAnchor.constraint(equalTo: sc.contentLayoutGuide.leadingAnchor),
            chips.trailingAnchor.constraint(equalTo: sc.contentLayoutGuide.trailingAnchor),
            chips.topAnchor.constraint(equalTo: sc.contentLayoutGuide.topAnchor),
            chips.bottomAnchor.constraint(equalTo: sc.contentLayoutGuide.bottomAnchor),
            chips.heightAnchor.constraint(equalTo: sc.frameLayoutGuide.heightAnchor),
            sc.heightAnchor.constraint(equalToConstant: 34),
        ])
        for (i, w) in c.forceWords.enumerated() where !w.isEmpty {
            chips.addArrangedSubview(button(w, on: c.liveForce.isEmpty && i == c.forceIndex, action: .selectWord(i)))
        }
        chips.addArrangedSubview(button("+ Nyt ord", action: .newWord))
        stack.addArrangedSubview(sc)

        stack.addArrangedSubview(row([
            button("Rum …", action: .editRoom),
            button("Send test", action: .sendTest),
            button("Nulstil", action: .reset),
        ]))

        stack.addArrangedSubview(heading("Greb på forslagsbjælken"))
        let lines = BarGesture.allCases.map { "\($0.label): \(c.action(for: $0).label)" }
        stack.addArrangedSubview(text(lines.joined(separator: "\n"), size: 12))
        stack.addArrangedSubview(button("Luk", action: .close))
        scroll.setContentOffset(.zero, animated: false)
    }
}

/// Simpel emoji-side (tredjepartstastaturer kan ikke åbne systemets emoji-tastatur)
final class EmojiPanel: UIView {
    var onEmoji: ((String) -> Void)?
    var onABC: (() -> Void)?
    var onDelete: (() -> Void)?

    static let emojis = Array("😀😂🥹😊😍🥰😘😉😎🤩🤔🙄😅😭😡🥳😴🤯🫶👍👏🙏💪👀🔥✨🎉❤️💛💙💚🖤🤍💯✅⭐️🌞🌙☕️🍕🍔🍺🎂🎁⚽️🎵📷🚗✈️🏠🐶🐱🌹🍀").map(String.init)

    private let scroll = UIScrollView()
    private var buttons: [UIButton] = []
    private let abc = UIButton(type: .system)
    private let del = UIButton(type: .system)
    private var theme = Theme(dark: false)

    override init(frame: CGRect) {
        super.init(frame: frame)
        scroll.showsHorizontalScrollIndicator = false
        addSubview(scroll)
        for e in Self.emojis {
            let b = UIButton(type: .custom)
            b.setTitle(e, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 30)
            b.addAction(UIAction { [weak self] _ in self?.onEmoji?(e) }, for: .touchUpInside)
            scroll.addSubview(b)
            buttons.append(b)
        }
        abc.setTitle("ABC", for: .normal)
        abc.titleLabel?.font = .systemFont(ofSize: CGFloat(L.smallFont))
        abc.addAction(UIAction { [weak self] _ in self?.onABC?() }, for: .touchUpInside)
        del.setImage(UIImage(systemName: "delete.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18)), for: .normal)
        del.addAction(UIAction { [weak self] _ in self?.onDelete?() }, for: .touchUpInside)
        addSubview(abc); addSubview(del)
    }

    required init?(coder: NSCoder) { fatalError() }

    func style(_ t: Theme) {
        theme = t
        abc.tintColor = t.text
        del.tintColor = t.text
        for b in [abc, del] { b.backgroundColor = t.key; b.layer.cornerRadius = L.radius }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let rowsH = bounds.height - 54
        scroll.frame = CGRect(x: 0, y: 4, width: bounds.width, height: rowsH)
        let cell: CGFloat = 46, rows = max(1, Int(rowsH / cell))
        for (i, b) in buttons.enumerated() {
            let col = i / rows, r = i % rows
            b.frame = CGRect(x: 6 + CGFloat(col) * cell, y: CGFloat(r) * cell, width: cell, height: cell)
        }
        scroll.contentSize = CGSize(width: 12 + CGFloat((buttons.count + rows - 1) / rows) * cell, height: rowsH)
        let y = bounds.height - CGFloat(L.keyH) - CGFloat(L.bottomPad)
        abc.frame = CGRect(x: CGFloat(L.side), y: y, width: CGFloat(L.numW), height: CGFloat(L.keyH))
        del.frame = CGRect(x: bounds.width - CGFloat(L.side) - CGFloat(L.shiftW), y: y, width: CGFloat(L.shiftW), height: CGFloat(L.keyH))
    }
}
