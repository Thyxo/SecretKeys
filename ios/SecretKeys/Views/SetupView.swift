import SwiftUI
import UIKit

/// Opsætning: tilføj tastaturet, giv fuld adgang, synk indstillinger, prøv det.
struct SetupView: View {
    @EnvironmentObject var model: AppModel
    @State private var syncField = ""
    @State private var test = ""
    @State private var added = AppModel.keyboardAdded
    @State private var copied = false
    @FocusState private var syncFocus: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Image(systemName: added ? "checkmark.circle.fill" : "circle.dashed")
                            .foregroundStyle(added ? .green : .orange)
                        Text(added ? "Tastaturet er tilføjet" : "Tastaturet er ikke tilføjet endnu")
                    }
                    Button("Åbn Indstillinger") {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    }
                } header: {
                    Text("1 · Tilføj tastaturet")
                } footer: {
                    Text("Indstillinger → SecretKeys → Tastaturer → slå **Dansk (SecretKeys)** til og slå **Tillad fuld adgang** til. Fuld adgang er nødvendig for peek, live-force og haptik.\n\nAlternativt: Generelt → Tastatur → Tastaturer → Tilføj nyt tastatur.")
                }

                Section {
                    TextField("Synk-kode", text: $syncField)
                        .font(.system(.footnote, design: .monospaced))
                        .lineLimit(1)
                        .focused($syncFocus)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Indsæt ny kode i feltet") {
                        syncField = model.syncCode
                        syncFocus = true
                    }
                    Button(copied ? "Kopieret ✓" : "Kopiér kode") {
                        UIPasteboard.general.string = model.syncCode
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    }
                    HStack {
                        Text("App Group")
                        Spacer()
                        Text(AppModel.groupShared ? "virker" : "ikke tilgængelig").foregroundStyle(.secondary)
                    }
                } header: {
                    Text("2 · Synk indstillinger")
                } footer: {
                    Text("Tryk i feltet og skift til SecretKeys med 🌐. Tastaturet læser koden og viser \"✓ indstillinger hentet\". Gør det efter hver ændring i Effekter. (Virker App Group, sker det automatisk.)")
                }

                Section {
                    TextField("Skriv her for at prøve", text: $test, axis: .vertical)
                        .lineLimit(2...5)
                    NavigationLink("Øvetilstand: træn grebene") { PracticeView() }
                } header: {
                    Text("3 · Prøv det")
                } footer: {
                    Text("""
                    Hemmelige greb på forslagsbjælken:
                    \(BarGesture.allCases.map { "• \($0.label): \(model.cfg.action(for: $0).label)" }.joined(separator: "\n"))
                    Tryk udenfor eller træk ned for at lukke tastaturet. Se Guide-fanen.
                    """)
                }
            }
            .navigationTitle("SecretKeys")
            .dismissableKeyboard()
            .onAppear { added = AppModel.keyboardAdded; syncField = model.syncCode }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                added = AppModel.keyboardAdded
            }
        }
    }
}
