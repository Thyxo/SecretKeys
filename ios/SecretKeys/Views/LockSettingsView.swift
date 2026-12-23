// Den falske låseskærm: genvej til editoren, ClockPlus, koden og oplåsning. Udseendet rettes i LockEditor.
import SwiftUI
import UIKit

struct LockSettingsView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var lock: LockModel
    @State private var editing = false

    var body: some View {
        Form {
            Section {
                LockGallery(lock: lock, screens: lock.screens) { editing = true }
                    .listRowInsets(EdgeInsets())
                Button { editing = true } label: {
                    RowLabel("Redigér", icon: "paintbrush.fill", color: .purple, detail: "Baggrund, ur, dato, knapper og top")
                }
                NavigationLink { LockClockPlusForm(lock: lock) } label: {
                    RowLabel("ClockPlus", icon: "clock.arrow.2.circlepath", color: .orange, detail: lock.s.clock.summary)
                }
                NavigationLink { LockNotesForm(lock: lock).onDisappear { lock.screens.keep() } } label: {
                    RowLabel("Notifikationer", icon: "bell.badge.fill", color: .red, detail: lock.s.notesOn ? "\(lock.s.notes.count) på låseskærmen" : "Fra")
                }
                Button { model.startPerform() } label: {
                    RowLabel("Perform", icon: "play.fill", color: .orange, detail: "Hold øverst til højre = ud")
                }
            }

            Section {
                Picker("Cifre", selection: $lock.s.codeLength) {
                    Text("4").tag(4)
                    Text("6").tag(6)
                }
                .pickerStyle(.segmented)
                Picker("Låser op", selection: $lock.s.unlock) {
                    Text("Din kode").tag("fixed")
                    Text("Tilskuerens tal").tag("typed")
                    Text("Samme tal anden gang").tag("repeat")
                    Text("Et bestemt forsøg").tag("attempt")
                    Text("Aldrig").tag("never")
                }
                if lock.s.unlock == "fixed" {
                    LabeledContent("Din kode") {
                        TextField(String(repeating: "0", count: lock.s.length), text: $lock.s.fixedCode)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .font(.body.monospacedDigit())
                    }
                }
                if lock.s.unlock == "attempt" {
                    Stepper("Forsøg nr. \(lock.s.unlockAttempt)", value: $lock.s.unlockAttempt, in: 1...10)
                }
                Picker("Omregning", selection: $lock.s.convert) {
                    ForEach(LockConvert.modes, id: \.id) { Text($0.label).tag($0.id) }
                }
                Toggle("Send hvert ciffer live", isOn: $lock.s.sendLive)
                FieldRow(title: "Overskrift", text: $lock.s.title, prompt: "Skriv kode")
                Toggle("Face ID-tekst", isOn: $lock.s.faceIDText)
            } header: { Text("Koden") } footer: {
                Text(codeHelp)
            }

            Section {
                Toggle("Vis hjemmeskærm efter oplåsning", isOn: $lock.s.showHome)
            } header: { Text("Oplåsning") } footer: {
                Text("Hjemmeskærmen og de røde tal sættes op i Perform-fanen. Uden hjemmeskærm går telefonen tilbage til låseskærmen, når den låses op. På hjemmeskærmen: 3 tryk på et tomt sted = lås igen.")
            }

            Section {
                Text("Stryg op → kode-skærmen. Den første stryg nederst bliver i appen, så iPhonen ikke går hjem. Hver tast sendes til relæet (uret og Peek). Forkert kode ryster. Hold fingeren 1 sek. øverst til højre, på et område så stort som et app-ikon = ud af Perform (også på hjemmeskærmen).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: { Text("Hemmeligt") }
        }
        .navigationTitle("Låseskærm")
        .navigationBarTitleDisplayMode(.inline)
        .dismissableKeyboard()
        .fullScreenCover(isPresented: $editing) { LockEditor(lock: lock) }
        .onChange(of: lock.s.fixedCode) { _, v in
            let clean = String(v.filter(\.isNumber).prefix(6))
            if clean != v { lock.s.fixedCode = clean }
        }
    }

    private var codeHelp: String {
        var s: String
        switch lock.s.unlock {
        case "fixed": s = "Din kode låser op, alt andet ryster som forkert kode."
        case "typed": s = "Låser op med det tal, tilskueren skrev med SecretKeys, i Fake Google eller Noter+ (op til en halv time før)."
        case "repeat": s = "Tilskuerens første kode er forkert. Taster de samme tal igen, låser den op."
        case "attempt": s = "Forsøg nr. \(lock.s.unlockAttempt) låser op, uanset koden."
        default: s = "Koden låser aldrig op."
        }
        if let m = LockConvert.modes.first(where: { $0.id == lock.s.convert }), m.id != "tal" { s += " " + m.help }
        return s
    }
}
