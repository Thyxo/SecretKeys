import SwiftUI

/// Peek på en anden telefon: se live hvad der skrives, og send force/spøgelse til tastaturet.
struct PeekView: View {
    @EnvironmentObject var model: AppModel
    @State private var word = ""

    private var statusColor: Color {
        switch model.relayStatus {
        case .online: return .green
        case .connecting: return .yellow
        case .offline: return .red
        case .off: return .gray
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(model.liveText.isEmpty ? "…" : model.liveText)
                        .font(.system(size: 34, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 90, alignment: .leading)
                        .textSelection(.enabled)
                } header: {
                    HStack {
                        Circle().fill(statusColor).frame(width: 8, height: 8)
                        Text("Live · rum \(model.cfg.roomClean)")
                    }
                } footer: {
                    Text(model.cfg.endpoint).font(.system(.caption2, design: .monospaced))
                }

                Section {
                    TextField("Ord eller tekst", text: $word)
                    HStack {
                        Button("Force") { model.send("force", word) }
                        Spacer()
                        Button("Spøgelse") { model.send("ghost", word) }
                        Spacer()
                        Button("Indsæt") { model.send("insert", word) }
                    }
                    .buttonStyle(.borderless)
                    .disabled(word.trimmingCharacters(in: .whitespaces).isEmpty)
                    HStack {
                        Button("Force til") { model.send("arm") }
                        Spacer()
                        Button("Force fra") { model.send("disarm") }
                    }
                    .buttonStyle(.borderless)
                } header: {
                    Text("Send til tastaturet")
                } footer: {
                    Text("Virker også fra Peek-appens Send-fane (inject). Tastaturet skal have fuld adgang og samme rum.")
                }

                if !model.history.isEmpty {
                    Section("Færdige") {
                        ForEach(Array(model.history.enumerated()), id: \.offset) { _, h in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(h.text).font(.headline)
                                HStack {
                                    Text(h.at, style: .time)
                                    if h.cursor { Text("· markør") }
                                    if !h.real.isEmpty && h.real != h.text { Text("· tastet: \(h.real)") }
                                }
                                .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section {
                    Button("Send test til rummet") { model.testRelay() }
                    Button("Ryd rummet", role: .destructive) { model.clearRoom() }
                }
            }
            .navigationTitle("Peek")
            .dismissableKeyboard()
            .onAppear { model.listen() }
            .onDisappear { model.stopListening() }
        }
    }
}
