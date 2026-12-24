// Låseskærm-editoren, bygget som Apples egen: hele skærmen er live, og alt redigeres dér, hvor det står.
//   Tryk på uret = skrift og farve · hjørnet = højde · træk i uret = op og ned
//   Tryk på dato, top, knapper eller teksten nederst = ret dem · knib og træk i baggrunden = udsnit
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct LockEditor: View {
    @ObservedObject var lock: LockModel
    @Environment(\.dismiss) private var dismiss

    enum Panel: String, Identifiable {
        case font, date, top, footer, clock, tune, notes
        var id: String { rawValue }
        var height: CGFloat {
            switch self {
            case .font: return 390
            case .top: return 400
            case .clock, .tune, .notes: return 480
            case .date: return 250
            case .footer: return 230
            }
        }
    }

    @State private var panel: Panel?
    @State private var before: LockSettings?
    @State private var beforeWall: UIImage?
    @State private var photo: PhotosPickerItem?
    @State private var note = ""
    @State private var cutting = false
    // Greb
    @State private var hold = 0.0
    @State private var startSize: Double?
    @State private var startY: Double?
    @State private var startPan: CGPoint?
    @State private var startZoom: Double?
    // Notifikationernes panel
    /// Tastaturets højde, 0 når der ikke skrives
    @State private var keyboard: CGFloat = 0
    @State private var typed = Date.distantPast
    @State private var pulled: CGFloat = 0

    /// Panelets synlige højde. Mens der skrives, fylder det resten mellem kortet under det lave ur og tastaturet.
    private func panelHeight(_ size: CGSize, _ one: ShownNote?) -> CGFloat {
        guard keyboard > 0 else { return 480 }
        let sy = size.height / 852
        let card = one.map { CGFloat(NoteLayout.height($0)) * size.width / 393 } ?? 0
        return min(300, max(150, size.height - keyboard - LockEditor.clockEnd * sy - card - 24))
    }

    /// Så langt ned når det lave ur (pt af 852)
    private static let clockEnd: CGFloat = 212

    /// Den notifikation, der redigeres
    private func edited(_ now: Date) -> ShownNote? {
        panel == .notes ? lock.previewNotes(now).first { $0.id == lock.editingNote } : nil
    }

    private func setKeyboard(_ h: CGFloat) {
        // Med et Bluetooth-tastatur er der kun en smal bjælke nederst: den tæller ikke
        let h = h > 140 ? h : 0
        guard h != keyboard else { return }
        if h == 0 { typed = Date() }
        withAnimation(.spring(response: 0.36, dampingFraction: 1)) { keyboard = h }
    }

    var body: some View {
        GeometryReader { g in
            let size = g.size
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let shown = lock.clockDate(ctx.date)
                let notes = lock.previewNotes(ctx.date).filter { !$0.note.old }
                let one = edited(ctx.date)
                let cards = one != nil || (!notes.isEmpty && lock.s.noteStyle != "count")
                // Over panelet er der kun plads til det lave ur
                let small = panel == .notes && cards
                ZStack(alignment: .topLeading) {
                    LockBackground(lock: lock, size: size, shade: cards ? 1 : 0)
                        .contentShape(Rectangle())
                        .gesture(pan(size))
                        .simultaneousGesture(zoom(size))
                    LockClock(lock: lock, time: lock.timeText(shown), size: size, compact: small, shade: cards ? 1 : 0).allowsHitTesting(false)
                    if !small { LockSubject(lock: lock, size: size, shade: cards ? 1 : 0) }
                    LockExtras(s: lock.s, size: size, date: shown, buttons: false, count: notes.isEmpty || cards ? "" : LockNotes.countText(notes))
                        .allowsHitTesting(false)
                    IslandOverlay(p: 0, size: size, pill: lock.s.island, padlock: lock.s.padlock).allowsHitTesting(false)
                    layer(notes, one, cards: cards, size)
                    tools(size)
                }
                .frame(width: size.width, height: size.height)
                .coordinateSpace(name: NoteLayout.space)
            }
        }
        .ignoresSafeArea()
        .background(Color.black)
        .statusBarHidden(true)
        .preferredColorScheme(.dark)
        .overlay(alignment: .center) { noteView }
        .overlay { notesPanel }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { m in
            guard let f = m.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            setKeyboard(UIScreen.main.bounds.height - f.minY)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in setKeyboard(0) }
        .sheet(item: Binding(get: { panel == .notes ? nil : panel }, set: { if panel != .notes { panel = $0 } })) { p in
            sheet(p)
                .presentationDetents(p == .date || p == .footer ? [.height(p.height)] : [.height(p.height), .large])
                .presentationBackgroundInteraction(.enabled)
                .presentationDragIndicator(.visible)
                .presentationContentInteraction(.scrolls)
        }
        .onAppear {
            guard before == nil else { return }
            before = lock.s
            beforeWall = lock.wallpaper
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            photo = nil
            Task {
                guard let d = try? await item.loadTransferable(type: Data.self), lock.setWallpaper(d) else { say("Billedet kunne ikke bruges"); return }
            }
        }
    }

    // MARK: Notifikationernes panel

    /// Et almindeligt ark springer op i fuld højde, når der skrives, og dækker låseskærmen. Panelet her bliver over tastaturet.
    @ViewBuilder private var notesPanel: some View {
        GeometryReader { g in
            if panel == .notes {
                let height = panelHeight(g.size, edited(Date()))
                VStack(spacing: 0) {
                    Capsule().fill(.white.opacity(0.35)).frame(width: 36, height: 5)
                        .frame(maxWidth: .infinity)
                        .frame(height: 22)
                        .contentShape(Rectangle())
                        .gesture(pullPanel)
                        .accessibilityLabel("Luk notifikationer")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { closeNotes() }
                    NavigationStack { LockNotesForm(lock: lock, live: true) }
                }
                .frame(width: g.size.width, height: height)
                // Panelets bund går ned bag tastaturet, så der ikke er et hul ved dets runde hjørner
                .padding(.bottom, keyboard)
                .background(.regularMaterial)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 34, bottomLeadingRadius: keyboard > 0 ? 0 : 44, bottomTrailingRadius: keyboard > 0 ? 0 : 44,
                                                  topTrailingRadius: 34, style: .continuous))
                .offset(y: g.size.height - keyboard - height + pulled)
                .transition(.move(edge: .bottom))
            }
        }
        .ignoresSafeArea()
        .animation(.spring(response: 0.4, dampingFraction: 0.9), value: panel == .notes)
    }

    private var pullPanel: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .global)
            .onChanged { pulled = max(0, $0.translation.height) }
            .onEnded { v in
                if v.translation.height > 90 || v.predictedEndTranslation.height > 260 { closeNotes() }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { pulled = 0 }
            }
    }

    private func closeNotes() {
        // Først tastaturet, så panelet
        if keyboard > 0 || Date().timeIntervalSince(typed) < 0.4 {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        } else {
            panel = nil
            lock.editingNote = ""
        }
    }

    // MARK: Annuller og OK

    private func close(back: LockSettings? = nil) {
        // Et åbent ark skal være væk først, ellers er det kun arket, der lukker
        let wait = panel != nil
        panel = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + (wait ? 0.45 : 0)) {
            // Et felt kan nå at gemme sin tekst, mens panelet lukker
            if let back { lock.s = back }
            lock.screens.keep()
            dismiss()
        }
    }

    private func cancel() {
        if let before { lock.s = before }
        if lock.wallpaper !== beforeWall {
            lock.restoreWallpaper(beforeWall)
            if let before { lock.s = before }
        }
        close(back: before)
    }

    private func say(_ t: String) {
        note = t
        Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if note == t { note = "" }
        }
    }

    @ViewBuilder private var noteView: some View {
        if !note.isEmpty {
            Text(note)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Capsule().fill(.ultraThinMaterial))
                .allowsHitTesting(false)
        }
    }

    // MARK: Rammer (målt på Apples editor)

    private let line = Color.white.opacity(0.38)

    @ViewBuilder
    private func frames(_ size: CGSize) -> some View {
        let sx = size.width / 393, sy = size.height / 852
        let w = 356 * sx
        let top = (LockClock.top + lock.s.clockY - 6) * sy, h = (lock.s.clockSize + 14) * sy

        // Toppen: Dynamic Island og hængelås. Øen med lås går fra 110 til 278 pt (`IslandOverlay`)
        let island = lock.s.island && IslandOverlay.hasIsland
        Button { panel = .top } label: {
            Capsule().stroke(line, lineWidth: 2)
                .frame(width: (island ? 180 : 150) * sx, height: 46 * sy)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .position(x: (island ? 194 : 196.5) * sx, y: 29.5 * sy)
        .accessibilityLabel("Dynamic Island og hængelås")

        // Uret: tryk = skrift, træk = op og ned
        RoundedRectangle(cornerRadius: 16 * sx, style: .continuous)
            .stroke(line, lineWidth: 3)
            .frame(width: w, height: h)
            .contentShape(Rectangle())
            .onTapGesture { panel = .font }
            .gesture(moveClock(sy))
            .position(x: size.width / 2, y: top + h / 2)
            .accessibilityLabel("Uret: skrift og farve")
            .accessibilityAddTraits(.isButton)

        // Datoen ligger over urets ramme, så den altid kan rammes
        Button { panel = .date } label: {
            Group {
                if LockExtras.dateLine(lock.s, Date()).isEmpty {
                    Label("Dato", systemImage: "plus.circle.fill").font(.system(size: 15 * sx, weight: .medium)).foregroundStyle(.white.opacity(0.8))
                }
            }
            .frame(width: w, height: 27 * sy)
            .overlay { Capsule().stroke(line, lineWidth: 3) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .position(x: size.width / 2, y: 92 * sy)
        .accessibilityLabel("Dato")

        handle(sx)
            .highPriorityGesture(stretch(sy))
            .position(x: size.width / 2 + w / 2 - 12 * sx, y: top + h - 12 * sx)

        quick(\.leftButton, "Venstre knap", sx).position(x: 75 * sx, y: 773 * sy)
        quick(\.rightButton, "Højre knap", sx).position(x: 318 * sx, y: 773 * sy)

        Button { panel = .footer } label: {
            Group {
                if lock.s.footer.isEmpty { Label("Tekst", systemImage: "plus.circle.fill").font(.system(size: 13 * sx, weight: .medium)).foregroundStyle(.white.opacity(0.8)) }
            }
            .frame(width: 150 * sx, height: 30 * sy)
            .overlay { Capsule().stroke(line, lineWidth: 2) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .position(x: size.width / 2, y: 819 * sy)
        .accessibilityLabel("Tekst nederst")
    }

    /// Rammer og kort. Er notifikationernes panel åbent, står kortene lige over det (ét kort, når det redigeres).
    @ViewBuilder
    private func layer(_ notes: [ShownNote], _ one: ShownNote?, cards: Bool, _ size: CGSize) -> some View {
        if panel == .notes {
            Color.clear.contentShape(Rectangle()).onTapGesture { closeNotes() }
            if cards {
                let top = size.height - keyboard - panelHeight(size, one) + pulled
                NoteStack(lock: lock, notes: one.map { [$0] } ?? notes, size: size,
                          stacked: one == nil && (lock.s.noteStyle == "stack" || notes.count > 2), bottom: Double(top / size.height) * 852 - 12)
                    .allowsHitTesting(false)
            }
        } else {
            frames(size)
            if cards { noteCards(notes, size) }
        }
    }

    /// Kortene står over værktøjerne, mens der redigeres. På låseskærmen står de 68 pt længere nede.
    private func noteCards(_ notes: [ShownNote], _ size: CGSize) -> some View {
        NoteStack(lock: lock, notes: notes, size: size, stacked: lock.s.noteStyle == "stack", bottom: 655)
            .allowsHitTesting(false)
            .overlay(alignment: .top) {
                let sy = size.height / 852
                let h = min(NoteLayout.most, lock.s.noteStyle == "stack" ? NoteLayout.height(notes[0]) + 16 : notes.reduce(-NoteLayout.gap) { $0 + NoteLayout.height($1) + NoteLayout.gap }) * sy
                Button { panel = .notes } label: {
                    RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(line, lineWidth: 3).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(width: size.width - 20, height: h + 10)
                .padding(.top, 655 * sy - h - 5)
                .accessibilityLabel("Notifikationer")
            }
    }

    /// Håndtaget i urets nederste højre hjørne
    private func handle(_ k: CGFloat) -> some View {
        let arc = Path { p in
            p.addArc(center: CGPoint(x: 28 * k, y: 28 * k), radius: 16 * k, startAngle: .degrees(8), endAngle: .degrees(82), clockwise: false)
        }
        return ZStack {
            arc.stroke(.white, style: StrokeStyle(lineWidth: 14 * k, lineCap: .round))
            arc.stroke(Color(red: 0.35, green: 0.45, blue: 0.62), style: StrokeStyle(lineWidth: 11.5 * k, lineCap: .round))
        }
        .frame(width: 60 * k, height: 60 * k)
        .contentShape(Rectangle())
        .accessibilityLabel("Urets højde")
        .accessibilityAdjustableAction { d in
            lock.reshape(size: lock.s.clockSize + (d == .increment ? 15 : -15), hold: lock.holdWidth)
        }
    }

    /// Rund knap: tryk = vælg symbol, minus = fjern
    private func quick(_ key: WritableKeyPath<LockSettings, String>, _ name: String, _ k: CGFloat) -> some View {
        let symbol = lock.s[keyPath: key]
        return Menu {
            Picker(name, selection: Binding(get: { lock.s[keyPath: key] }, set: { lock.s[keyPath: key] = $0 })) {
                ForEach(LockButtons.all, id: \.id) { Label($0.name, systemImage: $0.id).tag($0.id) }
                Label("Ingen", systemImage: "nosign").tag("")
            }
        } label: {
            ZStack {
                if symbol.isEmpty {
                    Image(systemName: "plus").font(.system(size: 22 * k, weight: .medium)).foregroundStyle(.white)
                } else {
                    QuickButton(symbol: symbol, d: 56 * k, icon: 24 * k)
                }
                Circle().stroke(line, lineWidth: 3).frame(width: 66 * k, height: 66 * k)
            }
            .frame(width: 70 * k, height: 70 * k)
            .contentShape(Circle())
        }
        .overlay(alignment: .topLeading) {
            if !symbol.isEmpty {
                Button { lock.s[keyPath: key] = "" } label: {
                    Image(systemName: "minus").font(.system(size: 13 * k, weight: .bold)).foregroundStyle(.black)
                        .frame(width: 25 * k, height: 25 * k)
                        .background(Circle().fill(Color(white: 0.72)))
                        .frame(width: 40, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .offset(x: -12, y: -12)
                .accessibilityLabel("Fjern " + name.lowercased())
            }
        }
        .accessibilityLabel(name)
    }

    // MARK: Værktøjer

    @ViewBuilder
    private func tools(_ size: CGSize) -> some View {
        let sx = size.width / 393, sy = size.height / 852
        pill("Annuller", action: cancel).position(x: 68 * sx, y: 30 * sy)
        pill("OK", action: { close() }).position(x: 325 * sx, y: 30 * sy)

        HStack(spacing: 11) {
            PhotosPicker(selection: $photo, matching: .images, photoLibrary: .shared()) {
                Group {
                    if let w = lock.wallpaper { Image(uiImage: w).resizable().scaledToFill() } else { Image(systemName: "photo.badge.plus").font(.title2) }
                }
                .frame(width: 50, height: 50)
                .background(Color(white: 0.2))
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(.white.opacity(0.5), lineWidth: 1) }
            }
            .accessibilityLabel("Skift baggrund")
            Spacer()
            Button { panel = .clock } label: {
                HStack(spacing: 6) {
                    Image(systemName: "clock.arrow.2.circlepath")
                    if lock.s.clock.on { Text(lock.s.clock.summary).lineLimit(1) }
                }
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(lock.s.clock.on ? Color.black : .white)
                .padding(.horizontal, 12)
                .frame(minWidth: 44, minHeight: 44)
                .background(Capsule().fill(lock.s.clock.on ? Color.orange : Color.black.opacity(0.4)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("ClockPlus, " + lock.s.clock.summary)
            Button { panel = .notes } label: {
                Image(systemName: lock.s.notesOn ? "bell.badge.fill" : "bell")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(lock.s.notesOn ? Color.black : .white)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(lock.s.notesOn ? Color.white : Color.black.opacity(0.4)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Notifikationer")
            if lock.wallpaper != nil {
                Button(action: toggleDepth) {
                    Group {
                        if cutting { ProgressView() } else { Image(systemName: lock.s.depth ? "person.and.background.dotted" : "person.slash") }
                    }
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(lock.s.depth ? Color.black : .white)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(lock.s.depth ? Color.white : Color.black.opacity(0.4)))
                }
                .buttonStyle(.plain)
                .disabled(cutting)
                .accessibilityLabel(lock.s.depth ? "Dybde til" : "Dybde fra")
            }
            Menu {
                Button("Finjustér", systemImage: "slider.horizontal.3") { panel = .tune }
                Button("Nulstil uret", systemImage: "arrow.counterclockwise") { lock.resetClock() }
                if lock.wallpaper != nil {
                    Button("Nulstil udsnit", systemImage: "crop") { lock.s.wallZoom = 1; lock.s.wallX = 0; lock.s.wallY = 0 }
                    Button("Fjern baggrund", systemImage: "trash", role: .destructive) { lock.removeWallpaper() }
                }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 19, weight: .bold)).foregroundStyle(.black)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(.white))
            }
            .accessibilityLabel("Mere")
        }
        .padding(.horizontal, 30 * sx)
        .frame(width: size.width)
        .position(x: size.width / 2, y: 690 * sy)
    }

    private func pill(_ t: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 72, height: 30)
                .background(Capsule().fill(.black.opacity(0.45)))
                .overlay { Capsule().stroke(.white.opacity(0.35), lineWidth: 1) }
                .frame(width: 88, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func toggleDepth() {
        if lock.s.depth { lock.s.depth = false; return }
        cutting = true
        Task {
            let ok = await lock.makeCutout()
            cutting = false
            if ok { lock.s.depth = true } else { say("Intet tydeligt motiv i billedet") }
        }
    }

    // MARK: Greb

    /// Uret må ikke nå ned over værktøjerne
    private static let lowest = 560.0

    private func stretch(_ sy: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { v in
                if startSize == nil {
                    startSize = lock.s.clockSize
                    hold = lock.holdWidth
                }
                let most = Self.lowest - LockClock.top - lock.s.clockY
                lock.reshape(size: min(most, (startSize ?? 0) + Double(v.translation.height / sy)), hold: hold)
            }
            .onEnded { _ in startSize = nil }
    }

    private func moveClock(_ sy: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { v in
                if startY == nil { startY = lock.s.clockY }
                var y = (startY ?? 0) + Double(v.translation.height / sy)
                if abs(y) < 5 { y = 0 }         // klikker på plads, hvor iOS har det
                y = max(min(0, startY ?? 0), min(Self.lowest - LockClock.top - lock.s.clockSize, y))
                if y == 0, lock.s.clockY != 0 { UISelectionFeedbackGenerator().selectionChanged() }
                lock.s.clockY = y.rounded()
            }
            .onEnded { _ in startY = nil }
    }

    private func pan(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { v in
                guard lock.wallpaper != nil else { return }
                if startPan == nil { startPan = CGPoint(x: lock.s.wallX, y: lock.s.wallY) }
                guard let p = startPan else { return }
                var n = lock.s
                n.wallX = p.x + v.translation.width / size.width
                n.wallY = p.y + v.translation.height / size.height
                place(n, size)
            }
            .onEnded { _ in startPan = nil }
    }

    private func zoom(_ size: CGSize) -> some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.01)
            .onChanged { v in
                guard lock.wallpaper != nil else { return }
                if startZoom == nil { startZoom = lock.s.wallZoom }
                var n = lock.s
                n.wallZoom = (startZoom ?? 1) * Double(v.magnification)
                place(n, size)
            }
            .onEnded { _ in startZoom = nil }
    }

    private func place(_ s: LockSettings, _ size: CGSize) {
        var n = s
        let slack = lock.wallSlack(size)
        n.clampWall(slackX: slack.x, slackY: slack.y)
        lock.s = n
    }

    // MARK: Ark

    @ViewBuilder
    private func sheet(_ p: Panel) -> some View {
        switch p {
        case .font: FontPanel(lock: lock)
        case .clock: NavigationStack { LockClockPlusForm(lock: lock) }
        case .notes: EmptyView()        // eget panel, se `notesPanel`
        case .date:
            page("Dato") {
                Section {
                    Picker("Viser", selection: $lock.s.dateMode) {
                        Text("Dato").tag("date")
                        Text("Egen tekst").tag("text")
                        Text("Ingen").tag("none")
                    }
                    .pickerStyle(.segmented)
                    if lock.s.dateMode == "text" { DraftField("Fx Fyldt op · 14°", text: $lock.s.dateText) }
                }
            }
        case .footer:
            page("Tekst nederst") {
                Section { 
                    DraftField("Fx dit navn", text: $lock.s.footer)
                    Toggle("Hjemmestreg", isOn: $lock.s.homeBar)
                }
            }
        case .top:
            page("Øverst") {
                Section {
                    Toggle("Dynamic Island", isOn: $lock.s.island)
                    Toggle("Hængelås", isOn: $lock.s.padlock)
                    Toggle("Streg under batteriet", isOn: $lock.s.grabber)
                } footer: {
                    Text("Dynamic Island fra: kun iPhonens egen ses, og låsen står under den.")
                }
            }
        case .tune: TunePanel(lock: lock)
        }
    }

    private func page<C: View>(_ title: String, @ViewBuilder _ content: @escaping () -> C) -> some View {
        NavigationStack {
            Form { content() }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Skrift og farve

private struct FontPanel: View {
    @ObservedObject var lock: LockModel
    @State private var hold = 0.0

    /// Aflæst på Apples farverække
    private static let colors = ["#FFFFFF", "#A5E1FA", "#B9CCFB", "#D9CBF8", "#D79BF9", "#EDB1C6", "#F7CFC0", "#FAE0BD",
                                 "#FDE9BA", "#FFFAD7", "#F4F9CF", "#D5EBBF"]

    var body: some View {
        VStack(spacing: 18) {
            Text("Skrift og farve").font(.headline).padding(.top, 22)
            fonts
            PillSlider(value: Binding(get: { lock.s.clockWeight }, set: { lock.reshape(weight: ($0 / 10).rounded() * 10, hold: hold) }),
                       range: 100...1000, wedge: true, label: "Tykkelse") { hold = lock.holdWidth }
                .padding(.horizontal, 24)
            Divider().padding(.horizontal, 24)
            colorRow
            PillSlider(value: $lock.s.clockOpacity, range: 0.3...1, wedge: false, label: lock.s.clockGlass ? "Glassets styrke" : "Dækning")
                .padding(.horizontal, 24)
            Picker("Materiale", selection: $lock.s.clockGlass) {
                Text("Glas").tag(true)
                Text("Dækkende").tag(false)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 24)
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private var fonts: some View {
        if lock.fonts.isEmpty {
            FontImport(lock: lock) {
                Label("Hent ur-skrifterne", systemImage: "textformat").font(.body.weight(.semibold)).frame(height: 56)
            }
        } else {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(LockFontInfo.all.filter { lock.fonts.contains($0.id) }, id: \.id) { f in
                            Button {
                                lock.reshape(font: f.id, hold: lock.holdWidth)
                                UISelectionFeedbackGenerator().selectionChanged()
                            } label: {
                                ClockShape(path: lock.samplePath(f.id), top: 11, height: 36).fill(.white)
                                    .frame(width: 76, height: 58)
                                    .overlay {
                                        if lock.s.font == f.id {
                                            RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.white.opacity(0.45), lineWidth: 3)
                                        }
                                    }
                                    .padding(2)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(f.name)
                            .accessibilityAddTraits(lock.s.font == f.id ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 24)
                }
                .onAppear { proxy.scrollTo(lock.s.font, anchor: .center) }
            }
        }
    }

    private var colorRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                dot("", AnyShapeStyle(LinearGradient(colors: [Color(hex: "#5F7FA8"), Color(hex: "#8FA07A")], startPoint: .topLeading, endPoint: .bottomTrailing)))
                ForEach(Self.colors, id: \.self) { c in dot(c, AnyShapeStyle(Color(hex: c))) }
                ColorPicker("Egen farve", selection: Binding(get: { Color(hex: lock.s.clockColor.isEmpty ? "#FFFFFF" : lock.s.clockColor) },
                                                              set: { lock.s.clockColor = $0.hexString }), supportsOpacity: false)
                    .labelsHidden()
            }
            .padding(.horizontal, 28)
            .frame(height: 46)
        }
    }

    private func dot(_ hex: String, _ style: AnyShapeStyle) -> some View {
        Button { lock.s.clockColor = hex } label: {
            Circle().fill(style)
                .frame(width: 33, height: 33)
                .overlay { if lock.s.clockColor == hex { Circle().stroke(.white, lineWidth: 2.5).padding(-5) } }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hex.isEmpty ? "Automatisk farve" : "Farve \(hex)")
        .accessibilityAddTraits(lock.s.clockColor == hex ? .isSelected : [])
    }
}

/// Skyder som i Apples editor: hvid pille på et spor, der bliver tykkere (`wedge`) eller lysere mod højre
private struct PillSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let wedge: Bool
    let label: String
    var began: () -> Void = {}
    @State private var active = false

    var body: some View {
        GeometryReader { g in
            let thumb: CGFloat = 36, w = max(1, g.size.width - thumb), mid = g.size.height / 2
            let f = CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
            ZStack(alignment: .topLeading) {
                Path { p in
                    let a: CGFloat = wedge ? 1.5 : 2.5, b: CGFloat = wedge ? 6.5 : 2.5
                    p.move(to: CGPoint(x: a, y: mid - a))
                    p.addLine(to: CGPoint(x: g.size.width - b, y: mid - b))
                    p.addArc(center: CGPoint(x: g.size.width - b, y: mid), radius: b, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
                    p.addLine(to: CGPoint(x: a, y: mid + a))
                    p.addArc(center: CGPoint(x: a, y: mid), radius: a, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
                }
                .fill(wedge ? AnyShapeStyle(.white.opacity(0.28)) : AnyShapeStyle(LinearGradient(colors: [.white.opacity(0.2), .white], startPoint: .leading, endPoint: .trailing)))
                Capsule().fill(.white)
                    .frame(width: thumb, height: 23)
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                    .position(x: thumb / 2 + max(0, min(1, f)) * w, y: mid)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        if !active { active = true; began() }
                        let x = Double(max(0, min(1, (v.location.x - thumb / 2) / w)))
                        value = range.lowerBound + x * (range.upperBound - range.lowerBound)
                    }
                    .onEnded { _ in active = false }
            )
        }
        .frame(height: 34)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int(((value - range.lowerBound) / (range.upperBound - range.lowerBound) * 100).rounded())) %")
        .accessibilityAdjustableAction { d in
            began()
            let step = (range.upperBound - range.lowerBound) / 10
            value = max(range.lowerBound, min(range.upperBound, value + (d == .increment ? step : -step)))
        }
    }
}

// MARK: - Finjustér

private struct TunePanel: View {
    @ObservedObject var lock: LockModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Skilletegn", selection: $lock.s.clockSep) {
                        Text("10.47").tag(".")
                        Text("10:47").tag(":")
                    }
                    .pickerStyle(.segmented)
                    if lock.s.clockGlass {
                        Toggle("Lyset følger telefonen", isOn: $lock.s.clockShine)
                        ValueSlider(title: "Runde hjørner", value: $lock.s.clockRound, range: 0...8, step: 0.2,
                                    text: lock.s.clockRound.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "da_DK"))) + " pt")
                    }
                    ValueSlider(title: "Højde", value: $lock.s.clockSize, range: 70...360, step: 1, text: "\(Int(lock.s.clockSize)) pt")
                    ValueSlider(title: "Strækning", value: $lock.s.clockHeight, range: 100...500, step: 5, text: "\(Int(lock.s.clockHeight))")
                    ValueSlider(title: "Bredde", value: $lock.s.clockWidth, range: 30...150, step: 1, text: "\(Int(lock.s.clockWidth))")
                    ValueSlider(title: "Placering", value: $lock.s.clockY, range: -40...300, step: 1, text: "\(Int(lock.s.clockY)) pt")
                    Button("Nulstil uret") { lock.resetClock() }
                } header: { Text("Uret") }
                if lock.wallpaper != nil {
                    Section {
                        Toggle("Blød bag uret", isOn: $lock.s.softTop)
                        ValueSlider(title: "Mørkere", value: $lock.s.dim, range: 0...0.5, text: "\(Int((lock.s.dim * 100).rounded())) %")
                        ValueSlider(title: "Sløring bag koden", value: $lock.s.passcodeBlur, range: 0...1, text: "\(Int((lock.s.passcodeBlur * 100).rounded())) %")
                    } header: { Text("Baggrund") }
                }
                Section {
                    FontImport(lock: lock) {
                        RowLabel(lock.fonts.isEmpty ? "Hent ur-skrifterne" : "Hent skrifter igen", icon: "textformat", color: .purple,
                                 detail: "\(lock.fonts.count) af \(LockFontInfo.all.count) hentet")
                    }
                    if !lock.fonts.isEmpty { Button("Slet skrifterne", role: .destructive) { lock.removeFonts() } }
                } header: { Text("Skrifter") } footer: {
                    Text("Vælg zip-filen \"iOS 26.3 Clock Fonts\" eller .otf-filerne i Filer.")
                }
            }
            .navigationTitle("Finjustér")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// Knap, der henter ur-skrifterne fra Filer
struct FontImport<L: View>: View {
    @ObservedObject var lock: LockModel
    @ViewBuilder let label: () -> L
    @State private var picking = false
    @State private var failed = false

    private var types: [UTType] { [.zip, .font, .data] + [UTType("public.opentype-font")].compactMap { $0 } }

    var body: some View {
        Button { picking = true } label: { label() }
            .fileImporter(isPresented: $picking, allowedContentTypes: types, allowsMultipleSelection: true) { r in
                guard case .success(let urls) = r, lock.importFonts(urls) > 0 else {
                    if case .success = r { failed = true }
                    return
                }
                if !lock.fonts.contains(lock.s.font), let f = LockFontInfo.all.first(where: { lock.fonts.contains($0.id) }) { lock.s.font = f.id }
            }
            .alert("Ingen ur-skrifter fundet i filen", isPresented: $failed) { Button("OK") {} }
    }
}
