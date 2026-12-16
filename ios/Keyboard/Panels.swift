import UIKit

/// Info-menu inde i tastaturet (åbnes fra den hemmelige værktøjslinje eller et swipe).
/// Alt står på én side uden at rulle (så intet bliver klippet): status, til/fra, force-ord, rum/test/vibration.
/// Lukkes med ✕ i værktøjslinjen.
final class InfoPanel: UIView {
    enum Action {
        case toggleForce, toggleLetters, togglePeek, toggleCursor, toggleVibration
        case selectWord(Int), newWord, editRoom, sendTest, loadConfig, reset, close, setPos(Int)
    }
    var onAction: ((Action) -> Void)?

    private let stack = UIStackView()
    private let chipScroll = UIScrollView()
    private let chips = UIStackView()
    private var theme = Theme(dark: false)
    private var selectedChip: UIView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous
        clipsToBounds = true
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
        ])
        // Force-ordene ruller vandret i hele panelets bredde, med luft i begge ender
        chipScroll.showsHorizontalScrollIndicator = false
        chipScroll.contentInset = UIEdgeInsets(top: 0, left: 10, bottom: 0, right: 10)
        chipScroll.clipsToBounds = true
        chips.axis = .horizontal
        chips.spacing = 6
        chips.translatesAutoresizingMaskIntoConstraints = false
        chipScroll.addSubview(chips)
        NSLayoutConstraint.activate([
            chips.leadingAnchor.constraint(equalTo: chipScroll.contentLayoutGuide.leadingAnchor),
            chips.trailingAnchor.constraint(equalTo: chipScroll.contentLayoutGuide.trailingAnchor),
            chips.topAnchor.constraint(equalTo: chipScroll.contentLayoutGuide.topAnchor),
            chips.bottomAnchor.constraint(equalTo: chipScroll.contentLayoutGuide.bottomAnchor),
            chips.heightAnchor.constraint(equalTo: chipScroll.frameLayoutGuide.heightAnchor),
            chipScroll.heightAnchor.constraint(equalToConstant: 34),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    private func button(_ title: String, on: Bool? = nil, action: Action) -> UIButton {
        var c = UIButton.Configuration.filled()
        c.title = title
        c.baseBackgroundColor = on == true ? theme.orange : theme.panelRow
        c.baseForegroundColor = on == true ? .black : theme.text
        c.cornerStyle = .medium
        c.contentInsets = NSDirectionalEdgeInsets(top: 7, leading: 10, bottom: 7, trailing: 10)
        c.titleLineBreakMode = .byTruncatingTail
        c.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { a in
            var a = a; a.font = .systemFont(ofSize: 14, weight: .medium); return a
        }
        let b = UIButton(configuration: c)
        b.heightAnchor.constraint(equalToConstant: 34).isActive = true
        b.addAction(UIAction { [weak self] _ in self?.onAction?(action) }, for: .touchUpInside)
        return b
    }

    /// Række med lige brede knapper og 10 pt luft til kanterne
    private func row(_ views: [UIView]) -> UIView {
        let r = UIStackView(arrangedSubviews: views)
        r.axis = .horizontal
        r.spacing = 6
        r.distribution = .fillEqually
        return padded(r)
    }

    private func padded(_ v: UIView) -> UIView {
        let w = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        w.addSubview(v)
        NSLayoutConstraint.activate([
            v.leadingAnchor.constraint(equalTo: w.leadingAnchor, constant: 10),
            v.trailingAnchor.constraint(equalTo: w.trailingAnchor, constant: -10),
            v.topAnchor.constraint(equalTo: w.topAnchor),
            v.bottomAnchor.constraint(equalTo: w.bottomAnchor),
        ])
        return w
    }

    private func text(_ s: String, size: CGFloat = 13, color: UIColor? = nil, lines: Int = 1) -> UIView {
        let l = UILabel()
        l.text = s
        l.numberOfLines = lines
        l.lineBreakMode = .byTruncatingTail
        l.font = .systemFont(ofSize: size)
        l.textColor = color ?? theme.text
        return padded(l)
    }

    func render(_ c: KeysConfig, theme: Theme, relay: String, online: Bool, fullAccess: Bool, sharedGroup: Bool, lastSent: String, diag: String = "") {
        self.theme = theme
        backgroundColor = theme.panel
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        // 1. Status på én linje (orange hvis noget mangler)
        let good = fullAccess && c.hasRoom && online
        stack.addArrangedSubview(text("Rum: \(c.hasRoom ? c.roomClean : "–") · \(relay)",
                                      color: good ? theme.text : theme.orange))

        // 2. Det man slår til og fra
        stack.addArrangedSubview(row([
            button("Force", on: c.forceArmed, action: .toggleForce),
            button("Bogstav", on: c.lettersArmed, action: .toggleLetters),
            button("Peek", on: c.peek, action: .togglePeek),
            button("Liste", on: c.cursorPeek, action: .toggleCursor),
        ]))

        // 3. Force-ord (det valgte er orange)
        chips.arrangedSubviews.forEach { $0.removeFromSuperview() }
        selectedChip = nil
        for (i, w) in c.forceWords.enumerated() where !w.isEmpty {
            let on = c.liveForce.isEmpty && i == c.forceIndex
            let b = button(w, on: on, action: .selectWord(i))
            if on { selectedChip = b }
            chips.addArrangedSubview(b)
        }
        if !c.liveForce.isEmpty { chips.insertArrangedSubview(button(c.liveForce, on: true, action: .toggleForce), at: 0) }
        chips.addArrangedSubview(button("+ Nyt ord", action: .newWord))
        stack.addArrangedSubview(chipScroll)

        // 4. Rum, hent indstillinger, test, vibration, nulstil
        stack.addArrangedSubview(row([
            button("Rum …", action: .editRoom),
            button("Hent", action: .loadConfig),
            button("Test", action: .sendTest),
            button("Vibration", on: c.peekHaptics, action: .toggleVibration),
            button("Nulstil", action: .reset),
        ]))

        // 5. Akrostikon: tilskuerens tal (pladsen i hver linje). Erstatter "Sidst sendt" for at holde højden.
        if c.acrostic {
            let r = UIStackView(arrangedSubviews: (1...9).map { n in
                let b = button("\(n)", on: n == c.acroPos, action: .setPos(n))
                var cf = b.configuration; cf?.contentInsets = NSDirectionalEdgeInsets(top: 7, leading: 2, bottom: 7, trailing: 2)
                b.configuration = cf
                return b
            })
            r.axis = .horizontal
            r.spacing = 4
            r.distribution = .fillEqually
            stack.addArrangedSubview(padded(r))
        } else if !lastSent.isEmpty {
            stack.addArrangedSubview(text("Sidst sendt: \(lastSent)", size: 12, color: theme.lang))
        }
        if !diag.isEmpty, !c.acrostic {
            stack.addArrangedSubview(text(diag, size: 10, color: theme.lang, lines: 2))
        }
        layoutIfNeeded()
        // Vis det valgte force-ord
        var off = -chipScroll.contentInset.left
        if let s = selectedChip {
            off = min(max(-chipScroll.contentInset.left, s.frame.midX - chipScroll.bounds.width / 2),
                      max(-chipScroll.contentInset.left, chipScroll.contentSize.width - chipScroll.bounds.width + chipScroll.contentInset.right))
        }
        chipScroll.setContentOffset(CGPoint(x: off, y: 0), animated: false)
    }
}

/// Emoji-tastaturet som iOS 26: søgefelt øverst, fire rækker emojis der ruller vandret og en kategorilinje i bunden.
/// Søgning: tryk i feltet, så vises bogstaverne nedenunder (controlleren styrer tasterne) og resultaterne i én række.
final class EmojiPanel: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    enum Mode { case grid, search }
    var onEmoji: ((String) -> Void)?
    var onABC: (() -> Void)?
    var onDelete: (() -> Void)?
    var onSearch: (() -> Void)?

    /// Højden emoji-tastaturet er højere end bogstav-tastaturet (søgefeltet)
    static let extra: CGFloat = 52

    var mode: Mode = .grid { didSet { if mode != oldValue { apply() } } }
    var query = "" { didSet { if query != oldValue { updateResults() } } }

    private var theme = Theme(dark: false)
    private let field = UIView()
    private let fieldIcon = UIImageView()
    private let fieldText = UILabel()
    private let caret = UIView()
    private let grid: UICollectionView
    private let flow = UICollectionViewFlowLayout()
    private let catBar = UIView()
    private let abc = UIButton(type: .system)
    private let del = UIButton(type: .system)
    private var catButtons: [UIButton] = []
    private let catPill = UIView()
    private let results = UIScrollView()
    private var resultButtons: [UIButton] = []
    private var sections: [[String]] = []
    private var current = 0

    private static let recentKey = "secretkeys.emoji.recent"
    static var recent: [String] {
        get { UserDefaults.standard.stringArray(forKey: recentKey) ?? ["😂", "❤️", "👍", "😊", "😍", "🙏", "😭", "🔥"] }
        set { UserDefaults.standard.set(Array(newValue.prefix(32)), forKey: recentKey) }
    }

    override init(frame: CGRect) {
        flow.scrollDirection = .horizontal
        flow.minimumLineSpacing = 0
        flow.minimumInteritemSpacing = 0
        grid = UICollectionView(frame: .zero, collectionViewLayout: flow)
        super.init(frame: frame)
        clipsToBounds = true

        field.layer.cornerRadius = 19
        field.layer.cornerCurve = .continuous
        fieldIcon.image = UIImage(systemName: "magnifyingglass", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium))
        fieldIcon.contentMode = .center
        fieldText.font = .systemFont(ofSize: 17)
        caret.layer.cornerRadius = 1
        field.addSubview(fieldIcon); field.addSubview(fieldText); field.addSubview(caret)
        field.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(fieldTap)))
        addSubview(field)

        grid.backgroundColor = Theme.touchable
        grid.showsHorizontalScrollIndicator = false
        grid.dataSource = self
        grid.delegate = self
        grid.register(EmojiCell.self, forCellWithReuseIdentifier: "e")
        addSubview(grid)

        results.showsHorizontalScrollIndicator = false
        addSubview(results)

        catPill.layer.cornerRadius = 13
        catBar.addSubview(catPill)
        abc.setTitle("ABC", for: .normal)
        abc.titleLabel?.font = .systemFont(ofSize: 14, weight: .regular)
        abc.addAction(UIAction { [weak self] _ in self?.onABC?() }, for: .touchUpInside)
        catBar.addSubview(abc)
        let symbols = ["clock"] + EmojiData.categories.map { $0.symbol }
        for (i, sym) in symbols.enumerated() {
            let b = UIButton(type: .system)
            b.setImage(UIImage(systemName: sym, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .regular)), for: .normal)
            b.addAction(UIAction { [weak self] _ in self?.jump(to: i) }, for: .touchUpInside)
            catBar.addSubview(b)
            catButtons.append(b)
        }
        del.setImage(UIImage(systemName: "delete.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16)), for: .normal)
        del.addAction(UIAction { [weak self] _ in self?.onDelete?() }, for: .touchUpInside)
        catBar.addSubview(del)
        addSubview(catBar)
        reloadSections()
        apply()
    }

    required init?(coder: NSCoder) { fatalError() }

    func reloadSections() {
        sections = [Self.recent] + EmojiData.categories.map { $0.emojis }
        grid.reloadData()
    }

    func style(_ t: Theme) {
        theme = t
        field.backgroundColor = t.dark ? UIColor(white: 1, alpha: 0.12) : UIColor(white: 0, alpha: 0.07)
        fieldIcon.tintColor = t.lang
        caret.backgroundColor = t.blue
        abc.tintColor = t.barText
        del.tintColor = t.barText
        catButtons.forEach { $0.tintColor = t.lang }
        catPill.backgroundColor = t.dark ? UIColor(white: 1, alpha: 0.16) : UIColor(white: 0, alpha: 0.08)
        apply()
    }

    private func apply() {
        let search = mode == .search
        grid.isHidden = search
        catBar.isHidden = search
        results.isHidden = !search
        caret.isHidden = !search
        updateField()
        updateResults()
        highlight(current)
        setNeedsLayout()
    }

    private func updateField() {
        fieldText.text = query.isEmpty && mode == .grid ? "Beskriv en emoji" : (query.isEmpty ? "Beskriv en emoji" : query)
        fieldText.textColor = query.isEmpty ? theme.lang : theme.text
        setNeedsLayout()
    }

    private func updateResults() {
        updateField()
        resultButtons.forEach { $0.removeFromSuperview() }
        let list = query.trimmingCharacters(in: .whitespaces).isEmpty ? Self.recent : EmojiData.search(query)
        resultButtons = list.prefix(40).map { e in
            let b = UIButton(type: .custom)
            b.setTitle(e, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 32)
            b.addAction(UIAction { [weak self] _ in self?.picked(e) }, for: .touchUpInside)
            results.addSubview(b)
            return b
        }
        setNeedsLayout()
    }

    private func picked(_ e: String) {
        var r = Self.recent.filter { $0 != e }
        r.insert(e, at: 0)
        Self.recent = r
        onEmoji?(e)
    }

    @objc private func fieldTap() { if mode == .grid { onSearch?() } }

    /// I søgning dækker panelet kun feltet og resultatrækken; tasterne nedenunder skal kunne trykkes.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard bounds.contains(point) else { return false }
        return mode == .grid || point.y < Self.extra + CGFloat(L.barH) - 8
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let W = bounds.width
        // Målt på iOS 26-screenshots (393 pt): felt 10–48, rækker med 53,5 pt afstand, kategorilinje 20 pt over bunden
        field.frame = CGRect(x: 10, y: 10, width: W - 20, height: 38)
        fieldIcon.frame = CGRect(x: 8, y: 0, width: 24, height: 38)
        let tw = min(field.bounds.width - 50, fieldText.intrinsicContentSize.width)
        fieldText.frame = CGRect(x: 36, y: 0, width: max(tw, 10), height: 38)
        let cx = query.isEmpty ? 36 : fieldText.frame.maxX + 1
        caret.frame = CGRect(x: cx, y: 9, width: 2, height: 20)

        let barCY = bounds.height - 20
        let gridTop: CGFloat = 60
        let gridH = max(0, barCY - 16 - gridTop)
        grid.frame = CGRect(x: 0, y: gridTop, width: W, height: gridH)
        flow.itemSize = CGSize(width: 53, height: floor(gridH / 4))
        flow.sectionInset = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: 6)
        flow.invalidateLayout()

        catBar.frame = CGRect(x: 0, y: barCY - 16, width: W, height: 32)
        abc.frame = CGRect(x: 4, y: 0, width: 40, height: 32)
        del.frame = CGRect(x: W - 44, y: 0, width: 40, height: 32)
        let a: CGFloat = 50, b = W - 50
        let step = (b - a) / CGFloat(catButtons.count)
        for (i, btn) in catButtons.enumerated() {
            btn.frame = CGRect(x: a + CGFloat(i) * step, y: 0, width: step, height: 32)
        }
        highlight(current)

        // Søgeresultater: én række under feltet (hvor forslagsbjælken plejer at være)
        let ry = Self.extra + CGFloat(L.barTextY) - 22
        results.frame = CGRect(x: 0, y: ry, width: W, height: 44)
        for (i, btn) in resultButtons.enumerated() {
            btn.frame = CGRect(x: 6 + CGFloat(i) * 50, y: 0, width: 50, height: 44)
        }
        results.contentSize = CGSize(width: 12 + CGFloat(resultButtons.count) * 50, height: 44)
    }

    private func highlight(_ i: Int) {
        current = i
        guard catButtons.indices.contains(i) else { return }
        let f = catButtons[i].frame
        catPill.frame = CGRect(x: f.midX - 13, y: f.midY - 13, width: 26, height: 26)
        for (j, b) in catButtons.enumerated() { b.tintColor = j == i ? theme.text : theme.lang }
    }

    private func jump(to section: Int) {
        guard sections.indices.contains(section) else { return }
        highlight(section)
        guard !sections[section].isEmpty, let a = grid.layoutAttributesForItem(at: IndexPath(item: 0, section: section)) else {
            if section == 0 { grid.setContentOffset(.zero, animated: false) }
            return
        }
        let maxX = max(0, grid.contentSize.width - grid.bounds.width)
        grid.setContentOffset(CGPoint(x: min(max(0, a.frame.minX - 6), maxX), y: 0), animated: false)
    }

    func scrollViewDidScroll(_ s: UIScrollView) {
        guard s === grid else { return }
        let x = s.contentOffset.x + 30
        let visible = grid.indexPathsForVisibleItems.filter { (grid.layoutAttributesForItem(at: $0)?.frame.maxX ?? 0) > x }
        if let first = visible.min() { if first.section != current { highlight(first.section) } }
    }

    // MARK: Data
    func numberOfSections(in collectionView: UICollectionView) -> Int { sections.count }
    func collectionView(_ c: UICollectionView, numberOfItemsInSection s: Int) -> Int { sections[s].count }
    func collectionView(_ c: UICollectionView, cellForItemAt i: IndexPath) -> UICollectionViewCell {
        let cell = c.dequeueReusableCell(withReuseIdentifier: "e", for: i) as! EmojiCell
        cell.label.text = sections[i.section][i.item]
        return cell
    }
    func collectionView(_ c: UICollectionView, didSelectItemAt i: IndexPath) {
        let e = sections[i.section][i.item]
        var r = Self.recent.filter { $0 != e }
        r.insert(e, at: 0)
        Self.recent = r
        onEmoji?(e)
    }
}

final class EmojiCell: UICollectionViewCell {
    let label = UILabel()
    override init(frame: CGRect) {
        super.init(frame: frame)
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 34)
        contentView.addSubview(label)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); label.frame = contentView.bounds }
    override var isHighlighted: Bool { didSet { contentView.alpha = isHighlighted ? 0.4 : 1 } }
}
