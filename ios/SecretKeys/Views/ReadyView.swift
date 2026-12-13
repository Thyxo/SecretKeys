import SwiftUI
import UIKit

/// Klar: er alt klar til show? Tjekliste øverst, så det vigtigste til showet, så hjælp.
struct ReadyView: View {
    @EnvironmentObject var model: AppModel
    @State private var added = AppModel.keyboardAdded
    @State private var shared = AppModel.groupShared

    private var words: [String] { model.cfg.forceWords.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    StatusRow(title: "Tastatur", icon: "keyboard", color: .gray,
                              ok: added, detail: added ? "Tilføjet" : "Ikke tilføjet endnu")
                    let kb = model.keyboardInRoom
                    StatusRow(title: "Fuld adgang og rum", icon: "antenna.radiowaves.left.and.right", color: .blue,
                              ok: kb.ok, detail: kb.detail)
                    StatusRow(title: "Relæ", icon: "server.rack", color: .indigo,
                              ok: model.relayCheck == .ok ? true : model.relayCheck == .bad ? false : nil,
                              detail: relayDetail)
                    StatusRow(title: "Synk", icon: "arrow.triangle.2.circlepath", color: .green,
                              ok: shared ? true : nil, detail: shared ? "Automatisk" : "Brug synk-koden nedenfor")
                    if !shared { SyncRow() }
                } header: {
                    TopBar(room: model.cfg.roomClean, dot: model.relayCheck.color)
                        .textCase(nil)
                } footer: {
                    if !statusHelp.isEmpty { Text(statusHelp) }
                }

                if !added {
                    Section {
                        Button { openSettings() } label: {
                            RowLabel("Åbn Indstillinger", icon: "gear", color: .gray)
                        }
                    }
                }

                Section {
                    Picker(selection: $model.cfg.forceIndex) {
                        ForEach(Array(words.enumerated()), id: \.offset) { i, w in Text(w).tag(i) }
                    } label: {
                        RowLabel("Force-ord", icon: "textformat", color: .purple)
                    }
                    .pickerStyle(.menu)
                    Toggle(isOn: $model.cfg.forceArmed) {
                        RowLabel("Force", icon: "character.cursor.ibeam", color: .purple)
                    }
                    Toggle(isOn: $model.cfg.peek) {
                        RowLabel("Peek", icon: "eye.fill", color: .blue)
                    }
                    HStack(spacing: 10) {
                        PillButton(title: "Test relæ", icon: "bolt.horizontal.fill", color: .blue) { model.testRelay() }
                        NavigationLink { PracticeView() } label: {
                            Label("Øv", systemImage: "figure.run")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 38)
                                .background(Capsule().fill(Color.orange))
                        }
                        .buttonStyle(.borderless)
                    }
                    .listRowSeparator(.hidden)
                } header: {
                    Text("Show")
                } footer: {
                    if !model.testResult.isEmpty { Text(model.testResult) }
                }

                Section {
                    NavigationLink { GuideView() } label: {
                        RowLabel("Sådan virker det", icon: "book.fill", color: .gray)
                    }
                } footer: {
                    Text("SecretKeys \(AppModel.version)")
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 8)
                }
            }
            .navigationTitle("Klar")
            .navigationBarTitleDisplayMode(.inline)
            .refreshable { refresh() }
            .onAppear(perform: refresh)
            .onChange(of: model.cfg.roomClean) { _, _ in model.seenAt = nil; model.checkStatus() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in refresh() }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { model.checkStatus() }
            }
            .dismissableKeyboard()
        }
    }

    /// Én linje hjælp til det første, der ikke er klar
    private var statusHelp: String {
        if !added { return "Indstillinger → SecretKeys → Tastaturer: slå Dansk og Tillad fuld adgang til." }
        if !shared { return "Tryk Synk og skift til SecretKeys med 🌐. Gør det efter hver ændring." }
        if model.keyboardInRoom.ok != true { return "Åbn et tekstfelt med SecretKeys, og træk så listen ned." }
        return ""
    }

    private var relayDetail: String {
        switch model.relayCheck {
        case .ok: return "Svarer"
        case .bad: return "Svarer ikke · tjek net"
        case .checking: return "Tjekker …"
        case .unknown: return "Ikke tjekket"
        }
    }

    private func refresh() {
        added = AppModel.keyboardAdded
        shared = AppModel.groupShared
        model.checkStatus()
    }

    private func openSettings() {
        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
    }
}

/// Synk-kode: tastaturet læser koden, når det åbnes i feltet. Kun nødvendig uden App Group.
struct SyncRow: View {
    @EnvironmentObject var model: AppModel
    @State private var field = ""
    @FocusState private var focus: Bool

    var body: some View {
        HStack {
            TextField("Synk-kode", text: $field)
                .font(.system(.footnote, design: .monospaced))
                .lineLimit(1)
                .focused($focus)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Synk") {
                field = model.syncCode
                // Efter tryk-lukningen (KeyboardDismisser), ellers lukkes tastaturet igen med det samme
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { focus = true }
            }
            .buttonStyle(.bordered)
        }
        .onAppear { field = model.syncCode }
        .onChange(of: model.syncCode) { _, v in field = v }
    }
}
