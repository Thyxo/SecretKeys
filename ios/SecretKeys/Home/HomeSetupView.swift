// Opsætning af den falske hjemmeskærm: tre screenshots af din egen hjemmeskærm (måles automatisk, som i webapps
// og RePhoto) eller en "hjemmeskaerm.json" fra en af de andre apps.
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// En opsætning under redigering: hele skærmbilledet af hver side + geometrien
struct HomeDraft {
    var geo: HomeGeo
    var full: [UIImage]
    var warnings: [String] = []

    static func from(geo g: HomeGeo, pages: [Data], bottoms: [Data]) -> HomeDraft? {
        var full: [UIImage] = []
        for i in 0..<3 {
            guard let p = UIImage(data: pages[i]), let b = UIImage(data: bottoms[i]) else { return nil }
            full.append(HomeStore.composite(geo: g, page: p, bottom: b))
        }
        var d = HomeDraft(geo: g, full: full)
        if d.geo.occupied.count != 3 || d.geo.occupied.contains(where: { $0.count != g.rows.count }) {
            d.geo.occupied = full.map { img in
                img.cgImage.flatMap { HomeStore.pixels($0) }.map { g.occupancy($0) } ?? Array(repeating: "1111", count: g.rows.count)
            }
        }
        return d
    }
}

struct HomeSetupView: View {
    @ObservedObject var home: HomeStore
    @State private var picks: [PhotosPickerItem] = []
    @State private var importing = false
    @State private var busy = false
    @State private var message = ""
    @State private var draft: HomeDraft?

    var body: some View {
        Form {
            if let d = draft {
                Section {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(0..<3, id: \.self) { i in
                            VStack(spacing: 6) {
                                Image(uiImage: d.full[i])
                                    .resizable()
                                    .aspectRatio(d.geo.W / d.geo.H, contentMode: .fit)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.25)))
                                Text("Side \(i + 1)").font(.caption)
                                HStack(spacing: 16) {
                                    Button { move(i, -1) } label: { Image(systemName: "chevron.left") }.disabled(i == 0)
                                    Button { move(i, 1) } label: { Image(systemName: "chevron.right") }.disabled(i == 2)
                                }
                                .buttonStyle(.borderless)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.vertical, 6)
                    ForEach(d.warnings, id: \.self) { Text($0).font(.footnote).foregroundStyle(.orange) }
                    Button { save() } label: { RowLabel("Gem og brug", icon: "checkmark", color: .green) }
                    Button("Annullér", role: .cancel) { draft = nil }
                } header: { Text("Tjek siderne") } footer: {
                    Text("Side 1 vises først efter oplåsning. Pilene flytter en side.")
                }
            }

            Section {
                if let g = home.geo, home.ready {
                    StatusRow(title: "Hjemmeskærm", icon: "apps.iphone", color: .blue, ok: true,
                              detail: "\(Int(g.W)) × \(Int(g.H)) · \(g.rows.count) rækker")
                    Button { edit() } label: { RowLabel("Redigér rækkefølgen", icon: "square.and.pencil", color: .gray) }
                    if let url = home.exportFile() {
                        ShareLink(item: url) { RowLabel("Del opsætningen", icon: "square.and.arrow.up", color: .gray) }
                    }
                    Button(role: .destructive) { home.remove() } label: { RowLabel("Slet", icon: "trash", color: .red) }
                } else {
                    StatusRow(title: "Hjemmeskærm", icon: "apps.iphone", color: .blue, ok: nil, detail: "Ikke sat op")
                }
            }

            Section {
                PhotosPicker(selection: $picks, maxSelectionCount: 3, selectionBehavior: .ordered, matching: .screenshots,
                             photoLibrary: .shared()) {
                    RowLabel("Vælg 3 screenshots", icon: "photo.on.rectangle", color: .blue)
                }
                Button { importing = true } label: {
                    RowLabel("Importér fil fra en anden app", icon: "square.and.arrow.down", color: .indigo)
                }
                if busy { HStack { ProgressView(); Text("Måler hjemmeskærmen …") } }
                if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(.orange) }
            } header: { Text("Opsætning") } footer: {
                Text("Sæt en mørk, helt ensfarvet baggrund på hjemmeskærmen (Indstillinger → Baggrund → Farve), og tag ét screenshot af hver af de tre første sider. Har du sat den op i RePhoto, Notes eller Stopwatch+, så del filen derfra og importér den her.")
            }
        }
        .navigationTitle("Hjemmeskærm")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: picks) { _, items in
            guard !items.isEmpty else { return }
            guard items.count == 3 else { message = "Vælg alle tre sider (\(items.count) valgt)."; picks = []; return }
            Task { await analyze(items) }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .data]) { r in
            if case .success(let url) = r { load(url) }
        }
    }

    private func move(_ i: Int, _ d: Int) {
        guard var dr = draft else { return }
        let j = i + d
        guard j >= 0, j < 3 else { return }
        dr.geo.swapPages(i, j)
        dr.full.swapAt(i, j)
        draft = dr
    }

    private func edit() {
        guard let s = HomeStore.read() else { return }
        draft = HomeDraft.from(geo: s.geo, pages: s.pages, bottoms: s.bottoms)
        if draft == nil { message = "Opsætningen kunne ikke åbnes." }
    }

    private func analyze(_ items: [PhotosPickerItem]) async {
        busy = true
        message = ""
        defer { busy = false; picks = [] }
        var imgs: [UIImage] = []
        for it in items {
            guard let data = try? await it.loadTransferable(type: Data.self), let img = UIImage(data: data) else {
                message = "Et af billederne kunne ikke åbnes."
                return
            }
            imgs.append(img)
        }
        let screen = UIScreen.main.bounds.size
        let result: Result<HomeDraft, Error> = await Task.detached(priority: .userInitiated) {
            do {
                let flat = imgs.map { HomeStore.normalized($0) }
                let px = flat.compactMap { $0.cgImage.flatMap { HomeStore.pixels($0) } }
                guard px.count == 3 else { throw HomeAnalyzer.Failure(description: "Billederne kunne ikke læses.") }
                var (geo, warnings) = try HomeAnalyzer.analyze(px)
                if abs(geo.H / geo.W - Double(screen.height / screen.width)) > 0.03 {
                    warnings.append("Screenshots ser ud til at være fra en anden iPhone. Tag dem på den telefon, du optræder med.")
                }
                geo.notes = nil
                return .success(HomeDraft(geo: geo, full: flat, warnings: warnings))
            } catch { return .failure(error) }
        }.value
        switch result {
        case .success(let d): draft = d
        case .failure(let e): message = "\(e)"
        }
    }

    private func load(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let p = try HomeSetupFile.parse(try Data(contentsOf: url))
            var geo = p.geo
            geo.notes = nil
            guard let d = HomeDraft.from(geo: geo, pages: p.pages, bottoms: p.bottoms) else {
                message = "Billederne i filen kunne ikke åbnes."
                return
            }
            message = ""
            draft = d
        } catch {
            message = "\(error)"
        }
    }

    private func save() {
        guard let d = draft else { return }
        let g = d.geo
        let pages = d.full.compactMap { HomeStore.crop($0, CGRect(x: 0, y: g.pagesTop, width: g.W, height: g.pagesH)) }
        let bottoms = d.full.compactMap { HomeStore.crop($0, CGRect(x: 0, y: g.dotsTop, width: g.W, height: g.dotsH)) }
        guard pages.count == 3, bottoms.count == 3 else { message = "Kunne ikke klippe siderne ud."; return }
        do {
            try home.save(.init(geo: g, pages: pages, bottoms: bottoms))
            draft = nil
            message = ""
        } catch {
            message = "Kunne ikke gemme: \(error.localizedDescription)"
        }
    }
}
