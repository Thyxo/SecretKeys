import SwiftUI

/// Sådan virker det: kort, én ting pr. række. Detaljer står i README.
struct GuideView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List {
            Section {
                RowLabel("Tilskueren skriver", icon: "iphone", color: .gray,
                         detail: "På din telefon, i en ægte app: Google, Spotify, Noter …")
                RowLabel("Tastaturet sender teksten", icon: "arrow.up.forward", color: .blue,
                         detail: "Lydløst til relæet, mens der skrives og ved retur.")
                RowLabel("Du læser den", icon: "eye.fill", color: .blue,
                         detail: "Peek-fanen på din anden telefon, samme rum.")
                RowLabel("Kun en del af navnet?", icon: "person.fill.questionmark", color: .orange,
                         detail: "Slå Fuldt navn til under Indstillinger, Peek. Så viser Peek det mest sandsynlige navn og andre bud.")
            } header: {
                Text("Peek")
            } footer: {
                Text("Kræver Fuld adgang. Uden net sendes intet, og tastaturet viser ingen fejl.")
            }

            Section {
                RowLabel("Force", icon: "textformat", color: .purple,
                         detail: "Hvert tryk skriver næste bogstav i dit ord.")
                RowLabel("Bogstaver", icon: "textformat.abc", color: .indigo,
                         detail: "Akrostikon: tilskuerne maser bogstaver linje for linje. Force-ordet står lodret på deres tal.")
                RowLabel("Note-liste", icon: "list.bullet", color: .green,
                         detail: "Tilskueren trykker på en linje i Noter. Linjen sendes.")
                RowLabel("Notifikation", icon: "bell.fill", color: .red,
                         detail: "Færdig tekst som notifikation via ntfy.")
                RowLabel("Spøgelse", icon: "wand.and.stars", color: .teal,
                         detail: "Tastaturet skriver selv. Tryk en tast for at stoppe.")
            } header: {
                Text("Effekter")
            }

            Section {
                RowLabel("Fake Google", icon: "magnifyingglass", color: .blue,
                         detail: "Tilskuerens færdige ord søges på Fake Google på en anden telefon. Fake Google skal stå på rummet keys.")
                RowLabel("Peek-appen", icon: "paperplane.fill", color: .orange,
                         detail: "Send et ord fra Peek. Tastaturet skriver det som force, spøgelse eller indsat tekst.")
            } header: {
                Text("Andre apps")
            } footer: {
                Text("Alle apps bruger samme rum: keys.")
            }

            Section {
                RowLabel("Start", icon: "lock.iphone", color: .orange,
                         detail: "Perform-fanen → Perform. Giv telefonen til tilskueren.")
                RowLabel("Redigér", icon: "paintbrush.fill", color: .purple,
                         detail: "Låseskærm → Redigér. Tryk på uret for skrift og farve, træk i hjørnet for højde. Tryk på dato, top og knapper for at rette dem.")
                RowLabel("ClockPlus", icon: "clock.arrow.2.circlepath", color: .orange,
                         detail: "Klokken går forud, viser din forudsigelse eller det klokkeslæt, tilskueren skriver.")
                RowLabel("Tilbage til rigtig tid", icon: "clock.fill", color: .blue,
                         detail: "2 tryk på uret: det tæller synligt på plads. Vælg selv sted, tryk, lydknap eller Action-knap under ClockPlus. Hold på uret = usynligt tastatur (1437 = 14.37).")
                RowLabel("Notifikationer", icon: "bell.badge.fill", color: .red,
                         detail: "Klokke-knappen i editoren. Flet ordet, koden eller sangen ind, så er notifikationen afsløringen. Klip rigtige app-ikoner ud af et screenshot af hjemmeskærmen.")
                RowLabel("Flere låseskærme", icon: "square.on.square", color: .blue,
                         detail: "Låseskærm → Ny. Tryk på en for at bruge den. \"…\" på kortet = omdøb, kopiér eller slet.")
                RowLabel("Koden", icon: "circle.grid.3x3.fill", color: .gray,
                         detail: "Stryg op og tast. Hvert ciffer går live til uret og Peek.")
                RowLabel("Oplåsning", icon: "lock.open.fill", color: .green,
                         detail: "Din kode, tilskuerens tal, samme tal anden gang eller forsøg nr. N. Forkert kode ryster.")
                RowLabel("Omregning", icon: "calendar", color: .red,
                         detail: "Koden som dato (110410 = 11. april 2010) eller som spillekort.")
                RowLabel("Hjemmeskærm", icon: "apps.iphone", color: .blue,
                         detail: "Efter oplåsning: din egen hjemmeskærm fra 3 screenshots. 3 tryk på et tomt sted = lås igen.")
                RowLabel("Røde tal", icon: "app.badge.fill", color: .red,
                         detail: "Tallene på de valgte ikoner, læst fra venstre, er tilskuerens tal.")
                RowLabel("Ud", icon: "hand.tap.fill", color: .purple,
                         detail: "Hold 1 sek. øverst til højre, på et område så stort som et app-ikon.")
            } header: {
                Text("Låseskærm")
            }

            Section {
                RowLabel("Peek på uret", icon: "applewatch", color: .red,
                         detail: "Teksten vises stort, og uret vibrerer 2 gange, når tilskueren er færdig.")
                RowLabel("Urskiver", icon: "applewatch.watchface", color: .orange,
                         detail: "Tryk Perform på uret. Peeket står i skivens egne felter. Uret-ikonet ved siden af vælger skive.")
                RowLabel("Tegn din egen", icon: "paintbrush.fill", color: .purple,
                         detail: "Perform-fanen → Ny skive. Start tom, fra en skabelon eller med et screenshot som baggrund.")
                RowLabel("Flere peeks", icon: "eye.fill", color: .blue,
                         detail: "Tryk + og vælg ord, kode, sang, Noter+ og mere. Så mange du vil på samme skive.")
                RowLabel("ClockPlus på uret", icon: "clock.arrow.2.circlepath", color: .orange,
                         detail: "Egen skive → tryk på klokkeslættet → Indhold → ClockPlus. \"Som telefon\" viser låseskærmens tid. Dobbelttryk på skiven ruller til rigtig tid.")
                RowLabel("Placér", icon: "arrow.up.and.down.and.arrow.left.and.right", color: .gray,
                         detail: "Træk på skiven, eller brug pilene. Pilene kan stoppe ved linjerne. Tryk igen = laget under.")
                RowLabel("Grupper", icon: "link", color: .teal,
                         detail: "Lag → Vælg flere → Gruppér. Så flyttes fx et ikon og et peek som én ting.")
                RowLabel("Sync", icon: "arrow.triangle.2.circlepath", color: .green,
                         detail: "Åbn SecretKeys på uret, så henter det selv skiverne. Driller det, så tryk Tjek igen i Perform-fanen.")
                RowLabel("Tilbage", icon: "hand.tap.fill", color: .purple,
                         detail: "Hold 1 sek. hvor som helst på skiven.")
            } header: {
                Text("Apple Watch")
            } footer: {
                Text("Uret henter rum og skiver fra appen, mens SecretKeys er åben på uret.")
            }

            Section {
                ForEach(BarGesture.allCases, id: \.self) { g in
                    LabeledContent {
                        Text(model.cfg.action(for: g).label)
                    } label: {
                        Text(g.label).monospacedDigit()
                    }
                }
            } header: {
                Text("Greb")
            } footer: {
                Text("Swipe på forslagsbjælken. Et kort tryk vælger ordet som normalt.")
            }

            Section {
                ToolRow(icon: "xmark", text: "Luk")
                ToolRow(icon: "character.cursor.ibeam", text: "Force til/fra")
                ToolRow(icon: "textformat.abc", text: "Bogstaver til/fra")
                ToolRow(icon: "lightbulb.fill", text: "Næste force-ord")
                ToolRow(icon: "paperplane.fill", text: "Peek til/fra")
                ToolRow(icon: "list.bullet", text: "Note-liste til/fra")
                ToolRow(icon: "scribble", text: "Spøgelse")
                ToolRow(icon: "command", text: "Genvej")
                ToolRow(icon: "info.circle", text: "Info: rum, status, sidst sendt")
            } header: {
                Text("Værktøjer i bjælken")
            } footer: {
                Text("Orange = slået til.")
            }

            Section {
                Text("Ingen peek: tjek Klar-fanen og samme rum på begge telefoner.")
                Text("Ændringer når ikke tastaturet: luk og åbn tastaturet, eller tryk ⓘ → Hent i tastaturet.")
                Text("Låseskærmen låser ikke op med tilskuerens tal: tjek at tallet blev skrevet i rummet keys.")
                Text("De røde tal står forkert: Perform → Røde tal, træk i et tal eller tryk Nulstil placering.")
                Text("Bjælken flugter ikke: justér Topafstand under Indstillinger → Tastatur.")
                Text("Vibrerer når den ikke skal: slå Hemmelig vibration fra under Indstillinger → Tastatur.")
            } header: {
                Text("Fejlfinding")
            }
            .font(.subheadline)
        }
        .navigationTitle("Sådan virker det")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ToolRow: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.orange)
                .frame(width: 29)
            Text(text)
        }
    }
}
