// Urskive-designeren: tilstand (fortryd, valg, gem) og skærmen med live-visning øverst og værktøjer nederst.
import SwiftUI
import UIKit

@MainActor
final class FaceEditorModel: ObservableObject {
    @Published private(set) var d: FaceDesign
    /// Valgte lag. Et tryk på et lag i en gruppe vælger hele gruppen, et tryk mere kun laget.
    @Published var picked: Set<String> = []
    /// Vælg flere: et tryk lægger til og trækker fra
    @Published var multi = false
    @Published var guides: [FaceSnap.Guide] = []
    @Published private(set) var undoStack: [FaceDesign] = []
    @Published private(set) var redoStack: [FaceDesign] = []
    /// Send hver ændring til uret med det samme
    @Published var liveOnWatch = false {
        didSet {
            store.live = liveOnWatch
            if liveOnWatch { flush(); store.select(d.id); store.sync() }
        }
    }

    let store: FaceStore
    private var lastKey = ""
    private var lastEdit = Date.distantPast
    private var saveWork: DispatchWorkItem?

    init(store: FaceStore, id: String) {
        self.store = store
        d = store.design(id) ?? FaceDesign()
    }

    /// Det ene valgte lag (nil, når flere er valgt)
    var layer: FaceLayer? { picked.count == 1 ? d.layers.first { picked.contains($0.id) } : nil }
    var selection: [FaceLayer] { d.layers.filter { picked.contains($0.id) } }
    /// Er det valgte præcis én hel gruppe?
    var isGroup: Bool {
        guard picked.count > 1, let id = picked.first else { return false }
        return Set(d.members(id).map(\.id)) == picked
    }

    /// Vælg laget, eller hele gruppen, det hører til
    func pick(_ id: String?) { picked = Set(id.map { d.members($0).map(\.id) } ?? []) }
    func pickOnly(_ id: String) { picked = [id] }
    func toggle(_ id: String) {
        let m = Set(d.members(id).map(\.id))
        if m.isSubset(of: picked) { picked.subtract(m) } else { picked.formUnion(m) }
    }

    /// De lag, det valgte kan flugte med
    var others: [FaceLayer] { d.layers.filter { !picked.contains($0.id) && !$0.hidden } }

    private var guideWork: DispatchWorkItem?
    /// Vis en hjælpelinje kort (tasterne)
    func flash(_ g: [FaceSnap.Guide]) {
        guideWork?.cancel()
        guides = g
        guard !g.isEmpty else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        let w = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.guides = [] } }
        guideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: w)
    }

    /// Ret rammen om det valgte (ét lag, eller flere som én ting). `from` = lagene, da grebet begyndte.
    func editBox(_ key: String, from: [FaceLayer]? = nil, _ f: (inout FaceLayer) -> Void) {
        let ls = from ?? selection
        guard !ls.isEmpty else { return }
        let a = FaceDesign.box(ls)
        var b = a
        f(&b)
        if b.w != a.w || b.h != a.h { b.limit(d.screen.unitsH) }
        edit(ls.map(\.id).joined() + key) { $0.transform(ls, a, b) }
    }

    /// Ret designet. Hurtige ændringer med samme nøgle (en skyder, et træk) bliver til ét trin i Fortryd.
    func edit(_ key: String, _ f: (inout FaceDesign) -> Void) {
        var n = d
        f(&n)
        guard n != d else { return }
        if key != lastKey || Date().timeIntervalSince(lastEdit) > 0.8 {
            undoStack.append(d)
            if undoStack.count > 60 { undoStack.removeFirst() }
            redoStack = []
        }
        lastKey = key
        lastEdit = Date()
        d = n
        saveSoon()
    }

    func editLayer(_ id: String, _ key: String = "lag", _ f: (inout FaceLayer) -> Void) {
        edit(id + key) { d in
            if let i = d.layers.firstIndex(where: { $0.id == id }) { f(&d.layers[i]) }
        }
    }

    /// Et træk er slut: næste ændring er et nyt trin
    func endGesture() { lastKey = "" }

    func undo() {
        guard let p = undoStack.popLast() else { return }
        redoStack.append(d)
        restore(p)
    }

    func redo() {
        guard let n = redoStack.popLast() else { return }
        undoStack.append(d)
        restore(n)
    }

    private func restore(_ n: FaceDesign) {
        d = n
        lastKey = ""
        picked.formIntersection(n.layers.map(\.id))
        saveSoon()
    }

    /// Flere lag på én gang bliver til en gruppe
    func add(_ ls: [FaceLayer]) {
        let ids = Set(ls.map(\.id))
        edit("ny") { $0.layers += ls; $0.group(ids) }
        endGesture()
        multi = false
        picked = ids
    }

    func delete(_ ids: Set<String>) {
        endGesture()
        edit("slet") { d in
            d.layers.removeAll { ids.contains($0.id) }
            d.tidyGroups()
        }
        endGesture()
        picked.subtract(ids)
    }

    func duplicate() {
        var new: Set<String> = []
        endGesture()
        let ids = picked
        edit("kopi") { new = $0.duplicate(ids) }
        endGesture()
        if !new.isEmpty { picked = new }
    }

    func group() {
        endGesture()
        let ids = picked
        edit("gruppe") { $0.group(ids) }
        endGesture()
        multi = false
    }

    func ungroup() {
        endGesture()
        let ids = picked
        edit("gruppe") { d in ids.forEach { d.ungroup($0) } }
        endGesture()
    }

    /// Ryk det valgte helt frem eller tilbage (et låst baggrundsbillede bliver nederst)
    func order(front: Bool) {
        endGesture()
        let ids = picked
        edit("rækkefølge") { d in
            let mine = d.layers.filter { ids.contains($0.id) }
            var rest = d.layers.filter { !ids.contains($0.id) }
            if front { rest += mine } else {
                let H = d.screen.unitsH
                let at = rest.first.map { $0.locked && $0.bleeds(H) } == true ? 1 : 0
                rest.insert(contentsOf: mine, at: at)
            }
            d.layers = rest
        }
        endGesture()
    }

    // MARK: Stil

    /// Huskes, så stilen også kan sættes ind i en anden skive
    static var style: FaceLayer?
    func copyStyle() { Self.style = layer; objectWillChange.send() }
    func pasteStyle() {
        guard let st = Self.style else { return }
        endGesture()
        let ids = picked
        edit("stil") { d in for i in d.layers.indices where ids.contains(d.layers[i].id) { d.layers[i].takeStyle(st) } }
        endGesture()
    }

    private func saveSoon() {
        saveWork?.cancel()
        let w = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.flush() } }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: w)
    }

    func flush() {
        saveWork?.cancel()
        saveWork = nil
        store.update(d)
    }
}

/// Hvad forhåndsvisningen viser i peek-felterne
enum PreviewData: String, CaseIterable {
    case sample, live, empty
    var name: String {
        switch self {
        case .sample: return "Prøvetekst"
        case .live: return "Live fra tilskueren"
        case .empty: return "Uden peek"
        }
    }
}

/// Relæet til forhåndsvisningen
@MainActor
final class PreviewFeed: ObservableObject {
    @Published var peek = UrPeek()
    private let relay = KeysRelay()

    func start(relay r: String, room: String) {
        relay.onState = { [weak self] st in MainActor.assumeIsolated { self?.peek = UrPeek.read(st) } }
        relay.configure(relay: r, room: room)
        relay.listen()
    }

    func stop() { relay.stop() }
}

struct FaceEditorView: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var ed: FaceEditorModel
    @StateObject private var feed = PreviewFeed()
    @ObservedObject private var store: FaceStore
    @AppStorage("secretkeys.face.grid") private var grid = 0.0
    @AppStorage("secretkeys.face.snap") private var snap = true
    @AppStorage("secretkeys.face.inside") private var inside = true
    @AppStorage("secretkeys.face.data") private var data = PreviewData.sample.rawValue
    @State private var adding = false
    @State private var sizes = false
    @State private var told = false

    init(store: FaceStore, id: String) {
        _store = ObservedObject(wrappedValue: store)
        _ed = StateObject(wrappedValue: FaceEditorModel(store: store, id: id))
    }

    private var source: PreviewData { PreviewData(rawValue: data) ?? .sample }

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                stage(width: g.size.width, height: stageHeight(g.size.height))
                FacePanel(ed: ed, grid: grid, inside: $inside, add: { adding = true })
                    .frame(maxHeight: .infinity)
                    .background(Color(uiColor: .systemGroupedBackground))
            }
        }
        .navigationTitle(ed.d.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar { toolbar }
        .sheet(isPresented: $adding) {
            AddLayerSheet(ed: ed).presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $sizes) { SizesSheet(design: ed.d, input: { input($0) }) }
        .onAppear { listen() }
        .onChange(of: data) { _, _ in listen() }
        .onDisappear {
            feed.stop()
            ed.flush()
            ed.liveOnWatch = false
            store.changed()          // uret henter selv den færdige skive
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in ed.flush() }
    }

    /// Med tastaturet fremme bliver visningen mindre, så feltet kan ses
    private func stageHeight(_ h: CGFloat) -> CGFloat { min(330, max(130, h * 0.46)) }

    private func listen() {
        feed.stop()
        if source == .live { feed.start(relay: model.cfg.relay, room: model.cfg.room) }
    }

    private func input(_ date: Date) -> FaceInput {
        switch source {
        case .sample: return FaceInput(peek: FaceInput.sample(now: date), date: date, battery: 0.82)
        case .live: return FaceInput(peek: feed.peek, date: date, battery: 0.82)
        case .empty: return FaceInput(peek: UrPeek(), date: date, battery: 0.82)
        }
    }

    // MARK: Live-visning

    private func stage(width: CGFloat, height: CGFloat) -> some View {
        let s = ed.d.screen
        let h = min(height - 28, (width - 130) * s.h / s.w)
        let size = CGSize(width: h * s.w / s.h, height: h)
        return ZStack {
            Color(white: 0.09)
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                FaceCanvas(ed: ed, input: input(ctx.date), size: size, area: CGSize(width: width, height: height),
                           grid: grid, snap: snap, inside: inside)
            }
            HStack {
                VStack(spacing: 10) {
                    Menu {
                        Picker("Gitter", selection: $grid) {
                            Text("Intet gitter").tag(0.0)
                            ForEach(FaceSnap.grids, id: \.id) { Text($0.name).tag($0.id) }
                        }
                        Toggle("Klik på plads", isOn: $snap)
                    } label: { RoundIcon("grid", on: grid > 0) }
                    .accessibilityLabel("Gitter")
                    Menu {
                        Picker("Vis", selection: $data) {
                            ForEach(PreviewData.allCases, id: \.rawValue) { Text($0.name).tag($0.rawValue) }
                        }
                    } label: { RoundIcon("eye", on: source == .live) }
                    .accessibilityLabel("Tekst i felterne")
                }
                Spacer()
                VStack(spacing: 10) {
                    Button { adding = true } label: { RoundIcon("plus", on: true) }
                        .accessibilityLabel("Tilføj lag")
                    Button { sizes = true } label: { RoundIcon("applewatch", on: false) }
                        .accessibilityLabel("Se på alle ure")
                }
            }
            .padding(.horizontal, 12)
        }
        .frame(width: width, height: height)
        .clipped()
        .overlay(alignment: .top) { syncNote }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { ed.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(ed.undoStack.isEmpty)
                .accessibilityLabel("Fortryd")
            Button { ed.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                .disabled(ed.redoStack.isEmpty)
                .accessibilityLabel("Gentag")
            Button {
                ed.flush()
                store.select(ed.d.id)
                store.sync()
                UISelectionFeedbackGenerator().selectionChanged()
                told = true
            } label: {
                if store.phase == .waiting || store.phase == .sending {
                    ProgressView()
                } else {
                    Image(systemName: synced ? "checkmark.applewatch" : "arrow.triangle.2.circlepath")
                }
            }
            .accessibilityLabel("Sync til uret")
        }
    }

    private var synced: Bool {
        guard let s = store.design(ed.d.id) else { return false }
        return store.have[s.id] == s.rev && store.current == s.id
    }

    /// Hvad Sync laver lige nu (kun efter et tryk på knappen)
    @ViewBuilder private var syncNote: some View {
        if told {
            Text(store.syncText)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(store.phase == .failed ? Color.red : .white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color(white: 0.22)))
                .padding(.top, 6)
                .allowsHitTesting(false)
                .task(id: store.phase) {
                    guard store.phase == .idle || store.phase == .failed else { return }
                    try? await Task.sleep(nanoseconds: 4_000_000_000)
                    if !Task.isCancelled { told = false }
                }
        }
    }
}

struct RoundIcon: View {
    let symbol: String
    let on: Bool
    init(_ s: String, on: Bool) { symbol = s; self.on = on }
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(on ? Color.orange : .white)
            .frame(width: 44, height: 44)
            .background(Circle().fill(Color(white: 0.2)))
            .contentShape(Circle())
    }
}

/// Uret, der redigeres på: tryk = vælg (igen = laget under), træk = ryk, hjørnet = størrelse, to fingre = skalér og drej.
/// En gruppe opfører sig som ét lag. Tryk på et lag i den valgte gruppe = kun det lag
struct FaceCanvas: View {
    @ObservedObject var ed: FaceEditorModel
    let input: FaceInput
    let size: CGSize
    let area: CGSize
    let grid: Double
    let snap: Bool
    let inside: Bool

    @State private var start: [FaceLayer] = []  // lagene, da grebet begyndte
    @State private var pinching = false
    @State private var pinch = 1.0
    @State private var angle = 0.0
    @State private var lastGuides: [FaceSnap.Guide] = []

    private var k: CGFloat { size.width / 1000 }

    var body: some View {
        let corner = CGFloat(ed.d.screen.corner) * size.width
        ZStack {
            Color.white.opacity(0.001)
            FaceDesignView(design: ed.d, input: input, size: size)
                .overlay { gridLines }
                .overlay { guideLines }
                .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: corner + 5, style: .continuous)
                        .stroke(Color(white: 0.32), lineWidth: 3)
                        .padding(-5)
                }
                .overlay { selectionFrames }
        }
        .frame(width: area.width, height: area.height)
        .contentShape(Rectangle())
        .gesture(drag)
        .simultaneousGesture(tap)
        .simultaneousGesture(zoom.simultaneously(with: turn))
    }

    /// Punkt i visningen → enheder fra skærmens midte
    private func unit(_ p: CGPoint) -> (Double, Double) {
        (Double((p.x - area.width / 2) / k), Double((p.y - area.height / 2) / k))
    }

    // MARK: Greb

    private var box: FaceLayer? { ed.picked.isEmpty ? nil : FaceDesign.box(ed.selection) }

    private var tap: some Gesture {
        SpatialTapGesture().onEnded { v in
            let p = unit(v.location)
            if let l = box, !l.locked, nearHandle(l, p) { return }
            let on = abs(p.0) <= 520 && abs(p.1) <= ed.d.screen.unitsH / 2 + 20
            let before = ed.picked
            if ed.multi {
                if on, let id = ed.d.hit(p.0, p.1) { ed.toggle(id) }
            } else if !on {
                ed.pick(nil)
            } else if ed.isGroup, let id = ed.d.hit(p.0, p.1), ed.picked.contains(id) {
                ed.pickOnly(id)
            } else {
                let one = ed.layer
                let id = ed.d.hit(p.0, p.1, selected: one?.id)
                // Er ét lag i en gruppe valgt alene, bliver du inde i gruppen
                if let id, let one, id == one.id || !one.group.isEmpty && ed.d.members(one.id).contains(where: { $0.id == id }) { ed.pickOnly(id) } else { ed.pick(id) }
            }
            if ed.picked != before { UISelectionFeedbackGenerator().selectionChanged() }
        }
    }

    /// Et tryk på størrelses-håndtaget skal ikke vælge noget andet
    private func nearHandle(_ l: FaceLayer, _ p: (Double, Double)) -> Bool {
        let a = l.rotation * .pi / 180, hx = l.w / 2 + 3 / Double(k), hy = l.h / 2 + 3 / Double(k)
        let x = l.x + hx * cos(a) - hy * sin(a), y = l.y + hx * sin(a) + hy * cos(a)
        return hypot(p.0 - x, p.1 - y) < 18 / Double(k)
    }

    /// Træk i det valgte lag, uanset hvor på visningen du trækker, så fingeren ikke dækker det.
    /// Begynder trækket på et andet lag (og ikke på det valgte), er det det, der rykkes.
    private var drag: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { v in
                guard !pinching else { return }
                if start.isEmpty {
                    let p = unit(v.startLocation)
                    let onSelected = box.map { $0.contains(p.0, p.1, slack: 25) } ?? false
                    if !onSelected, !ed.multi, let id = ed.d.hit(p.0, p.1) { ed.pick(id) }
                    guard movable else { return }
                    start = ed.selection
                }
                let l = FaceDesign.box(start)
                let x = l.x + Double(v.translation.width / k), y = l.y + Double(v.translation.height / k)
                let others = ed.others
                let r = FaceSnap.move(l, x: x, y: y, others: snap ? others : [], unitsH: ed.d.screen.unitsH,
                                      grid: snap ? grid : 0, tol: snap ? 9 : -1, inside: inside)
                if r.guides != lastGuides, !r.guides.isEmpty { UISelectionFeedbackGenerator().selectionChanged() }
                lastGuides = r.guides
                ed.guides = r.guides
                ed.editBox("træk", from: start) { $0.x = r.x; $0.y = r.y }
            }
            .onEnded { _ in done() }
    }

    private var zoom: some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.02)
            .onChanged { v in
                guard begin() else { return }
                pinch = Double(v.magnification)
                twoFingers()
            }
            .onEnded { _ in done() }
    }

    private var turn: some Gesture {
        RotateGesture(minimumAngleDelta: .degrees(8))
            .onChanged { v in
                guard begin() else { return }
                let r = FaceDesign.box(start).rotation
                var a = (r + v.rotation.degrees).rounded()
                let q = (a / 45).rounded() * 45
                if abs(a - q) < 4 { a = q }
                angle = a - r
                twoFingers()
            }
            .onEnded { _ in done() }
    }

    /// To fingre: begynd fra lagene, som de var (den første finger kan have nået at rykke dem lidt)
    private func begin() -> Bool {
        guard !start.isEmpty || movable else { return false }
        pinching = true
        if start.isEmpty { start = ed.selection }
        return true
    }

    private var movable: Bool { box.map { !$0.locked } == true && !ed.selection.allSatisfy(\.hidden) }

    private func twoFingers() {
        ed.editBox("to fingre", from: start) { b in
            b.scale(pinch)
            b.rotation = Self.wrap(b.rotation + angle)
        }
    }

    private func done() {
        start = []
        pinching = false
        pinch = 1
        angle = 0
        lastGuides = []
        ed.guides = []
        ed.endGesture()
    }

    static func wrap(_ a: Double) -> Double {
        var v = a.truncatingRemainder(dividingBy: 360)
        if v > 180 { v -= 360 }
        if v <= -180 { v += 360 }
        return v
    }

    // MARK: Linjer

    private var gridLines: some View {
        Canvas { ctx, s in
            guard grid > 0 else { return }
            let step = CGFloat(grid) * k
            func line(_ a: CGPoint, _ b: CGPoint, _ mid: Bool) {
                var p = Path()
                p.move(to: a)
                p.addLine(to: b)
                ctx.stroke(p, with: .color(.white.opacity(mid ? 0.7 : 0.24)), lineWidth: mid ? 1 : 0.5)
            }
            for i in 0...Int(s.width / 2 / step) {
                for d in [CGFloat(i), -CGFloat(i)] {
                    line(CGPoint(x: s.width / 2 + d * step, y: 0), CGPoint(x: s.width / 2 + d * step, y: s.height), i == 0)
                }
            }
            for i in 0...Int(s.height / 2 / step) {
                for d in [CGFloat(i), -CGFloat(i)] {
                    line(CGPoint(x: 0, y: s.height / 2 + d * step), CGPoint(x: s.width, y: s.height / 2 + d * step), i == 0)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private var guideLines: some View {
        Canvas { ctx, s in
            for g in ed.guides {
                var p = Path()
                if g.vertical {
                    let x = min(s.width - 0.5, max(0.5, s.width / 2 + CGFloat(g.at) * k))
                    p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: s.height))
                } else {
                    let y = min(s.height - 0.5, max(0.5, s.height / 2 + CGFloat(g.at) * k))
                    p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: s.width, y: y))
                }
                ctx.stroke(p, with: .color(.yellow), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder private var selectionFrames: some View {
        let ls = ed.selection
        if ls.count > 1 {
            // Tynde rammer om hvert lag i gruppen
            ForEach(ls) { l in
                Rectangle().stroke(Color.orange.opacity(0.8), lineWidth: 1)
                    .frame(width: CGFloat(l.w) * k, height: CGFloat(l.h) * k)
                    .rotationEffect(.degrees(l.rotation))
                    .position(x: size.width / 2 + CGFloat(l.x) * k, y: size.height / 2 + CGFloat(l.y) * k)
            }
            .allowsHitTesting(false)
        }
        if let b = box, !ls.allSatisfy(\.hidden) { selection(b) }
    }

    /// Stiplet ramme og et håndtag i nederste højre hjørne
    private func selection(_ l: FaceLayer) -> some View {
        let w = CGFloat(l.w) * k, h = CGFloat(l.h) * k
        return ZStack {
            Rectangle().stroke(.black.opacity(0.7), lineWidth: 1.5)
            Rectangle().stroke(.white, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
        }
        .frame(width: w, height: h)
        .allowsHitTesting(false)
        .overlay(alignment: .bottomTrailing) {
            if !l.locked {
                Circle().fill(.orange)
                    .overlay { Circle().stroke(.white, lineWidth: 2) }
                    .frame(width: 16, height: 16)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
                    .highPriorityGesture(handle)
                    .offset(x: 23, y: 23)
                    .accessibilityLabel("Skift størrelse")
            }
        }
        .rotationEffect(.degrees(l.rotation))
        .position(x: size.width / 2 + CGFloat(l.x) * k, y: size.height / 2 + CGFloat(l.y) * k)
    }

    private var handle: some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { v in
                if start.isEmpty { start = ed.selection }
                guard !start.isEmpty else { return }
                let l = FaceDesign.box(start)
                let a = -l.rotation * .pi / 180
                let tx = Double(v.translation.width / k), ty = Double(v.translation.height / k)
                let dx = tx * cos(a) - ty * sin(a), dy = tx * sin(a) + ty * cos(a)
                let H = ed.d.screen.unitsH
                // Former og billeder kan trækkes skæve, resten (og grupper) beholder forholdet
                let free = start.count == 1 && l.free
                var n = l
                n.resize(dx: dx, dy: dy, proportional: !free, unitsH: H)
                var g: [FaceSnap.Guide] = []
                if free, snap {
                    let r = FaceSnap.resize(n, others: ed.others, unitsH: H, tol: 9)
                    g = r.guides
                    n = l
                    n.resize(dx: dx + r.dx, dy: dy + r.dy, proportional: false, unitsH: H)
                }
                if g != lastGuides, !g.isEmpty { UISelectionFeedbackGenerator().selectionChanged() }
                lastGuides = g
                ed.guides = g
                if inside {
                    let p = FaceSnap.keepInside(n, x: n.x, y: n.y, unitsH: H)
                    n.x = p.x; n.y = p.y
                }
                ed.editBox("hjørne", from: start) { $0 = n }
            }
            .onEnded { _ in done() }
    }
}

/// Skiven på alle ure på én gang
private struct SizesSheet: View {
    let design: FaceDesign
    let input: (Date) -> FaceInput
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 22) {
                        ForEach(WatchScreen.all) { s in
                            VStack(spacing: 8) {
                                FaceThumb(face: design.id, design: design, input: input(ctx.date), screen: s, width: CGFloat(s.w) * 0.72)
                                Text(s.name).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            }
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("På alle ure")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Færdig") { dismiss() } } }
        }
    }
}

/// Lille ur med en skive
struct FaceThumb: View {
    let face: String
    let design: FaceDesign?
    let input: FaceInput
    let screen: WatchScreen
    let width: CGFloat

    var body: some View {
        let r = CGFloat(screen.corner) * width
        FaceView(face: face, design: design, input: input, size: CGSize(width: width, height: width * screen.h / screen.w))
            .clipShape(RoundedRectangle(cornerRadius: r, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: r + 3, style: .continuous).stroke(Color(white: 0.32), lineWidth: 2).padding(-3) }
            .padding(4)
    }
}
