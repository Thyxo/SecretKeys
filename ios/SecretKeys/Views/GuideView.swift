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
                RowLabel("Ur", icon: "applewatch", color: .red,
                         detail: "Færdig tekst som notifikation via ntfy.")
                RowLabel("Spøgelse", icon: "wand.and.stars", color: .teal,
                         detail: "Tastaturet skriver selv. Tryk en tast for at stoppe.")
            } header: {
                Text("Effekter")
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
                Text("Ændringer når ikke tastaturet: luk og åbn tastaturet. Er Synk ikke grøn under Klar, så tryk Synk.")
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
