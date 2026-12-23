// Arkene i designeren: tilføj et lag, vælg ikon.
import PhotosUI
import SwiftUI
import UIKit

struct AddLayerSheet: View {
    @ObservedObject var ed: FaceEditorModel
    @Environment(\.dismiss) private var dismiss
    @State private var photo: PhotosPickerItem?
    @State private var failed = false

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 10)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(FaceSource.peeks, id: \.title) { g in
                        Caption("Peek · " + g.title)
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(g.items, id: \.id) { i in
                                tile(i.name, Self.icon(i.id), .orange) { text(i.id) }
                            }
                        }
                    }
                    Caption("Tid og tekst")
                    LazyVGrid(columns: columns, spacing: 10) {
                        tile("Klokkeslæt", "clock", .blue) { text("time") }
                        tile("Dato", "calendar", .red) { text("date") }
                        tile("Tekst", "textformat", .gray) { text("static") }
                        tile("Dag, kun tallet", "calendar", .red) { only("date", "d") }
                        tile("Kun ugedag", "calendar", .red) { only("date", "dddd") { $0.w = 560; $0.h = 120; $0.size = 90; $0.capital = true } }
                        tile("Kun måned", "calendar", .red) { only("date", "MMMM") { $0.w = 560; $0.h = 120; $0.size = 90; $0.capital = true } }
                        tile("Ugenummer", "calendar", .red) { only("date", "ww") }
                        tile("Kun timer", "clock", .blue) { only("time", "HH") { $0.w = 460; $0.h = 330; $0.size = 300 } }
                        tile("Kun minutter", "clock", .blue) { only("time", "mm") { $0.w = 460; $0.h = 330; $0.size = 300 } }
                        tile("Kun sekunder", "clock", .blue) { only("time", "ss") }
                        tile("Kalenderblad", "calendar.badge.clock", .red) { group(Self.calendar) }
                        tile("Batteri", "battery.75percent", .green) { text("battery") }
                        tile("Visere", "clock.fill", .blue) { add(.hands) { $0.w = 860; $0.h = 860; $0.line = 34 } }
                        tile("Analog skive", "dial.low", .blue) { add(.dial) { $0.w = 960; $0.h = 960; $0.numbers = 12; $0.size = 90; $0.color2 = "#FFFFFF"; $0.weight = 5 } }
                    }
                    Caption("Grafik")
                    LazyVGrid(columns: columns, spacing: 10) {
                        tile("Ring", "circle.dashed", .pink) { add(.ring) { $0.w = 300; $0.h = 300; $0.line = 36; $0.color = "#FA124F"; $0.color2 = "#FA124F" } }
                        tile("Firkant", "square.fill", .indigo) { add(.shape) { $0.w = 300; $0.h = 200; $0.radius = 40; $0.color = "#242424" } }
                        tile("Cirkel", "circle.fill", .indigo) { add(.shape) { $0.w = 220; $0.h = 220; $0.shape = "circle"; $0.color = "#242424" } }
                        tile("Måler", "gauge.with.needle", .pink) {
                            add(.ring) { $0.w = 300; $0.h = 300; $0.line = 30; $0.color = "#A6FF00"; $0.color2 = "#A6FF00"; $0.arcSpan = 270; $0.arcStart = -135; $0.value = "battery" }
                        }
                        tile("Pille", "capsule.fill", .indigo) { add(.shape) { $0.w = 400; $0.h = 130; $0.shape = "capsule"; $0.color = "#242424" } }
                        tile("Farveovergang", "square.fill", .indigo) {
                            add(.shape) { $0.w = 1000; $0.h = ed.d.screen.unitsH; $0.color = "#0A84FF"; $0.gradient = "linear"; $0.gradientColor = "#8573FF" }
                            ed.order(front: false)
                        }
                        tile("Peek med ikon", "eye.fill", .orange) { group(Self.peekIcon) }
                        tile("Ikon", "star.fill", .purple) { add(.icon) { $0.w = 130; $0.h = 130 } }
                        PhotosPicker(selection: $photo, matching: .images, photoLibrary: .shared()) { TileLabel(title: "Billede", icon: "photo", color: .teal) }
                        BackgroundPicker(ed: ed, done: { dismiss() }) { TileLabel(title: "Baggrund", icon: "photo.fill", color: .teal) }
                    }
                }
                .buttonStyle(.plain)
                .padding()
            }
            .navigationTitle("Tilføj")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Luk") { dismiss() } } }
        }
        .onChange(of: photo) { _, i in
            guard let i else { return }
            photo = nil
            Task {
                guard let d = try? await i.loadTransferable(type: Data.self), let img = ed.store.addImage(d) else { failed = true; return }
                let k = 400 / max(img.size.width, img.size.height)
                add(.image) { $0.image = img.name; $0.w = Double(img.size.width * k); $0.h = Double(img.size.height * k) }
            }
        }
        .alert("Billedet kunne ikke åbnes", isPresented: $failed) { Button("OK") {} }
    }

    private func tile(_ title: String, _ icon: String, _ color: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { TileLabel(title: title, icon: icon, color: color) }
    }

    private func add(_ k: FaceLayer.Kind, _ f: (inout FaceLayer) -> Void) {
        ed.add([FaceLayer(k, f)])
        dismiss()
    }

    private func group(_ ls: [FaceLayer]) {
        ed.add(ls)
        dismiss()
    }

    /// Kun én ting fra uret eller kalenderen
    private func only(_ source: String, _ format: String, _ f: @escaping (inout FaceLayer) -> Void = { _ in }) {
        add(.text) {
            $0.source = source; $0.format = format
            $0.w = 260; $0.h = 170; $0.size = 140; $0.weight = 5
            f(&$0)
        }
    }

    private func text(_ source: String) {
        add(.text) {
            $0.source = source
            $0.w = 700; $0.h = 130; $0.size = 100; $0.weight = 5
            switch source {
            case "static": $0.text = "Tekst"
            case "time": $0.size = 230; $0.h = 270; $0.w = 800; $0.weight = 4
            case "date": $0.format = "ddd d"; $0.upper = true
            case "battery": $0.w = 300
            default: break
            }
        }
    }

    /// Hvidt blad med rød ugedag og stort tal, samlet i en gruppe
    private static var calendar: [FaceLayer] {
        [FaceLayer(.shape) { $0.name = "Blad"; $0.w = 300; $0.h = 300; $0.radius = 66; $0.color = "#FFFFFF" },
         FaceLayer(.text) { $0.source = "date"; $0.format = "ddd"; $0.upper = true; $0.y = -84; $0.w = 240; $0.h = 74; $0.size = 60; $0.weight = 6; $0.color = "#FF3B30" },
         FaceLayer(.text) { $0.source = "date"; $0.format = "d"; $0.y = 40; $0.w = 260; $0.h = 190; $0.size = 170; $0.weight = 4; $0.color = "#000000" }]
    }

    /// Ikonet står altid. Teksten kommer, når peeket gør.
    private static var peekIcon: [FaceLayer] {
        [FaceLayer(.icon) { $0.x = -280; $0.w = 90; $0.h = 90; $0.symbol = "cloud.sun.fill"; $0.color = "#FFD60A" },
         FaceLayer(.text) { $0.source = "word"; $0.text = "12°"; $0.x = 60; $0.w = 540; $0.h = 110; $0.size = 84; $0.weight = 5; $0.align = "leading" }]
    }

    static func icon(_ id: String) -> String {
        switch id {
        case "word", "final": return "keyboard"
        case "live": return "pencil"
        case "person": return "person.fill"
        case "code", "codeClock": return "circle.grid.3x3.fill"
        case "codeText": return "calendar"
        case "song", "songLine", "songNext": return "music.note"
        case "artist": return "music.mic"
        case "sent": return "paperplane.fill"
        case "noter", "noterTal": return "note.text"
        case "calc": return "plus.forwardslash.minus"
        case "card": return "suit.heart.fill"
        default: return "textformat"
        }
    }
}

struct TileLabel: View {
    let title: String
    let icon: String
    let color: Color
    var body: some View {
        VStack(spacing: 7) {
            RowIcon(symbol: icon, color: color)
            Text(title).font(.caption).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).foregroundStyle(.white)
        }
        .padding(6)
        .frame(maxWidth: .infinity, minHeight: 78)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(white: 0.14)))
        .contentShape(Rectangle())
    }
}

/// Ikoner, der ligner dem på rigtige urskiver
struct SymbolGrid: View {
    @Binding var selected: String

    private static let all = [
        "heart.fill", "figure.run", "figure.walk", "flame.fill", "bed.double.fill", "lungs.fill", "drop.fill", "pills.fill",
        "sun.max.fill", "moon.fill", "cloud.fill", "cloud.sun.fill", "cloud.rain.fill", "snowflake", "wind", "umbrella.fill",
        "thermometer.medium", "sunrise.fill", "sunset.fill", "bolt.fill", "battery.100percent", "wifi", "location.fill", "location.north.fill",
        "bell.fill", "alarm.fill", "stopwatch", "timer", "clock.fill", "calendar", "envelope.fill", "message.fill",
        "phone.fill", "music.note", "play.fill", "pause.fill", "backward.fill", "forward.fill", "speaker.wave.2.fill", "airplayaudio",
        "mic.fill", "waveform", "headphones", "camera.fill", "photo.fill", "map.fill", "car.fill", "tram.fill",
        "bicycle", "airplane", "house.fill", "cart.fill", "bag.fill", "creditcard.fill", "banknote.fill", "book.fill",
        "graduationcap.fill", "checkmark.circle.fill", "list.bullet", "gearshape.fill", "magnifyingglass", "star.fill", "flag.fill", "leaf.fill",
        "pawprint.fill", "cup.and.saucer.fill", "fork.knife", "wineglass.fill", "gift.fill", "gamecontroller.fill", "suit.heart.fill", "suit.spade.fill",
        "suit.club.fill", "suit.diamond.fill", "dice.fill", "wand.and.stars", "eye.fill", "lock.fill", "key.fill", "chevron.left",
    ].filter { UIImage(systemName: $0) != nil }

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 6)], spacing: 6) {
            ForEach(Self.all, id: \.self) { s in
                Button { selected = s } label: {
                    Image(systemName: s)
                        .font(.system(size: 18))
                        .foregroundStyle(selected == s ? .orange : .primary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(RoundedRectangle(cornerRadius: 9).fill(Color(white: selected == s ? 0.28 : 0.17)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }
}
