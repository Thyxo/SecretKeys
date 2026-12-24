// Fanen "Perform": den falske låseskærm på telefonen og urskiverne på uret.
import SwiftUI
import UIKit

struct StageView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        StageList(faces: model.faces, lock: model.lock, home: model.lock.home, watch: model.watch)
    }
}

private struct StageList: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var faces: FaceStore
    @ObservedObject var lock: LockModel
    @ObservedObject var home: HomeStore
    @ObservedObject var watch: WatchLink
    @Environment(\.scenePhase) private var phase
    @State private var path: [String] = []
    @State private var naming = false
    @State private var name = ""
    @State private var deleting = false

    var body: some View {
        stack
            // Urets svar gennem relæet læses kun, mens fanen (eller designeren) ses
            .onAppear { faces.watchPipe(phase == .active) }
            .onDisappear { faces.watchPipe(false) }
            .onChange(of: phase) { _, p in faces.watchPipe(p == .active) }
    }

    private var stack: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    Button { model.startPerform() } label: {
                        RowLabel("Perform", icon: "play.fill", color: .orange, detail: "Hold øverst til højre = ud")
                    }
                    NavigationLink { LockSettingsView(lock: lock) } label: {
                        RowLabel("Låseskærm", icon: "lock.iphone", color: .gray, detail: lockStatus)
                    }
                    NavigationLink { HomeSetupView(home: home) } label: {
                        RowLabel("Hjemmeskærm", icon: "apps.iphone", color: .blue, detail: home.ready ? "Sat op" : "Ikke sat op")
                    }
                    NavigationLink { BadgeSetupView(lock: lock, home: home) } label: {
                        RowLabel("Røde tal", icon: "app.badge.fill", color: .red, detail: lock.s.badges ? "Til" : "Fra")
                    }
                } header: { Text("iPhone") }

                Section {
                    gallery
                        .listRowInsets(EdgeInsets())
                    if faces.design(faces.current) != nil {
                        Button { path = [faces.current] } label: { RowLabel("Redigér", icon: "paintbrush.fill", color: .purple, detail: faces.name(faces.current)) }
                    } else {
                        Button { path = [faces.create(faces.current).id] } label: {
                            RowLabel("Redigér en kopi", icon: "paintbrush.fill", color: .purple, detail: faces.name(faces.current) + " er indbygget")
                        }
                    }
                    Button {
                        faces.sync()
                        UISelectionFeedbackGenerator().selectionChanged()
                    } label: {
                        HStack {
                            RowLabel("Sync til uret", icon: "arrow.triangle.2.circlepath", color: .green, detail: faces.syncText)
                            Spacer()
                            if faces.phase == .waiting || faces.phase == .sending { ProgressView() }
                            else if faces.phase == .failed || faces.oldWatchApp { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red) }
                            else if faces.watchFound {
                                Image(systemName: faces.missing.isEmpty ? "checkmark.circle.fill" : "clock.arrow.circlepath")
                                    .foregroundStyle(faces.missing.isEmpty ? .green : .orange)
                            }
                        }
                    }
                } header: { Text("Apple Watch") } footer: {
                    Text("Tryk på en skive for at vælge den. Tryk Perform på uret for at vise den, og hold 1 sek. på skiven for at gå tilbage. Uret henter selv ændringer, mens ur-appen er åben.")
                }

                Section {
                    Picker(selection: $faces.watch) {
                        ForEach(WatchScreen.all) { Text($0.name).tag($0.id) }
                    } label: {
                        RowLabel("Dit ur", icon: "applewatch", color: .gray, detail: faces.watchKnown ? "Fundet automatisk" : "Bruges til nye skiver")
                    }
                    .disabled(faces.watchKnown)
                    HStack {
                        RowLabel("Forbindelse", icon: "antenna.radiowaves.left.and.right", color: faces.watchFound ? .green : .gray, detail: connection)
                        Spacer()
                        Button("Tjek igen") {
                            faces.sync()
                            UISelectionFeedbackGenerator().selectionChanged()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(faces.phase == .waiting || faces.phase == .sending)
                    }
                } footer: {
                    if faces.oldWatchApp {
                        Text("Ur-appen kan ikke hente skiver selv. Hent SecretKeys-Watch.ipa og installér den via My Apps → + i SideStore.")
                    } else if faces.phase == .failed {
                        Text("Åbn SecretKeys på uret, lad skærmen være tændt, og tryk Tjek igen. Hjælper det ikke: luk begge apps helt, og åbn dem igen. Uret skal have Bluetooth eller net.")
                    } else if !faces.watchFound {
                        Text("Åbn SecretKeys på uret, så melder det sig selv.")
                    }
                }
            }
            .navigationTitle("Perform")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { id in FaceEditorView(store: faces, id: id).id(id) }
            .alert("Navn", isPresented: $naming) {
                TextField("Navn", text: $name)
                Button("Gem") {
                    let n = name.trimmingCharacters(in: .whitespaces)
                    if !n.isEmpty, var d = faces.design(faces.current) { d.name = n; faces.update(d) }
                }
                Button("Annullér", role: .cancel) {}
            }
            .confirmationDialog("Slet \(faces.name(faces.current))?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Slet", role: .destructive) { faces.delete(faces.current) }
            }
        }
    }

    // MARK: Galleri

    private var gallery: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    newFace
                    // Synlig knap i stedet for langt tryk: i en liste-række kan iOS vise menuen for den forkerte
                    ForEach(faces.designs) { d in
                        card(d.id, d).overlay(alignment: .topTrailing) {
                            Menu { menu(d.id) } label: { MoreDot() }
                                .accessibilityLabel("Mere for " + faces.name(d.id))
                                .offset(x: 8, y: -8)
                        }
                    }
                    ForEach(FaceID.builtin, id: \.id) { f in card(f.id, nil) }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .onAppear { proxy.scrollTo(faces.current, anchor: .center) }
        }
    }

    private let cardWidth: CGFloat = 92

    private var newFace: some View {
        let s = WatchScreen.by(faces.watch)
        return Menu {
            ForEach(FaceTemplates.names, id: \.id) { t in
                Button(t.id == "blank" ? "Tom skive" : "Fra " + t.name) { path = [faces.create(t.id).id] }
            }
        } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: CGFloat(s.corner) * cardWidth, style: .continuous)
                    .stroke(Color(white: 0.4), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .overlay { Image(systemName: "plus").font(.title2.weight(.semibold)).foregroundStyle(.orange) }
                    .frame(width: cardWidth, height: cardWidth * s.h / s.w)
                    .padding(4)
                Text("Ny skive").font(.caption).foregroundStyle(.primary)
            }
            .contentShape(Rectangle())
        }
    }

    private func card(_ id: String, _ d: FaceDesign?) -> some View {
        let on = faces.current == id
        return Button {
            faces.select(id)
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            VStack(spacing: 6) {
                // Kun billedet opdateres hvert sekund: en åben menu må ikke tegnes om
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    FaceThumb(face: id, design: d, input: FaceInput(peek: FaceInput.sample(now: ctx.date), date: ctx.date, battery: 0.82),
                              screen: WatchScreen.by(faces.watch), width: cardWidth)
                }
                HStack(spacing: 3) {
                    if on { Image(systemName: "checkmark").font(.caption2.weight(.bold)) }
                    Text(faces.name(id)).lineLimit(1)
                }
                .font(.caption.weight(on ? .semibold : .regular))
                .foregroundStyle(on ? Color.orange : .primary)
                .frame(width: cardWidth + 8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(id)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private func menu(_ id: String) -> some View {
        Button("Redigér", systemImage: "paintbrush") { faces.select(id); path = [id] }
        Button("Duplikér", systemImage: "plus.square.on.square") { faces.duplicate(id) }
        Button("Omdøb", systemImage: "pencil") { faces.select(id); name = faces.name(id); naming = true }
        Button("Slet “\(faces.name(id))”", systemImage: "trash", role: .destructive) { faces.select(id); deleting = true }
    }

    // MARK: Status

    private var connection: String {
        guard let t = faces.lastSeen else { return watch.paired ? "Venter på uret" : "Intet ur fundet" }
        let s = max(0, Date().timeIntervalSince(t))
        let ago = s < 60 ? "lige nu" : s < 3600 ? "for \(Int(s / 60)) min siden" : s < 86_400 ? "for \(Int(s / 3600)) t siden" : "for \(Int(s / 86_400)) dage siden"
        return "Uret meldte sig " + ago + (faces.viaRelay ? " (via relæet)" : "")
    }

    /// Det første, der mangler til låseskærmen
    private var lockStatus: String {
        if lock.wallpaper == nil { return "Vælg baggrund" }
        if !lock.fontReady { return "Hent ur-skrifterne" }
        if lock.s.showHome && !home.ready { return "Hjemmeskærm ikke sat op" }
        return lock.s.clock.on ? "ClockPlus: " + lock.s.clock.summary : "Klar"
    }
}
