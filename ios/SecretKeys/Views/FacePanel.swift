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
            if let l = ed.layer {
                header(l)
                Picker("Værktøj", selection: $tab) {
                    Text("Placering").tag(0)
                    Text("Indhold").tag(1)
                    Text("Udseende").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)
                switch tab {
                case 0: PlacePanel(ed: ed, l: l, grid: grid, inside: $inside)
                case 1: ContentPanel(ed: ed, l: binding(l)).id(l.id)
                default: LookPanel(l: binding(l)).id(l.id)
                }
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

    private func header(_ l: FaceLayer) -> some View {
        HStack(spacing: 4) {
            Button { ed.sel = nil } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                .accessibilityLabel("Alle lag")
            VStack(alignment: .leading, spacing: 0) {
                Text(l.title).font(.headline).lineLimit(1)
                if l.isPeek { Text("Peek").font(.caption).foregroundStyle(.orange) }
            }
            Spacer()
            Button { ed.editLayer(l.id, "lås") { $0.locked.toggle() } } label: {
                Image(systemName: l.locked ? "lock.fill" : "lock.open").frame(width: 40, height: 44)
            }
            .accessibilityLabel(l.locked ? "Lås op" : "Lås")
            Button { ed.duplicateLayer(l.id) } label: { Image(systemName: "plus.square.on.square").frame(width: 40, height: 44) }
                .accessibilityLabel("Duplikér")
            Button { ed.deleteLayer(l.id) } label: { Image(systemName: "trash").foregroundStyle(.red).frame(width: 40, height: 44) }
                .accessibilityLabel("Slet")
        }
        .padding(.horizontal, 8)
    }
}

// MARK: - Lag

private struct LayerList: View {
    @ObservedObject var ed: FaceEditorModel
    let add: () -> Void

    var body: some View {
        List {
            Section {
                Button(action: add) { RowLabel("Tilføj", icon: "plus", color: .orange, detail: "Peek, tid, tekst, ring, form, ikon, billede …") }
            }
            if !ed.d.layers.isEmpty {
                Section {
                    // Øverst i listen = øverst på skiven
                    ForEach(ed.d.layers.reversed()) { l in row(l) }
                        .onMove(perform: move)
                        .onDelete { o in
                            let ids = o.map { ed.d.layers.reversed()[$0].id }
                            ids.forEach(ed.deleteLayer)
                        }
                } footer: {
                    Text("Hold og træk for at ændre rækkefølgen. Låste lag kan ikke rammes ved et uheld på skiven.")
                }
            }
        }
    }

    private func row(_ l: FaceLayer) -> some View {
        HStack(spacing: 12) {
            Button { ed.sel = l.id } label: {
                HStack(spacing: 12) {
                    Image(systemName: Self.icon(l))
                        .foregroundStyle(l.isPeek ? Color.orange : .secondary)
                        .frame(width: 26)
                    Text(l.title).lineLimit(1).foregroundStyle(l.hidden ? .secondary : .primary)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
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
    let l: FaceLayer
    let grid: Double
    @Binding var inside: Bool
    @AppStorage("secretkeys.face.step") private var step = 5.0
    @State private var typing = false
    @State private var fields = ["", "", "", ""]

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Picker("Trin", selection: $step) {
                    ForEach(FaceSnap.steps, id: \.id) { Text("Trin " + $0.name).tag($0.id) }
                    if grid > 0 { Text("Gitter").tag(0.0) }
                }
                .pickerStyle(.segmented)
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
                HStack(spacing: 8) {
                    alignButton("align.horizontal.left", "Venstre kant") { $0.x = -500 + FaceSnap.bounds($0).0 / 2 }
                    alignButton("align.horizontal.center", "Midt vandret") { $0.x = 0 }
                    alignButton("align.horizontal.right", "Højre kant") { $0.x = 500 - FaceSnap.bounds($0).0 / 2 }
                    alignButton("align.vertical.top", "Øverste kant") { $0.y = -H / 2 + FaceSnap.bounds($0).1 / 2 }
                    alignButton("align.vertical.center", "Midt lodret") { $0.y = 0 }
                    alignButton("align.vertical.bottom", "Nederste kant") { $0.y = H / 2 - FaceSnap.bounds($0).1 / 2 }
                }
                HStack(spacing: 10) {
                    Button { set("vinkel") { $0.rotation = 0 } } label: {
                        Text("Vinkel \(Int(l.rotation))°").monospacedDigit().frame(maxWidth: .infinity, minHeight: 40)
                            .background(Capsule().fill(Color(white: 0.17)))
                    }
                    .accessibilityHint("Nulstil vinklen")
                    roundButton("minus", "Drej mod uret", size: 40) { turn(-1) }
                    roundButton("plus", "Drej med uret", size: 40) { turn(1) }
                }
                Toggle("Hold inden for skærmen", isOn: $inside).font(.subheadline)
                Text("0, 0 er midten af skærmen. Skærmen er 1000 bred og \(Int(H.rounded())) høj. Tryk på tallene for at skrive dem.")
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .disabled(l.locked)
            .opacity(l.locked ? 0.45 : 1)
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .onChange(of: grid) { _, g in if g == 0 && step == 0 { step = 5 } }
        .onAppear { if grid == 0 && step == 0 { step = 5 } }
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
    private var amount: Double { step == 0 ? grid : step }

    private func set(_ key: String, _ f: @escaping (inout FaceLayer) -> Void) { ed.editLayer(l.id, key, f) }

    private func nudge(_ dx: Double, _ dy: Double) {
        set("ryk") { n in
            n.x += dx * amount
            n.y += dy * amount
            if inside {
                let p = FaceSnap.keepInside(n, x: n.x, y: n.y, unitsH: H)
                n.x = p.x; n.y = p.y
            }
        }
    }

    /// Midten bliver, hvor den er
    private func grow(_ dw: Double, _ dh: Double) {
        set("størrelse") { n in
            n.w = max(FaceLayer.minSide, n.w + dw * amount)
            n.h = max(FaceLayer.minSide, n.h + dh * amount)
        }
    }

    private func turn(_ s: Double) {
        set("vinkel") { $0.rotation = FaceCanvas.wrap($0.rotation + s * (amount >= 10 ? 15 : amount >= 5 ? 5 : 1)) }
    }

    private func applyFields() {
        let v = fields.map { Double($0.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) }
        ed.endGesture()
        set("tal") { n in
            if let x = v[0], x.isFinite { n.x = max(-1000, min(1000, x)) }
            if let y = v[1], y.isFinite { n.y = max(-1000, min(1000, y)) }
            if let w = v[2], w.isFinite { n.w = max(FaceLayer.minSide, min(2000, w)) }
            if let h = v[3], h.isFinite { n.h = max(FaceLayer.minSide, min(2000, h)) }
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
        Button { ed.endGesture(); set("stil", f) } label: {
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
                }
            case .hands:
                Section { Toggle("Sekundviser", isOn: $l.seconds) }
            }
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
                if s == "time", !FaceSource.timeFormats.contains(l.format) { l.format = "H.mm" }
                if s == "date", !FaceSource.dateFormats.contains(l.format) { l.format = "ddd d" }
            }
            switch l.source {
            case "static":
                TextField("Tekst", text: $l.text, axis: .vertical).lineLimit(1...3)
            case "time", "date":
                Picker("Format", selection: $l.format) {
                    ForEach(l.source == "time" ? FaceSource.timeFormats : FaceSource.dateFormats, id: \.self) { f in
                        Text(FaceSource.format(f, Self.exampleDate)).tag(f)
                    }
                }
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
        Section { Toggle("Store bogstaver", isOn: $l.upper) }
    }

    /// Onsdag 23. december kl. 9.05.07: viser forskellen på formaterne
    private static let exampleDate: Date =
        Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 9, minute: 5, second: 7)) ?? Date()

    // MARK: Ring

    private var ringContent: some View {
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
            if l.kind == .text || l.kind == .dial && l.numbers > 0 { font }
            if l.kind == .text { layout }
            shapeLook
            Section {
                ValueSlider(title: "Synlighed", value: $l.opacity, range: 0.05...1, text: percent(l.opacity))
            }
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
                ValueSlider(title: "Omrids", value: $l.line, range: 0...80, step: 1, text: l.line < 1 ? "Udfyldt" : "\(Int(l.line.rounded()))")
                if l.shape == "rect" { corners }
            }
        case .image: Section { corners }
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
