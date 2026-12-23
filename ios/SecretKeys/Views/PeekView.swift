import SwiftUI
import UIKit

/// Peek på telefon nr. 2: stor tekst, live-linje, seneste, og Send/Nulstil/Skjul i bunden (som Peek-appen).
struct PeekView: View {
    @EnvironmentObject var model: AppModel
    @State private var hidden = false
    @State private var sending = false
    @State private var editRoom = false

    private var last: AppModel.Peeked? { model.history.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TopBar(room: model.cfg.roomClean, dot: model.relayStatus.color, trailing: model.relayStatus.text)
                .onTapGesture { editRoom = true }
            Spacer(minLength: 0)
            Text(model.liveText.isEmpty ? " " : "✎ " + model.liveText)
                .font(.title2)
                .foregroundStyle(.orange)
                .lineLimit(2)
            Text(last?.text ?? "—")
                .font(.system(size: 64, weight: .bold))
                .minimumScaleFactor(0.3)
                .lineLimit(3)
                .textSelection(.enabled)
            if model.fullName, let g = model.person, let t = last?.text, g.fits(t), !g.full { PersonBox(guess: g) { model.pick($0) } }
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                Text(meta(ctx.date)).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)

            if model.history.count > 1 {
                Caption("Seneste")
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(model.history.dropFirst()) { h in
                            HStack {
                                Text(h.text).lineLimit(1)
                                Spacer()
                                Text(h.at, style: .time).font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 9)
                            Divider()
                        }
                    }
                }
                .frame(maxHeight: 170)
            }

            HStack(spacing: 10) {
                Button { sending = true } label: { Text("Send").frame(maxWidth: .infinity) }
                Button { model.resetPeek() } label: { Text("Nulstil").frame(maxWidth: .infinity) }
                Button { hidden = true } label: { Text("Skjul").frame(maxWidth: .infinity) }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding()
        .roomEditor($editRoom)
        .sheet(isPresented: $sending) {
            SendSheet()
                .environmentObject(model)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $hidden) { BlackScreen { hidden = false } }
    }

    /// "for 12 s siden · note-liste · tastet: abc"
    private func meta(_ now: Date) -> String {
        guard let h = last else { return "Venter på tekst …" }
        let s = max(0, Int(now.timeIntervalSince(h.at)))
        var parts = [s < 60 ? "for \(s) s siden" : "for \(s / 60) min siden"]
        if h.cursor { parts.append("note-liste") }
        if !h.real.isEmpty && h.real != h.text { parts.append("tastet: \(h.real)") }
        return parts.joined(separator: " · ")
    }
}

/// Skrev tilskueren kun en del af et navn: det mest sandsynlige hele navn, og de andre bud (tryk = det rigtige)
struct PersonBox: View {
    let guess: PersonGuess
    let pick: (PersonGuess.Person) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !guess.weak {
                VStack(alignment: .leading, spacing: 2) {
                    Text(guess.best.name + "?").font(.title.weight(.semibold)).foregroundStyle(.orange)
                        .minimumScaleFactor(0.5).lineLimit(2)
                    if !guess.best.desc.isEmpty {
                        Text(guess.best.desc).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(guess.all.filter { guess.weak || $0.id != guess.best.id }) { p in
                        Button { pick(p) } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(p.name).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                                Text(p.desc.isEmpty ? " " : p.desc).font(.caption2).foregroundStyle(.secondary)
                            }
                            .lineLimit(1)
                            .frame(maxWidth: 190, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.14)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

/// Send et ord til tastaturet på tilskuerens telefon (samme rum, fuld adgang)
struct SendSheet: View {
    @EnvironmentObject var model: AppModel
    @State private var word = ""
    @FocusState private var focus: Bool

    private var empty: Bool { word.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Send til tastaturet").font(.headline)
            TextField("fx Paris", text: $word)
                .font(.title2)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.12)))
                .focused($focus)
                .submitLabel(.send)
                .onSubmit { if !empty { model.send("force", word) } }
            HStack(spacing: 8) {
                PillButton(title: "Force", icon: "character.cursor.ibeam", color: .purple) { model.send("force", word) }
                PillButton(title: "Spøgelse", icon: "wand.and.stars", color: .teal) { model.send("ghost", word) }
                PillButton(title: "Indsæt", icon: "text.insert", color: .gray) { model.send("insert", word) }
            }
            .disabled(empty)

            Caption("Force på tastaturet")
            HStack(spacing: 8) {
                PillButton(title: "Til", icon: "checkmark", color: .green) { model.send("arm") }
                PillButton(title: "Fra", icon: "xmark", color: .red) { model.send("disarm") }
            }

            Text(model.sendResult.isEmpty ? " " : model.sendResult)
                .font(.subheadline)
                .foregroundStyle(model.sendResult.hasPrefix("✗") ? .red : .secondary)
            Spacer(minLength: 0)
        }
        .padding()
        .padding(.top, 8)
        .onAppear { model.sendResult = ""; focus = true }
    }
}
