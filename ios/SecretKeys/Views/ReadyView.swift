import SwiftUI
import UIKit

/// Klar: er alt klar til show? Tjekliste øverst, så det vigtigste til showet, så hjælp.
struct ReadyView: View {
    @EnvironmentObject var model: AppModel
    @State private var added = AppModel.keyboardAdded
    @State private var shared = AppModel.groupShared
    @State private var editRoom = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    StatusRow(title: "Tastatur", icon: "keyboard", color: .gray,
                              ok: added, detail: added ? "Tilføjet" : "Ikke tilføjet endnu")
                    let kb = model.keyboardInRoom
                    StatusRow(title: "Forbindelse", icon: "antenna.radiowaves.left.and.right", color: .blue,
                              ok: kb.ok, detail: kb.detail)
                    StatusRow(title: "Relæ", icon: "server.rack", color: .indigo,
                              ok: model.relayCheck == .ok ? true : model.relayCheck == .bad ? false : nil,
                              detail: relayDetail)
                    StatusRow(title: "Synk", icon: "arrow.triangle.2.circlepath", color: .green,
                              ok: shared ? true : nil, detail: shared ? "Automatisk" : "Tryk Synk")
                    if !shared { SyncRow() }
                } header: {
                    TopBar(room: model.cfg.roomClean, dot: model.relayCheck.color)
                        .textCase(nil)
                        .onTapGesture { editRoom = true }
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
                    Picker(selection: model.forceIndexBinding) {
                        ForEach(Array(model.forceWordList.enumerated()), id: \.offset) { i, w in Text(w).tag(i) }
                    } label: {
                        RowLabel("Force-ord", icon: "textformat", color: .purple)
                    }
                    .pickerStyle(.menu)
                    Toggle(isOn: $model.cfg.forceArmed) {
                        RowLabel("Force", icon: "character.cursor.ibeam", color: .purple)
                    }
                    Toggle(isOn: $model.cfg.lettersArmed) {
                        RowLabel("Bogstaver", icon: "textformat.abc", color: .indigo,
                                 detail: model.letterSummary)
                    }
                    Toggle(isOn: $model.cfg.peek) {
                        RowLabel("Peek", icon: "eye.fill", color: .blue)
                    }
                    Button { model.testRelay() } label: {
                        RowLabel("Test relæ", icon: "bolt.horizontal.fill", color: .blue,
                                 detail: model.testResult.isEmpty ? nil : model.testResult)
                    }
                } header: {
                    Text("Show")
                } footer: {
                    if model.cfg.liveForce.isEmpty == false {
                        Text("Live-ord fra Peek: \(model.cfg.liveForce)")
                    }
                }

                Section {
                    Button { model.startPerform() } label: {
                        RowLabel("Perform", icon: "lock.iphone", color: .orange, detail: "Falsk låseskærm")
                    }
                    NavigationLink { LockSettingsView(lock: model.lock) } label: {
                        RowLabel("Låseskærm", icon: "lock.fill", color: .gray, detail: lockStatus)
                    }
                } header: {
                    Text("Låseskærm")
                }

                Section {
                    NavigationLink { PracticeView() } label: {
                        RowLabel("Øv", icon: "figure.run", color: .orange)
                    }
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
            .roomEditor($editRoom)
        }
    }

    /// Én linje hjælp til det første, der ikke er klar
    private var statusHelp: String {
        if !added { return "Indstillinger → SecretKeys → Tastaturer: slå Dansk og Tillad fuld adgang til." }
        if !shared { return "Tryk Synk og skift til SecretKeys med globus-tasten. Gør det efter hver ændring." }
        if model.keyboardInRoom.ok != true { return "Åbn et tekstfelt med SecretKeys, og træk så listen ned." }
        return ""
    }

    /// Det første, der mangler til låseskærmen
    private var lockStatus: String {
        let l = model.lock
        if l.wallpaper == nil { return "Vælg baggrund" }
        if !l.fontReady { return "Hent ur-skrifterne" }
        if l.s.showHome && !l.home.ready { return "Hjemmeskærm ikke sat op" }
        return "Klar"
    }

    private var relayDetail: String {
        switch model.relayCheck {
        case .ok: return "Svarer"
        case .bad: return "Intet svar"
        case .checking: return "Tjekker …"
        case .unknown: return "Ikke tjekket"
        }
    }

    private func refresh() {
        model.reload()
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
