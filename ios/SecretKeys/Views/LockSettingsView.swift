// Indstillinger for den falske låseskærm: baggrund, ur (skrift og akser), koden, hjemmeskærm og urskive.
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct LockSettingsView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var lock: LockModel
    @State private var photo: PhotosPickerItem?
    @State private var importing = false
    @State private var fontMessage = ""
    @State private var wallMessage = ""

    var body: some View {
        Form {
            Section {
                LockPreview(lock: lock)
                    .frame(height: 300)
                    .frame(maxWidth: .infinity)
                    .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 12, trailing: 0))
                Button { model.startPerform() } label: {
                    RowLabel("Perform", icon: "lock.iphone", color: .orange, detail: "Hold øverst til højre = ud")
                }
            }

            Section {
                PhotosPicker(selection: $photo, matching: .images, photoLibrary: .shared()) {
                    RowLabel(lock.wallpaper == nil ? "Vælg baggrund" : "Skift baggrund", icon: "photo", color: .blue)
                }
                if lock.wallpaper != nil {
                    ValueSlider(title: "Mørkere", value: $lock.s.dim, range: 0...0.5, text: pct(lock.s.dim))
                    ValueSlider(title: "Sløring bag koden", value: $lock.s.passcodeBlur, range: 0...1, text: pct(lock.s.passcodeBlur))
                    Button(role: .destructive) { lock.removeWallpaper() } label: { RowLabel("Fjern baggrund", icon: "trash", color: .red) }
                }
                if !wallMessage.isEmpty { Text(wallMessage).font(.footnote).foregroundStyle(.orange) }
            } header: { Text("Baggrund") } footer: {
                Text("Alle billeder kan bruges. Tag fx et screenshot af din egen låseskærm uden ur, eller brug det samme billede som din rigtige baggrund.")
            }

            Section {
                Button { importing = true } label: {
                    RowLabel(lock.fonts.isEmpty ? "Hent ur-skrifterne" : "Hent skrifter igen", icon: "textformat", color: .purple,
                             detail: "\(lock.fonts.count) af \(LockFontInfo.all.count) hentet")
                }
                if !fontMessage.isEmpty { Text(fontMessage).font(.footnote).foregroundStyle(.secondary) }
                Picker("Skrift", selection: $lock.s.font) {
                    ForEach(LockFontInfo.all, id: \.id) { f in
                        Text(lock.fonts.contains(f.id) ? f.name : f.name + " (mangler)").tag(f.id)
                    }
                }
                ValueSlider(title: "Størrelse", value: $lock.s.clockSize, range: 120...320, step: 1, text: "\(Int(lock.s.clockSize)) pt")
                ValueSlider(title: "Vægt", value: $lock.s.clockWeight, range: 100...1000, step: 10, text: "\(Int(lock.s.clockWeight))")
                ValueSlider(title: "Strækning", value: $lock.s.clockHeight, range: 100...500, step: 5, text: "\(Int(lock.s.clockHeight))")
                ValueSlider(title: "Bredde", value: $lock.s.clockWidth, range: 30...150, step: 1, text: "\(Int(lock.s.clockWidth))")
                ValueSlider(title: "Placering", value: $lock.s.clockY, range: -40...120, step: 1, text: "\(Int(lock.s.clockY)) pt")
                Picker("Skilletegn", selection: $lock.s.clockSep) {
                    Text("10.47").tag(".")
                    Text("10:47").tag(":")
                }
                Toggle("Glas", isOn: $lock.s.clockGlass)
                ValueSlider(title: lock.s.clockGlass ? "Glassets styrke" : "Dækning", value: $lock.s.clockOpacity,
                            range: 0.3...1, text: pct(lock.s.clockOpacity))
                Button("Nulstil uret") {
                    let d = LockSettings()
                    lock.s.clockSize = d.clockSize; lock.s.clockWeight = d.clockWeight; lock.s.clockHeight = d.clockHeight
                    lock.s.clockWidth = d.clockWidth; lock.s.clockY = d.clockY; lock.s.clockOpacity = d.clockOpacity
                }
                if !lock.fonts.isEmpty {
                    Button("Slet skrifterne", role: .destructive) { lock.removeFonts() }
                }
            } header: { Text("Uret") } footer: {
                Text("Vælg zip-filen \"iOS 26.3 Clock Fonts\" (eller .otf-filerne) i Filer. Den gemmes i appen. Standard er målt på iOS 26. Strækning virker med SF Adaptive og New York. Glas lader baggrunden skinne igennem cifrene.")
            }

            Section {
                Picker("Cifre", selection: $lock.s.codeLength) {
                    Text("4").tag(4)
                    Text("6").tag(6)
                }
                .pickerStyle(.segmented)
                Picker("Låser op", selection: $lock.s.unlock) {
                    Text("Din kode").tag("fixed")
                    Text("Tilskuerens tal").tag("typed")
                    Text("Samme tal anden gang").tag("repeat")
                    Text("Et bestemt forsøg").tag("attempt")
                    Text("Aldrig").tag("never")
                }
                if lock.s.unlock == "fixed" {
                    LabeledContent("Din kode") {
                        TextField(String(repeating: "0", count: lock.s.length), text: $lock.s.fixedCode)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .font(.body.monospacedDigit())
                    }
                }
                if lock.s.unlock == "attempt" {
                    Stepper("Forsøg nr. \(lock.s.unlockAttempt)", value: $lock.s.unlockAttempt, in: 1...10)
                }
                Picker("Omregning", selection: $lock.s.convert) {
                    ForEach(LockConvert.modes, id: \.id) { Text($0.label).tag($0.id) }
                }
                Toggle("Send hvert ciffer live", isOn: $lock.s.sendLive)
            } header: { Text("Koden") } footer: {
                Text(codeHelp)
            }

            Section {
                FieldRow(title: "Overskrift", text: $lock.s.title, prompt: "Indtast kode")
                Toggle("Face ID-tekst", isOn: $lock.s.faceIDText)
                FieldRow(title: "Tekst nederst", text: $lock.s.footer, prompt: "ingen")
                Toggle("Dynamic Island", isOn: $lock.s.island)
            } header: { Text("Tekster") } footer: {
                Text("Dynamic Island fra: kun iPhonens egen island ses, og låsen står under den.")
            }

            Section {
                Toggle("Vis hjemmeskærm efter oplåsning", isOn: $lock.s.showHome)
                NavigationLink { HomeSetupView(home: lock.home) } label: {
                    RowLabel("Hjemmeskærm", icon: "apps.iphone", color: .blue, detail: lock.home.ready ? "Sat op" : "Ikke sat op")
                }
                NavigationLink { BadgeSetupView(lock: lock, home: lock.home) } label: {
                    RowLabel("Røde tal", icon: "app.badge.fill", color: .red, detail: lock.s.badges ? "Til" : "Fra")
                }
            } header: { Text("Oplåsning") } footer: {
                Text("Uden hjemmeskærm går telefonen tilbage til låseskærmen, når den låses op. På hjemmeskærmen: 3 tryk på et tomt sted = lås igen. Røde tal: ikonernes tal, læst fra venstre, er tilskuerens tal.")
            }

            Section {
                Picker("Urskive", selection: Binding(get: { lock.s.watchFace }, set: { lock.setWatchFace($0) })) {
                    Text("Aktivitet").tag("activity")
                    Text("Orange").tag("orange")
                    Text("Modulær").tag("modular")
                    Text("Musik").tag("music")
                }
            } header: { Text("Apple Watch") } footer: {
                Text("Tryk Perform på uret. Aktivitet: koden i de tre tal, ordet nederst. Orange: koden som digitalt ur, ordet nederst til venstre. Modulær: ord, kode og live-tekst i midten. Musik: sangen, der spiller på Hypnotisk lyd.")
            }

            Section {
                Text("Stryg op → kode-skærmen. Hver tast sendes til relæet (uret og Peek). Forkert kode ryster. Hold fingeren 1 sek. øverst til højre, på et område så stort som et app-ikon = ud af Perform (også på hjemmeskærmen).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: { Text("Hemmeligt") }
        }
        .navigationTitle("Låseskærm")
        .navigationBarTitleDisplayMode(.inline)
        .dismissableKeyboard()
        .onChange(of: photo) { _, item in
            guard let item else { return }
            photo = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self) else { wallMessage = "Billedet kunne ikke åbnes."; return }
                wallMessage = lock.setWallpaper(data) ? "" : "Billedet kunne ikke bruges."
            }
        }
        .onChange(of: lock.s.fixedCode) { _, v in
            let clean = String(v.filter(\.isNumber).prefix(6))
            if clean != v { lock.s.fixedCode = clean }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: fontTypes, allowsMultipleSelection: true) { r in
            switch r {
            case .success(let urls):
                let n = lock.importFonts(urls)
                fontMessage = n > 0 ? "✓ \(n) skrifter hentet" : "Ingen ur-skrifter fundet i filen."
                if n > 0, !lock.fonts.contains(lock.s.font), let f = LockFontInfo.all.first(where: { lock.fonts.contains($0.id) }) {
                    lock.s.font = f.id
                }
            case .failure: fontMessage = "Filen kunne ikke åbnes."
            }
        }
    }

    private var fontTypes: [UTType] {
        var t: [UTType] = [.zip, .font, .data]
        if let otf = UTType("public.opentype-font") { t.append(otf) }
        return t
    }

    private var codeHelp: String {
        var s: String
        switch lock.s.unlock {
        case "fixed": s = "Din kode låser op, alt andet ryster som forkert kode."
        case "typed": s = "Låser op med det tal, tilskueren skrev med SecretKeys, i Fake Google eller Noter+ (op til en halv time før)."
        case "repeat": s = "Tilskuerens første kode er forkert. Taster de samme tal igen, låser den op."
        case "attempt": s = "Forsøg nr. \(lock.s.unlockAttempt) låser op, uanset koden."
        default: s = "Koden låser aldrig op."
        }
        if let m = LockConvert.modes.first(where: { $0.id == lock.s.convert }), m.id != "tal" { s += " " + m.help }
        return s
    }

    private func pct(_ v: Double) -> String { "\(Int((v * 100).rounded())) %" }
}

/// Lille forhåndsvisning af låseskærmen (baggrund, dato og ur)
struct LockPreview: View {
    @ObservedObject var lock: LockModel

    var body: some View {
        let screen = UIScreen.main.bounds.size
        let k: CGFloat = 300 / screen.height
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let c = Calendar.current.dateComponents([.hour, .minute, .weekday, .day, .month], from: ctx.date)
            ZStack(alignment: .top) {
                if let w = lock.wallpaper {
                    Image(uiImage: w).resizable().scaledToFill()
                        .frame(width: screen.width * k, height: 300).clipped()
                } else {
                    LinearGradient(colors: [Color(red: 0.05, green: 0.10, blue: 0.28), Color(red: 0.80, green: 0.38, blue: 0.36)],
                                   startPoint: .top, endPoint: .bottom)
                }
                Color.black.opacity(lock.s.dim)
                VStack(spacing: 0) {
                    Text(LockLogic.dateLine(weekday: c.weekday ?? 1, day: c.day ?? 1, month: c.month ?? 1))
                        .font(.system(size: 22 * k, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.95))
                        .frame(height: 26 * k)
                        .padding(.top, (93 - 13) * k * screen.height / 852)
                    ClockGlyphs(text: LockLogic.time(hour: c.hour ?? 0, minute: c.minute ?? 0, sep: lock.s.clockSep),
                                font: lock.clockFont(size: 200), color: .white, height: CGFloat(lock.s.clockSize) * k * screen.height / 852,
                                rev: lock.fontRev)
                        .frame(height: CGFloat(lock.s.clockSize) * k * screen.height / 852)
                        .opacity(lock.s.clockGlass ? 0.75 * lock.s.clockOpacity : lock.s.clockOpacity)
                        .padding(.top, (114 - 93 - 13 + CGFloat(lock.s.clockY)) * k * screen.height / 852)
                    Spacer(minLength: 0)
                }
            }
            .frame(width: screen.width * k, height: 300)
            .clipShape(RoundedRectangle(cornerRadius: 34 * k * 3, style: .continuous))
        }
    }
}
