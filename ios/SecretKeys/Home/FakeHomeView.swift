// Den falske hjemmeskærm efter oplåsning (UIKit, som fakehome.js/RePhoto): siderne glider som på iPhone
// (fjeder uden bounce, gummibånd ved kanterne, grib en side midt i en animation), ikonet bliver mørkt,
// når det trykkes, og prikkerne følger med. 3 tryk på et tomt sted inden for 4 sek. = lås igen.
// Røde badges (notifikationstal) tegnes over de valgte ikoner og glider med siden.
import SwiftUI
import UIKit

/// Et rødt notifikationstal på et ikon
struct HomeBadge: Equatable {
    var page: Int, row: Int, col: Int
    var label: String
}

extension HomeGeo {
    /// Kan feltet få et badge (der står et ikon)? Uden målte felter tæller alle felter.
    func canBadge(_ c: LockBadges.Cell) -> Bool {
        guard c.page >= 0, c.page < 3, c.row < rows.count, c.col < cols.count else { return false }
        return occupied.count == 3 ? hasIcon(page: c.page, Cell(row: c.row, col: c.col)) : true
    }

    /// De valgte ikoner med hvert sit ciffer (læst fra venstre, side for side)
    func badges(_ s: LockSettings, number: String) -> [HomeBadge] {
        guard s.badges else { return [] }
        let cells = LockBadges.ordered(s.badgeCells).filter(canBadge)
        let labels = LockBadges.labels(number, count: cells.count)
        return zip(cells, labels).compactMap { c, l in l.map { HomeBadge(page: c.page, row: c.row, col: c.col, label: $0) } }
    }

    /// Ikonets øverste venstre hjørne på siden (screenshot-pixels, siden starter i pagesTop)
    func iconOrigin(row: Int, col: Int) -> (x: Double, y: Double) { (cols[col], rows[row]) }
}

/// iOS' badge-rød
let badgeRed = UIColor(red: 1, green: 0.231, blue: 0.188, alpha: 1)

struct FakeHomeScreen: UIViewRepresentable {
    let geo: HomeGeo
    let pages: [UIImage]
    let bottoms: [UIImage]
    var badges: [HomeBadge] = []
    var style = LockSettings()
    var onSecret: () -> Void

    func makeUIView(context: Context) -> FakeHomeUIView {
        let v = FakeHomeUIView(geo: geo, pages: pages, bottoms: bottoms)
        v.onSecret = onSecret
        v.setBadges(badges, style: style)
        return v
    }

    func updateUIView(_ v: FakeHomeUIView, context: Context) {
        v.onSecret = onSecret
        v.setBadges(badges, style: style)
    }
}

final class FakeHomeUIView: UIView {
    let geo: HomeGeo
    var onSecret: (() -> Void)?

    private let track = UIView()
    private var pageViews: [UIImageView] = []
    private var bottomViews: [UIImageView] = []
    private let press = UIView()
    private var badgeViews: [UILabel] = []
    private var badges: [HomeBadge] = []
    private var badgeStyle = LockSettings()
    private var page = 0
    private var offset: CGFloat = 0
    private var animator: UIViewPropertyAnimator?
    private var taps: [Date] = []
    private var laidOut: CGRect = .null

    private struct Drag {
        var start: CGPoint
        var startOffset: CGFloat
        var startPage: Int
        var samples: [(x: CGFloat, t: TimeInterval)]
        var lock: Character?
    }
    private var drag: Drag?

    init(geo: HomeGeo, pages: [UIImage], bottoms: [UIImage]) {
        self.geo = geo
        super.init(frame: .zero)
        let (r, g, b) = geo.bgRGB
        backgroundColor = UIColor(red: r, green: g, blue: b, alpha: 1)
        isMultipleTouchEnabled = false
        addSubview(track)
        for img in pages {
            let v = UIImageView(image: img)
            v.contentMode = .scaleToFill
            track.addSubview(v)
            pageViews.append(v)
        }
        press.backgroundColor = UIColor.black.withAlphaComponent(0.42)
        press.alpha = 0
        press.isUserInteractionEnabled = false
        track.addSubview(press)
        for (i, img) in bottoms.enumerated() {
            let v = UIImageView(image: img)
            v.contentMode = .scaleToFill
            v.alpha = i == 0 ? 1 : 0
            addSubview(v)
            bottomViews.append(v)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    private var k: CGFloat { bounds.width / CGFloat(geo.W) }
    /// Skærmbilledet står nederst (som i webappen); over det er baggrundsfarven
    private var stageTop: CGFloat { bounds.height - CGFloat(geo.H) * k }
    private var width: CGFloat { max(1, bounds.width) }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds != laidOut else { return }
        laidOut = bounds
        stopAnim()
        let k = self.k
        let ph = CGFloat(geo.pagesH) * k
        track.transform = .identity
        track.frame = CGRect(x: 0, y: stageTop + CGFloat(geo.pagesTop) * k, width: width * 3, height: ph)
        for (i, v) in pageViews.enumerated() { v.frame = CGRect(x: CGFloat(i) * width, y: 0, width: width, height: ph) }
        for v in bottomViews { v.frame = CGRect(x: 0, y: stageTop + CGFloat(geo.dotsTop) * k, width: width, height: CGFloat(geo.dotsH) * k) }
        if animator == nil && drag == nil { offset = -CGFloat(page) * width }
        track.transform = CGAffineTransform(translationX: offset, y: 0)
        layoutBadges()
    }

    // MARK: Røde tal

    func setBadges(_ b: [HomeBadge], style: LockSettings) {
        let sameStyle = style.badgeDX == badgeStyle.badgeDX && style.badgeDY == badgeStyle.badgeDY
            && style.badgeScale == badgeStyle.badgeScale
        guard b != badges || !sameStyle else { return }
        let fresh = !badges.isEmpty || window != nil
        badges = b
        badgeStyle = style
        while badgeViews.count < b.count {
            let l = UILabel()
            l.backgroundColor = badgeRed
            l.textColor = .white
            l.textAlignment = .center
            l.clipsToBounds = true
            l.isUserInteractionEnabled = false
            track.insertSubview(l, belowSubview: press)
            badgeViews.append(l)
        }
        while badgeViews.count > b.count { badgeViews.removeLast().removeFromSuperview() }
        for (l, x) in zip(badgeViews, b) where l.text != x.label {
            l.text = x.label
            if fresh {
                // nyt tal mens hjemmeskærmen ses: dukker op som på iPhone
                l.transform = CGAffineTransform(scaleX: 0.2, y: 0.2)
                l.alpha = 0
                UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0) {
                    l.transform = .identity
                    l.alpha = 1
                }
            }
        }
        layoutBadges()
    }

    private func layoutBadges() {
        guard bounds.width > 0 else { return }
        let k = self.k
        for (l, b) in zip(badgeViews, badges) {
            guard b.row < geo.rows.count, b.col < geo.cols.count else { l.isHidden = true; continue }
            let o = geo.iconOrigin(row: b.row, col: b.col)
            let f = LockBadges.frame(iconX: o.x, iconY: o.y - geo.pagesTop, icon: geo.icon, label: b.label, s: badgeStyle)
            let t = l.transform
            l.transform = .identity
            l.frame = CGRect(x: CGFloat(b.page) * width + CGFloat(f.x) * k, y: CGFloat(f.y) * k,
                             width: CGFloat(f.w) * k, height: CGFloat(f.h) * k)
            l.transform = t
            l.layer.cornerRadius = l.frame.height / 2
            l.font = .systemFont(ofSize: CGFloat(f.h) * k * 0.64, weight: .regular)
            l.isHidden = false
        }
    }

    private func shot(_ p: CGPoint) -> (Double, Double) {
        (Double(p.x / k), Double((p.y - stageTop) / k))
    }

    private func setOffset(_ x: CGFloat) {
        offset = x
        track.transform = CGAffineTransform(translationX: x, y: 0)
    }

    private func currentOffset() -> CGFloat {
        if animator != nil, let t = track.layer.presentation()?.affineTransform() { return t.tx }
        return offset
    }

    private func stopAnim() {
        guard let a = animator else { return }
        let now = currentOffset()
        a.stopAnimation(true)
        animator = nil
        setOffset(now)
    }

    private func setDot(_ i: Int) {
        for (j, v) in bottomViews.enumerated() { v.alpha = j == i ? 1 : 0 }
    }

    private func rubber(_ x: CGFloat) -> CGFloat {
        let minX = -2 * width
        func band(_ over: CGFloat) -> CGFloat { (1 - 1 / ((over * 0.55) / width + 1)) * width }
        if x > 0 { return band(x) }
        if x < minX { return minX - band(minX - x) }
        return x
    }

    private func animate(to target: CGFloat, velocity: CGFloat) {
        stopAnim()
        let from = offset
        guard abs(target - from) > 0.5 else { setOffset(target); return }
        let rel = velocity / (target - from)
        let spring = UISpringTimingParameters(duration: 0.28, bounce: 0, initialVelocity: CGVector(dx: rel, dy: 0))
        let a = UIViewPropertyAnimator(duration: 0.28, timingParameters: spring)
        offset = target
        a.addAnimations { self.track.transform = CGAffineTransform(translationX: target, y: 0) }
        a.addCompletion { [weak self] _ in
            guard let self, self.animator === a else { return }
            self.animator = nil
        }
        animator = a
        a.startAnimation()
    }

    private func showPress(_ c: HomeGeo.Cell?) {
        guard let c, geo.hasIcon(page: page, c) else { return }
        let k = self.k, size = CGFloat(geo.icon) * k
        press.frame = CGRect(x: CGFloat(page) * width + CGFloat(geo.cols[c.col]) * k,
                             y: CGFloat(geo.rows[c.row] - geo.pagesTop) * k, width: size, height: size)
        press.layer.cornerRadius = size * 0.23
        press.layer.cornerCurve = .continuous
        press.layer.removeAllAnimations()
        press.alpha = 1
    }

    private func hidePress() {
        UIView.animate(withDuration: 0.22) { self.press.alpha = 0 }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard drag == nil, let t = touches.first else { return }
        let p = t.location(in: self)
        let grabbed = currentOffset()
        stopAnim()
        setOffset(grabbed)
        let startPage = max(0, min(2, Int((-grabbed / width).rounded())))
        page = startPage
        drag = Drag(start: p, startOffset: grabbed, startPage: startPage, samples: [(p.x, t.timestamp)], lock: nil)
        let (x, y) = shot(p)
        showPress(geo.iconCellAt(x, y))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard var d = drag, let t = touches.first else { return }
        let p = t.location(in: self)
        let dx = p.x - d.start.x, dy = p.y - d.start.y
        if d.lock == nil && hypot(dx, dy) > 8 {
            d.lock = abs(dx) > abs(dy) ? "x" : "y"
            hidePress()
        }
        if d.lock == "x" {
            d.samples.append((p.x, t.timestamp))
            if d.samples.count > 12 { d.samples.removeFirst() }
            let pos = rubber(d.startOffset + dx)
            setOffset(pos)
            setDot(max(0, min(2, Int((-pos / width).rounded()))))
        }
        drag = d
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard var d = drag, let t = touches.first else { return }
        drag = nil
        hidePress()
        let p = t.location(in: self)
        if d.lock == "x" {
            if p.x != d.samples.last?.x { d.samples.append((p.x, t.timestamp)) }
            let v = velocity(d.samples, release: t.timestamp)
            var target = Int((-offset / width).rounded())
            if v < -300 { target = Int((-offset / width).rounded(.down)) + 1 }
            else if v > 300 { target = Int((-offset / width).rounded(.up)) - 1 }
            target = max(0, min(2, max(d.startPage - 1, min(d.startPage + 1, target))))
            page = target
            setDot(page)
            animate(to: -CGFloat(page) * width, velocity: v)
            return
        }
        if abs(offset + CGFloat(d.startPage) * width) > 0.5 {
            page = d.startPage
            setDot(page)
            animate(to: -CGFloat(page) * width, velocity: 0)
            return
        }
        guard d.lock == nil else { return }
        let (x, y) = shot(p)
        if geo.iconCellAt(x, y) == nil && p.y < stageTop + CGFloat(geo.dockTop ?? geo.dotsTop) * k { secretTap() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard drag != nil else { return }
        drag = nil
        hidePress()
        setDot(page)
        animate(to: -CGFloat(page) * width, velocity: 0)
    }

    private func velocity(_ s: [(x: CGFloat, t: TimeInterval)], release: TimeInterval) -> CGFloat {
        guard let last = s.last else { return 0 }
        if release - last.t > 0.15 { return 0 }
        let first = s.first { last.t - $0.t <= 0.1 } ?? s[0]
        let dt = last.t - first.t
        return dt > 0 ? (last.x - first.x) / CGFloat(dt) : 0
    }

    private func secretTap() {
        let now = Date()
        taps = taps.filter { now.timeIntervalSince($0) < 4 } + [now]
        if taps.count >= 3 {
            taps = []
            onSecret?()
        }
    }
}
