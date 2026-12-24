// Notifikationerne redigeres her: arket i låseskærm-editoren og siden under Låseskærm.
import PhotosUI
import SwiftUI
import UIKit

struct LockNotesForm: View {
    @ObservedObject var lock: LockModel
    /// I editoren: kortet ses live på låseskærmen over panelet
    var live = false

    var body: some View {
        Form {
            Section {
                Toggle("Notifikationer", isOn: $lock.s.notesOn)
                if lock.s.notesOn {
                    Picker("Vis som", selection: $lock.s.noteStyle) {
                        ForEach(LockNotes.styles, id: \.id) { Text($0.name).tag($0.id) }
                    }
                    .pickerStyle(.segmented)
                }
            }
            if lock.s.notesOn {
                Section {
                    ForEach($lock.s.notes) { $n in
                        NavigationLink { LockNoteForm(lock: lock, n: $n, live: live) } label: { row(n) }
                            .swipeActions(edge: .leading) {
                                Button("Duplikér", systemImage: "plus.square.on.square") { duplicate(n) }.tint(.blue)
                            }
                    }
                    .onDelete { lock.s.notes.remove(atOffsets: $0) }
                    Menu {
                        ForEach(LockNotes.templates, id: \.name) { t in
                            Button(t.name) { lock.s.notes.append(t.make()) }
                        }
                    } label: {
                        Label("Tilføj notifikation", systemImage: "plus.circle.fill")
                    }
                } footer: {
                    Text("Nyeste står øverst. Stryg en til venstre for at slette, til højre for at kopiere.")
                }
                Section {
                    Toggle("Vibrér, når en kommer", isOn: $lock.s.noteBuzz)
                } footer: {
                    Text("Tryk på en stak for at folde den ud. Stryg op midt på skærmen for Notifikationscenter, og stryg op nederst for koden. Er der ingen i Notifikationscenter, åbner stryg op altid koden.")
                }
            }
        }
        .navigationTitle("Notifikationer")
        .navigationBarTitleDisplayMode(.inline)
        .dismissableKeyboard(bar: !live)
        .seeThrough(live)
    }

    private func row(_ n: LockNote) -> some View {
        HStack(spacing: 12) {
            NoteIcon(lock: lock, icon: n.icon, d: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(n.title.isEmpty ? "Uden titel" : n.title).font(.body.weight(.medium)).lineLimit(1)
                Text(when(n)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    private func when(_ n: LockNote) -> String {
        var t = LockNotes.triggers.first { $0.id == n.when }?.name ?? ""
        if n.when != "start", n.delay > 0 { t += " + \(n.delay) sek." }
        return n.old ? "Notifikationscenter · " + t : t
    }

    private func duplicate(_ n: LockNote) {
        var c = n
        c.id = LockNote.newID()
        lock.s.notes.append(c)
    }
}

/// Én notifikation
struct LockNoteForm: View {
    @ObservedObject var lock: LockModel
    @Binding var n: LockNote
    var live = false
    enum Field: Hashable { case title, subtitle, text, time }
    @FocusState private var field: Field?
    @State private var shots: [PhotosPickerItem] = []
    @State private var cut: [PhotosPickerItem] = []
    @State private var iconPhoto: PhotosPickerItem?
    @State private var avatarPhoto: PhotosPickerItem?
    @State private var thumbPhoto: PhotosPickerItem?
    @State private var home = false

    var body: some View {
        ScrollViewReader { proxy in
            form
                .onChange(of: field) { _, f in
                    // Panelet bliver lavere, når tastaturet kommer: hold feltet synligt
                    guard live, let f else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { withAnimation { proxy.scrollTo(f, anchor: .center) } }
                }
        }
        .onAppear {
            lock.importHomeIcons()
            if live { lock.editingNote = n.id }
        }
        .onDisappear { if lock.editingNote == n.id { lock.editingNote = "" } }
    }

    private var form: some View {
        Form {
            if !live {
                Section {
                    preview
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
            Section {
                if !lock.ownIcons.isEmpty {
                    mine.listRowInsets(EdgeInsets(top: 10, leading: 0, bottom: 10, trailing: 0))
                }
                icons
                    .listRowInsets(EdgeInsets(top: 10, leading: 0, bottom: 10, trailing: 0))
                PhotosPicker(selection: $shots, maxSelectionCount: 10, matching: .images) { Label("Klip ikoner ud af et screenshot", systemImage: "scissors") }
                PhotosPicker(selection: $iconPhoto, matching: .images) { Label("Et billede som ikon", systemImage: "photo") }
            } header: { Text("App") } footer: {
                Text("Tag et screenshot af hjemmeskærmen, så finder appen ikonerne. De røde tal fjernes.")
            }

            Section {
                DraftField("Titel", text: words(\.title)).focused($field, equals: .title).id(Field.title)
                DraftField("Undertitel (valgfri)", text: words(\.subtitle)).focused($field, equals: .subtitle).id(Field.subtitle)
                DraftField("Tekst", text: words(\.text), axis: .vertical).lineLimit(1...5).focused($field, equals: .text).id(Field.text)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(LockNotes.tokens, id: \.id) { t in
                            Button(t.name) { n.text += (n.text.isEmpty || n.text.hasSuffix(" ") ? "" : " ") + t.id }
                                .font(.subheadline.weight(.medium))
                                .buttonStyle(.bordered)
                                .buttonBorderShape(.capsule)
                                .tint(.orange)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            } header: { Text("Indhold") } footer: {
                Text("Knapperne fletter det ind, tilskueren har skrevet, tastet eller spillet.")
            }

            Section {
                Picker("Kommer", selection: $n.when) {
                    ForEach(LockNotes.triggers, id: \.id) { Text($0.name).tag($0.id) }
                }
                if n.when == "start" {
                    Stepper(value: $n.minutes, in: 0...2880, step: step) { value("Alder", age) }
                } else {
                    Stepper(value: $n.delay, in: 0...600, step: n.delay >= 60 ? 15 : 5) { value("Vent", n.delay == 0 ? "ingen" : "\(n.delay) sek.") }
                }
                FieldRow(title: "Egen tid", text: words(\.time), prompt: "regnes ud").focused($field, equals: .time).id(Field.time)
                Toggle("Kun i Notifikationscenter", isOn: $n.old)
            } header: { Text("Hvornår") } footer: {
                Text(LockNotes.triggers.first { $0.id == n.when }?.help ?? "")
            }

            Section {
                Stepper(value: $n.count, in: 1...99) { value("Antal i bunken", "\(n.count)") }
                Toggle("Tidsfølsom", isOn: $n.urgent)
                picture("Kontaktbillede", $avatarPhoto, $n.avatar, round: true)
                picture("Lille billede til højre", $thumbPhoto, $n.thumb, round: false)
            } header: { Text("Detaljer") }
        }
        .navigationTitle(n.title.isEmpty ? "Notifikation" : n.title)
        .navigationBarTitleDisplayMode(.inline)
        .dismissableKeyboard(bar: !live)
        .toolbar {
            // I panelet står "Færdig" øverst, så der ikke er en bjælke mellem panel og tastatur
            if live, field != nil {
                ToolbarItem(placement: .confirmationAction) { Button("Færdig") { field = nil }.fontWeight(.semibold) }
            }
        }
        .seeThrough(live)
        .sheet(isPresented: $home, onDismiss: { cut = [] }) { OwnIcons(lock: lock, photos: cut) { n.icon = $0 } }
        .onChange(of: shots) { _, i in
            guard !i.isEmpty else { return }
            cut = i
            shots = []
            // Billedvælgeren skal være lukket, før arket kan åbnes
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { home = true }
        }
        .onChange(of: iconPhoto) { _, i in load(i) { n.icon = "img:" + $0 }; iconPhoto = nil }
        .onChange(of: avatarPhoto) { _, i in load(i) { n.avatar = $0 }; avatarPhoto = nil }
        .onChange(of: thumbPhoto) { _, i in load(i) { n.thumb = $0 }; thumbPhoto = nil }
    }

    /// Feltets tekst, fundet på id: er notifikationen slettet i mellemtiden, sker der ikke noget
    private func words(_ key: WritableKeyPath<LockNote, String>) -> Binding<String> {
        let id = n.id, now = n[keyPath: key]
        return Binding(get: { lock.s.notes.first { $0.id == id }?[keyPath: key] ?? now }, set: { v in
            guard let i = lock.s.notes.firstIndex(where: { $0.id == id }) else { return }
            lock.s.notes[i][keyPath: key] = v
        })
    }

    /// Kortet, som det kommer til at se ud, med prøveord
    private var preview: some View {
        let now = Date()
        let width = UIScreen.main.bounds.width - 40
        let screen = CGSize(width: width, height: width * 852 / 393)
        let one = lock.preview(n, now)
        return NoteCard(lock: lock, n: one, screen: screen)
            .frame(width: width)
            .padding(.vertical, 14)
            .background {
                LockWallpaper(image: lock.backdrop, s: lock.s, size: screen)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            .coordinateSpace(name: NoteLayout.space)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .frame(maxWidth: .infinity)
    }

    /// Dine egne ikoner, det valgte forrest
    private var mine: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 8) {
                Button { home = true } label: {
                    Image(systemName: "square.grid.3x3.fill").font(.system(size: 18)).foregroundStyle(.orange)
                        .frame(width: 46, height: 46)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.white.opacity(0.1)))
                        .padding(3)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Alle dine ikoner")
                ForEach(lock.ownIcons, id: \.self) { name in
                    Button { n.icon = "img:" + name } label: { square("img:" + name) }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
        }
        .frame(height: 54)
    }

    private func square(_ icon: String) -> some View {
        NoteIcon(lock: lock, icon: icon, d: 46)
            .padding(3)
            .overlay { if n.icon == icon { RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.orange, lineWidth: 2.5) } }
            .contentShape(Rectangle())
    }

    private var icons: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                if n.icon.hasPrefix("img:"), !lock.ownIcons.contains(String(n.icon.dropFirst(4))) { tile(n.icon, "Eget") }
                ForEach(NoteApp.all, id: \.id) { a in
                    Button {
                        // Titlen følger app-navnet, så længe man ikke selv har skrevet en
                        if n.title == NoteApp.by(n.icon)?.name { n.title = a.name }
                        n.icon = "app:" + a.id
                    } label: { tile("app:" + a.id, a.name) }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func tile(_ icon: String, _ name: String) -> some View {
        VStack(spacing: 5) {
            square(icon)
            Text(name).font(.caption2).lineLimit(1)
        }
        .frame(width: 66)
        .contentShape(Rectangle())
    }

    private func value(_ title: String, _ v: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(v).foregroundStyle(.secondary).monospacedDigit()
        }
    }

    private var step: Int { n.minutes >= 180 ? 30 : n.minutes >= 60 ? 10 : n.minutes >= 15 ? 5 : 1 }

    private var age: String { n.minutes < 60 ? "\(n.minutes) min" : "\(n.minutes / 60) t" + (n.minutes % 60 == 0 ? "" : " \(n.minutes % 60) min") }

    private func picture(_ title: String, _ item: Binding<PhotosPickerItem?>, _ name: Binding<String>, round: Bool) -> some View {
        HStack {
            PhotosPicker(selection: item, matching: .images) {
                HStack {
                    Text(title).foregroundStyle(.primary)
                    Spacer()
                    if let i = lock.noteImage(name.wrappedValue) {
                        Image(uiImage: i).resizable().scaledToFill().frame(width: 32, height: 32)
                            .clipShape(RoundedRectangle(cornerRadius: round ? 16 : 6, style: .continuous))
                    } else {
                        Text("Vælg").foregroundStyle(.orange)
                    }
                }
            }
            .buttonStyle(.borderless)
            if !name.wrappedValue.isEmpty {
                Button { name.wrappedValue = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Fjern " + title.lowercased())
            }
        }
    }

    private func load(_ item: PhotosPickerItem?, _ use: @escaping @MainActor (String) -> Void) {
        guard let item else { return }
        Task { @MainActor in
            guard let d = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: d), let name = lock.saveNoteImage(img) else { return }
            use(name)
        }
    }
}

/// Dine egne app-ikoner: alle i samlingen, og nye fra et screenshot af hjemmeskærmen
private struct OwnIcons: View {
    @ObservedObject var lock: LockModel
    /// Billedet, der skal klippes i (nil = bare se samlingen)
    let photos: [PhotosPickerItem]
    let pick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var more: [PhotosPickerItem] = []
    @State private var busy = false
    @State private var found: [UIImage] = []
    @State private var off: Set<Int> = []
    @State private var message = ""

    private let columns = Array(repeating: GridItem(.flexible()), count: 4)

    var body: some View {
        NavigationStack {
            ScrollView {
                // Uden VStack lægger de sig oven på hinanden
                VStack(spacing: 0) {
                    if busy {
                        ProgressView("Finder ikonerne").padding(.top, 60)
                    } else if !found.isEmpty {
                        Text("Fjern dem, du ikke vil have, med et tryk.").font(.subheadline).foregroundStyle(.secondary).padding(.top, 12)
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(found.indices, id: \.self) { i in
                                Button { if off.remove(i) == nil { off.insert(i) } } label: {
                                    tile(found[i]).opacity(off.contains(i) ? 0.25 : 1)
                                        .overlay(alignment: .bottomTrailing) {
                                            Image(systemName: off.contains(i) ? "circle" : "checkmark.circle.fill")
                                                .symbolRenderingMode(.palette).foregroundStyle(.white, .orange).offset(x: 5, y: 5)
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(20)
                    } else {
                        if !message.isEmpty { Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).padding([.top, .horizontal], 20) }
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(lock.ownIcons, id: \.self) { name in
                                if let i = lock.noteImage(name) {
                                    Button { pick("img:" + name); dismiss() } label: { tile(i) }
                                        .buttonStyle(.plain)
                                        .contextMenu { Button("Slet", systemImage: "trash", role: .destructive) { lock.removeIcon(name) } }
                                }
                            }
                        }
                        .padding(20)
                    }
                }
            }
            .navigationTitle(found.isEmpty ? "Dine ikoner" : "Fundet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(found.isEmpty ? "Luk" : "Annuller") { if found.isEmpty { dismiss() } else { found = [] } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if found.isEmpty {
                        PhotosPicker(selection: $more, maxSelectionCount: 10, matching: .images) { Image(systemName: "plus") }
                            .accessibilityLabel("Klip ud af et screenshot")
                    } else {
                        Button("Gem") { keep() }.disabled(off.count == found.count)
                    }
                }
            }
        }
        .onAppear { if !photos.isEmpty, found.isEmpty, !busy { cut(photos) } }
        .onChange(of: more) { _, m in if !m.isEmpty { cut(m); more = [] } }
    }

    private func tile(_ i: UIImage) -> some View {
        Image(uiImage: i).resizable().scaledToFit().frame(width: 60, height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func cut(_ items: [PhotosPickerItem]) {
        busy = true
        message = ""
        off = []
        Task { @MainActor in
            var all: [UIImage] = []
            for i in items {
                guard let d = try? await i.loadTransferable(type: Data.self) else { continue }
                all += await Task.detached(priority: .userInitiated) { LockModel.cutIcons(d) }.value
            }
            found = all
            busy = false
            if all.isEmpty { message = "Fandt ingen ikoner. Brug et screenshot af hjemmeskærmen, hvor den ikke er i gang med at blive redigeret." }
        }
    }

    private func keep() {
        let n = lock.addIcons(found.indices.filter { !off.contains($0) }.map { found[$0] })
        found = []
        message = n == 0 ? "Dem havde du allerede." : n == 1 ? "1 nyt ikon. Tryk på det, du vil bruge." : "\(n) nye ikoner. Tryk på det, du vil bruge."
    }
}

private extension View {
    /// I editorens panel ses glasset bag listen
    @ViewBuilder
    func seeThrough(_ on: Bool) -> some View {
        if on { scrollContentBackground(.hidden).containerBackground(.clear, for: .navigation) } else { self }
    }
}
