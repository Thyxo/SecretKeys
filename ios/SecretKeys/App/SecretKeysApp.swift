import SwiftUI
import UIKit

@main
struct SecretKeysApp: App {
    @StateObject private var model = AppModel.shared
    @State private var tab = 0

    init() { _ = AppModel.shared }

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                ReadyView()
                    .tabItem { Label("Klar", systemImage: "checkmark.seal") }
                    .tag(0)
                PeekView()
                    .tabItem { Label("Peek", systemImage: "eye") }
                    .tag(1)
                StageView()
                    .tabItem { Label("Perform", systemImage: "applewatch.watchface") }
                    .tag(3)
                SettingsView()
                    .tabItem { Label("Indstillinger", systemImage: "gearshape") }
                    .tag(2)
            }
            .tint(.orange)
            .onAppear {
                DispatchQueue.main.async { KeyboardDismisser.shared.install() }
                peekTab(tab == 1)
            }
            .onChange(of: tab) { _, t in peekTab(t == 1) }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                KeyboardDismisser.shared.install()
                model.reload()
            }
            .environmentObject(model)
            .modifier(PerformHost(lock: model.lock))
            .preferredColorScheme(.dark)
            .onChange(of: model.cfg) { _, _ in model.persist() }
        }
    }

    /// Peek lytter, så længe fanen er valgt, også under Skjul (sort skærm), og skærmen slukker ikke.
    private func peekTab(_ on: Bool) {
        if on { model.listen() } else { model.stopListening() }
        UIApplication.shared.isIdleTimerDisabled = on
    }
}

/// Perform: den falske låseskærm over hele appen
struct PerformHost: ViewModifier {
    @ObservedObject var lock: LockModel

    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: Binding(get: { lock.performing }, set: { if !$0 { lock.stopPerform() } })) {
            PerformView(lock: lock, home: lock.home)
        }
    }
}
