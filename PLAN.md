# SecretKeys – plan

> **Status:** v1 er bygget (fase 1–5 i første udgave). Se README.md og CLAUDE.md. Peek bruger de eksisterende felter `googleLive`/`google`, så Fake Googles Peek-app og Bio virker uden ændringer.

Egen version af idéen bag KeyFX (hemmeligt iOS-tastatur til mentalisme). Bygges efter reglerne i https://github.com/Thyxo/Thyxo (AGENTS.md, guides/magi.md, guides/iphone-apps.md). Eget navn, egen kode, ingen kopi af KeyFX' UI eller branding.

## Effekt (én sætning)

Tilskueren skriver frit i en **ægte** app på din telefon (Spotify, Google, Kort, Noter …), og du kender ordet – eller det, de skriver, ændrer sig til din forudsigelse.

## Research: hvad KeyFX gør

| Funktion | Kort |
|---|---|
| Covert typing | Det tilskueren skriver, sendes live til et API (peek) |
| Ghost typing | Tastaturet "skriver selv" |
| Force keyboard | Uanset hvilke taster der trykkes, kommer et forudvalgt ord ud |
| Skjulte genveje | Usynlige zoner udløser iOS Genveje / makroer |
| Integrationer | PeekSmith, Inject, Hydra m.fl. (tredjeparts-API'er) |

iOS only, 75 USD. Ingen tekniske detaljer offentliggjort.

## Metode

- **iOS Custom Keyboard Extension** (`UIInputViewController`) i en SwiftUI-værtsapp. Kræver *Tillad fuld adgang* for netværk.
- Info ud: tastaturet sender teksten til **eksisterende relæ** (`magic-relay` på Railway), samme rum-system som Fake Google/Bio. Modtager = Peek-appen fra Fake Google (genbrug).
- Info ind (force): ord vælges før showet i værtsappen eller sendes live via relæet. Delt via App Group (`group.dk.thyxo.secretkeys`).

## Platform

**iPhone-app (SideStore)** – webapp er umulig, da kun native kan levere et systemtastatur.

- Bundle: `dk.thyxo.secretkeys` + `dk.thyxo.secretkeys.keyboard`
- OBS: gratis Apple-ID i SideStore = maks 3 app-id'er; udvidelsen tæller som ét ekstra.
- Visningsnavn: neutralt (fx "Tastatur"), ikon neutralt.

## Funktioner – faser

| Fase | Indhold |
|---|---|
| **1. MVP** | Dansk tastatur pixel-klonet efter iOS 26 (mørk/lys, æøå), Peek via relæ, værtsapp med rum-kode + opsætningsguide |
| **2. Force** | Force-ord (hver tast giver næste bogstav), forudsigelses-liste, deterministisk |
| **3. Ghost** | Selvskrivning med realistisk tempo, udløst fra skjult zone eller relæ |
| **4. Genveje** | Usynlige zoner → åbn `shortcuts://run-shortcut?name=…`, emoji/autocomplete-forslag som skjult indgang |
| **5. Polish** | Haptik/klik-lyd som iOS, øve-tilstand, panik (tilbage til neutral), diagnose |

## Hemmelig styring

- Menu i værtsappen (5 tryk øverst til højre). I tastaturet: hold mellemrumstasten 1 sek. = skift mode (normal/peek/force). Panik: swipe ned på tastaturet → normal.
- Aldrig synlige ekstra knapper.

## Struktur (efter guiden)

```
ios/project.yml
ios/SecretKeys/Model/      layout, force-logik, ghost-timing (ren Swift + tests)
ios/SecretKeys/App/        relæ-klient, App Group-settings
ios/SecretKeys/Views/      værtsapp (SwiftUI)
ios/Keyboard/              UIInputViewController + tastatur-views
ios/Tests/main.swift
ref/                       screenshots af ægte iOS-tastatur (dansk, iOS 26)
sidestore/apps.json
.github/workflows/ios.yml  (fra skabeloner/ios.yml)
CLAUDE.md, README.md
```

## Risici

- Tastatur-udvidelser har ~70 MB hukommelse og ingen adgang i sikre felter (adgangskoder) – fint.
- Pixel-klon af iOS-tastaturet er det sværeste: screenshots i `ref/` er et must.
- Brug kun på din egen telefon som showrekvisit; ingen lagring af tekst ud over showet.

## Tjek før show (fra magi.md)

Offline-fallback (force virker uden net), Forstyr ikke, nulstil mellem tilskuere, outs-plan.
