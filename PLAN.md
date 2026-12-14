# SecretKeys – plan og overblik

Et hemmeligt dansk iOS 26-tastatur til mentalisme plus en ledsagerapp. Bygget efter https://github.com/Thyxo/Thyxo.
Opdateres efter hver runde. ✅ = færdig · 🔜 = næste · ⏳ = venter på dig · 💭 = idé, ikke besluttet.

## Status nu: v1.3.0

| Version | Indhold |
|---|---|
| 1.0 | Tastatur (dansk, lys/mørk), peek, force, spøgelse, genvej, app med 3 faner |
| 1.1 | Swipe-greb på forslagsbjælken, værktøjslinje, info-menu, note-liste, ægte tast-ikoner, hurtigere skrivning |
| 1.2 | Notifikation til ur (ntfy), øvetilstand |
| 1.3 | Ny app-UI i Thyxo-designsystemet: Klar, Peek, Indstillinger |

**Ikke testet på telefon endnu:** 1.1, 1.2 og 1.3. Det er det vigtigste lige nu.

## Hvad jeg skal bruge fra dig

| # | Hvad | Hvorfor | Status |
|---|---|---|---|
| 1 | **Test 1.3 på telefonen** + skærmoptagelse af app og tastatur (åbn værktøjslinjen og ⓘ-menuen) | Subagenten har kun set appen, ikke tastaturets menuer. Jeg kan ikke køre iOS her | ⏳ |
| 2 | **Skriv hurtigt** i fx Noter med SecretKeys og Apples tastatur. Er SecretKeys stadig langsommere? Hvilke taster? | Skrivefart var din største klage | ⏳ |
| 3 | **Screenshot side om side** (samme app, samme felt): SecretKeys og Apples tastatur, mørk og lys | Så jeg kan måle Topafstand og ikoner igen | ⏳ |
| 4 | **Video af dig, der holder på en tast** (e, a, o) og **swipe-skriver** på Apples tastatur | Skabelon til accenter og swipe-skrivning (fase B) | ⏳ |
| 5 | **Lyd-optagelse** af Apples tastelyde (bogstav, slet, mellemrum) | Tre forskellige lyde som iOS | ⏳ |
| 6 | **Vælg fase** nedenfor (eller byt om på rækkefølgen) | Så jeg bygger det, du vil bruge først | ⏳ |
| 7 | **Skriveadgang til Thyxo/thyxo** (eller sig, at jeg skal springe det over) | SecretKeys i oversigten (projects.json + ikon) | ⏳ |
| 8 | Har du **iPhone med Action-knap** (15 Pro eller nyere)? | Afgør, om fase C bruger Action-knappen | ⏳ |

## Faser (forslag)

### A. Rettelser efter din test 🔜
Alt fra punkt 1–3 ovenfor. Altid først.

### B. Ægthed: tastaturet må ikke kunne skelnes fra Apples
- Hold på en tast for accenter (é, ö, å …)
- Tre tastelyde som iOS
- Bedre danske forslag (ordhyppighed, lærer tilskuerens ord)
- Ægte emoji-tastatur (kategorier, søgning)
- Swipe-skrivning (stort stykke arbejde, gør det til sidst i fasen)

### C. Stærkere effekter
- **Skift ved retur:** tilskueren ser sit eget ord, men retur skriver dit force-ord
- **Forslags-force:** dit ord dukker op som forslag, tilskueren vælger det "selv"
- Force-lister pr. kategori (kort, byer, navne, sange)
- Peek → force i ét tryk fra Peek-fanen

### D. Styring for dig
- **Rutiner:** gem en hel opsætning ("Spotify-sang", "Kortet") og skift med ét tryk eller greb
- Siri og Action-knap: "Sæt force-ord til Paris", force til/fra
- Haptisk peek: telefon 2 vibrerer ordets længde eller første bogstav
- Kopiér peek-link (soeg.vercel.app/peek.html?r=rum) på Klar

### E. Luksus 💭
- Live Activity / Dynamic Island med peek på telefon 2
- Kryptering mellem telefonerne
- Kø uden net
- Show-tilstand der låser indstillingerne
- Samspil med Bio og Mosaik

## Beslutninger

- **App-ikonet beholdes** (ejerens valg, 14-12-2026). Ændres aldrig uden besked.
- Al styring på tastaturet sker med swipes på forslagsbjælken. Ingen hold-greb på taster.
- App-UI følger designsystemet fra Penge Trick, MindTrace og Peek.
- Alt udgives via main → SideStore-sourcen.

## Pris og risiko

- Widgets, Kontrolcenter og Live Activity kræver ekstra app-mål = ekstra App ID'er (gratis konto: 10 pr. 7 dage, 3 aktive apps). Siri og Action-knappen bør kunne laves uden.
- Swipe-skrivning og ægte forslag er de største opgaver. Resten er mindre.
- Peek kræver net og Fuld adgang. Force og spøgelse virker uden net (outs).

## Peek-modtagere

| Hvor | Adresse / app |
|---|---|
| SecretKeys' Peek-fane | Samme rum som tastaturet |
| Peek-appen (Fake Google) | Samme rum |
| Web | https://soeg.vercel.app/peek.html?r=DIT-RUM |
| Ur | ntfy-appen på telefon 2 (Indstillinger → Ur) |
