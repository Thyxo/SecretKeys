import SwiftUI
import UIKit

/// Guide: hvordan peek, markør-peek, force, spøgelse og de hemmelige greb virker.
struct GuideView: View {
    @EnvironmentObject var model: AppModel
    @State private var copied = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        PracticeView()
                    } label: {
                        Label("Øvetilstand: træn grebene", systemImage: "figure.run")
                    }
                }

                Section {
                    Step(n: 1, icon: "iphone", title: "Tilskueren skriver",
                         text: "Din telefon med SecretKeys som tastatur. Tilskueren skriver i en ægte app: Google, Spotify, Noter, Beskeder …")
                    Step(n: 2, icon: "arrow.up.forward.circle", title: "Tastaturet sender teksten",
                         text: "Mens der skrives (ca. hvert 0,15 s) og igen ved retur eller når tastaturet lukkes. Det sker lydløst over internettet.")
                    Step(n: 3, icon: "eye", title: "Du læser den",
                         text: "På din anden telefon: åbn Peek-fanen her i SecretKeys (eller Peek-appen fra Fake Google) med samme rum. Teksten står live.")
                } header: {
                    Text("Sådan virker peek")
                } footer: {
                    Text("Eksempel: Du rækker telefonen til Mette i Netto-køen og beder hende google sin drømmeferie. Mens hun skriver \"Lofoten\", står det på din anden telefon.")
                }

                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Adresse").font(.caption).foregroundStyle(.secondary)
                        Text(model.cfg.endpoint)
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)
                    }
                    Button(copied ? "Kopieret ✓" : "Kopiér adressen") {
                        UIPasteboard.general.string = model.cfg.endpoint
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    }
                    Button("Send test til rummet") { model.testRelay() }
                    if let t = model.lastTest {
                        Text("Sendt kl. \(t.formatted(date: .omitted, time: .standard)). Åbn Peek-fanen: der skal stå \"Test fra SecretKeys-appen\".")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Hvor sendes det hen?")
                } footer: {
                    Text("""
                    Relæet er det samme som Fake Google, Bio og Mosaik bruger (magic-relay på Railway). Tastaturet skriver i rummet:
                    • googleLive.q: teksten mens der skrives
                    • google.q: den færdige tekst (via \"keys\" eller \"cursor\")
                    • keys.text / keys.real: det viste og det faktisk tastede (forskelligt under force)
                    Kræver Fuld adgang. Uden net eller uden rum sendes intet, og tastaturet viser ingen fejl.
                    """)
                }

                Section {
                    Text("1. Installér ntfy (gratis) på din ANDEN telefon, den der ligger i lommen.")
                    Text("2. Tryk + i ntfy og abonnér på dit emne: \(model.cfg.topicClean)")
                    Text("3. Slå \"Send notifikation\" til under Effekter og tryk \"Send test-notifikation\".")
                    Text("4. Når tilskueren trykker retur, lukker tastaturet eller rammer en linje i note-listen, vibrerer telefonen i lommen. Er dit ur parret med den, står teksten på uret.")
                } header: {
                    Text("Notifikation på uret")
                } footer: {
                    Text("Abonnér IKKE på den telefon, tilskueren holder: så dukker notifikationen op på skærmen. Uret viser kun notifikationer, når dens telefon er låst. Gratis ntfy.sh tillader ca. 250 beskeder om dagen. Emnet er hemmeligt: alle, der kender det, kan læse med.")
                }

                Section {
                    Text("Lav en note i Noter med en liste, én ting pr. linje: film, retter, byer i Danmark …")
                    Text("Tilskueren tænker på én og trykker på den for at \"tjekke, at den står der\". Markøren lander i linjen.")
                    Text("Efter 0,6 s sendes linjen (uden punkttegn, tal og flueben) til Peek. Du får den, før de har kigget op.")
                } header: {
                    Text("Note-liste (markør-peek)")
                } footer: {
                    Text("Slå til under Effekter → Markør-peek, med ☰ i værktøjslinjen eller med et greb. Vælg \"kun ordet\", hvis listen står på én linje (fx \"Aarhus, Odense, Aalborg\"). Sendes kun når linjen skifter.")
                }

                Section {
                    Text("Hvert tastetryk skriver næste bogstav i force-ordet, uanset hvilken tast der rammes. Slet går tilbage. Når ordet er skrevet, virker tastaturet normalt igen.")
                    Text("Live-force: skriv et ord i Peek-fanen på din anden telefon og tryk Force. Tastaturet giver ét tik, når det er modtaget.")
                } header: {
                    Text("Force")
                } footer: {
                    Text("Haptik: 1 tik = til, 2 tik = fra. Kræver Fuld adgang.")
                }

                Section {
                    Text("Tastaturet skriver selv din tekst. Tasterne lyser op, som om en usynlig skrev. Tryk på en tast for at stoppe.")
                } header: {
                    Text("Spøgelse")
                }

                Section {
                    ForEach(BarGesture.allCases, id: \.self) { g in
                        HStack(alignment: .firstTextBaseline) {
                            Text(g.label).font(.subheadline)
                            Spacer(minLength: 8)
                            Text(model.cfg.action(for: g).label)
                                .font(.subheadline.weight(.semibold))
                                .multilineTextAlignment(.trailing)
                        }
                    }
                } header: {
                    Text("Hemmelige greb")
                } footer: {
                    Text("Grebene laves på forslagsbjælken over tasterne. Et kort tryk vælger stadig ordet som normalt, så tilskueren ser intet. Skift grebene under Effekter.")
                }

                Section {
                    ToolRow(icon: "xmark", text: "Luk værktøjslinjen")
                    ToolRow(icon: "character.cursor.ibeam", text: "Force til/fra")
                    ToolRow(icon: "lightbulb.fill", text: "Næste force-ord")
                    ToolRow(icon: "paperplane.fill", text: "Peek til/fra")
                    ToolRow(icon: "list.bullet", text: "Markør-peek (note-liste) til/fra")
                    ToolRow(icon: "scribble", text: "Spøgelse skriver")
                    ToolRow(icon: "command", text: "Kør genvejen")
                    ToolRow(icon: "info.circle", text: "Info-menu: adresse, status, sidst sendt, force-ord, rum")
                } header: {
                    Text("Værktøjslinjen")
                } footer: {
                    Text("Åbnes med et greb (standard: swipe ned på det midterste ord). Orange = slået til. Den glider væk igen med ✕ eller ved panik.")
                }

                Section {
                    Text("Skriver tastaturet anderledes end Apples? Justér \"Topafstand\" under Effekter → Udseende, til bjælken flugter med en rigtig iPhone ved siden af.")
                    Text("Ingen peek? Tjek Fuld adgang, samme rum på begge telefoner og \"Send test\" ovenfor.")
                    Text("App Group virker ikke (SideStore)? Brug synk-koden under Opsæt efter hver ændring.")
                } header: {
                    Text("Fejlfinding")
                }
            }
            .navigationTitle("Guide")
        }
    }
}

private struct Step: View {
    let n: Int
    let icon: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(Color.accentColor.opacity(0.18)).frame(width: 34, height: 34)
                Image(systemName: icon).foregroundStyle(Color.accentColor)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("\(n). \(title)").font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct ToolRow: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).frame(width: 24).foregroundStyle(.orange)
            Text(text).font(.subheadline)
        }
    }
}
