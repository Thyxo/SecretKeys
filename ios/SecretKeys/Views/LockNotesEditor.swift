// Notifikationerne redigeres her: arket i låseskærm-editoren og siden under Låseskærm.
import PhotosUI
import SwiftUI
import UIKit

struct LockNotesForm: View {
    @ObservedObject var lock: LockModel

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
                        NavigationLink { LockNoteForm(lock: lock, n: $n) } label: { row(n) }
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
        .dismissableKeyboard()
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
    @State private var iconPhoto: PhotosPickerItem?
    @State private var avatarPhoto: PhotosPickerItem?
    @State private var thumbPhoto: PhotosPickerItem?
    @State private var home = false

    var body: some View {
        Form {
            Section {
                preview
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            Section {
                icons
                    .listRowInsets(EdgeInsets(top: 10, leading: 0, bottom: 10, trailing: 0))
                if lock.home.ready {
                    Button { home = true } label: { Label("Ikon fra din hjemmeskærm", systemImage: "apps.iphone") }
                }
                PhotosPicker(selection: $iconPhoto, matching: .images) { Label("Ikon fra Fotos", systemImage: "photo") }
            } header: { Text("App") }

            Section {
                TextField("Titel", text: $n.title)
                TextField("Undertitel (valgfri)", text: $n.subtitle)
                TextField("Tekst", text: $n.text, axis: .vertical).lineLimit(1...5)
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
                Text("Knapperne fletter det ind, tilskueren har skrevet, tastet eller spillet. Notifikationen venter, til det er kommet.")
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
                FieldRow(title: "Egen tid", text: $n.time, prompt: "regnes ud")
                Toggle("Kun i Notifikationscenter", isOn: $n.old)
            } header: { Text("Hvornår") } footer: {
                Text(LockNotes.triggers.first { $0.id == n.when }?.help ?? "")
            }

            Section {
                Stepper(value: $n.count, in: 1...99) { value("Antal i bunken", "\(n.count)") }
                picture("Kontaktbillede", $avatarPhoto, $n.avatar, round: true)
                picture("Lille billede til højre", $thumbPhoto, $n.thumb, round: false)
            } header: { Text("Detaljer") }
        }
        .navigationTitle(n.title.isEmpty ? "Notifikation" : n.title)
        .navigationBarTitleDisplayMode(.inline)
        .dismissableKeyboard()
        .sheet(isPresented: $home) { HomeIconPicker(lock: lock) { img in if let f = lock.saveNoteImage(img) { n.icon = "img:" + f } } }
        .onChange(of: iconPhoto) { _, i in load(i) { n.icon = "img:" + $0 }; iconPhoto = nil }
        .onChange(of: avatarPhoto) { _, i in load(i) { n.avatar = $0 }; avatarPhoto = nil }
        .onChange(of: thumbPhoto) { _, i in load(i) { n.thumb = $0 }; thumbPhoto = nil }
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

    private var icons: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                if n.icon.hasPrefix("img:") { tile(n.icon, "Eget") }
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
            NoteIcon(lock: lock, icon: icon, d: 46)
                .padding(3)
                .overlay { if n.icon == icon { RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.orange, lineWidth: 2.5) } }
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

/// Vælg et app-ikon fra den falske hjemmeskærm: de rigtige ikoner, som de står på telefonen
private struct HomeIconPicker: View {
    @ObservedObject var lock: LockModel
    let pick: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var icons: [UIImage] = []

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 20) {
                    ForEach(icons.indices, id: \.self) { i in
                        Button { pick(icons[i]); dismiss() } label: {
                            Image(uiImage: icons[i]).resizable().scaledToFit().frame(width: 60, height: 60)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
            .navigationTitle("Vælg ikon")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annullér") { dismiss() } } }
        }
        .onAppear { icons = lock.home.icons() }
    }
}
