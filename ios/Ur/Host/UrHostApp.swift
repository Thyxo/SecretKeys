import SwiftUI
import WatchConnectivity

/// "SecretKeys Ur" på iPhonen: sender rummet til uret og viser det samme som uret (så relæet kan testes uden ur).
/// Uret ligger inde i denne app (Watch/), og den installeres med WatchBridge.
@main
struct UrHostApp: App {
    @StateObject private var model = HostModel()

    var body: some Scene {
        WindowGroup {
            HostView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
                .tint(.orange)
        }
    }
}

final class HostModel: NSObject, ObservableObject {
    @Published var room: String { didSet { roomChanged() } }
    @Published var paired = false
    @Published var installed = false
    @Published var reachable = false
    @Published var sent = false
    @Published var peek = UrPeek()
    @Published var online = false

    let relay = UrPoller.defaultRelay
    private let poller = UrPoller()
    private var sendWork: DispatchWorkItem?

    override init() {
        room = UserDefaults.standard.string(forKey: "ur.room") ?? ""
        super.init()
        poller.onOnline = { [weak self] in self?.online = $0 }
        poller.onPeek = { [weak self] p in if self?.peek != p { self?.peek = p } }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
        poller.start(relay: relay, room: room)
    }

    var roomOK: Bool { KeysConfig.clean(room).count >= 3 }

    private func roomChanged() {
        UserDefaults.standard.set(room, forKey: "ur.room")
        sent = false
        poller.start(relay: relay, room: room)
        // Send automatisk lidt efter, at man er holdt op med at skrive
        sendWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.sendToWatch() }
        sendWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: w)
    }

    func sendToWatch() {
        guard roomOK, WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let ctx: [String: Any] = ["room": KeysConfig.clean(room), "relay": relay, "at": Date().timeIntervalSince1970]
        do {
            try WCSession.default.updateApplicationContext(ctx)   // når uret, også når appen derovre er lukket
            if WCSession.default.isReachable { WCSession.default.sendMessage(ctx, replyHandler: nil) }
            sent = true
        } catch {
            sent = false
        }
    }

    private func refreshState(_ s: WCSession) {
        DispatchQueue.main.async {
            self.paired = s.isPaired
            self.installed = s.isWatchAppInstalled
            self.reachable = s.isReachable
        }
    }
}

extension HostModel: WCSessionDelegate {
    func session(_ s: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        refreshState(s)
        DispatchQueue.main.async { self.sendToWatch() }
    }
    func sessionDidBecomeInactive(_ s: WCSession) {}
    func sessionDidDeactivate(_ s: WCSession) { s.activate() }
    func sessionWatchStateDidChange(_ s: WCSession) {
        refreshState(s)
        DispatchQueue.main.async { self.sendToWatch() }
    }
    func sessionReachabilityDidChange(_ s: WCSession) { refreshState(s) }
}

struct HostView: View {
    @EnvironmentObject var m: HostModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Rum", text: $m.room)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Rum")
                } footer: {
                    Text("Samme rum som i SecretKeys. Det sendes selv til uret.")
                }

                Section {
                    row("Ur parret", ok: m.paired)
                    row("App på uret", ok: m.installed)
                    row("Sendt til uret", ok: m.sent)
                    Button("Send rum til uret igen") { m.sendToWatch() }
                        .disabled(!m.roomOK)
                } header: {
                    Text("Ur")
                } footer: {
                    Text("Åbn SecretKeys på uret én gang, så henter det rummet.")
                }

                Section {
                    HStack {
                        Circle().fill(m.online ? Color.green : Color.red).frame(width: 8, height: 8)
                        Text(m.online ? "Forbundet" : (m.roomOK ? "Ingen forbindelse" : "Skriv et rum"))
                            .foregroundStyle(.secondary)
                    }
                    if !m.peek.live.isEmpty {
                        Text("✎ " + m.peek.live).foregroundStyle(.orange)
                    }
                    Text(m.peek.final.isEmpty ? "—" : m.peek.final)
                        .font(.system(size: 34, weight: .bold))
                        .minimumScaleFactor(0.4)
                        .lineLimit(3)
                } header: {
                    Text("Test")
                } footer: {
                    Text("Viser det samme som uret. Skriv med SecretKeys-tastaturet og tryk retur.")
                }
            }
            .navigationTitle("SecretKeys Ur")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func row(_ title: String, ok: Bool) -> some View {
        HStack {
            Text(title)
            Spacer()
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle")
                .foregroundStyle(ok ? .green : .secondary)
        }
    }
}
