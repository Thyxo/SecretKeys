# CLAUDE.md

<!-- Følger reglerne i https://github.com/Thyxo/Thyxo (AGENTS.md og guides/). -->

**SecretKeys**: et tredjeparts-tastatur, der ligner det danske iOS 26-tastatur til forveksling. Tilskueren skriver i en ægte app (Spotify, Google, Noter …), og tastaturet sender teksten til relæet (peek), skriver et forudvalgt ord (force), skriver selv (spøgelse) eller kører en iOS-genvej. Dansk UI. Se README.md.

Basis og fælles regler: https://github.com/Thyxo/Thyxo (guides/magi.md, guides/iphone-apps.md).

## Byg og udgiv

- iOS: `cd ios && xcodegen generate`. To mål: `SecretKeys` (app) og `Keyboard` (app-extension, `com.apple.keyboard-service`). `Shared/` kompileres ind i begge.
- Test: `swiftc ios/Shared/Model/*.swift ios/Tests/main.swift -o /tmp/t && /tmp/t` (kører også på Linux).
- CI (`.github/workflows/ios.yml`): alle branches bygger og tester. **Kun `main`** laver Release og opdaterer `sidestore/apps.json`. **Hent `main` før du pusher** (CI committer selv). Hæv `MARKETING_VERSION` i `ios/project.yml` ved større ændringer.
- SideStore-source: `https://raw.githubusercontent.com/Thyxo/SecretKeys/main/sidestore/apps.json`
- CI signerer ad hoc med `ios/Entitlements/*.entitlements` (App Group), så SideStore kan se og registrere gruppen.

## Arkitektur

- `ios/Shared/Model/` – ren Swift (kun Foundation), testes: `Layout` (målte tal i `enum L`, taster pr. lag, hit-test), `Force` (`ForceEngine`, `Ghost`, `SeededRNG`), `TextRules` (auto-stort, dobbelt mellemrum, næste-ord-tabel), `Config` (`KeysConfig` + synk-kode `SK1:`), `RelayCodec` (felter og kommandoer), `SSEParser` (fra Fake Google).
- `ios/Shared/Relay/` – `Store` (UserDefaults + App Group, nyeste `rev` vinder), `KeysRelay` (SSE + POST).
- `ios/Keyboard/` – `KeyboardViewController` (al logik), `KeyboardView` (taster, popup, berøring), `SuggestionBar`, `Panels` (hemmelig menu, emoji), `Theme` (målte farver).
- `ios/SecretKeys/` – SwiftUI-app: Opsæt (tilføj tastatur, synk-kode, testfelt), Effekter (indstillinger), Peek (modtager + send kommandoer).

## Relæ-felter (tilføj kun, ændr aldrig)

Skriver: `googleLive {q,at,done}` mens der skrives, `google {q,at,via:"keys"}` ved retur/luk, `keys {text,real,at,done}`, `injectAck {id,at}`.
Læser: `inject {id,q,at}` (Peek-appens Send → force/spøgelse/indsæt efter `injectAction`), `keysCmd {id,at,force|ghost|insert|arm}` (SecretKeys-appen).
En kommando køres én gang (id gemt i `Store.handled`) og kun hvis den er under 15 min gammel.

## Hemmelig styring (tastaturet)

- Hold 😀 0,8 s: force til/fra (haptik: 1 tik = til, 2 = fra).
- Hold ⏎ 0,8 s: spøgelses-skrivning af `ghostText`.
- Hold 123 1,2 s: hemmelig menu (force, peek, popup, force-ord, rum, spøgelse, genvej, nulstil).
- Hold ⇧ 1 s: panik (force og spøgelse fra).
- Hold venstre tredjedel af forslagsbjælken 0,8 s: kør genvejen.

## Synk mellem app og tastatur

1. App Group (`group.dk.thyxo.secretkeys`, eller navnet SideStore skriver i `ALTAppGroups`).
2. Virker den ikke: synk-koden. Appen viser `SK1:…` i et felt; når tastaturet åbnes i feltet, læser det koden fra `documentContextBeforeInput`.
3. Tastaturets egen hemmelige menu.

## Nemme at ødelægge

- **Målene i `enum L` og `Theme` er målt** på `ref/*.png` (393 pt, 3x). Ret kun efter nye målinger. Testene i `main.swift` holder dem fast.
- Tastaturet må **aldrig vise noget mistænkeligt**: ingen ekstra knapper, ingen engelske tekster, fejl ved netværk er tavse.
- `KeyboardView` ligger OVER forslagsbjælken (så popup-boblen tegnes over den) og lader tryk i bjælken gå igennem (`point(inside:)`).
- Xcode kræver `APPLICATION_EXTENSION_API_ONLY: YES`. `shortcuts://` åbnes derfor via runtime (`openURL:options:completionHandler:` på UIApplication i responder-kæden), se `openURL` i controlleren.
- Globus/mikrofon-rækken tegnes af iOS under tastaturet (Face ID-iPhones). Den skal vi ikke tegne.
- Ikonet (`icons/icon-512.png`, `AppIcon.appiconset/icon-1024.png`) er en midlertidig pladsholder. Generér det ikke igen uden at blive bedt om det.
