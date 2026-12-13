import SwiftUI
import UIKit

/// Øvetilstand: skriv i feltet med SecretKeys. Tastaturet viser i forslagsbjælken, hvad det genkender.
/// Feltet starter med usynlige tegn (`Practice.marker`). Kun her kan tastaturet se, at det er en øvelse.
struct PracticeView: View {
    @EnvironmentObject var model: AppModel
    @State private var text = Practice.marker + "Pizza\nSushi\nLasagne\nSmørrebrød\nPad thai\nTacos"
    @FocusState private var focus: Bool

    var body: some View {
        List {
            Section {
                TextEditor(text: $text)
                    .focused($focus)
                    .frame(minHeight: 170)
                    .onChange(of: text) { _, v in
                        if !v.hasPrefix(Practice.marker) { text = Practice.marker + Practice.strip(v) }
                    }
                Button("Nulstil øvefeltet") {
                    text = Practice.marker + "Pizza\nSushi\nLasagne\nSmørrebrød\nPad thai\nTacos"
                }
            } header: {
                Text("Øvefelt")
            } footer: {
                Text("Skift til SecretKeys med 🌐. Her (og kun her) skriver forslagsbjælken, hvad der sker: greb, force-bogstaver, markør-peek og om noget blev sendt.")
            }

            Section {
                PracticeTask(n: 1, text: "Swipe ned på 1. forslag. Bjælken skriver fx \"↓ 1. ord: Force til/fra · TIL (Elefant)\".")
                PracticeTask(n: 2, text: "Skriv løs. Bjælken tæller \"Force 3/7\". Slet går tilbage.")
                PracticeTask(n: 3, text: "Swipe mod højre: næste force-ord. Mod venstre: panik.")
                PracticeTask(n: 4, text: "Swipe ned på 2. forslag: værktøjslinjen. Tryk ⓘ for info-menuen.")
                PracticeTask(n: 5, text: "Slå markør-peek til (☰) og tryk på \"Sushi\". Bjælken skriver \"Markør → Sushi\".")
                PracticeTask(n: 6, text: "Tryk retur: \"Peek sendt ✓\" og evt. \"Notifikation sendt ✓\".")
            } header: {
                Text("Øvelser")
            } footer: {
                Text("Et swipe, der ikke bliver genkendt, viser hvor langt du nåede, fx \"For kort: 12 pt ned (mindst 18)\". Husk: grebene virker for alvor, også her. Slå force fra (←) når du er færdig.")
            }

            Section("Dine greb") {
                ForEach(BarGesture.allCases, id: \.self) { g in
                    HStack {
                        Text(g.short).font(.subheadline.monospaced())
                        Spacer()
                        Text(model.cfg.action(for: g).label).font(.subheadline)
                    }
                }
            }
        }
        .navigationTitle("Øvetilstand")
        .dismissableKeyboard()
    }
}

private struct PracticeTask: View {
    let n: Int
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(.footnote.bold()).frame(width: 22, height: 22)
                .background(Circle().fill(Color.orange.opacity(0.25)))
            Text(text).font(.subheadline)
        }
    }
}
