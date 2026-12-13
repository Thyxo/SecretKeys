import SwiftUI

@main
struct SecretKeysApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            TabView {
                SetupView()
                    .tabItem { Label("Opsæt", systemImage: "keyboard") }
                EffectsView()
                    .tabItem { Label("Effekter", systemImage: "wand.and.stars") }
                PeekView()
                    .tabItem { Label("Peek", systemImage: "eye") }
                GuideView()
                    .tabItem { Label("Guide", systemImage: "book") }
            }
            .onAppear { DispatchQueue.main.async { KeyboardDismisser.shared.install() } }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                KeyboardDismisser.shared.install()
            }
            .environmentObject(model)
            .preferredColorScheme(.dark)
            .onChange(of: model.cfg) { _, _ in model.persist() }
        }
    }
}
