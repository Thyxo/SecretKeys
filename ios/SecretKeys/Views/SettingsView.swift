import SwiftUI
import UIKit

/// Indstillinger. Det mest brugte øverst. Kun én sektion foldet ud fra start; åbne sektioner huskes.
/// Alt gemmes straks og når tastaturet via App Group eller synk-koden.
struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    private var watch: WatchLink { model.watch }
    @AppStorage("secretkeys.settings.open") private var openRaw = "force"
    @State private var newWord = ""
    @State private var letterWord = ""
    @State private var letterEvery = 3

    private var openSet: Binding<Set<String>> {
        Binding(get: { Set(openRaw.split(separator: ",").map(String.init)) },
                set: { openRaw = $0.sorted().joined(separator: ",") })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink { LockSettingsView(lock: model.lock) } label: {
                        RowLabel("Låseskærm", icon: "lock.iphone", color: .orange, detail: "Perform, baggrund, ur, kode og urskive")
                    }
                }
                forceSection
                lettersSection
                gestureSection
                peekSection
                noteSection
                watchSection
                ghostSection
                shortcutSection
                keyboardSection
                advancedSection
            }
            .navigationTitle("Indstillinger")
            .navigationBarTitleDisplayMode(.inline)
            .dismissableKeyboard()
        }
    }

    // MARK: Force

    private var forceSection: some View {
        FoldSection("Force", icon: "textformat", color: .purple, id: "force",
                    detail: model.cfg.forceArmed ? "Til · \(model.cfg.forceWord)" : "Fra", open: openSet) {
            Toggle("Force til", isOn: $model.cfg.forceArmed)
            if !model.cfg.liveForce.isEmpty {
                HStack {
                    Text("Live: \(model.cfg.liveForce)").fontWeight(.semibold)
                    Spacer()
                    Button("Ryd") { model.cfg.liveForce = "" }.buttonStyle(.borderless)
                }
            }
            ForEach(Array(model.cfg.forceWords.enumerated()), id: \.offset) { _, w in
                Button {
                    model.selectForceWord(w)
                } label: {
                    HStack {
                        Text(w).foregroundStyle(.primary)
                        Spacer()
                        if model.cfg.liveForce.isEmpty && model.cfg.forceWord == w {
                            Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .onDelete { model.deleteForceWords(at: $0) }
            HStack {
                TextField("Nyt ord", text: $newWord)
                    .submitLabel(.done)
                    .onSubmit(addWord)
                Button("Tilføj", action: addWord)
                    .buttonStyle(.borderless)
                    .disabled(newWord.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Toggle("Kun én gang", isOn: $model.cfg.forceOneShot)
            Toggle("Mellemrum tæller", isOn: $model.cfg.forceSpace)
            Picker("Ord fra Fake Google", selection: $model.cfg.injectAction) {
                Text("Force").tag("force")
                Text("Spøgelse").tag("ghost")
                Text("Indsæt").tag("insert")
                Text("Ignorér").tag("ignore")
            }
        } footer: {
            Text("Hvert tryk skriver næste bogstav i det valgte ord. Swipe til venstre på et ord for at slette.")
        }
    }

    private func addWord() {
        let w = newWord.trimmingCharacters(in: .whitespaces)
        guard !w.isEmpty else { return }
        model.cfg.forceWords.append(w)
        newWord = ""
    }

    // MARK: Bogstav-rutine

    private var lettersSection: some View {
        FoldSection("Bogstaver", icon: "textformat.abc", color: .indigo, id: "letters",
                    detail: model.cfg.lettersArmed ? "Til · \(model.letterSummary)" : "Fra", open: openSet) {
            Toggle("Bogstaver til", isOn: $model.cfg.lettersArmed)
            Picker("Rutine", selection: $model.cfg.lettersMode) {
                Text("Akrostikon").tag("acrostic")
                Text("Faste pladser").tag("slots")
            }
            .pickerStyle(.segmented)
            if model.cfg.acrostic {
                LabeledContent("Ord", value: model.cfg.forceWord.isEmpty ? "–" : model.cfg.forceWord)
                Stepper(value: $model.cfg.acroPos, in: 1...12) {
                    Text("Plads i hver linje: \(model.cfg.acroPos)").monospacedDigit()
                }
                Toggle("Første linje er din demo", isOn: $model.cfg.acroSkipFirst)
            } else {
                ForEach($model.cfg.letterSlots) { $slot in
                    HStack {
                        Stepper(value: $slot.pos, in: 1...99) {
                            Text("Plads \(slot.pos)").monospacedDigit()
                        }
                        TextField("A", text: Binding(
                            get: { slot.letter },
                            set: { slot.letter = String($0.filter { !$0.isWhitespace }.suffix(1)).uppercased() }))
                            .multilineTextAlignment(.center)
                            .font(.body.weight(.semibold))
                            .frame(width: 44)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                    }
                }
                .onDelete { model.deleteLetterSlots(at: $0) }
                Button("Tilføj plads") { model.addLetterSlot() }
                HStack {
                    TextField("Ord", text: $letterWord)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    Picker("Hver", selection: $letterEvery) {
                        ForEach(1...6, id: \.self) { Text("hver \($0).").tag($0) }
                    }
                    .labelsHidden()
                    Button("Lav") {
                        model.lettersFromWord(letterWord, every: letterEvery)
                        letterWord = ""
                    }
                    .buttonStyle(.borderless)
                    .disabled(letterWord.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            Toggle("Mellemrum tæller", isOn: $model.cfg.lettersSpaces)
            Toggle("Kun én gang", isOn: $model.cfg.lettersOneShot)
        } footer: {
            Text(model.cfg.acrostic
                 ? "Hver linje får næste bogstav i force-ordet på tilskuerens plads. Ordet læses lodret."
                 : "Tilskueren skriver frit. På de valgte pladser skriver tastaturet dit bogstav i stedet.")
        }
    }

    // MARK: Greb

    private var gestureSection: some View {
        FoldSection("Greb", icon: "hand.draw.fill", color: .orange, id: "gestures", open: openSet) {
            ForEach(BarGesture.allCases, id: \.self) { g in
                Picker(selection: model.gestureBinding(g)) {
                    ForEach(GestureAction.allCases, id: \.self) { a in Text(a.label).tag(a) }
                } label: {
                    Text(g.label).monospacedDigit()
                }
            }
            Button("Standard") { model.resetGestures() }
        } footer: {
            Text("Swipe på forslagsbjælken over tasterne. ↓ = ned på et forslag, → og ← = hen over bjælken.")
        }
    }

    // MARK: Peek

    private var peekSection: some View {
        FoldSection("Peek", icon: "eye.fill", color: .blue, id: "peek",
                    detail: model.cfg.peek ? "Til" : "Fra", open: openSet) {
            Toggle("Peek", isOn: $model.cfg.peek)
            FieldRow(title: "Rum", text: $model.cfg.room, prompt: KeysConfig.defaultRoom)
            Toggle("Send ved luk", isOn: $model.cfg.peekOnClose)
            Toggle("Vibration ved peek", isOn: $model.cfg.peekHaptics)
            Picker("Send til Fake Google", selection: $model.cfg.injectOut) {
                Text("Fra").tag("off")
                Text("Ved retur").tag("return")
                Text("Retur eller luk").tag("close")
            }
        } footer: {
            Text("Brug samme rum på begge telefoner. Send til Fake Google søger tilskuerens ord på den anden telefon, når de er færdige.")
        }
    }

    // MARK: Note-liste

    private var noteSection: some View {
        FoldSection("Note-liste", icon: "list.bullet", color: .green, id: "note",
                    detail: model.cfg.cursorPeek ? "Til" : "Fra", open: openSet) {
            Toggle("Note-liste", isOn: $model.cfg.cursorPeek)
            if model.cfg.cursorPeek {
                Picker("Send", selection: $model.cfg.cursorWord) {
                    Text("Linjen").tag(false)
                    Text("Ordet").tag(true)
                }
                .pickerStyle(.segmented)
            }
        } footer: {
            Text("Linjen, markøren står i, sendes til Peek. Brug en liste i Noter.")
        }
    }

    // MARK: Ur

    private var watchSection: some View {
        FoldSection("Ur", icon: "applewatch", color: .red, id: "watch",
                    detail: watch.installed ? "App på uret" : (model.cfg.notify ? "Notifikation" : "Fra"), open: openSet) {
            if watch.paired {
                HStack {
                    Text("App på uret")
                    Spacer()
                    Image(systemName: watch.installed ? "checkmark.circle.fill" : "xmark.circle")
                        .foregroundStyle(watch.installed ? .green : .secondary)
                }
                if watch.installed {
                    Button(watch.sent ? "Rum sendt ✓ · send igen" : "Send rum til uret") { model.sendRoomToWatch() }
                }
            }
            Toggle("Notifikation (ntfy)", isOn: $model.cfg.notify)
            if model.cfg.notify {
                HStack {
                    Text("Emne")
                    Spacer()
                    Text(masked(model.cfg.topicClean)).font(.body.monospaced()).foregroundStyle(.secondary)
                    Button("Kopiér") { copyToPasteboard(model.cfg.topicClean) }.buttonStyle(.borderless)
                }
                Button("Nyt emne") { model.newTopic() }
                FieldRow(title: "Titel", text: $model.cfg.notifyTitle, prompt: "ingen")
                Button("Send test") { model.testNotify() }
                    .disabled(!model.cfg.hasTopic)
                Link("Hent ntfy", destination: URL(string: "https://apps.apple.com/app/ntfy/id1625396347")!)
            }
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if !model.notifyResult.isEmpty { Text(model.notifyResult).fontWeight(.semibold) }
                Text(watch.installed ? "Uret henter selv tilskuerens tekst og vibrerer, når de er færdige." : "Abonnér på emnet i ntfy på din anden telefon. Uret viser det, når den er låst.")
            }
        }
    }

    // MARK: Spøgelse

    private var ghostSection: some View {
        FoldSection("Spøgelse", icon: "wand.and.stars", color: .teal, id: "ghost", open: openSet) {
            TextField("Tekst", text: $model.cfg.ghostText, axis: .vertical)
                .lineLimit(1...4)
            ValueSlider(title: "Fart", value: $model.cfg.ghostSpeed, range: 0.5...2.5, step: 0.25,
                        text: String(format: "%g×", model.cfg.ghostSpeed).replacingOccurrences(of: ".", with: ","))
        } footer: {
            Text("Tastaturet skriver teksten selv, og tasterne lyser op.")
        }
    }

    // MARK: Genvej

    private var shortcutSection: some View {
        FoldSection("Genvej", icon: "command", color: .gray, id: "shortcut", open: openSet) {
            FieldRow(title: "Navn", text: $model.cfg.shortcutName, prompt: "genvejens navn")
            Toggle("Kør ved retur", isOn: $model.cfg.shortcutOnReturn)
        } footer: {
            Text("Genvejen får det skrevne som input.")
        }
    }

    // MARK: Tastatur

    private var keyboardSection: some View {
        FoldSection("Tastatur", icon: "keyboard", color: .gray, id: "keyboard", open: openSet) {
            Toggle("Forslag", isOn: $model.cfg.predictions)
            Toggle("Autokorrektur", isOn: $model.cfg.autocorrect)
            Toggle("Hurtig skrivning", isOn: $model.cfg.fastTyping)
            Toggle("Swipe-skrivning", isOn: $model.cfg.swipeTyping)
            Toggle("Præcis skrivning", isOn: $model.cfg.smartTouch)
            Toggle("Vibration ved tryk", isOn: $model.cfg.haptics)
            Toggle("Hemmelig vibration", isOn: $model.cfg.signalHaptics)
            Toggle("Klik-lyd", isOn: $model.cfg.clicks)
            Toggle("Popup over tasterne", isOn: $model.cfg.popups)
            Toggle("\"DA\" på mellemrum", isOn: $model.cfg.showLang)
            Toggle("Egen baggrund", isOn: $model.cfg.solidBackground)
            ValueSlider(title: "Topafstand", value: $model.cfg.topTrim, range: 0...24, step: 1,
                        text: "\(Int(model.cfg.topTrim)) pt")
        } footer: {
            Text("Hurtig skrivning skriver bogstavet, når fingeren rammer. Topafstand 16 pt flugter med iOS 26 i Apples apps.")
        }
    }

    // MARK: Avanceret

    private var advancedSection: some View {
        FoldSection("Avanceret", icon: "gearshape.2.fill", color: .gray, id: "advanced", open: openSet) {
            FieldRow(title: "Relæ", text: $model.cfg.relay, mono: true)
            FieldRow(title: "ntfy", text: $model.cfg.ntfyServer, mono: true)
            LabeledContent("App Group", value: AppModel.groupShared ? "Virker" : "Ikke tilgængelig")
        } footer: {
            Text("Ændr kun relæ og ntfy-server, hvis du kører din egen.")
        }
    }
}
