// Værktøjerne under live-visningen: uden valg = lag og skive, med valg = placering, indhold og udseende.
import PhotosUI
import SwiftUI
import UIKit

struct FacePanel: View {
    @ObservedObject var ed: FaceEditorModel
    let grid: Double
    @Binding var inside: Bool
    let add: () -> Void
    @State private var page = 0         // uden valg: 0 = lag, 1 = skive
    @State private var tab = 0          // med valg: 0 = placering, 1 = indhold, 2 = udseende

    var body: some View {
        VStack(spacing: 0) {
            if !ed.multi, let l = ed.layer {
                header(l.title, sub: l.isPeek ? "Peek" : l.group.isEmpty ? nil : "Ét lag i en gruppe", locked: l.locked)
                Picker("Værktøj", selection: $tab) {
                    Text("Placering").tag(0)
                    Text("Indhold").tag(1)
                    Text("Udseende").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)
                switch tab {
                case 0: PlacePanel(ed: ed, l: l, count: 1, grid: grid, inside: $inside)
                case 1: ContentPanel(ed: ed, l: binding(l)).id(l.id)
                default: LookPanel(l: binding(l)).id(l.id)
                }
            } else if !ed.multi, ed.picked.count > 1 {
                let b = FaceDesign.box(ed.selection)
                header(ed.isGroup ? "Gruppe" : "\(ed.picked.count) lag", sub: ed.isGroup ? "\(ed.picked.count) lag flyttes som ét" : "Ikke grupperet", locked: b.locked)
                PlacePanel(ed: ed, l: b, count: ed.picked.count, grid: grid, inside: $inside)
            } else {
                Picker("Værktøj", selection: $page) {
                    Text("Lag").tag(0)
                    Text("Skive").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)
                if page == 0 { LayerList(ed: ed, add: add) } else { DesignPanel(ed: ed) }
            }
        }
    }

    /// Bindingen peger på laget via id: rækkefølgen kan ændres, mens et felt er åbent
    private func binding(_ l: FaceLayer) -> Binding<FaceLayer> {
        Binding(get: { ed.d.layers.first { $0.id == l.id } ?? l },
                set: { n in ed.editLayer(l.id) { $0 = n } })
    }

    private func header(_ title: String, sub: String?, locked: Bool) -> some View {
        HStack(spacing: 2) {
            Button { ed.pick(nil) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                .accessibilityLabel("Alle lag")
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.headline).lineLimit(1)
                if let sub { Text(sub).font(.caption).foregroundStyle(.orange).lineLimit(1) }
            }
            Spacer(minLength: 4)
            Button {
                let ids = ed.picked, on = !locked
                ed.edit("lås") { d in for i in d.layers.indices where ids.contains(d.layers[i].id) { d.layers[i].locked = on } }
                ed.endGesture()
            } label: {
                Image(systemName: locked ? "lock.fill" : "lock.open").frame(width: 40, height: 44)
            }
            .accessibilityLabel(locked ? "Lås op" : "Lås")
            Button { ed.duplicate() } label: { Image(systemName: "plus.square.on.square").frame(width: 40, height: 44) }
                .accessibilityLabel("Duplikér")
            Button { ed.delete(ed.picked) } label: { Image(systemName: "trash").foregroundStyle(.red).frame(width: 40, height: 44) }
                .accessibilityLabel("Slet")
            Menu {
                if ed.isGroup {
                    Button("Opløs gruppen", systemImage: "rectangle.on.rectangle.slash") { ed.ungroup() }
                } else if ed.picked.count > 1 {
                    Button("Gruppér", systemImage: "square.on.square.dashed") { ed.group() }
                } else if let l = ed.layer {
                    if !l.group.isEmpty { Button("Vælg hele gruppen", systemImage: "square.on.square.dashed") { ed.pick(l.id) } }
                    Button("Gruppér med andre …", systemImage: "square.on.square.dashed") { page = 0; ed.multi = true }
                }
                Section {
                    Button("Helt frem", systemImage: "square.3.layers.3d.top.filled") { ed.order(front: true) }
                    Button("Helt tilbage", systemImage: "square.3.layers.3d.bottom.filled") { ed.order(front: false) }
                }
                Section {
                    if ed.layer != nil { Button("Kopiér stil", systemImage: "paintbrush") { ed.copyStyle() } }
                    if FaceEditorModel.style != nil { Button("Indsæt stil", systemImage: "paintbrush.fill") { ed.pasteStyle() } }
                }
            } label: { Image(systemName: "ellipsis.circle").frame(width: 40, height: 44) }
                .accessibilityLabel("Mere")
        }
        .padding(.horizontal, 8)
    }
}

// MARK: - Lag

private struct LayerList: View {
    @ObservedObject var ed: FaceEditorModel
    let add: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if ed.multi { bar }
            list
        }
    }

    /// Mens der vælges flere
    private var bar: some View {
        HStack(spacing: 10) {
            Button("Annullér") { ed.multi = false; ed.pick(nil) }
            Spacer()
            Text(ed.picked.isEmpty ? "Tryk på lagene" : "\(ed.picked.count) valgt").font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            Button("Ret ind") { ed.multi = false }.disabled(ed.picked.count < 2)
            Button("Gruppér") { ed.group() }.fontWeight(.semibold).disabled(ed.picked.count < 2 || ed.isGroup)
        }
        .tint(.orange)
        .padding(.horizontal)
        .frame(minHeight: 44)
    }

    private var list: some View {
        List {
            if !ed.multi {
                Section {
                    Button(action: add) { RowLabel("Tilføj", icon: "plus", color: .orange, detail: "Peek, tid, tekst, ring, form, ikon, billede …") }
                    if ed.d.layers.count > 1 {
                        Button { ed.pick(nil); ed.multi = true } label: {
                            RowLabel("Vælg flere", icon: "checklist", color: .blue, detail: "Gruppér dem, eller ret dem ind efter hinanden")
                        }
                    }
                }
            }
            if !ed.d.layers.isEmpty {
                Section {
                    // Øverst i listen = øverst på skiven
                    ForEach(ed.d.layers.reversed()) { l in row(l) }
                        .onMove(perform: move)
                        .onDelete { o in
                            let r = Array(ed.d.layers.reversed())
                            ed.delete(Set(o.map { r[$0].id }))
                        }
                } footer: {
                    Text("Hold og træk for at ændre rækkefølgen. Låste lag kan ikke rammes ved et uheld på skiven. ") + Text(Image(systemName: "link")) + Text(" = i en gruppe, tryk for at vælge den.")
                }
            }
        }
    }

    private func row(_ l: FaceLayer) -> some View {
        HStack(spacing: 12) {
            Button { if ed.multi { ed.toggle(l.id) } else { ed.pickOnly(l.id) } } label: {
                HStack(spacing: 12) {
                    if ed.multi {
                        Image(systemName: ed.picked.contains(l.id) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(ed.picked.contains(l.id) ? Color.orange : .secondary)
                    }
                    Image(systemName: Self.icon(l))
                        .foregroundStyle(l.isPeek ? Color.orange : .secondary)
                        .frame(width: 26)
                    Text(l.title).lineLimit(1).foregroundStyle(l.hidden ? .secondary : .primary)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !l.group.isEmpty {
                Button { if ed.multi { ed.toggle(l.id) } else { ed.pick(l.id) } } label: {
                    Image(systemName: "link").foregroundStyle(groupColor(l.group)).frame(width: 34, height: 34)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Vælg gruppen")
            }
            if !ed.multi {
                Button { ed.editLayer(l.id, "lås") { $0.locked.toggle() } } label: {
                    Image(systemName: l.locked ? "lock.fill" : "lock.open").frame(width: 34, height: 34)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(l.locked ? Color.orange : .secondary)
                .accessibilityLabel(l.locked ? "Lås op" : "Lås")
                Button { ed.editLayer(l.id, "skjul") { $0.hidden.toggle() } } label: {
                    Image(systemName: l.hidden ? "eye.slash" : "eye").frame(width: 34, height: 34)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .accessibilityLabel(l.hidden ? "Vis" : "Skjul")
            }
        }
    }

    /// Hver gruppe har sin egen farve i listen
    private func groupColor(_ g: String) -> Color {
        var seen: [String] = []
        for l in ed.d.layers where !l.group.isEmpty && !seen.contains(l.group) { seen.append(l.group) }
        let colors: [Color] = [.blue, .green, .pink, .yellow, .cyan, .purple]
        return colors[(seen.firstIndex(of: g) ?? 0) % colors.count]
    }

    private func move(_ from: IndexSet, _ to: Int) {
        ed.edit("rækkefølge") { d in
            var r = Array(d.layers.reversed())
            r.move(fromOffsets: from, toOffset: to)
            d.layers = r.reversed()
        }
        ed.endGesture()
    }

    static func icon(_ l: FaceLayer) -> String {
        switch l.kind {
        case .text: return l.isPeek ? "eye.fill" : l.source == "time" ? "clock" : l.source == "date" ? "calendar" : l.source == "battery" ? "battery.75percent" : "textformat"
        case .ring: return "circle.dashed"
        case .shape: return l.shape == "circle" ? "circle.fill" : l.shape == "capsule" ? "capsule.fill" : "square.fill"
        case .icon: return l.symbol
        case .image: return "photo"
        case .dial: return "dial.low"
        case .hands: return "clock.fill"
        }
    }
}

// MARK: - Skive

private struct DesignPanel: View {
    @ObservedObject var ed: FaceEditorModel

    private func bind<T>(_ key: String, _ p: WritableKeyPath<FaceDesign, T>) -> Binding<T> {
        Binding(get: { ed.d[keyPath: p] }, set: { v in ed.edit(key) { $0[keyPath: p] = v } })
    }

    var body: some View {
        Form {
            Section {
                FieldRow(title: "Navn", text: bind("navn", \.name), prompt: "Min urskive")
                ColorRow(title: "Baggrundsfarve", hex: bind("baggrund", \.background))
                BackgroundPicker(ed: ed) { RowLabel("Baggrundsbillede", icon: "photo", color: .blue, detail: "Fx et screenshot af din egen urskive") }
            }
            Section {
                Picker("Tegnet til", selection: Binding(get: { ed.d.watch }, set: { id in ed.edit("ur") { $0 = $0.converted(to: id) } })) {
                    ForEach(WatchScreen.all) { Text($0.name).tag($0.id) }
                }
                Picker("Glem peek efter", selection: bind("glem", \.forget)) {
                    Text("10 min").tag(10)
                    Text("30 min").tag(30)
                    Text("1 time").tag(60)
                    Text("3 timer").tag(180)
                    Text("Aldrig").tag(0)
                }
                Toggle("Vis på uret, mens jeg retter", isOn: $ed.liveOnWatch)
            } footer: {
                Text("På et andet ur skaleres skiven, så alt står samme sted. Et glemt peek erstattes af standardteksten.")
            }
        }
        .dismissableKeyboard()
    }
}

/// Vælg et billede, der fylder hele skærmen og ligger låst nederst. Et tidligere baggrundsbillede erstattes.
struct BackgroundPicker<L: View>: View {
    @ObservedObject var ed: FaceEditorModel
    var done: () -> Void = {}
    @ViewBuilder let label: () -> L
    @State private var item: PhotosPickerItem?
    @State private var failed = false

    var body: some View {
        PhotosPicker(selection: $item, matching: .images, photoLibrary: .shared()) { label() }
            .onChange(of: item) { _, i in
                guard let i else { return }
                item = nil
                Task {
                    guard let d = try? await i.loadTransferable(type: Data.self), let img = ed.store.addImage(d) else { failed = true; return }
                    ed.edit("baggrundsbillede") { f in
                        let H = f.screen.unitsH
                        if let old = f.layers.first, old.kind == .image, old.bleeds(H) { f.layers.removeFirst() }
                        f.layers.insert(FaceLayer(.image) { $0.name = "Baggrund"; $0.w = 1000; $0.h = H; $0.image = img.name; $0.locked = true }, at: 0)
                    }
                    done()
                }
            }
            .alert("Billedet kunne ikke åbnes", isPresented: $failed) { Button("OK") {} }
    }
}

// MARK: - Placering

private struct PlacePanel: View {
    @ObservedObject var ed: FaceEditorModel
    /// Laget, eller rammen om alle de valgte
    let l: FaceLayer
    let count: Int
    let grid: Double
    @Binding var inside: Bool
    @AppStorage("secretkeys.face.snapKeys") private var snapKeys = true
    @AppStorage("secretkeys.face.step") private var step = 5.0
    @State private var typing = false
    @State private var fields = ["", "", "", ""]

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Picker("Trin", selection: $step) {
                    ForEach(FaceSnap.steps, id: \.id) { Text("Trin " + $0.name).tag($0.id) }
                    Text("Linje").tag(-1.0)
                }
                .pickerStyle(.segmented)
                Toggle("Stop ved linjerne", isOn: $snapKeys)
                    .font(.subheadline)
                    .disabled(step == -1)
                HStack(alignment: .top, spacing: 0) {
                    VStack(spacing: 6) {
                        Text("Placering").font(.subheadline.weight(.semibold))
                        pad(up: ("arrow.up", "Op", { nudge(0, -1) }), left: ("arrow.left", "Venstre", { nudge(-1, 0) }),
                            right: ("arrow.right", "Højre", { nudge(1, 0) }), down: ("arrow.down", "Ned", { nudge(0, 1) }),
                            a: l.x, b: l.y)
                    }
                    .frame(maxWidth: .infinity)
                    VStack(spacing: 6) {
                        Text("Størrelse").font(.subheadline.weight(.semibold))
                        pad(up: ("minus", "Lavere", { grow(0, -1) }), left: ("minus", "Smallere", { grow(-1, 0) }),
                            right: ("plus", "Bredere", { grow(1, 0) }), down: ("plus", "Højere", { grow(0, 1) }),
                            a: l.w, b: l.h)
                    }
                    .frame(maxWidth: .infinity)
                }
                if count > 1, !ed.isGroup { together }
                HStack(spacing: 8) {
                    alignButton("align.horizontal.left", "Venstre kant") { $0.x = -500 + FaceSnap.bounds($0).0 / 2 }
                    alignButton("align.horizontal.center", "Midt vandret") { $0.x = 0 }
                    alignButton("align.horizontal.right", "Højre kant") { $0.x = 500 - FaceSnap.bounds($0).0 / 2 }
                    alignButton("align.vertical.top", "Øverste kant") { $0.y = -H / 2 + FaceSnap.bounds($0).1 / 2 }
                    alignButton("align.vertical.center", "Midt lodret") { $0.y = 0 }
                    alignButton("align.vertical.bottom", "Nederste kant") { $0.y = H / 2 - FaceSnap.bounds($0).1 / 2 }
                }
                HStack(spacing: 10) {
                    Button { if count == 1 { set("vinkel") { $0.rotation = 0 } } } label: {
                        Text(count > 1 ? "Drej samlet" : "Vinkel \(Int(l.rotation.rounded()))°").monospacedDigit().frame(maxWidth: .infinity, minHeight: 40)
                            .background(Capsule().fill(Color(white: 0.17)))
                    }
                    .accessibilityHint("Nulstil vinklen")
                    roundButton("minus", "Drej mod uret", size: 40) { turn(-1) }
                    roundButton("plus", "Drej med uret", size: 40) { turn(1) }
                }
                Toggle("Hold inden for skærmen", isOn: $inside).font(.subheadline)
                Text("Linjerne er skærmens midte og kanter, de andre lags midte og kanter og gitteret, når det er slået til. \"Linje\" hopper helt hen til den næste.\n0, 0 er midten. Skærmen er 1000 bred og \(Int(H.rounded())) høj. Tryk på tallene for at skrive dem.")
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .disabled(l.locked)
            .opacity(l.locked ? 0.45 : 1)
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .onAppear { if step == 0 { step = -1 } }        // "Gitter" fra 2.0
        .alert("Placering og størrelse", isPresented: $typing) {
            TextField("x", text: $fields[0]).keyboardType(.numbersAndPunctuation)
            TextField("y", text: $fields[1]).keyboardType(.numbersAndPunctuation)
            TextField("Bredde", text: $fields[2]).keyboardType(.numbersAndPunctuation)
            TextField("Højde", text: $fields[3]).keyboardType(.numbersAndPunctuation)
            Button("Brug", action: applyFields)
            Button("Annullér", role: .cancel) {}
        } message: {
            Text("x, y, bredde og højde")
        }
    }

    private var H: Double { ed.d.screen.unitsH }
    /// 0 = hop til næste linje
    private var amount: Double { max(0, step) }
    private var snapping: Bool { snapKeys || step == -1 }

    private func set(_ key: String, _ f: @escaping (inout FaceLayer) -> Void) { ed.editBox(key, f) }

    private func nudge(_ dx: Double, _ dy: Double) {
        guard !ed.selection.isEmpty else { return }
        var n = FaceDesign.box(ed.selection)
        var guide: FaceSnap.Guide?
        if snapping {
            let r = FaceSnap.nudge(n, vertical: dx != 0, dir: dx != 0 ? dx : dy, step: amount, others: ed.others, unitsH: H, grid: grid)
            if dx != 0 { n.x = r.v } else { n.y = r.v }
            guide = r.guide
        } else {
            n.x += dx * amount
            n.y += dy * amount
        }
        if inside {
            let p = FaceSnap.keepInside(n, x: n.x, y: n.y, unitsH: H)
            n.x = p.x; n.y = p.y
        }
        set("ryk") { $0.x = n.x; $0.y = n.y }
        ed.flash([guide].compactMap { $0 })
    }

    /// Midten bliver, hvor den er. Aldrig større end skærmen. Flere lag beholder forholdet.
    private func grow(_ dw: Double, _ dh: Double) {
        guard !ed.selection.isEmpty else { return }
        let a = FaceDesign.box(ed.selection), wide = dw != 0, dir = wide ? dw : dh
        let old = wide ? a.w : a.h
        var side = old + dir * amount
        var guide: FaceSnap.Guide?
        if snapping {
            let r = FaceSnap.grow(a, vertical: wide, dir: dir, step: amount, others: ed.others, unitsH: H, grid: grid)
            side = r.side
            guide = r.guide
        }
        side = max(FaceLayer.minSide, min(wide ? 1000 : H, side))
        set("størrelse") { n in
            if count > 1 { n.scale(side / max(1, old)) } else if wide { n.w = side } else { n.h = side }
            if inside {
                let p = FaceSnap.keepInside(n, x: n.x, y: n.y, unitsH: H)
                n.x = p.x; n.y = p.y
            }
        }
        ed.flash([guide].compactMap { $0 })
    }

    private func turn(_ s: Double) {
        set("vinkel") { $0.rotation = FaceCanvas.wrap($0.rotation + s * (step >= 10 ? 15 : step == 1 ? 1 : 5)) }
    }

    /// Flere valgte lag, der ikke er en gruppe: ret dem ind efter hinanden
    private var together: some View {
        VStack(spacing: 8) {
            Text("Efter hinanden").font(.subheadline.weight(.semibold))
            HStack(spacing: 8) {
                edge("align.horizontal.left", "Venstre kanter") { $0.align($1, .left) }
                edge("align.horizontal.center", "Midter under hinanden") { $0.align($1, .centerX) }
                edge("align.horizontal.right", "Højre kanter") { $0.align($1, .right) }
                edge("align.vertical.top", "Øverste kanter") { $0.align($1, .top) }
                edge("align.vertical.center", "Midter på linje") { $0.align($1, .centerY) }
                edge("align.vertical.bottom", "Nederste kanter") { $0.align($1, .bottom) }
            }
            HStack(spacing: 8) {
                edge("distribute.horizontal.center", "Fordel vandret") { $0.distribute($1, vertical: false) }
                edge("distribute.vertical.center", "Fordel lodret") { $0.distribute($1, vertical: true) }
                Button { ed.group() } label: {
                    Label("Gruppér", systemImage: "link").font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.orange))
                }
            }
            Text("På skærmen").font(.subheadline.weight(.semibold)).padding(.top, 4)
        }
    }

    private func edge(_ icon: String, _ label: String, _ f: @escaping (inout FaceDesign, Set<String>) -> Void) -> some View {
        Button {
            ed.endGesture()
            let ids = ed.picked
            ed.edit("ret ind") { f(&$0, ids) }
            ed.endGesture()
        } label: {
            Image(systemName: icon)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(white: 0.17)))
        }
        .accessibilityLabel(label)
    }

    private func applyFields() {
        let v = fields.map { Double($0.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) }
        ed.endGesture()
        set("tal") { n in
            if let x = v[0], x.isFinite { n.x = max(-1000, min(1000, x)) }
            if let y = v[1], y.isFinite { n.y = max(-1000, min(1000, y)) }
            let w = v[2].flatMap { $0.isFinite ? max(FaceLayer.minSide, min(1000, $0)) : nil }
            let h = v[3].flatMap { $0.isFinite ? max(FaceLayer.minSide, min(H, $0)) : nil }
            if count > 1 {
                // Forholdet bevares: det tal, der er ændret, bestemmer
                if let w, abs(w - n.w) >= 0.5 { n.scale(w / max(1, n.w)) } else if let h, abs(h - n.h) >= 0.5 { n.scale(h / max(1, n.h)) }
            } else {
                // Uændrede tal er rundet af i felterne og skal ikke skrives tilbage
                if let w, abs(w - n.w) >= 0.5 { n.w = w }
                if let h, abs(h - n.h) >= 0.5 { n.h = h }
            }
        }
    }

    private typealias Key = (icon: String, label: String, action: () -> Void)

    private func pad(up: Key, left: Key, right: Key, down: Key, a: Double, b: Double) -> some View {
        VStack(spacing: 2) {
            roundButton(up.icon, up.label, action: up.action)
            HStack(spacing: 2) {
                roundButton(left.icon, left.label, action: left.action)
                Button {
                    fields = [l.x, l.y, l.w, l.h].map { String(Int($0.rounded())) }
                    typing = true
                } label: {
                    VStack(spacing: 0) {
                        Text("\(Int(a.rounded()))")
                        Text("\(Int(b.rounded()))")
                    }
                    .font(.footnote.weight(.medium).monospacedDigit())
                    .frame(width: 50, height: 50)
                    .contentShape(Rectangle())
                }
                roundButton(right.icon, right.label, action: right.action)
            }
            roundButton(down.icon, down.label, action: down.action)
        }
    }

    private func roundButton(_ icon: String, _ label: String, size: CGFloat = 50, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: size, height: size)
                .background(Circle().fill(Color(white: 0.17)))
                .contentShape(Circle())
        }
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }

    private func alignButton(_ icon: String, _ label: String, _ f: @escaping (inout FaceLayer) -> Void) -> some View {
        Button { ed.endGesture(); set("kant", f); ed.endGesture() } label: {
            Image(systemName: icon)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(white: 0.17)))
        }
        .accessibilityLabel(label)
    }
}

// MARK: - Indhold

private struct ContentPanel: View {
    @ObservedObject var ed: FaceEditorModel
    @Binding var l: FaceLayer
    @State private var photo: PhotosPickerItem?
    @State private var customSymbol = ""

    var body: some View {
        Form {
            switch l.kind {
            case .text: textContent
            case .ring: ringContent
            case .shape:
                Section {
                    Picker("Form", selection: $l.shape) {
                        Text("Firkant").tag("rect")
                        Text("Cirkel").tag("circle")
                        Text("Pille").tag("capsule")
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("Læg en form i baggrundens farve over en gammel tekst i et screenshot, og sæt et peek ovenpå.")
                }
            case .icon:
                Section { SymbolGrid(selected: $l.symbol) }
                Section {
                    HStack {
                        TextField("SF Symbol, fx bolt.fill", text: $customSymbol)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Brug") { l.symbol = customSymbol.trimmingCharacters(in: .whitespaces) }
                            .disabled(UIImage(systemName: customSymbol.trimmingCharacters(in: .whitespaces)) == nil)
                    }
                } footer: { Text("Alle navne fra Apples SF Symbols-app kan bruges.") }
            case .image:
                Section {
                    PhotosPicker(selection: $photo, matching: .images, photoLibrary: .shared()) {
                        RowLabel("Skift billede", icon: "photo", color: .blue)
                    }
                }
            case .dial:
                Section {
                    Picker("Viser", selection: dialPreset) {
                        Text("Streger og tal").tag(0)
                        Text("Kun streger").tag(1)
                        Text("Kun tal").tag(2)
                        Text("Kun timestreger").tag(3)
                        Text("Tilpasset").tag(4)
                    }
                    Picker("Streger", selection: $l.ticks) {
                        Text("Ingen").tag(0)
                        Text("12").tag(12)
                        Text("60").tag(60)
                        Text("120").tag(120)
                    }
                    Picker("Tal", selection: $l.numbers) {
                        Text("Ingen").tag(0)
                        Text("12, 3, 6, 9").tag(4)
                        Text("Alle").tag(12)
                    }
                    if l.ticks > 12 { Toggle("Fremhæv timerne", isOn: $l.hourTicks) }
                    if l.numbers > 0 { Toggle("Romertal", isOn: $l.roman) }
                }
            case .hands:
                Section {
                    Toggle("Timeviser", isOn: $l.hourHand)
                    Toggle("Minutviser", isOn: $l.minuteHand)
                    Toggle("Sekundviser", isOn: $l.seconds)
                    Toggle("Prik i midten", isOn: $l.dot)
                    Picker("Form", selection: $l.handStyle) {
                        Text("Som Apples").tag("apple")
                        Text("Lige").tag("bar")
                        Text("Spids").tag("pointed")
                    }
                    offset
                }
            }
            if l.showsTime { clockPlus }
            visibility
            Section {
                FieldRow(title: "Navn i listen", text: $l.name, prompt: autoTitle)
            }
        }
        .dismissableKeyboard()
        .onChange(of: photo) { _, i in
            guard let i else { return }
            photo = nil
            Task {
                if let d = try? await i.loadTransferable(type: Data.self), let img = ed.store.addImage(d) { l.image = img.name }
            }
        }
    }

    /// Hurtigt valg af, hvad skiven viser
    private var dialPreset: Binding<Int> {
        Binding(get: {
            switch (l.ticks, l.numbers) {
            case (60, 12): return 0
            case (60, 0): return 1
            case (0, 12): return 2
            case (12, 0): return 3
            default: return 4
            }
        }, set: { v in
            switch v {
            case 0: l.ticks = 60; l.numbers = 12
            case 1: l.ticks = 60; l.numbers = 0
            case 2: l.ticks = 0; l.numbers = 12
            case 3: l.ticks = 12; l.numbers = 0
            default: break
            }
        })
    }

    /// Urets tid plus eller minus timer: et ur i en anden by, eller et ur, der går forkert
    private var offset: some View {
        Stepper(value: $l.offset, in: -720...840, step: 30) {
            HStack {
                Text("Tidsforskel")
                Spacer()
                Text(l.offset == 0 ? "ingen" : (l.offset > 0 ? "+" : "−") + "\(abs(l.offset) / 60)" + (l.offset % 60 == 0 ? " t" : " t 30 min"))
                    .foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }

    /// Den hemmelige tid. Kontakten er lagets, resten gælder hele skiven, så timer og minutter i hvert sit lag følges ad.
    @ViewBuilder private var clockPlus: some View {
        Section {
            Toggle(isOn: $l.clock) { RowLabel("ClockPlus", icon: "clock.arrow.2.circlepath", color: .orange, detail: "Forskudt tid eller en forudsigelse") }
        } footer: {
            if l.clock { Text("Indstillingerne herunder gælder alle lag på skiven, der har ClockPlus slået til.") }
        }
        if l.clock {
            ClockPlanSections(plan: Binding(get: { ed.d.clock }, set: { p in ed.edit("clockplus") { $0.clock = p } }), place: .watch)
        }
    }

    /// Fx et ikon, der først dukker op, når peeket er kommet
    private var visibility: some View {
        Section {
            Picker("Vis laget", selection: $l.when) {
                Text("Altid").tag("always")
                Text("Når der er et peek").tag("has")
                Text("Når der ikke er et peek").tag("none")
            }
            if l.when != "always" {
                Picker("Peek", selection: $l.whenSource) {
                    ForEach(FaceSource.peeks, id: \.title) { g in
                        Section(g.title) { ForEach(g.items, id: \.id) { Text($0.name).tag($0.id) } }
                    }
                }
            }
        } footer: {
            if l.when != "always" { Text("Skift øjet øverst til \"Uden peek\" for at se skiven i begge tilstande.") }
        }
    }

    private var autoTitle: String {
        var c = l
        c.name = ""
        return c.title
    }

    // MARK: Tekst

    @ViewBuilder private var textContent: some View {
        Section {
            Picker("Viser", selection: $l.source) {
                Section("Almindeligt") {
                    ForEach(FaceSource.plain, id: \.id) { Text($0.name).tag($0.id) }
                }
                ForEach(FaceSource.peeks, id: \.title) { g in
                    Section(g.title) { ForEach(g.items, id: \.id) { Text($0.name).tag($0.id) } }
                }
            }
            .onChange(of: l.source) { _, s in
                if s == "time", !FaceSource.timeFormats.contains(where: { $0.id == l.format }) { l.format = "H.mm" }
                if s == "date", !FaceSource.dateFormats.contains(where: { $0.id == l.format }) { l.format = "ddd d" }
            }
            switch l.source {
            case "static":
                TextField("Tekst", text: $l.text, axis: .vertical).lineLimit(1...3)
            case "time", "date":
                Picker("Viser kun", selection: $l.format) {
                    ForEach(l.source == "time" ? FaceSource.timeFormats : FaceSource.dateFormats, id: \.id) { f in
                        Text(FaceSource.format(f.id, Self.exampleDate) + "  ·  " + f.name).tag(f.id)
                    }
                }
                offset
            case "battery":
                EmptyView()
            default:
                FieldRow(title: "Når der intet er", text: $l.text, prompt: "tomt")
                FieldRow(title: "Tekst før", text: $l.prefix, prompt: "ingen")
                FieldRow(title: "Tekst efter", text: $l.suffix, prompt: "ingen")
            }
        } footer: {
            if FaceSource.isPeek(l.source) {
                Text((FaceSource.item(l.source)?.help ?? "") + " \"Når der intet er\" får skiven til at ligne en almindelig urskive, til peeket kommer.")
            }
        }
        if FaceSource.isPeek(l.source) {
            Section {
                Picker("Vis", selection: $l.part) {
                    Text("Det hele").tag(0)
                    Text("1 tegn").tag(1)
                    Text("2 tegn").tag(2)
                    Text("3 tegn").tag(3)
                    Text("4 tegn").tag(4)
                }
                if l.part > 0 {
                    Stepper("Nr. \(l.partIndex)  (tegn \((l.partIndex - 1) * l.part + 1)–\(l.partIndex * l.part))", value: $l.partIndex, in: 1...20)
                }
            } footer: {
                Text("Del et peek ud på flere felter, fx koden to cifre ad gangen i tre ringe.")
            }
        }
        Section {
            Picker("Bogstaver", selection: Binding(get: { l.upper ? 2 : l.capital ? 1 : 0 }, set: { l.upper = $0 == 2; l.capital = $0 == 1 })) {
                Text("onsdag").tag(0)
                Text("Onsdag").tag(1)
                Text("ONSDAG").tag(2)
            }
            .pickerStyle(.segmented)
        }
    }

    /// Onsdag 23. december kl. 9.05.07: viser forskellen på formaterne
    private static let exampleDate: Date =
        Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 9, minute: 5, second: 7)) ?? Date()

    // MARK: Ring

    @ViewBuilder private var ringContent: some View {
        Section {
            Picker("Viser", selection: $l.value) {
                Text("Fast").tag("fixed")
                Text("Sekunder").tag("second")
                Text("Minutter").tag("minute")
                Text("Timer").tag("hour")
                Text("Batteri").tag("battery")
                Text("Sangens fremgang").tag("song")
            }
            if l.value == "fixed" {
                ValueSlider(title: "Fyldt", value: $l.amount, range: 0...1, text: percent(l.amount))
            }
        }
        Section {
            Picker("Form", selection: Binding(get: { l.arcSpan >= 359 ? 0 : l.arcSpan == 270 && l.arcStart == -135 ? 1 : l.arcSpan == 180 && l.arcStart == -90 ? 2 : 3 }, set: { v in
                switch v {
                case 0: l.arcSpan = 360; l.arcStart = 0
                case 1: l.arcSpan = 270; l.arcStart = -135
                case 2: l.arcSpan = 180; l.arcStart = -90
                default: break
                }
            })) {
                Text("Hel").tag(0)
                Text("Måler").tag(1)
                Text("Halv").tag(2)
                Text("Egen").tag(3)
            }
            .pickerStyle(.segmented)
            ValueSlider(title: "Længde", value: $l.arcSpan, range: 20...360, step: 5, text: "\(Int(l.arcSpan))°")
            ValueSlider(title: "Begynder", value: $l.arcStart, range: -180...180, step: 5, text: "\(Int(l.arcStart))°")
        }
    }
}

private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded())) %" }

// MARK: - Udseende

private struct LookPanel: View {
    @Binding var l: FaceLayer

    var body: some View {
        Form {
            if l.kind != .image {
                Section {
                    ColorRow(title: l.kind == .dial ? "Streger" : l.kind == .hands ? "Visere" : "Farve", hex: $l.color)
                    if l.kind == .dial && l.numbers > 0 { ColorRow(title: "Tal", hex: $l.color2) }
                    if l.kind == .hands && l.seconds { ColorRow(title: "Sekundviser", hex: $l.color2) }
                    if l.kind == .ring {
                        ColorRow(title: "Spor", hex: $l.color2)
                        ValueSlider(title: "Sporets styrke", value: $l.track, range: 0...1, text: percent(l.track))
                    }
                }
            }
            presets
            if ![.image, .dial, .hands].contains(l.kind) { gradient }
            if l.kind == .text || l.kind == .dial && l.numbers > 0 { font }
            if l.kind == .text { layout }
            shapeLook
            shadow
            if l.kind != .dial && l.kind != .hands { emboss }
            edge
            Section {
                ValueSlider(title: "Synlighed", value: $l.opacity, range: 0.05...1, text: percent(l.opacity))
            }
        }
    }

    // MARK: Effekter

    /// Ét tryk: en hel effekt. Kan rettes nedenunder.
    private var presets: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip("Ingen") { _ in }
                    chip("Skygge") { $0.shadow = 0.6; $0.shadowBlur = 24; $0.shadowY = 14 }
                    chip("Glød") { $0.shadow = 0.9; $0.shadowBlur = 50; $0.shadowY = 0; $0.shadowColor = $0.color }
                    if l.kind != .dial && l.kind != .hands {
                        chip("Emboss") { $0.emboss = "raised"; $0.shadow = 0.45; $0.shadowBlur = 14; $0.shadowY = 8 }
                        chip("Præget") { $0.emboss = "sunken" }
                    }
                    chip("Kant") { $0.outline = 8; $0.outlineColor = "#000000" }
                    chip("Hård skygge") { $0.shadow = 1; $0.shadowBlur = 0; $0.shadowX = 8; $0.shadowY = 8 }
                }
            }
        } header: { Text("Hurtige effekter") }
    }

    private func chip(_ t: String, _ f: @escaping (inout FaceLayer) -> Void) -> some View {
        Button {
            let d = FaceLayer()
            var n = l
            n.shadow = 0; n.shadowBlur = d.shadowBlur; n.shadowX = d.shadowX; n.shadowY = d.shadowY; n.shadowColor = d.shadowColor
            n.emboss = "none"; n.embossSize = d.embossSize
            n.outline = 0
            f(&n)
            l = n
        } label: {
            Text(t).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                .padding(.horizontal, 14).frame(minHeight: 36)
                .background(Capsule().fill(Color(white: 0.24)))
        }
        .buttonStyle(.plain)
    }

    private var gradient: some View {
        Section {
            Picker("Gradient", selection: $l.gradient) {
                Text("Ingen").tag("none")
                Text("Lige").tag("linear")
                Text("Fra midten").tag("radial")
                Text("Rundt").tag("angular")
            }
            if l.gradient != "none" {
                ColorRow(title: "Til farven", hex: $l.gradientColor)
                if l.gradient == "linear" {
                    ValueSlider(title: "Retning", value: $l.gradientAngle, range: 0...360, step: 15, text: "\(Int(l.gradientAngle))°")
                }
                Button("Byt farverne") { let c = l.color; var n = l; n.color = n.gradientColor; n.gradientColor = c; l = n }
            }
        }
    }

    private var shadow: some View {
        Section {
            Toggle("Skygge", isOn: Binding(get: { l.shadow > 0 }, set: { l.shadow = $0 ? 0.6 : 0 }))
            if l.shadow > 0 {
                ColorRow(title: "Skyggens farve", hex: $l.shadowColor)
                ValueSlider(title: "Styrke", value: $l.shadow, range: 0.05...1, text: percent(l.shadow))
                ValueSlider(title: "Blødhed", value: $l.shadowBlur, range: 0...150, step: 1, text: "\(Int(l.shadowBlur.rounded()))")
                ValueSlider(title: "Mod højre", value: $l.shadowX, range: -80...80, step: 1, text: "\(Int(l.shadowX.rounded()))")
                ValueSlider(title: "Nedad", value: $l.shadowY, range: -80...80, step: 1, text: "\(Int(l.shadowY.rounded()))")
            }
        } footer: {
            if l.shadow > 0 { Text("På sort baggrund ses en mørk skygge ikke. Vælg en lys farve, så bliver den til en glød.") }
        }
    }

    private var emboss: some View {
        Section {
            Picker("Emboss", selection: $l.emboss) {
                Text("Ingen").tag("none")
                Text("Hævet").tag("raised")
                Text("Trykket ind").tag("sunken")
            }
            if l.emboss != "none" {
                ValueSlider(title: "Dybde", value: $l.embossSize, range: 1...40, step: 1, text: "\(Int(l.embossSize.rounded()))")
            }
        }
    }

    private var edge: some View {
        Section {
            ValueSlider(title: "Kant uden om", value: $l.outline, range: 0...60, step: 1, text: l.outline < 1 ? "Ingen" : "\(Int(l.outline.rounded()))")
            if l.outline > 0 { ColorRow(title: "Kantens farve", hex: $l.outlineColor) }
        }
    }

    private var font: some View {
        Section {
            ValueSlider(title: "Størrelse", value: $l.size, range: 20...500, step: 1, text: "\(Int(l.size.rounded()))")
            Picker("Skrift", selection: $l.design) {
                Text("Standard").tag("default")
                Text("Rund").tag("rounded")
                Text("Serif").tag("serif")
                Text("Mono").tag("mono")
            }
            Picker("Vægt", selection: $l.weight) {
                ForEach(Array(["Ultralet", "Tynd", "Let", "Normal", "Medium", "Halvfed", "Fed", "Tung", "Sort"].enumerated()), id: \.offset) {
                    Text($0.element).tag($0.offset + 1)
                }
            }
            Picker("Bredde", selection: $l.width) {
                Text("Komprimeret").tag("compressed")
                Text("Smal").tag("condensed")
                Text("Normal").tag("standard")
                Text("Bred").tag("expanded")
            }
        }
    }

    private var layout: some View {
        Section {
            Picker("Justering", selection: $l.align) {
                Image(systemName: "text.alignleft").tag("leading")
                Image(systemName: "text.aligncenter").tag("center")
                Image(systemName: "text.alignright").tag("trailing")
            }
            .pickerStyle(.segmented)
            Stepper("Linjer: \(l.lines)", value: $l.lines, in: 1...6)
            Toggle("Gør lang tekst mindre", isOn: $l.fit)
            Toggle("Lige brede cifre", isOn: $l.monoDigits)
            ValueSlider(title: "Afstand mellem tegn", value: $l.kerning, range: -20...60, step: 1, text: "\(Int(l.kerning.rounded()))")
        } footer: {
            Text("Slået fra forkortes lang tekst med … i stedet for at blive mindre.")
        }
    }

    @ViewBuilder private var shapeLook: some View {
        switch l.kind {
        case .ring:
            Section {
                ValueSlider(title: "Tykkelse", value: $l.line, range: 4...150, step: 1, text: "\(Int(l.line.rounded()))")
                Toggle("Runde ender", isOn: $l.round)
            }
        case .hands:
            Section { ValueSlider(title: "Tykkelse", value: $l.line, range: 6...80, step: 1, text: "\(Int(l.line.rounded()))") }
        case .shape:
            Section {
                ValueSlider(title: "Kun omrids", value: $l.line, range: 0...80, step: 1, text: l.line < 1 ? "Udfyldt" : "\(Int(l.line.rounded()))")
                if l.shape == "rect" { corners }
            }
        case .dial where l.ticks > 0:
            Section {
                ValueSlider(title: "Stregernes længde", value: $l.tickLength, range: 0.2...3, step: 0.05, text: percent(l.tickLength))
                ValueSlider(title: "Stregernes tykkelse", value: $l.tickWidth, range: 0.3...5, step: 0.1, text: percent(l.tickWidth))
            }
        case .image:
            Section {
                corners
                ValueSlider(title: "Slør", value: $l.blur, range: 0...80, step: 1, text: l.blur < 1 ? "Intet" : "\(Int(l.blur.rounded()))")
                ValueSlider(title: "Mørkere", value: $l.dim, range: 0...0.9, text: percent(l.dim))
                ValueSlider(title: "Farvestyrke", value: $l.saturation, range: 0...2, text: percent(l.saturation))
            }
        default: EmptyView()
        }
    }

    private var corners: some View {
        ValueSlider(title: "Runde hjørner", value: $l.radius, range: 0...500, step: 5, text: "\(Int(l.radius.rounded()))")
    }
}

/// Farvevælger med hurtige farver. iOS' vælger har også en pipette til at tage en farve fra et screenshot.
struct ColorRow: View {
    let title: String
    @Binding var hex: String

    private static let quick = ["#FFFFFF", "#9E9E9E", "#242424", "#000000", "#FA124F", "#FF9500", "#FFD60A", "#A6FF00", "#00EDFA", "#0A84FF", "#8573FF"]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ColorPicker(title, selection: Binding(get: { Color(hex: hex) }, set: { hex = $0.hexString }), supportsOpacity: false)
            HStack(spacing: 0) {
                ForEach(Self.quick, id: \.self) { c in
                    Button { hex = c } label: {
                        Circle().fill(Color(hex: c))
                            .overlay { Circle().stroke(hex == c ? Color.orange : Color(white: 0.35), lineWidth: hex == c ? 3 : 1) }
                            .frame(width: 22, height: 22)
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Farve \(c)")
                }
            }
        }
        .padding(.vertical, 2)
    }
}

extension Color {
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func v(_ c: CGFloat) -> Int { Int((max(0, min(1, c)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", v(r), v(g), v(b))
    }
}
