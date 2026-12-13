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
            }
            .environmentObject(model)
            .preferredColorScheme(.dark)
            .onChange(of: model.cfg) { _, _ in model.persist() }
        }
    }
}
