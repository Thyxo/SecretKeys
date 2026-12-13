import SwiftUI

/// Indstillinger for effekterne. Alt gemmes straks (og sendes til tastaturet via App Group / synk-kode).
struct EffectsView: View {
    @EnvironmentObject var model: AppModel
    @State private var newWord = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Rum", text: $model.cfg.room)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Toggle("Peek (send det skrevne)", isOn: $model.cfg.peek)
                    Toggle("Send som færdig når tastaturet lukkes", isOn: $model.cfg.peekOnClose)
                } header: {
                    Text("Peek")
                } footer: {
                    Text("Samme relæ som Fake Google, Bio og Mosaik. Brug samme rum i Peek-appen (eller Peek-fanen her på en anden telefon). Retur sender `google.q`, så Bio kan sætte tanken i din Instagram-bio.")
                }

                Section {
                    Toggle("Force aktiv nu", isOn: $model.cfg.forceArmed)
                    Picker("Force-ord", selection: $model.cfg.forceIndex) {
                        ForEach(Array(model.cfg.forceWords.enumerated()), id: \.offset) { i, w in
                            Text(w).tag(i)
                        }
                    }
                    ForEach(Array(model.cfg.forceWords.enumerated()), id: \.offset) { i, w in
                        Text(w)
                            .swipeActions {
                                Button("Slet", role: .destructive) {
                                    model.cfg.forceWords.remove(at: i)
                                    model.cfg.forceIndex = min(model.cfg.forceIndex, max(0, model.cfg.forceWords.count - 1))
                                }
                            }
                    }
                    HStack {
                        TextField("Nyt force-ord", text: $newWord)
                        Button("Tilføj") {
                            let w = newWord.trimmingCharacters(in: .whitespaces)
                            guard !w.isEmpty else { return }
                            model.cfg.forceWords.append(w)
                            newWord = ""
                        }
                    }
                    if !model.cfg.liveForce.isEmpty {
                        HStack {
                            Text("Live-force: \(model.cfg.liveForce)")
                            Spacer()
                            Button("Ryd") { model.cfg.liveForce = "" }
                        }
                    }
                    Toggle("Kun én gang (slå fra når ordet er skrevet)", isOn: $model.cfg.forceOneShot)
                    Toggle("Mellemrumstasten tæller med", isOn: $model.cfg.forceSpace)
                    Picker("Inject fra Peek-appen", selection: $model.cfg.injectAction) {
                        Text("Bliver force-ord").tag("force")
                        Text("Spøgelsen skriver det").tag("ghost")
                        Text("Indsættes straks").tag("insert")
                        Text("Ignorér").tag("ignore")
                    }
                } header: {
                    Text("Force")
                } footer: {
                    Text("Når force er aktiv, skriver hvert tastetryk næste bogstav i ordet, uanset hvilken tast tilskueren rammer. Slet går tilbage. Hold 😀 på tastaturet for at slå til/fra.")
                }

                Section {
                    TextField("Tekst", text: $model.cfg.ghostText, axis: .vertical)
                    HStack {
                        Text("Fart")
                        Slider(value: $model.cfg.ghostSpeed, in: 0.5...2.5, step: 0.25)
                        Text(String(format: "%.2g×", model.cfg.ghostSpeed)).monospacedDigit().frame(width: 44)
                    }
                } header: {
                    Text("Spøgelse")
                } footer: {
                    Text("Hold ⏎ på tastaturet: teksten skrives af sig selv, og tasterne lyser op, som om nogen skrev.")
                }

                Section {
                    TextField("Genvejens navn", text: $model.cfg.shortcutName)
                    Toggle("Kør genvejen med teksten ved retur", isOn: $model.cfg.shortcutOnReturn)
                } header: {
                    Text("Genvej")
                } footer: {
                    Text("Genvejen får det skrevne som input. Hold venstre del af forslagsbjælken for at køre den når som helst.")
                }

                Section("Udseende") {
                    Toggle("Popup over tasterne", isOn: $model.cfg.popups)
                    Toggle("Haptik", isOn: $model.cfg.haptics)
                    Toggle("Klik-lyd", isOn: $model.cfg.clicks)
                    Toggle("\"DA\" på mellemrumstasten", isOn: $model.cfg.showLang)
                    Toggle("Forslag", isOn: $model.cfg.predictions)
                    Toggle("Autokorrektur", isOn: $model.cfg.autocorrect)
                    Toggle("Egen baggrundsfarve", isOn: $model.cfg.solidBackground)
                }

                Section {
                    TextField("Relæ", text: $model.cfg.relay)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.footnote)
                } header: {
                    Text("Avanceret")
                }
            }
            .navigationTitle("Effekter")
        }
    }
}
