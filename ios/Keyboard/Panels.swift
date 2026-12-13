import UIKit

/// Hemmelig menu inde i tastaturet (hold "123" i 1,2 sek.). Dækker tastområdet.
final class SecretPanel: UIView {
    enum Action {
        case toggleForce, togglePeek, togglePopups, selectWord(Int), newWord, editRoom, ghostNow, shortcutNow, reset, close
    }
    var onAction: ((Action) -> Void)?

    private let stack = UIStackView()
    private let status = UILabel()
    private var theme = Theme(dark: false)

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous
        stack.axis = .vertical
        stack.spacing = 7
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 8),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    private func button(_ title: String, on: Bool? = nil, action: Action) -> UIButton {
        var c = UIButton.Configuration.filled()
        c.title = title
        c.baseBackgroundColor = on == true ? theme.green : theme.panelRow
        c.baseForegroundColor = on == true ? .white : theme.text
        c.cornerStyle = .medium
        c.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8)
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

    func render(_ c: KeysConfig, theme: Theme, relay: String, fullAccess: Bool, sharedGroup: Bool) {
        self.theme = theme
        backgroundColor = theme.panel
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        status.font = .systemFont(ofSize: 11.5, weight: .regular)
        status.textColor = theme.lang
        status.numberOfLines = 2
        let room = c.hasRoom ? c.roomClean : "–"
        status.text = "Rum: \(room) · Relæ: \(relay) · Fuld adgang: \(fullAccess ? "ja" : "NEJ") · App Group: \(sharedGroup ? "ja" : "nej")\nForce-ord nu: \(c.forceWord.isEmpty ? "–" : c.forceWord)"
        stack.addArrangedSubview(status)

        stack.addArrangedSubview(row([
            button("Force", on: c.forceArmed, action: .toggleForce),
            button("Peek", on: c.peek, action: .togglePeek),
            button("Popup", on: c.popups, action: .togglePopups),
        ]))

        // Force-ord som chips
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
            button("Spøgelse ▶︎", action: .ghostNow),
            button("Genvej ▶︎", action: .shortcutNow),
        ]))
        stack.addArrangedSubview(row([
            button("Nulstil", action: .reset),
            button("Luk", action: .close),
        ]))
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
