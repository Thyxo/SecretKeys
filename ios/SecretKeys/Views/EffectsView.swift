import SwiftUI
import UIKit

/// Indstillinger for effekterne. Alt gemmes straks (og sendes til tastaturet via App Group / synk-kode).
struct EffectsView: View {
    @EnvironmentObject var model: AppModel
    @State private var newWord = ""
    @State private var notifyCopied = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Rum", text: $model.cfg.room)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Toggle("Peek (send det skrevne)", isOn: $model.cfg.peek)
                    Toggle("Send som færdig når tastaturet lukkes", isOn: $model.cfg.peekOnClose)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Sendes til").font(.caption).foregroundStyle(.secondary)
                        Text(model.cfg.endpoint)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                    }
                } header: {
                    Text("Peek")
                } footer: {
                    Text("Samme relæ som Fake Google, Bio og Mosaik. Brug samme rum i Peek-appen (eller Peek-fanen her på en anden telefon). Retur sender `google.q`, så Bio kan sætte tanken i din Instagram-bio. Se Guide.")
                }

                Section {
                    Toggle("Markør-peek", isOn: $model.cfg.cursorPeek)
                    Picker("Send", selection: $model.cfg.cursorWord) {
                        Text("Hele linjen").tag(false)
                        Text("Kun ordet").tag(true)
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Note-liste")
                } footer: {
                    Text("Når markøren står stille i en linje (fx en liste i Noter), sendes linjen til Peek. Punkttegn, tal og flueben fjernes.")
                }

                Section {
                    Toggle("Send notifikation", isOn: $model.cfg.notify)
                    TextField("Emne", text: $model.cfg.ntfyTopic)
                        .font(.system(.footnote, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Titel (tom = ingen)", text: $model.cfg.notifyTitle)
                    Button(notifyCopied ? "Kopieret ✓" : "Kopiér emnet") {
                        UIPasteboard.general.string = model.cfg.topicClean
                        notifyCopied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { notifyCopied = false }
                    }
                    Button("Send test-notifikation") { model.testNotify() }
                        .disabled(!model.cfg.hasTopic)
                    if !model.notifyResult.isEmpty {
                        Text(model.notifyResult).font(.footnote).foregroundStyle(.secondary)
                    }
                    Link("Hent ntfy i App Store", destination: URL(string: "https://apps.apple.com/app/ntfy/id1625396347")!)
                } header: {
                    Text("Notifikation (ur)")
                } footer: {
                    Text("Den færdige tekst (retur, luk, markør) sendes som push via ntfy.sh. Installér ntfy på din ANDEN telefon og abonnér på emnet. Uret, der er parret med den, får den også. Se Guide.")
                }

                Section {
                    ForEach(BarGesture.allCases, id: \.self) { g in
                        Picker(g.label, selection: model.gestureBinding(g)) {
                            ForEach(GestureAction.allCases, id: \.self) { a in
                                Text(a.label).tag(a)
                            }
                        }
                    }
                    Button("Standardgreb") {
                        model.cfg.gestures = Dictionary(uniqueKeysWithValues: GestureAction.defaults.map { ($0.key.rawValue, $0.value.rawValue) })
                    }
                } header: {
                    Text("Hemmelige greb")
                } footer: {
                    Text("Grebene laves på forslagsbjælken over tasterne. Et kort tryk vælger ordet som normalt.")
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
                    Text("Når force er aktiv, skriver hvert tastetryk næste bogstav i ordet, uanset hvilken tast tilskueren rammer. Slet går tilbage. Slå til/fra med et greb (standard: swipe ned på 1. ord).")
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
                    Text("Standard: swipe ned på 3. ord. Teksten skrives af sig selv, og tasterne lyser op, som om nogen skrev.")
                }

                Section {
                    TextField("Genvejens navn", text: $model.cfg.shortcutName)
                    Toggle("Kør genvejen med teksten ved retur", isOn: $model.cfg.shortcutOnReturn)
                } header: {
                    Text("Genvej")
                } footer: {
                    Text("Genvejen får det skrevne som input. Kør den med ⌘ i værktøjslinjen eller et greb.")
                }

                Section {
                    Toggle("Popup over tasterne", isOn: $model.cfg.popups)
                    Toggle("Haptik", isOn: $model.cfg.haptics)
                    Toggle("Klik-lyd", isOn: $model.cfg.clicks)
                    Toggle("\"DA\" på mellemrumstasten", isOn: $model.cfg.showLang)
                    Toggle("Forslag", isOn: $model.cfg.predictions)
                    Toggle("Autokorrektur", isOn: $model.cfg.autocorrect)
                    Toggle("Egen baggrundsfarve", isOn: $model.cfg.solidBackground)
                    HStack {
                        Text("Topafstand")
                        Slider(value: $model.cfg.topTrim, in: 0...24, step: 1)
                        Text("\(Int(model.cfg.topTrim)) pt").monospacedDigit().frame(width: 44)
                    }
                } header: {
                    Text("Udseende")
                } footer: {
                    Text("Topafstand: iOS 26 lægger luft over tredjepartstastaturer. 16 pt får bjælken til at flugte med Apples tastatur. Gælder næste gang tastaturet åbnes.")
                }

                Section {
                    TextField("Relæ", text: $model.cfg.relay)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.footnote)
                    TextField("ntfy-server", text: $model.cfg.ntfyServer)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.footnote)
                } header: {
                    Text("Avanceret")
                }
            }
            .navigationTitle("Effekter")
            .dismissableKeyboard()
        }
    }
}
