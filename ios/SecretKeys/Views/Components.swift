// Byggeklodser i samme stil som Penge Trick, MindTrace og Peek (farvet ikon som i Indstillinger).
import SwiftUI
import UIKit

struct RowIcon: View {
    let symbol: String
    let color: Color
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 29, height: 29)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(color))
    }
}

struct RowLabel: View {
    let title: String
    let icon: String
    let color: Color
    var detail: String? = nil
    init(_ title: String, icon: String, color: Color, detail: String? = nil) {
        self.title = title; self.icon = icon; self.color = color; self.detail = detail
    }
    var body: some View {
        HStack(spacing: 12) {
            RowIcon(symbol: icon, color: color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.primary)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}

/// Række i Klar-tjeklisten: ikon, titel, detalje og ✓ / ✗ / ? til højre
struct StatusRow: View {
    let title: String
    let icon: String
    let color: Color
    let ok: Bool?
    let detail: String
    var body: some View {
        HStack {
            RowLabel(title, icon: icon, color: color, detail: detail)
            Spacer()
            Image(systemName: ok == true ? "checkmark.circle.fill" : ok == false ? "xmark.circle.fill" : "questionmark.circle")
                .font(.title3)
                .foregroundStyle(ok == true ? .green : ok == false ? .red : .secondary)
        }
    }
}

/// Sektion der kan foldes ud, med ikon-række som overskrift. Åbne sektioner huskes af kalderen.
struct FoldSection<Content: View, Footer: View>: View {
    let title: String
    let icon: String
    let color: Color
    let id: String
    var detail: String? = nil
    @Binding var open: Set<String>
    @ViewBuilder var content: () -> Content
    @ViewBuilder var footer: () -> Footer

    init(_ title: String, icon: String, color: Color, id: String, detail: String? = nil, open: Binding<Set<String>>,
         @ViewBuilder content: @escaping () -> Content, @ViewBuilder footer: @escaping () -> Footer) {
        self.title = title; self.icon = icon; self.color = color; self.id = id; self.detail = detail
        _open = open
        self.content = content
        self.footer = footer
    }

    var body: some View {
        let isOpen = open.contains(id)
        Section {
            Button {
                withAnimation(.snappy(duration: 0.25)) {
                    if isOpen { open.remove(id) } else { open.insert(id) }
                }
            } label: {
                HStack {
                    RowLabel(title, icon: icon, color: color)
                        .fontWeight(.semibold)
                    Spacer()
                    if let detail, !isOpen {
                        Text(detail).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if isOpen { content() }
        } footer: {
            if isOpen { footer() }
        }
    }
}

extension FoldSection where Footer == EmptyView {
    init(_ title: String, icon: String, color: Color, id: String, detail: String? = nil, open: Binding<Set<String>>,
         @ViewBuilder content: @escaping () -> Content) {
        self.init(title, icon: icon, color: color, id: id, detail: detail, open: open, content: content) { EmptyView() }
    }
}

/// Skyder med titel og værdi til højre
struct ValueSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 0.01
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(text).monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: $value, in: range, step: step)
        }
        .padding(.vertical, 2)
    }
}

/// Lille afrundet knap
struct PillButton: View {
    let title: String
    let icon: String
    let color: Color
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(Capsule().fill(color.opacity(enabled ? 1 : 0.35)))
        }
        .buttonStyle(.borderless)
    }
}

/// Rund "…"-knap i hjørnet af et kort
struct MoreDot: View {
    var body: some View {
        Image(systemName: "ellipsis").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(Circle().fill(.black.opacity(0.55)))
            .overlay { Circle().stroke(.white.opacity(0.25), lineWidth: 1) }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}

/// Et tekstfelt med sin egen kladde. Bindes feltet direkte til indstillingerne, tegnes alt om ved hvert tegn,
/// og ved hurtig skrivning lægger den gamle tekst sig over den nye. Kladden gives videre, når der er en lille pause.
struct DraftField: View {
    let prompt: String
    @Binding var text: String
    var axis: Axis = .horizontal
    @State private var draft: String
    @State private var sent: String
    @State private var wait: Task<Void, Never>?

    init(_ prompt: String, text: Binding<String>, axis: Axis = .horizontal) {
        self.prompt = prompt
        _text = text
        self.axis = axis
        _draft = State(initialValue: text.wrappedValue)
        _sent = State(initialValue: text.wrappedValue)
    }

    var body: some View {
        TextField(prompt, text: $draft, axis: axis)
            .onChange(of: draft) { _, d in
                wait?.cancel()
                guard d != sent else { return }
                wait = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 180_000_000)
                    if !Task.isCancelled { send() }
                }
            }
            // Ændret udefra (fx en flette-knap), ikke af feltet selv
            .onChange(of: text) { _, t in
                guard t != sent else { return }
                wait?.cancel()
                sent = t
                draft = t
            }
            .onSubmit(send)
            .onDisappear(perform: send)
    }

    private func send() {
        wait?.cancel()
        guard draft != sent else { return }
        sent = draft
        text = draft
    }
}

/// Tekstfelt med label til venstre (som Indstillinger), så felter ikke ligner almindelig tekst
struct FieldRow: View {
    let title: String
    @Binding var text: String
    var prompt = ""
    var mono = false
    var body: some View {
        LabeledContent(title) {
            DraftField(prompt, text: $text)
                .multilineTextAlignment(.trailing)
                .font(mono ? .system(.body, design: .monospaced) : .body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }
}

/// Sektionsoverskrift i samme stil på alle skærme (Peek).
struct Caption: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 6)
    }
}

/// Rum og forbindelsesprik
struct TopBar: View {
    let room: String
    let dot: Color
    var trailing: String = ""
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(dot).frame(width: 8, height: 8)
            Text("rum: \(room)")
            Image(systemName: "pencil").imageScale(.small)
            Spacer()
            Text(trailing)
        }
        .contentShape(Rectangle())
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}

/// Tryk på rummet: skift eller kopiér det (samme rum på begge telefoner)
struct RoomEditor: ViewModifier {
    @EnvironmentObject var model: AppModel
    @Binding var isPresented: Bool
    @State private var draft = ""

    func body(content: Content) -> some View {
        content
            .alert("Rum", isPresented: $isPresented) {
                TextField("rum", text: $draft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Brug") { if KeysConfig.clean(draft).count >= 3 { model.cfg.room = draft } }
                Button("Kopiér") { copyToPasteboard(model.cfg.roomClean) }
                Button("Annullér", role: .cancel) {}
            } message: {
                Text("Samme rum på begge telefoner.")
            }
            .onChange(of: isPresented) { _, on in if on { draft = model.cfg.roomClean } }
    }
}

extension View {
    func roomEditor(_ isPresented: Binding<Bool>) -> some View { modifier(RoomEditor(isPresented: isPresented)) }
}

extension KeysRelay.Status {
    var color: Color {
        switch self {
        case .online: return .green
        case .connecting: return .yellow
        case .offline: return .red
        case .off: return .gray
        }
    }
    var text: String {
        switch self {
        case .online: return "forbundet"
        case .connecting: return "forbinder …"
        case .offline: return "offline"
        case .off: return ""
        }
    }
}

extension AppModel.Check {
    var color: Color {
        switch self {
        case .ok: return .green
        case .checking: return .yellow
        case .bad: return .red
        case .unknown: return .gray
        }
    }
}

/// Helsort skærm (Skjul). Dobbelttryk hvor som helst lukker.
struct BlackScreen: View {
    var close: () -> Void
    var body: some View {
        Color.black
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture(count: 2, perform: close)
            .statusBarHidden(true)
            .persistentSystemOverlays(.hidden)
    }
}

/// "sk-i9em…" så emnet ikke kan læses over skulderen
func masked(_ s: String) -> String {
    s.count <= 6 ? s : String(s.prefix(6)) + "…"
}

func copyToPasteboard(_ s: String) {
    UIPasteboard.general.string = s
    UINotificationFeedbackGenerator().notificationOccurred(.success)
}
