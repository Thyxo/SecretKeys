// Urskive-designeren: tilstand (fortryd, valg, gem) og skærmen med live-visning øverst og værktøjer nederst.
import SwiftUI
import UIKit

@MainActor
final class FaceEditorModel: ObservableObject {
    @Published private(set) var d: FaceDesign
    @Published var sel: String?
    @Published var guides: [FaceSnap.Guide] = []
    @Published private(set) var undoStack: [FaceDesign] = []
    @Published private(set) var redoStack: [FaceDesign] = []
    /// Send hver ændring til uret med det samme
    @Published var liveOnWatch = false { didSet { if liveOnWatch { flush(); store.select(d.id); store.sync() } } }

    let store: FaceStore
    private var lastKey = ""
    private var lastEdit = Date.distantPast
    private var saveWork: DispatchWorkItem?

    init(store: FaceStore, id: String) {
        self.store = store
        d = store.design(id) ?? FaceDesign()
    }

    var layer: FaceLayer? { sel.flatMap { s in d.layers.first { $0.id == s } } }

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
        if layer == nil { sel = nil }
        saveSoon()
    }

    func add(_ l: FaceLayer) {
        edit("ny" + l.id) { $0.layers.append(l) }
        sel = l.id
    }

    func deleteLayer(_ id: String) {
        edit("slet" + id) { $0.layers.removeAll { $0.id == id } }
        if sel == id { sel = nil }
    }

    func duplicateLayer(_ id: String) {
        guard let i = d.layers.firstIndex(where: { $0.id == id }) else { return }
        var c = d.layers[i]
        c.id = FaceDesign.newID()
        c.locked = false
        let p = FaceSnap.keepInside(c, x: c.x + 40, y: c.y + 40, unitsH: d.screen.unitsH)
        c.x = p.x; c.y = p.y
        edit("kopi" + c.id) { $0.layers.insert(c, at: i + 1) }
        sel = c.id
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
        if liveOnWatch, let saved = store.design(d.id), store.have[d.id] != saved.rev { store.push(saved) }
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
        .onDisappear { feed.stop(); ed.flush() }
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
                UINotificationFeedbackGenerator().notificationOccurred(model.watch.installed ? .success : .error)
            } label: {
                Image(systemName: synced ? "checkmark.applewatch" : "arrow.triangle.2.circlepath")
            }
            .accessibilityLabel("Sync til uret")
        }
    }

    private var synced: Bool {
        guard let s = store.design(ed.d.id) else { return false }
        return store.have[s.id] == s.rev && store.current == s.id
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

/// Uret, der redigeres på: tryk = vælg (igen = laget under), træk = ryk, hjørnet = størrelse, to fingre = skalér og drej
struct FaceCanvas: View {
    @ObservedObject var ed: FaceEditorModel
    let input: FaceInput
    let size: CGSize
    let area: CGSize
    let grid: Double
    let snap: Bool
    let inside: Bool

    @State private var start: FaceLayer?        // laget, da grebet begyndte
    @State private var pinching = false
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
                .overlay { if let l = ed.layer, !l.hidden { selection(l) } }
        }
        .frame(width: area.width, height: area.height)
        .contentShape(Rectangle())
        .gesture(drag)
        .simultaneousGesture(tap)
        .simultaneousGesture(pinch.simultaneously(with: turn))
    }

    /// Punkt i visningen → enheder fra skærmens midte
    private func unit(_ p: CGPoint) -> (Double, Double) {
        (Double((p.x - area.width / 2) / k), Double((p.y - area.height / 2) / k))
    }

    // MARK: Greb

    private var tap: some Gesture {
        SpatialTapGesture().onEnded { v in
            let p = unit(v.location)
            if let l = ed.layer, !l.locked, nearHandle(l, p) { return }
            let on = abs(p.0) <= 520 && abs(p.1) <= ed.d.screen.unitsH / 2 + 20
            let hit = on ? ed.d.hit(p.0, p.1, selected: ed.sel) : nil
            if hit != ed.sel { UISelectionFeedbackGenerator().selectionChanged() }
            ed.sel = hit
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
                if start == nil {
                    let p = unit(v.startLocation)
                    let onSelected = ed.layer.map { $0.contains(p.0, p.1, slack: 25) } ?? false
                    if !onSelected, let id = ed.d.hit(p.0, p.1) { ed.sel = id }
                    guard let l = ed.layer, !l.locked, !l.hidden else { return }
                    start = l
                }
                guard let l = start else { return }
                let x = l.x + Double(v.translation.width / k), y = l.y + Double(v.translation.height / k)
                let others = ed.d.layers.filter { $0.id != l.id && !$0.hidden }
                let r = FaceSnap.move(l, x: x, y: y, others: snap ? others : [], unitsH: ed.d.screen.unitsH,
                                      grid: snap ? grid : 0, tol: snap ? 9 : -1, inside: inside)
                if r.guides != lastGuides, !r.guides.isEmpty { UISelectionFeedbackGenerator().selectionChanged() }
                lastGuides = r.guides
                ed.guides = r.guides
                ed.editLayer(l.id, "træk") { $0.x = r.x; $0.y = r.y }
            }
            .onEnded { _ in done() }
    }

    private var pinch: some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.02)
            .onChanged { v in
                guard let l = begin() else { return }
                ed.editLayer(l.id, "to fingre") { n in
                    var s = l
                    s.scale(Double(v.magnification))
                    s.rotation = n.rotation
                    n = s
                }
            }
            .onEnded { _ in done() }
    }

    private var turn: some Gesture {
        RotateGesture(minimumAngleDelta: .degrees(8))
            .onChanged { v in
                guard let l = begin() else { return }
                var a = (l.rotation + v.rotation.degrees).rounded()
                let q = (a / 45).rounded() * 45
                if abs(a - q) < 4 { a = q }
                ed.editLayer(l.id, "to fingre") { $0.rotation = Self.wrap(a) }
            }
            .onEnded { _ in done() }
    }

    /// To fingre: begynd fra laget, som det var (den første finger kan have nået at rykke det lidt)
    private func begin() -> FaceLayer? {
        guard let l = start ?? ed.layer, !l.locked, !l.hidden else { return nil }
        pinching = true
        start = l
        return l
    }

    private func done() {
        start = nil
        pinching = false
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
                guard let l = start ?? ed.layer else { return }
                start = l
                let a = -l.rotation * .pi / 180
                let tx = Double(v.translation.width / k), ty = Double(v.translation.height / k)
                let dx = tx * cos(a) - ty * sin(a), dy = tx * sin(a) + ty * cos(a)
                ed.editLayer(l.id, "hjørne") { n in
                    n = l
                    // Former og billeder kan trækkes skæve, resten beholder forholdet
                    n.resize(dx: dx, dy: dy, proportional: !(l.kind == .shape || l.kind == .image))
                }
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
