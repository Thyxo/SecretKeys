import SwiftUI
import WatchKit

/// Egne urskiver på uret: gemmes som filer, så de er der uden iPhonen.
final class WatchFaces: ObservableObject {
    @Published private(set) var designs: [FaceDesign] = []
    private let file: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Faces", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = dir.appendingPathComponent("designs.json")
        if let d = try? Data(contentsOf: file), let v = try? JSONDecoder().decode([FaceDesign].self, from: d) { designs = v }
    }

    func design(_ id: String) -> FaceDesign? { designs.first { $0.id == id } }

    func install(_ p: FacePack) {
        for (name, data) in p.images { FaceImages.shared.save(data, as: name) }
        if let i = designs.firstIndex(where: { $0.id == p.design.id }) { designs[i] = p.design } else { designs.append(p.design) }
        save()
    }

    /// Appens liste: rækkefølgen, og hvad der er slettet
    func keep(_ ids: [String]) {
        let sorted = ids.compactMap { id in designs.first { $0.id == id } }
        guard sorted != designs else { return }
        designs = sorted
        save()
    }

    /// Slet billeder, der ikke bruges. Kun ved start: et billede kan være på vej i sin egen besked.
    func cleanImages() { FaceImages.shared.keep(designs.reduce(into: Set<String>()) { $0.formUnion($1.images) }) }

    private func save() {
        if let d = try? JSONEncoder().encode(designs) { try? d.write(to: file, options: .atomic) }
    }

    /// Det, appen skal vide for kun at sende det, der mangler. En skive uden alle sine billeder tæller som manglende.
    var report: [String: Any] {
        let saved = FaceImages.shared.names
        let whole = designs.filter { $0.images.isSubset(of: saved) }
        return [
            "have": Dictionary(uniqueKeysWithValues: whole.map { ($0.id, $0.rev) }),
            "images": designs.reduce(into: Set<String>()) { $0.formUnion($1.images) }.intersection(saved).sorted(),
        ]
    }
}

/// Vælg urskive på uret, med små levende billeder af skiverne
struct FacePicker: View {
    @EnvironmentObject var m: WatchModel
    @ObservedObject var faces: WatchFaces
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let screen = WKInterfaceDevice.current().screenBounds.size
        let input = FaceInput(peek: FaceInput.sample(), battery: 0.8)
        List {
            ForEach(faces.designs) { d in row(d.id, d.name, d, input, screen) }
            ForEach(FaceID.builtin, id: \.id) { f in row(f.id, f.name, nil, input, screen) }
        }
        .navigationTitle("Urskive")
    }

    private func row(_ id: String, _ name: String, _ d: FaceDesign?, _ input: FaceInput, _ screen: CGSize) -> some View {
        Button {
            m.setFace(id)
            dismiss()
        } label: {
            HStack(spacing: 8) {
                FaceView(face: id, design: d, input: input, size: CGSize(width: 44, height: 44 * screen.height / screen.width))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color(white: 0.35), lineWidth: 1))
                Text(name).lineLimit(2).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if m.face == id { Image(systemName: "checkmark").foregroundStyle(.orange) }
            }
        }
    }
}
