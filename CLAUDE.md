# CLAUDE.md

<!-- Følger reglerne i https://github.com/Thyxo/Thyxo (AGENTS.md og guides/). -->

**SecretKeys**: et tredjeparts-tastatur, der ligner det danske iOS 26-tastatur til forveksling. Tilskueren skriver i en ægte app (Spotify, Google, Noter …), og tastaturet sender teksten til relæet (peek), skriver et forudvalgt ord (force), skriver selv (spøgelse) eller kører en iOS-genvej. Dansk UI. Se README.md.

Basis og fælles regler: https://github.com/Thyxo/Thyxo (guides/magi.md, guides/iphone-apps.md).
Plan, faser og hvad ejeren skal levere: PLAN.md (opdatér den efter hver runde).

## Byg og udgiv

- iOS: `cd ios && xcodegen generate`. To mål: `SecretKeys` (app) og `Keyboard` (app-extension, `com.apple.keyboard-service`). `Shared/` kompileres ind i begge.
- Test: `swiftc ios/Shared/Model/*.swift ios/Tests/main.swift -o /tmp/t && /tmp/t` (kører også på Linux).
- CI (`.github/workflows/ios.yml`): alle branches bygger og tester. **Kun `main`** laver Release og opdaterer `sidestore/apps.json`. **Hent `main` før du pusher** (CI committer selv). Hæv `MARKETING_VERSION` i `ios/project.yml` ved større ændringer.
- SideStore-source: `https://raw.githubusercontent.com/Thyxo/SecretKeys/main/sidestore/apps.json`
- CI signerer ad hoc med `ios/Entitlements/*.entitlements` (App Group), så SideStore kan se og registrere gruppen.

## Arkitektur

- `ios/Shared/Model/` – ren Swift (kun Foundation), testes: `Layout` (målte tal i `enum L`, taster pr. lag, hit-test), `Force` (`ForceEngine`, `LetterEngine` = faste pladser, `AcrosticEngine` = akrostikon (ordet lodret, ét bogstav pr. linje på tilskuerens plads), `Ghost`, `SeededRNG`), `Swipe` (`DanishWords`, `Keyboard.smartHit` = præcis skrivning, `Keyboard.gapHit` = tryk mellem tasterne (bogstavet der fortsætter et kendt ord), `Swipe.decode` = swipe-skrivning), `Emoji` (kategorier + dansk søgning), `TextRules` (auto-stort, dobbelt mellemrum, næste-ord-tabel), `Config` (`KeysConfig` + synk-kode `SK1:`), `RelayCodec` (felter og kommandoer), `SSEParser` (fra Fake Google).
- `ios/Shared/Relay/` – `Store` (UserDefaults + App Group, nyeste `rev` vinder), `KeysRelay` (SSE + POST).
- `ios/Keyboard/` – `KeyboardViewController` (al logik), `KeyboardView` (taster, popup, berøring, swipe-spor), `SuggestionBar`, `Panels` (info-menu uden rul, emoji-tastatur som iOS: 52 pt højere, søgning bruger bogstav-tasterne), `Theme` (målte farver).
- `ios/SecretKeys/` – SwiftUI-app med 4 faner: **Klar** (tjekliste: tastatur, fuld adgang + rum via `keysSeen`, relæ, synk; show-kort; Øv og "Sådan virker det"), **Peek** (som Peek-appen: stor tekst, Send-ark, Nulstil, Skjul), **Perform** (`StageView`: låseskærm, hjemmeskærm, røde tal, urskiver, Sync), **Indstillinger** (`FoldSection`er). Tryk udenfor lukker tastaturet (`KeyboardDismisser`).
- `ios/Ur/` – ur-appen (mål `KeysWatch`, watchOS 10, bundle `dk.thyxo.secretkeys.watchkitapp`). CI lægger den i `SecretKeys.app/Watch/` → `SecretKeys-Watch.ipa` (installeres med WatchBridge, se UR.md; SideStore-IPA'en er uden ur). Uret henter rummet hvert sekund (`UrPoller`), `UrPeek` (Shared/Model) vælger tekst, 2 vibrationer ved ny færdig tekst, `WKExtendedRuntimeSession` mindfulness = i gang op til 1 time. Appen sender rum/relæ med `WatchLink` (WatchConnectivity). Gratis profil = 3 apps pr. iPhone i alt (uanset Apple ID), derfor ingen separat ur-app. Fejl i ur-trinnet stopper ikke SideStore-udgivelsen. SideStore-sourcen peger på `SecretKeys-Watch.ipa` (ejeren bruger en SideStore-fork med Watch-understøttelse; almindelig SideStore signerer ikke `Watch/`); fejler ur-trinnet, bruges `SecretKeys.ipa`.
- Designsystem = ejerens andre apps (Penge Trick, MindTrace, Peek): `Views/Components.swift` (`RowIcon`/`RowLabel` 29×29 farvet ikon, `FoldSection`, `ValueSlider`, `PillButton`, `FieldRow`, `TopBar`, `Caption`, `StatusRow`). Inline titler, korte footers (én sætning), ingen udviklerord (feltnavne, URL'er) i UI'en, emnet maskeres. Tint orange.

## Relæ-felter (tilføj kun, ændr aldrig)

Skriver: `googleLive {q,at,done}` mens der skrives, `keysSeen {at,full}` når tastaturet åbnes (Klar-tjek), `google {q,at,via:"keys"|"cursor"}` ved retur/luk eller markør-peek, `keys {text,real,at,done,cursor?}`, `injectAck {id,at}`, `inject {id,q,at}` ved retur/luk når `injectOut` er til (tilskuerens ord → Fake Google; vælger de et forslag i appen (`hostText`: appen ændrer teksten uden tastetryk), tæller luk også som færdig; eget id gemmes i `Store.handled`, så tastaturet ikke kører det selv).
Appen skriver `keysTest {id,at}` (Test relæ: skriv og læs igen) og `keysSync {code,rev,at}` (indstillingerne som synk-kode) i rummet, i standardrummet og i rum brugt tidligere i kørslen.
Læser: `keysSync` (tages kun, hvis `rev` er nyere end tastaturets egen kopi), `inject {id,q,at}` (Peek-appens Send → force/spøgelse/indsæt efter `injectAction`), `keysCmd {id,at,force|ghost|insert|arm}` (SecretKeys-appen).
En kommando køres én gang (id gemt i `Store.handled`) og kun hvis den er under 15 min gammel.

## Hemmelig styring (tastaturet)

- Kun swipes på forslagsbjælken (`BarGesture` i `Gestures.swift`, kortlægning i `KeysConfig.gestures`, vælges i appen). Ingen hold-greb på tasterne (kun mellemrum = trackpad).
- Standard: ↓ 1. ord = force (1 tik til, 2 fra), ↓ 2. ord = værktøjslinje, ↓ 3. ord = spøgelse, → = næste force-ord, ← = panik.
- Værktøjslinjen (`ToolItem` i `SuggestionBar`) glider ind over forslagene: ✕, force, næste ord, peek, markør-peek, spøgelse, genvej, ⓘ info. Orange = til.
- Info-menuen (`InfoPanel`) viser endpoint, status, sidst sendt, force-ord, rum, Hent (appens indstillinger fra relæet, `keysSync`), test og et greb-overblik.
- Markør-peek (`cursorPeek`): `selectionDidChange` → 0,6 s → linjen/ordet (`TextRules.line/word`, punkttegn fjernet) sendes med `RelayCodec.cursorPatch` (`google.via:"cursor"`, `keys.cursor`).

- Fuldt navn (2.2, `AppModel.fullName`, standard fra, gemmes kun på telefonen): tastaturet kan ikke se et Google-forslag, hvis siden skifter, før feltet ændres. Peek i appen slår derfor den færdige tekst op (`PersonSearch`: Wikipedia + Wikidata, testes med faste svar; rigtige navne: `NAVNE=1 /tmp/t`) og skriver `person {q, at, ok, id, name, desc, full, weak, alts}` i rummet til uret. `PersonGuess` læser det; vises kun, når `q` er den samme som den færdige tekst. `weak` vises kun som bud i Peek, aldrig på uret. Et bud vises altid med "?" ved siden af det, der blev skrevet. Som peek på egne urskiver (2.6.1): feltet `person` viser `UrPeek.fullName` (også når de selv skrev hele navnet, "?" = svagt bud, tomt uden navn). Bruger den valgte skive feltet (`FaceDesign.uses`), slår uret selv op (`WatchModel.findName`), så det virker uden indstillingen og med telefonens app lukket. Et navn i rummet går forud.

- Notifikation (`notify`, `ntfyTopic`): færdig tekst (retur/luk/markør) POST'es til `ntfyServer/emne` (`KeysConfig.notifyURL`, `KeysRelay.notify`). Uden for relæ-kontrakten.
- Vibrationer: `haptics` (tastetryk), `signalHaptics` (hemmelige 1/2 tik ved greb), `peekHaptics` (retur der sender, Peek-fanen, ntfy-prioritet; knappen "Vibration" i info-menuen). Alle signaler går gennem `signal()`.
- Swipe-skrivning er slået fra, mens force eller bogstav-rutinen er slået til (hvert tryk skal tælle).
- Øvetilstand: appens øvefelt starter med `Practice.marker` (usynlige tegn). Kun når tastaturet ser den, viser bjælken greb, force-tæller, markør og sendt-status. Fjern aldrig markør-tjekket: tilskueren må ikke se det.

## Synk mellem app og tastatur

0. **Der er altid et rum**: tomt/for kort rum = `KeysConfig.defaultRoom` = `keys` (ejerens rum; Fake Google og Peek skal stå på samme rum, Fake Google med `?r=keys`). Med Fuld adgang forbinder tastaturet derfor altid, og appen lægger indstillingerne i rummet (`keysSync`), så resten kommer via relæet. Appen flyttede ét gang et gammelt automatisk `keys-…`-rum til `keys` (1.6).
1. App Group (`group.dk.thyxo.secretkeys`, navnet SideStore skriver i `ALTAppGroups`, eller navnet i `embedded.mobileprovision` (`Provision.bundleGroups`, til WatchBridge)).
2. Virker den ikke: synk-koden. Appen viser `SK1:…` i et felt; når tastaturet åbnes i feltet, læser det koden fra `documentContextBeforeInput`.
3. Tastaturets egen hemmelige menu.

## Låseskærm (Perform, 1.7)

- `ios/Shared/Model/Lock.swift` (testes): `LockSettings` (gemmes i appens UserDefaults `secretkeys.lock.v1`, ikke i KeysConfig; alle felter har standard ved læsning), `LockConvert` (tal, dato DDMM/DDMMÅÅ/DDMMÅÅÅÅ, kort CHaSeD), `LockLogic` (oplåsning: din kode / tilskuerens tal fra relæet / samme tal anden gang / forsøg nr. N / aldrig, relæ-patch, tid og dato som iOS).
- `App/LockModel.swift` (baggrund i Application Support, sløret kopi regnes én gang, Perform og relæ), `App/LockFonts.swift` (ur-skrifterne: importeres fra zip/.otf i appen, indlæses fra data uden registrering, akser wght/HGHT/wdth/opsz), `Views/PerformView.swift` (låseskærm, stryg op, kode-tastatur med Liquid Glass, oplåsning, hold øverst til højre = ud; iOS' egen statuslinje, island tegnes), `Views/LockSettingsView.swift`.
- `Home/`: falsk hjemmeskærm fra RePhoto (`HomeGeo` + analyse af 3 screenshots med ensfarvet baggrund, `HomeStore`, `FakeHomeView`, `HomeSetupView`). Samme filformat som webapps (`fakehome-setup`).
- Røde tal (1.8): `LockBadges` i Lock.swift (testes: læserækkefølge side/række/kolonne, 0 = "10", ramme som iOS: 37 % af ikonet, midt 7 % inde fra øverste højre hjørne, `badgeDX/DY/Scale` flytter alle). `badgeCells` = "side,række,kolonne". Tegnes i `FakeHomeUIView` (UILabels i `track`, glider med siden), opsætning i `Views/BadgeSetupView.swift`. Tallet: `LockModel.badgeNumber` (relæet live, koden eller fast). Ejeren tager screenshots med Kendetegn slået fra (gamle tal kan ikke fjernes, kun dækkes). Docken får ikke tal (dens ikoner er ikke målt).
- Ud-zonen (`zones`/`exitHeight`): øverste højre kvart af bredden, fra toppen til under hjemmeskærmens første ikonrække. `IslandOverlay(pill:)`: `LockSettings.island`.
- Relæ: skriver `lock {digits, text, at, done, attempt, unlocked, prev?}` (hvert ciffer med done=false, når "Send hvert ciffer live" er til). Læser `keys`/`google`/`googleLive`/`force.digits`/`result.value` til "Tilskuerens tal".
- Uret: `Ur/Watch/Faces.swift` (Aktivitet, Orange, Modulær, Musik). Musik = lydafspiller med sangen, siden Hypnotisk lyd (Slomo) selv melder i relæfeltet `slomo`; `music` ses kun som "Næste: …", til siden har skiftet. Én `.success`-vibration, når en skrevet sang høres. Perform-knap på uret, hold 1 sek. hvor som helst = tilbage (overlay over skiven). Målene på Aktivitet er målt på 40 mm-screenshots (324 × 394 px). `UrPeek` læser `lock`.

## Låseskærm-editor og ClockPlus (2.3)

- `Views/LockFace.swift`: lagene (baggrund, ur, motiv, dato/knapper, statuslinje) deles af Perform, editoren og forhåndsvisningen. Ret udseendet dér, ikke tre steder. `ClockShape` = cifrene som `CGPath` (højden måles på "0").
- `Glass/ClockGlass.metal` + `.swift` (2.4): urets glas. **Brug ikke `glassEffect` til cifrene** (2.3 gjorde: striber midt i stregerne, farvet kant, skarpe hjørner; ejeren afviste det). Tallene er tilpasset ægte screenshots: baggrund sløret 16 pt × 0,96 + 23 % hvidt, yderste 4 pt bryder lyset indad (op til 40 pt, sløret 3 pt), lysstribe i den yderste 1 pt, hvor kanten vender mod lyset (`ClockLight`: −107° i ro, følger tyngdekraften), og en hårfin linje 0,83 pt uden for, hjørner rundet 2,8 pt. `Shared/Model/DistanceField.swift` (testes) laver afstanden til kanten. `GlassUniforms` skal have samme rækkefølge i Metal og Swift. Forhåndsvisning og miniaturer får et billede (`ClockGlass.image`), for `ImageRenderer` kan ikke tegne Metal-views.
- `Views/LockEditor.swift`: editoren. Ændringer skrives direkte i `lock.s`; Annuller lægger `before` tilbage. Hjørnet kalder `LockModel.reshape`: uret holder 335 pt i bredden og strækkes med HGHT-aksen (`ClockFit`), som på iOS 26.
- `Shared/Model/ClockPlan.swift` (testes; samme regler som ClockPlus/src/clock.js): `ClockPlan` (valg) + `ClockRun` (start, tilskuerens tid, `override` fra rul/tastatur) → vist tid. Uden tilstand, så app og ur regner ens. Minutterne må aldrig gå baglæns undtagen ved "roll" og "jump". Står klokken stille, går sekunderne stadig.
- Med ClockPlus skjules iPhonens statuslinje (den viser den rigtige tid), og `FakeStatusBar` tegnes, også på hjemmeskærmen.
- Nedtællingens udløsere (2.6): `Shared/Model/ClockTrigger.swift` (testes; område som del af skærmen), `App/ClockButtons.swift` (`SecretTouch` = greb på vinduet, der ikke stjæler trykket; `VolumeKeys`; `CountdownIntent` til Action-knappen), `Views/ClockTriggerView.swift`. Tryk og knapper kalder `LockModel.trigger` (ventetid efter tryk, `rollWait`), "af sig selv" kalder `rollBack`, som kun virker under Perform. Urskiverne har altid dobbelttryk.
- På uret: `FaceLayer.clock` (kontakten pr. lag) + `FaceDesign.clock` (planen, fælles for skiven). De 4 indbyggede skiver har det ikke; brug en kopi.
- Relæ-feltet `lock` har fået `own: true`, når koden er performerens egen faste kode: den må ikke blive til et klokkeslæt.

## Notifikationer og flere låseskærme (2.4)

- `Shared/Model/LockNotes.swift` (testes): `LockNote`, udløsere (`start/delay/typed/code/tap`), fletteord (`{ord}`, `{kode}` …), tidstekster som iOS på dansk. Tilstandsløs: `LockNotes.shown(notes, Context)` regnes hvert sekund. Et fletteord uden værdi holder notifikationen tilbage (undtagen `start`, se 2.5).
- `Views/LockNotesView.swift`: kort, stak, Notifikationscenter. Målt (pt af 393): kort 364 bredt, radius 23,5, bund 723, afstand 8,7, tekst 15/22, ikon 38. Kortets glas = baggrunden sløret 3,4 pt + 7,5 % hvidt; bag kortene mørkner baggrunden fra 200 til 500 pt (34,5 %), i Notifikationscenter 50 % overalt. Er der ikke plads, bliver uret lavt (95 pt), og motivet foran det skjules.
- `App/LockScreens.swift`: gemte låseskærme (Application Support/LockScreens). Den valgte lever i `LockModel`; `keep()` gemmer den. `LockSettings.wearing` bestemmer, hvad der skifter: nye felter om showet (kode, oplåsning) skal med dér.
- Relæ-feltet `lockClock {on, at, t0, offset, behavior, dur}`: låseskærmens tid. Urskiver med `clock.kind == "lock"` (standard på nye) følger det.
- Perform: grebet nulstilles via `@GestureState pulling` (iOS kalder ikke `onEnded`, når appen forlades), og `willResignActive` låser igen. `defersSystemGestures(.bottom)`, så stryg op nederst ikke går hjem.

## Editorens panel, ikoner og banner (2.5)

- Screenshots fra iPhone er Display P3: omregn til sRGB, før de måles mod appens egne (uden profil).
- Styrken 90–96 % er iPhonens glas (ejerens skyder stod på ca. 94 %, og glasset blev for lyst).
- Notifikationer redigeres i `LockEditor.notesPanel`, ikke i et ark: et ark springer op i fuld højde, når tastaturet kommer. Kortet, der redigeres (`LockModel.editingNote`), ses over panelet.
- "Ligger der fra start" vises altid. Mangler fletteordet, er teksten `LockNotes.hiddenText`. Alderen ændres ikke, når ordet kommer.
- `Shared/Model/IconGrid.swift` (testes): finder ikon-nettet på et screenshot (4 kolonner spejlet om midten, kanter), `cleanBadge` spejler venstre hjørne over det røde tal. Samlingen er `LockModel.ownIcons` (`eget-*.png` i `noteDir`, ryddes ikke væk).
- Panelets tastatur (2.5.1): kun over 140 pt tæller (`setKeyboard`; et Bluetooth-tastatur giver en bjælke på ca. 80 pt, også efter "Færdig"). Ingen `.keyboard`-værktøjslinje i panelet: den tæller med i tastaturets højde, men er gennemsigtig (hul). "Færdig" står i panelets top.
- Tekstfelter til `lock.s` og `model.cfg` er `DraftField`/`FieldRow` (egen kladde, gives videre efter 0,18 s). Bind aldrig et `TextField` direkte: hvert tegn tegner alt om, og hurtig skrivning taber bogstaver.
- iOS 26-docken har samme ikonstørrelse, men sine egne afstande (88 pt mod sidens 93): `IconGrid.dockRow`.
- **Aldrig `.contextMenu` på kort inde i én `List`/`Form`-række** (gallerierne): iOS viser menuen for det første kort, og ejeren kan miste en låseskærm. Brug `MoreDot`-menuen. Slettede låseskærme ligger i `File.trash` (10 stk., med billeder).
- Banner på hjemmeskærmen: `PerformView.homeNotes`.
- Den store island: 94,3–298,7 pt, Face ID midt i 273,8. Telefonens egen island dækker 133–260 pt. På kode-skærmen tegnes statuslinjen kort (uden signal), som iOS gør.

## Urskive-designeren (2.0, 2.1)

- `Shared/Model/FaceDesign.swift` (testes): `FaceDesign` + `FaceLayer` (7 slags lag; alle felter har standard ved læsning, ukendte lag springes over), `WatchScreen` (urenes mål), `FaceGeo` (plads på en rigtig skærm), `FaceSource`/`FaceInput` (peek-felter, tid, dato, del af et peek, `forget`), `FaceSnap` (gitter, hjælpelinjer), `FacePack` (design + billeder som JSON), `FaceTemplates`.
- Mål: 1000 enheder = skærmens bredde, x/y = lagets midte fra skærmens midte. `watch` er det ur, der er tegnet til. Andre ure skaleres; et billede eller en form, der dækker hele skærmen, dækker også der (`bleeds`).
- `ios/Face/` tegner skiverne og er fælles for app og ur: `Faces.swift` = de 4 indbyggede (rettes ikke i appen, kun kopieres som skabelon), `FaceDesignView.swift` = egne.
- `App/FaceStore.swift`: designs og billeder i Application Support/Faces, valgt skive, hvad uret har. Nyeste `faceAt` vinder.
- **Synk (2.1): uret henter selv.** `Ur/Watch/WatchSync.swift` spørger appen hvert 4. sek., mens ur-appen er åben (10 under Perform, 1 når "Vis på uret, mens jeg retter" er til), med `sendMessage` + svar: `FaceReport` ud, `FaceManifest.context` + én bid (`FacePart`, 40 KB) tilbage. Appen kan kun prikke (`WatchLink.poke`). Svarer iPhonen ikke, læses et privat rum i relæet (`Face/FacePipe.swift`, AES-GCM; nøglen laves på uret og sendes kun direkte til iPhonen). Logikken er i `Shared/Model/FaceSync.swift` (testes). `AppModel.shared` laves ved start, så iPhonen kan svare, når uret vækker appen i baggrunden.
- Effekter tegnes i `LayerView`: skygge om hele laget, kant (tekst og ikoner: 12 kopier hele vejen rundt), gradient og emboss (indre skygger) i `paint`. Nye felter i `FaceLayer` skal i `CodingKeys` og `init(from:)`, og mål i enheder også i `scale`.
- Grupper: lag med samme `group`. `FaceDesign.box` = rammen om flere lag som et lag, `transform` flytter, skalerer og drejer dem samlet. `FaceEditorModel.picked` = de valgte; al placering går gennem `editBox`. `limit`/`resize(unitsH:)` holder lag inden for skærmens mål.
- `Views/FaceEditor.swift` (tilstand, fortryd, lærred, greb), `FacePanel.swift` (placering, indhold, udseende, lag), `FaceAdd.swift`, `StageView.swift`.
- Nyt peek-felt: tilføj det i `UrPeek` (evt. `other`), `FaceSource.peeks`, `FaceInput.value` og `FaceInput.sample`. Testen fejler, hvis prøvedata mangler.

## Nemme at ødelægge

- **Apples ur-skrifter må aldrig committes** (repoet er offentligt). Brugeren vælger zip-filen i appen (Låseskærm → Hent ur-skrifterne).
- **Stol aldrig på `WCSession.isWatchAppInstalled`** (og byg ikke synk på `updateApplicationContext`/`transferFile` fra iPhonen): 2.0 sendte aldrig noget, fordi iOS svarede nej, selvom ur-appen var der (lagt på uret uden om Watch-appen). Kun `FaceStore.lastSeen` (uret har meldt sig) tæller.
- Kode-tasterne tæller ved berøring (DragGesture minimumDistance 0), som iPhone. Ingen haptik på tasterne, kun "forkert kode".
- Uret på uret: `._statusBarHidden(true)` (privat, men vi er ikke i App Store) skjuler systemets klokkeslæt over den falske skive.
- Låseskærmens mål er taget fra iOS 26 på 393 × 852 pt og skaleres (`PasscodePad`).

- `topTrim` (standard 16 pt): iOS 26 lægger luft over tredjepartstastaturer. Viewet er `L.height − topTrim` højt, og bjælke + taster tegnes `topTrim` over toppen. Justeres i appen.
- Tast-ikonerne (⇧, ⌫, emoji, ⏎) er skabeloner klippet fra `ref/`-screenshots (`ios/Keyboard/Resources/key-*@3x.png`, `-light` = lys tilstand). Brug ikke SF Symbols i stedet.
- Hurtig skrivning: bogstaver skrives ved tryk ned (`commitOnDown`/`fastTyping`; et swipe fjerner bogstavet igen via `swipeBegan`). Stavekontrollen kører på `spellQueue` (egen `UITextChecker`), mellemrum regner rettelsen selv, hvis svaret ikke er kommet. `removeSystemTouchDelays` køres ved hver visning, når vinduet skifter og i `KeyboardView.didMoveToWindow` (iOS lægger nye greb på). Læg ikke arbejde i `afterEdit()`.
- iOS 26-kanten over tastaturet (kun i Apples egne apps) ligger uden for vores vindue og kan ikke tegnes i. `SuggestionBar.visibleTop` rykker pillen ned under kanten, men teksten står altid på `L.barTextY` (som Apples); info-menuen viser målene (skærm, tastatur, plads over).
- **Aldrig `.clear` som baggrund** i tastaturet: iOS ignorerer tryk på helt gennemsigtige punkter (død plads mellem tasterne). Brug `Theme.touchable` (sort, 1,2 %; grå giver en synlig lys bar, fordi iOS blander i lineært lys).
- Mørke taster og forslags-pille er hvide med lav dækning (17,5 % / 38,6 %), som iOS 26's glas. Popup-boblen er uigennemsigtig (`popupFill`).
- **Målene i `enum L` og `Theme` er målt** på `ref/*.png` (393 pt, 3x). Ret kun efter nye målinger. Testene i `main.swift` holder dem fast.
- Tastaturet må **aldrig vise noget mistænkeligt**: ingen ekstra knapper, ingen engelske tekster, fejl ved netværk er tavse.
- `KeyboardView` ligger OVER forslagsbjælken (så popup-boblen tegnes over den) og lader tryk i bjælken gå igennem (`point(inside:)`).
- Xcode kræver `APPLICATION_EXTENSION_API_ONLY: YES`. `shortcuts://` åbnes derfor via runtime (`openURL:options:completionHandler:` på UIApplication i responder-kæden), se `openURL` i controlleren.
- Globus/mikrofon-rækken tegnes af iOS under tastaturet (Face ID-iPhones). Den skal vi ikke tegne.
- Ikonet (`icons/icon-512.png`, `AppIcon.appiconset/icon-1024.png`) er **endeligt** (ejerens valg). Ændr eller generér det aldrig.
