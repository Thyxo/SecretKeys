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
                Text("Skift til SecretKeys med globus-tasten. Bjælken viser, hvad der sker.")
            }

            Section {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, st in
                    step(i + 1, st.0, st.1)
                }
            } header: {
                Text("Øvelser")
            } footer: {
                Text("Bjælken viser, hvad tastaturet genkendte. Grebene virker for alvor, så slå force fra bagefter.")
            }

            Section {
                Button("Nulstil feltet") { text = Practice.marker + PracticeView.sample }
            }
        }
        .navigationTitle("Øv")
        .navigationBarTitleDisplayMode(.inline)
        .dismissableKeyboard()
    }

    /// Øvelser ud fra dine egne greb (Indstillinger → Greb)
    private var steps: [(String, String)] {
        var list: [(String, String)] = BarGesture.allCases.compactMap { g -> (String, String)? in
            let a = model.cfg.action(for: g)
            return a == .none ? nil : (g.label, a.label)
        }
        list.append(("Skriv", "Med force til tæller bjælken bogstaverne."))
        list.append(("Note-liste", "Slå til med ☰ i værktøjerne, og tryk på \"Sushi\"."))
        list.append(("Retur", "Bjælken viser, om peek blev sendt."))
        return list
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
