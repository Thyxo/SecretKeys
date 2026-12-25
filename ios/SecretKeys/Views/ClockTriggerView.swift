// Hvad starter nedtællingen, og hvor? Vælges på et billede af din egen låseskærm.
import SwiftUI
import UIKit

struct ClockTriggerSection: View {
    @ObservedObject var lock: LockModel

    var body: some View {
        Section {
            Picker("Berøring", selection: $lock.s.clock.rollTouch) {
                ForEach(ClockTrigger.touches, id: \.id) { Text($0.name).tag($0.id) }
            }
            if lock.s.clock.rollTouch != "none" {
                NavigationLink { ClockAreaView(lock: lock) } label: {
                    LabeledContent("Hvor", value: ClockTrigger.name(ClockTrigger.places, lock.s.clock.rollPlace))
                }
            }
            Picker("Lydstyrkeknap", selection: $lock.s.clock.rollVolume) {
                ForEach(ClockTrigger.volumes, id: \.id) { Text($0.name).tag($0.id) }
            }
            Toggle("Action-knappen", isOn: $lock.s.clock.rollAction)
            WaitRow(secs: $lock.s.clock.rollWait)
            Stepper(value: $lock.s.clock.rollAuto, in: 0...600, step: lock.s.clock.rollAuto >= 60 ? 15 : 5) {
                LabeledContent("Af sig selv", value: lock.s.clock.rollAuto == 0 ? "Fra" : "efter \(lock.s.clock.rollAuto) sek.")
            }
        } header: { Text("Start nedtællingen med") } footer: {
            Text(help)
        }
    }

    private var help: String {
        var t = "Du kan bruge flere på én gang."
        if lock.s.clock.rollWait > 0 { t += " Uret begynder at tælle \(Seconds.text(lock.s.clock.rollWait)) sek. efter, du har trykket." }
        if lock.s.clock.rollVolume != "none" { t += " Lydstyrken bliver, som den var." }
        if lock.s.clock.rollAction { t += " Action-knappen: iPhonens Indstillinger → Action-knap → Genvej → SecretKeys → Nedtælling. Den virker kun, mens Perform er åben." }
        if lock.s.clockHoldTaken { t += " Hold på uret starter nedtællingen, så det usynlige tastatur er fra." }
        return t
    }
}

/// Ventetiden: skriv et tal (også 2,5), eller brug − og +
private struct WaitRow: View {
    @Binding var secs: Double
    @State private var text = ""

    var body: some View {
        HStack(spacing: 8) {
            Text("Ventetid efter tryk")
            Spacer(minLength: 4)
            DraftField("0", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 52)
            Text("sek.").foregroundStyle(.secondary)
            Stepper("Ventetid efter tryk", onIncrement: { step(0.5) }, onDecrement: { step(-0.5) }).labelsHidden()
        }
        .onAppear { text = Seconds.text(secs) }
        .onChange(of: text) { _, t in if let v = Seconds.parse(t), v != secs { secs = v } }
    }

    private func step(_ d: Double) { text = Seconds.text(min(3600, max(0, secs + d))) }
}

/// Området på skærmen: færdige valg, eller træk rammen derhen, hvor den skal være
struct ClockAreaView: View {
    @ObservedObject var lock: LockModel
    @State private var from: ClockArea?

    private var area: ClockArea { lock.s.clockTouchArea }

    var body: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ClockTrigger.places, id: \.id) { p in
                        let on = lock.s.clock.rollPlace == p.id
                        Button { pick(p.id) } label: {
                            Text(p.name).font(.subheadline.weight(.medium))
                                .foregroundStyle(on ? Color.black : .white)
                                .padding(.horizontal, 14).frame(minHeight: 38)
                                .background(Capsule().fill(on ? Color.orange : Color(white: 0.25)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 20)
            }
            GeometryReader { g in
                let screen = UIScreen.main.bounds.size
                let h = min(g.size.height, g.size.width * 0.9 * screen.height / screen.width)
                let size = CGSize(width: screen.width * h / screen.height, height: h)
                LockPreview(lock: lock, height: h)
                    .allowsHitTesting(false)
                    .overlay(alignment: .topLeading) { frame(size) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Text("Træk i rammen for at flytte den, og i hjørnet for at ændre størrelsen. Rammen ses ikke under Perform.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 24)
        }
        .padding(.vertical, 12)
        .navigationTitle("Hvor på skærmen")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func pick(_ id: String) {
        // Eget område begynder dér, hvor rammen står nu
        if id == "own", lock.s.clock.rollPlace != "own", lock.s.clock.rollPlace != "all" { lock.s.clock.rollArea = area }
        lock.s.clock.rollPlace = id
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func frame(_ size: CGSize) -> some View {
        let a = area
        let w = CGFloat(a.w) * size.width, h = CGFloat(a.h) * size.height
        return RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.orange.opacity(0.28))
            .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.orange, lineWidth: 2) }
            .contentShape(Rectangle())
            .highPriorityGesture(drag(size) { s, dx, dy in ClockArea(x: s.x + dx, y: s.y + dy, w: s.w, h: s.h) })
            .overlay(alignment: .bottomTrailing) {
                Circle().fill(.orange).frame(width: 20, height: 20)
                    .overlay { Circle().stroke(.white, lineWidth: 2) }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .highPriorityGesture(drag(size) { s, dx, dy in
                        ClockArea(x: s.x, y: s.y, w: min(1 - s.x, s.w + dx), h: min(1 - s.y, s.h + dy))
                    })
                    .offset(x: 12, y: 12)
                    .accessibilityLabel("Størrelse")
            }
            .frame(width: w, height: h)
            .offset(x: CGFloat(a.x) * size.width, y: CGFloat(a.y) * size.height)
    }

    private func drag(_ size: CGSize, _ change: @escaping (ClockArea, Double, Double) -> ClockArea) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { v in
                let s = from ?? area
                from = s
                lock.s.clock.rollArea = change(s, Double(v.translation.width / size.width), Double(v.translation.height / size.height)).kept
                lock.s.clock.rollPlace = "own"
            }
            .onEnded { _ in from = nil }
    }
}
