// Røde tal på ikonerne: vælg ikonerne på den falske hjemmeskærm (tryk), flyt alle badges (træk) og vælg,
// hvor tallet kommer fra. Cifrene læses fra venstre, side for side, uanset hvilken rækkefølge ikonerne blev valgt i.
import SwiftUI

struct BadgeSetupView: View {
    @ObservedObject var lock: LockModel
    @ObservedObject var home: HomeStore
    @State private var page = 0
    @State private var full: [UIImage] = []
    @State private var dragStart: (dx: Double, dy: Double)?

    var body: some View {
        Form {
            Section {
                Toggle("Røde tal på ikonerne", isOn: $lock.s.badges)
                Picker("Tallet", selection: $lock.s.badgeSource) {
                    Text("Tilskuerens tal").tag("typed")
                    Text("Koden på låseskærmen").tag("code")
                    Text("Fast tal").tag("fixed")
                }
                if lock.s.badgeSource == "fixed" {
                    LabeledContent("Fast tal") {
                        TextField("1234", text: $lock.s.badgeFixed)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .font(.body.monospacedDigit())
                    }
                }
            } footer: {
                Text(sourceHelp)
            }

            if let g = home.geo, home.ready, full.count == 3 {
                Section {
                    Picker("Side", selection: $page) {
                        ForEach(0..<3, id: \.self) { Text("Side \($0 + 1)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        Spacer()
                        preview(g)
                        Spacer()
                    }
                    .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 12, trailing: 0))
                    ValueSlider(title: "Størrelse", value: $lock.s.badgeScale, range: 0.6...1.6, text: pct(lock.s.badgeScale))
                    Button("Nulstil placering") {
                        lock.s.badgeDX = 0; lock.s.badgeDY = 0; lock.s.badgeScale = 1
                    }
                    if !lock.s.badgeCells.isEmpty {
                        Button("Fjern alle tal", role: .destructive) { lock.s.badgeCells = [] }
                    }
                } header: {
                    Text("Ikonerne · \(selected(g).count) valgt")
                } footer: {
                    Text("Tryk på de ikoner, der skal have et tal. Træk i et tal for at flytte dem alle. Prøvetallet her er 1, 2, 3 …")
                }
            } else {
                Section {
                    NavigationLink { HomeSetupView(home: home) } label: {
                        RowLabel("Sæt hjemmeskærmen op", icon: "apps.iphone", color: .blue)
                    }
                } footer: {
                    Text("De røde tal står på den falske hjemmeskærm, der vises efter oplåsning.")
                }
            }

            Section {
                Text("Har nogle apps altid tal på ikonet, så slå dem fra, mens du tager de 3 screenshots: Indstillinger → Notifikationer → appen → Kendetegn. Slå det til igen bagefter.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: { Text("Screenshots") }
        }
        .navigationTitle("Røde tal")
        .navigationBarTitleDisplayMode(.inline)
        .dismissableKeyboard()
        .onAppear(perform: makeFull)
        .onChange(of: home.pages.count) { _, _ in makeFull() }
        .onChange(of: lock.s.badgeFixed) { _, v in
            let clean = String(v.filter(\.isNumber).prefix(12))
            if clean != v { lock.s.badgeFixed = clean }
        }
    }

    private var sourceHelp: String {
        switch lock.s.badgeSource {
        case "code": return "Tallene viser den kode, tilskueren tastede på låseskærmen."
        case "fixed": return "Tallene viser altid dit faste tal."
        default: return "Tallene viser det tal, tilskueren skrev med SecretKeys, i Fake Google, Noter+ eller Calc+. De skifter live, mens hjemmeskærmen ses."
        }
    }

    private func makeFull() {
        guard let g = home.geo, home.ready else { full = []; return }
        full = (0..<3).map { HomeStore.composite(geo: g, page: home.pages[$0], bottom: home.bottoms[$0]) }
    }

    private func selected(_ g: HomeGeo) -> [LockBadges.Cell] {
        LockBadges.ordered(lock.s.badgeCells).filter(g.canBadge)
    }

    /// Siden med de valgte ikoners badges (prøvetal 1, 2, 3 … i læserækkefølge)
    private func preview(_ g: HomeGeo) -> some View {
        let w: CGFloat = 240
        let k = w / CGFloat(g.W)
        let h = CGFloat(g.H) * k
        let cells = selected(g)
        let labels = LockBadges.labels(String(repeating: "123456789", count: 4), count: cells.count)
        return ZStack(alignment: .topLeading) {
            Image(uiImage: full[page]).resizable().frame(width: w, height: h)
            ForEach(Array(zip(cells, labels).enumerated()), id: \.offset) { e in
                let c = e.element.0
                if c.page == page, let label = e.element.1 {
                    let f = LockBadges.frame(iconX: g.cols[c.col], iconY: g.rows[c.row], icon: g.icon, label: label, s: lock.s)
                    BadgeLabel(label: label, w: CGFloat(f.w) * k, h: CGFloat(f.h) * k)
                        .position(x: CGFloat(f.x + f.w / 2) * k, y: CGFloat(f.y + f.h / 2) * k)
                }
            }
        }
        .frame(width: w, height: h)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(.white.opacity(0.25)))
        .contentShape(Rectangle())
        .onTapGesture(coordinateSpace: .local) { p in
            guard let cell = g.iconCellAt(Double(p.x / k), Double(p.y / k)) else { return }
            let c = LockBadges.Cell(page: page, row: cell.row, col: cell.col)
            guard g.canBadge(c) else { return }
            lock.s.badgeCells = LockBadges.toggle(lock.s.badgeCells, c)
            if !lock.s.badges { lock.s.badges = true }
            UISelectionFeedbackGenerator().selectionChanged()
        }
        .gesture(
            DragGesture(minimumDistance: 6)
                .onChanged { v in
                    let start = dragStart ?? (lock.s.badgeDX, lock.s.badgeDY)
                    dragStart = start
                    let icon = CGFloat(g.icon) * k
                    lock.s.badgeDX = max(-0.6, min(0.6, start.dx + Double(v.translation.width / icon)))
                    lock.s.badgeDY = max(-0.6, min(0.6, start.dy + Double(v.translation.height / icon)))
                }
                .onEnded { _ in dragStart = nil }
        )
    }

    private func pct(_ v: Double) -> String { "\(Int((v * 100).rounded())) %" }
}

/// Et rødt notifikationstal som på iPhone
struct BadgeLabel: View {
    let label: String
    let w: CGFloat
    let h: CGFloat

    var body: some View {
        Text(label)
            .font(.system(size: h * 0.64, weight: .regular))
            .foregroundStyle(.white)
            .frame(width: w, height: h)
            .background(Capsule().fill(Color(uiColor: badgeRed)))
    }
}
