import SwiftUI
import UIKit

@main
struct SecretKeysApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            TabView {
                ReadyView()
                    .tabItem { Label("Klar", systemImage: "checkmark.seal") }
                PeekView()
                    .tabItem { Label("Peek", systemImage: "eye") }
                SettingsView()
                    .tabItem { Label("Indstillinger", systemImage: "gearshape") }
            }
            .tint(.orange)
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
