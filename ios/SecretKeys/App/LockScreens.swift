// Gemte låseskærme: hver har sit udseende, sin baggrund, ClockPlus og notifikationer. Den valgte ligger i LockModel;
// her gemmes den igen, når der skiftes, eller når den er redigeret.
import SwiftUI
import UIKit

struct SavedLock: Codable, Equatable, Identifiable {
    var id = LockNote.newID()
    var name = "Låseskærm"
    var s = LockSettings()
}

@MainActor
final class LockScreens: ObservableObject {
    struct File: Codable, Equatable {
        var current = ""
        var items: [SavedLock] = []
        /// Slettet for nylig, nyeste først. Baggrunden bliver liggende, så de kan gendannes.
        var trash: [SavedLock] = []
        /// Alle, også de slettede: deres billeder må ikke ryddes væk
        var all: [SavedLock] { items + trash }

        init() {}
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            current = (try? c.decode(String.self, forKey: .current)) ?? ""
            items = (try? c.decode([SavedLock].self, forKey: .items)) ?? []
            trash = (try? c.decode([SavedLock].self, forKey: .trash)) ?? []
        }
    }

    @Published private(set) var file: File
    @Published private(set) var thumbs: [String: UIImage] = [:]
    private unowned let lock: LockModel

    var current: String { file.current }

    init(_ lock: LockModel) {
        self.lock = lock
        file = Self.load()
        if file.items.isEmpty || !file.items.contains(where: { $0.id == file.current }) {
            // Første gang: den låseskærm, der allerede er lavet
            let mine = SavedLock(name: "Min låseskærm", s: lock.s)
            file.items.insert(mine, at: 0)
            file.current = mine.id
            save()
        }
        for i in file.items { thumbs[i.id] = UIImage(contentsOfFile: Self.url(i.id, "png").path) }
    }

    // MARK: Filer

    nonisolated private static var dir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("LockScreens", isDirectory: true)
    }

    nonisolated private static func url(_ id: String, _ ext: String) -> URL { dir.appendingPathComponent(id + "." + ext) }

    nonisolated static func load() -> File {
        guard let d = try? Data(contentsOf: dir.appendingPathComponent("screens.json")), let f = try? JSONDecoder().decode(File.self, from: d) else { return File() }
        return f
    }

    private func save() {
        try? FileManager.default.createDirectory(at: Self.dir, withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(file) { try? d.write(to: Self.dir.appendingPathComponent("screens.json"), options: .atomic) }
    }

    private func copy(_ from: URL, _ to: URL) {
        try? FileManager.default.removeItem(at: to)
        if FileManager.default.fileExists(atPath: from.path) { try? FileManager.default.copyItem(at: from, to: to) }
    }

    // MARK: Handlinger

    /// Gem den valgte, som den ser ud nu
    func keep() {
        guard let i = file.items.firstIndex(where: { $0.id == file.current }) else { return }
        file.items[i].s = lock.s
        save()
        copy(LockModel.wallpaperURL, Self.url(file.current, "jpg"))
        let r = ImageRenderer(content: LockPreview(lock: lock, height: 300, still: Date()).environment(\.colorScheme, .dark))
        r.scale = 2
        if let img = r.uiImage {
            thumbs[file.current] = img
            if let png = img.pngData() { try? png.write(to: Self.url(file.current, "png")) }
        }
    }

    func select(_ id: String) {
        guard id != file.current, let it = file.items.first(where: { $0.id == id }) else { return }
        keep()
        file.current = id
        save()
        lock.wear(it.s, wallpaper: UIImage(contentsOfFile: Self.url(id, "jpg").path))
    }

    /// Ny låseskærm: en kopi af den valgte eller en tom i samme skrift
    func add(copy same: Bool) {
        keep()
        var n = SavedLock(name: free(same ? name(file.current) : "Låseskærm"), s: lock.s)
        if !same {
            var s = LockSettings()
            s.font = lock.s.font
            n.s = lock.s.wearing(s)
        }
        file.items.append(n)
        file.current = n.id
        save()
        if !same { lock.wear(n.s, wallpaper: nil) }
        keep()
    }

    func rename(_ id: String, _ name: String) {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, let i = file.items.firstIndex(where: { $0.id == id }) else { return }
        file.items[i].name = n
        save()
    }

    func delete(_ id: String) {
        guard file.items.count > 1, let i = file.items.firstIndex(where: { $0.id == id }) else { return }
        if id == file.current { select(file.items[i == 0 ? 1 : i - 1].id) }
        guard let at = file.items.firstIndex(where: { $0.id == id }) else { return }
        file.trash.insert(file.items.remove(at: at), at: 0)
        while file.trash.count > 10 {
            let old = file.trash.removeLast()
            for e in ["jpg", "png"] { try? FileManager.default.removeItem(at: Self.url(old.id, e)) }
        }
        save()
    }

    /// Hent en slettet låseskærm tilbage og vælg den
    func restore(_ id: String) {
        guard let i = file.trash.firstIndex(where: { $0.id == id }) else { return }
        var it = file.trash.remove(at: i)
        it.name = free(it.name)
        file.items.append(it)
        save()
        if thumbs[id] == nil { thumbs[id] = UIImage(contentsOfFile: Self.url(id, "png").path) }
        select(id)
    }

    func name(_ id: String) -> String { file.items.first { $0.id == id }?.name ?? "Låseskærm" }

    private func free(_ base: String) -> String {
        let used = Set(file.items.map(\.name))
        if !used.contains(base) { return base }
        // En kopi af "Min låseskærm 2" hedder 3, ikke "2 2"
        var words = base.split(separator: " ")
        if words.count > 1, let end = words.last, Int(end) != nil { words.removeLast() }
        let stem = words.joined(separator: " ")
        var n = 2
        while used.contains("\(stem) \(n)") { n += 1 }
        return "\(stem) \(n)"
    }
}

/// Galleriet øverst i Låseskærm: tryk = vælg, tryk på den valgte = redigér
struct LockGallery: View {
    @ObservedObject var lock: LockModel
    @ObservedObject var screens: LockScreens
    let edit: () -> Void
    @State private var naming: String?
    @State private var name = ""
    @State private var deleting: String?
    /// Navnet skal blive stående, mens spørgsmålet lukker
    @State private var doomed = ""

    private let height: CGFloat = 300
    private var width: CGFloat { UIScreen.main.bounds.width * height / UIScreen.main.bounds.height }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 16) {
                    ForEach(screens.file.items) { it in card(it) }
                    new
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .onAppear { proxy.scrollTo(screens.current, anchor: .center) }
            .onChange(of: screens.current) { _, id in withAnimation { proxy.scrollTo(id, anchor: .center) } }
        }
        .alert("Navn", isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("Navn", text: $name)
            Button("Gem") { if let naming { screens.rename(naming, name) } }
            Button("Annullér", role: .cancel) {}
        }
        .alert("Slet “\(doomed)”?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { id in
            Button("Slet", role: .destructive) { screens.delete(id) }
            Button("Annullér", role: .cancel) {}
        } message: { id in
            Text((id == screens.current ? "Det er den, du bruger lige nu. En anden bliver valgt i stedet." : "Den er ikke i brug. Din valgte låseskærm, “\(screens.name(screens.current))”, bliver.") + " Du kan hente den tilbage under Ny.")
        }
    }

    private func card(_ it: SavedLock) -> some View {
        let on = it.id == screens.current
        return pick(it, on).overlay(alignment: .topTrailing) { more(it, on) }.id(it.id)
    }

    /// En synlig knap på hvert kort. Et langt tryk (contextMenu) dur ikke her: hele galleriet er én række i en liste,
    /// og iOS viser så menuen for det forkerte kort.
    private func more(_ it: SavedLock, _ on: Bool) -> some View {
        Menu {
            if !on { Button("Vælg", systemImage: "checkmark") { screens.select(it.id) } }
            Button("Duplikér", systemImage: "plus.square.on.square") { screens.select(it.id); screens.add(copy: true) }
            Button("Omdøb", systemImage: "pencil") { name = it.name; naming = it.id }
            if screens.file.items.count > 1 { Button("Slet “\(it.name)”", systemImage: "trash", role: .destructive) { doomed = it.name; deleting = it.id } }
        } label: { MoreDot() }
        .accessibilityLabel("Mere for " + it.name)
    }

    private func pick(_ it: SavedLock, _ on: Bool) -> some View {
        Button {
            if on { edit() } else {
                screens.select(it.id)
                UISelectionFeedbackGenerator().selectionChanged()
            }
        } label: {
            VStack(spacing: 8) {
                Group {
                    if on { LockPreview(lock: lock, height: height) }
                    else if let t = screens.thumbs[it.id] { Image(uiImage: t).resizable().scaledToFit().opacity(0.75) }
                    else { RoundedRectangle(cornerRadius: 0.13 * width, style: .continuous).fill(Color(white: 0.15)) }
                }
                .frame(width: width, height: height)
                HStack(spacing: 4) {
                    if on { Image(systemName: "checkmark").font(.caption2.weight(.bold)) }
                    Text(it.name).lineLimit(1)
                }
                .font(.caption.weight(on ? .semibold : .regular))
                .foregroundStyle(on ? Color.orange : .primary)
                .frame(width: width)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(it.name + (on ? ", valgt. Redigér" : ""))
    }

    private var new: some View {
        Menu {
            Button("Kopi af den valgte", systemImage: "plus.square.on.square") { screens.add(copy: true) }
            Button("Tom låseskærm", systemImage: "plus") { screens.add(copy: false) }
            if !screens.file.trash.isEmpty {
                Menu("Hent slettet tilbage", systemImage: "arrow.uturn.backward") {
                    ForEach(screens.file.trash) { t in Button(t.name) { screens.restore(t.id) } }
                }
            }
        } label: {
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 0.13 * width, style: .continuous)
                    .stroke(Color(white: 0.4), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    .overlay { Image(systemName: "plus").font(.title.weight(.semibold)).foregroundStyle(.orange) }
                    .frame(width: width, height: height)
                Text("Ny").font(.caption).foregroundStyle(.primary)
            }
            .contentShape(Rectangle())
        }
    }
}
