import SwiftUI

/// Øvetilstand: skriv i feltet med SecretKeys. Kun her viser forslagsbjælken, hvad tastaturet genkender.
/// Feltet starter med usynlige tegn (`Practice.marker`), som tastaturet kender.
struct PracticeView: View {
    @EnvironmentObject var model: AppModel
    private static let sample = "Pizza\nSushi\nLasagne\nSmørrebrød\nPad thai\nTacos"
    @State private var text = Practice.marker + PracticeView.sample

    var body: some View {
        List {
            Section {
                TextEditor(text: $text)
                    .frame(minHeight: 160)
                    .onChange(of: text) { _, v in
                        if !v.hasPrefix(Practice.marker) { text = Practice.marker + Practice.strip(v) }
                    }
            } header: {
                Text("Øvefelt")
            } footer: {
                Text("Skift til SecretKeys med 🌐. Bjælken viser, hvad der sker.")
            }

            Section {
                step(1, "↓ Ord 1", "Force til. Bjælken skriver ordet.")
                step(2, "Skriv", "Bjælken tæller bogstaverne.")
                step(3, "→ og ←", "Næste ord og panik.")
                step(4, "↓ Ord 2", "Værktøjer. Tryk ⓘ for info.")
                step(5, "Note-liste", "Slå til med ☰, tryk på \"Sushi\".")
                step(6, "Retur", "Viser om peek blev sendt.")
            } header: {
                Text("Øvelser")
            } footer: {
                Text("Grebene virker for alvor. Slå force fra med ← bagefter.")
            }

            Section {
                Button("Nulstil feltet") { text = Practice.marker + PracticeView.sample }
            }
        }
        .navigationTitle("Øv")
        .navigationBarTitleDisplayMode(.inline)
        .dismissableKeyboard()
    }

    private func step(_ n: Int, _ title: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(n).").monospacedDigit().foregroundStyle(.secondary).frame(width: 22, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
