# SecretKeys ⌨️🎩

Et hemmeligt tastatur til iPhone, der ligner det danske iOS 26-tastatur. Tilskueren skriver i en **ægte** app på din telefon, og du ved, hvad de skrev, eller tastaturet skriver dit force-ord.

## Effekter

| Effekt | Hvad sker der |
|---|---|
| **Peek** | Alt, der skrives, sendes live til relæet. Se det i **Peek**-appen (Fake Google) eller i SecretKeys' Peek-fane på en anden telefon. Retur sender også `google.q`, så **Bio** kan sætte tanken i din Instagram-bio. |
| **Fuldt navn** | Slås til under Indstillinger → Peek på den telefon, du kigger på. Skriver tilskueren kun en del af et navn (*de morgan*), viser Peek det mest sandsynlige hele navn (*Augustus De Morgan?*) og andre kendte med samme navn. Tryk på det rigtige, så følger uret med. På egne urskiver er *Fuldt navn* et peek for sig, og der slår uret selv op. |
| **Force** | Hvert tastetryk skriver næste bogstav i force-ordet, uanset hvilken tast der rammes. Slet går tilbage. |
| **Live-force** | Send et ord fra Peek-appen (Send-fanen) eller SecretKeys-appen. Det bliver force-ordet med det samme. |
| **Spøgelse** | Tastaturet skriver selv en tekst med menneskelig rytme, og tasterne lyser op. |
| **Note-liste** (markør-peek) | Tilskueren trykker på et ord i en liste i Noter. Linjen, markøren står i, sendes til Peek. |
| **Notifikation** | Den færdige tekst sendes som push via ntfy til din anden telefon og dens ur. |
| **Genvej** | Kør en iOS-genvej, evt. med det skrevne som input (fx skift baggrund, send besked). |

Alt sendes til `https://relay-production-03f5.up.railway.app/r/<rum>` (rummet vises øverst i appen og i tastaturets info-menu).

## Falsk låseskærm (Perform)

Telefonen ligner en låst iPhone (iOS 26) med din egen baggrund. Tilskueren stryger op og taster en kode på Liquid Glass-tasterne. Hvert ciffer går til relæet, så du ser det på uret (eller Peek på en anden telefon).

1. **Perform → Låseskærm → Redigér**: hele låseskærmen er live, som i Apples egen editor. Vælg baggrund (knib og træk = udsnit), tryk på uret for skrift, tykkelse, farve og glas (hent først zip-filen "iOS 26.3 Clock Fonts" fra Filer), træk i urets hjørne for højden og i uret for at flytte det. Tryk på dato, top (Dynamic Island, hængelås), de runde knapper eller teksten nederst for at rette dem. Dybde lægger motivet foran uret. Finmål ligger under ….
2. Vælg hvad der låser op: din kode, tilskuerens eget tal (skrevet med SecretKeys, i Fake Google eller Noter+), samme tal anden gang (første forsøg er forkert), et bestemt forsøg eller aldrig. 4 cifre er standard, 6 kan vælges.
3. Omregning: dato (110410 = 11. april 2010) eller kort.
4. Hjemmeskærm (valgfri): 3 screenshots med ensfarvet baggrund, eller importér filen fra RePhoto/webapps. Efter oplåsning glider den ind og kan swipes.
5. **Perform**. Hold fingeren øverst til højre i 1 sek. = ud (også fra hjemmeskærmen). 3 tryk på et tomt sted på hjemmeskærmen = lås igen.

**ClockPlus** (samme idé som clockplus.vercel.app): klokken går forud eller bagud, viser et bestemt klokkeslæt (forudsigelse) eller det klokkeslæt, tilskueren skriver. Bagefter kan den stå stille, gå videre, vente på, glide til eller springe til rigtig tid. Nedtællingen til rigtig tid startes, som du vil: 1, 2 eller 3 tryk, hold eller 2 fingre på et område, du selv trækker på plads (standard: 2 tryk på uret), lydstyrkeknap, Action-knappen (Indstillinger → Action-knap → Genvej → SecretKeys → Nedtælling, kun mens Perform er åben) eller af sig selv efter x sek. "Ventetid efter tryk" udskyder starten (standard 4 sek., skriv selv et tal, også 2,5). Hold på uret = usynligt tastatur i 8 sek. (1437 = 14.37). Statuslinjen tegnes så, for iPhonens egen viser den rigtige tid. På egne urskiver slås det til på klokkeslættet (Indhold → ClockPlus); "Som telefon" viser samme tid som låseskærmen.

**Notifikationer:** klokke-knappen i editoren (eller Låseskærm → Notifikationer). Vælg app-ikon (dine egne, klippet ud af et screenshot af hjemmeskærmen, eller et tegnet), titel, tekst, alder, antal og billeder. Vis som liste, stak eller antal. En notifikation kan ligge der fra start, komme efter lidt tid, når tilskueren har skrevet, efter en kode, eller når du dobbelttrykker på datoen. Flet tilskuerens ord, kode, sang eller kort ind i teksten, fx "Hvorfor drømte jeg om {ord} i nat?". Dem, der er sat til "Kun i Notifikationscenter", ses ved at stryge op midt på skærmen; stryg op nederst = koden.

Mangler tilskuerens ord endnu, står der "Notifikation" i dem, der ligger der fra start; teksten kommer frem, når ordet er der. Er telefonen låst op i Perform, kommer nye som et banner øverst.

**Flere låseskærme:** Låseskærm → Ny. Hver har sin baggrund, sit ur, ClockPlus og sine notifikationer. Koden og de røde tal er fælles.

**Uret:** tryk Perform i ur-appen. Aktivitet (koden i de tre tal, to cifre pr. ring, ordet nederst), Orange (koden som digitalt ur, ordet nederst til venstre) eller Modulær (ord, kode og live-tekst i midten). **Musik** er en lydafspiller med titel og kunstner på den sang, der lige nu høres på hypnotisk-lyd.vercel.app; uret giver én vibration, når skiftet er helt færdigt. Hold fingeren 1 sek. hvor som helst = tilbage til appen. Skiven vælges på uret eller i appen.

## Egne urskiver

Perform-fanen → **Ny skive**. Start tom eller fra en skabelon, og brug evt. et screenshot af din egen urskive som baggrund.

- Tryk **+** og vælg felter: ord (Keys), kode (låseskærm), sang (Hypnotisk lyd), Noter+, Calc+, kort, tid, dato, ringe, visere, ikoner og billeder. Så mange peeks du vil på samme skive.
- Træk felterne på plads, eller brug pilene (trin 1, 5, 10, 50). Pilene kan stoppe ved linjerne eller hoppe til den næste ("Linje"). To fingre skalerer og drejer.
- **Grupper**: Lag → Vælg flere → Gruppér, så fx et peek og et ikon flyttes som én ting. Tryk på gruppen igen for at vælge ét lag i den.
- **Udseende**: skygge, glød, emboss, kant, gradient. Stilen kan kopieres til et andet lag (…-menuen).
- Tid og dato kan vise kun én ting (kun tallet, kun ugedag, kun timer). Det analoge ur kan vises uden tal, streger eller enkelte visere.
- "Vis laget" kan skjule et lag, til peeket er kommet.
- "Når der intet er" er teksten, der står i feltet, til peeket kommer.
- Uret henter selv skiverne, når SecretKeys er åben på uret. **Sync** og **Tjek igen** gør det med det samme og viser status. Nye funktioner i ur-appen kræver, at `SecretKeys-Watch.ipa` installeres igen.

## Installation

1. SideStore → Sources → + → `https://raw.githubusercontent.com/Thyxo/SecretKeys/main/sidestore/apps.json` → SecretKeys → Installér. **Behold app-udvidelsen**, hvis SideStore spørger.
2. Indstillinger → SecretKeys → Tastaturer → slå **Dansk** og **Tillad fuld adgang** til.
3. Åbn SecretKeys → **Klar**. Alle fire rækker skal være grønne. Tastaturet bruger rummet `keys`, indtil andet er valgt (sæt Peek og Fake Google (`?r=keys`) på samme rum), og henter appens indstillinger via relæet, når det åbnes. Det kræver kun **Fuld adgang**. Synk-koden virker stadig som reserve.
4. Vælger du et andet rum, så sæt det samme i Peek-appen og Fake Google (`?r=rum`).

> SideStore med gratis Apple-ID: appen og tastaturet bruger **2 App ID'er** (af 10 pr. 7 dage). Om udvidelsen også optager en af de 3 aktive app-pladser, er ikke dokumenteret. Regn med at den kan.

## Hemmelige greb

Alle greb laves på forslagsbjælken. Et kort tryk vælger ordet som normalt. Grebene kan skiftes under Indstillinger → Greb.

| Greb (standard) | Virkning |
|---|---|
| ↓ Ord 1 | Force til/fra (1 tik = til, 2 tik = fra) |
| ↓ Ord 2 | Hemmelig værktøjslinje (✕, force, næste ord, peek, note-liste, spøgelse, genvej, info) |
| ↓ Ord 3 | Spøgelset skriver din tekst |
| → Bjælke | Næste force-ord |
| ← Bjælke | Panik: alt fra |

**Øvetilstand** (Klar → Øv): skriv i øvefeltet, så viser forslagsbjælken hvilket greb der blev genkendt, force-tælleren og markør-peek. Kun i appens eget felt.

Info-menuen (ⓘ i værktøjslinjen) viser adressen, status, sidst sendte tekst, force-ord og rum.

## Rutine-eksempel: "Sangen du tænker på"

1. Før showet: rum sat, peek til.
2. Giv tilskueren din telefon med Spotify åben. "Søg efter en sang, du kan lide, men vis mig den ikke."
3. De skriver. Du ser det live i Peek på dit ur/din anden telefon (eller får haptik ved retur).
4. Afslør sangen, eller lad **Bio** have sat den i din Instagram-bio.

**Force-variant:** swipe ned på 1. forslag (ét tik). Tilskueren "skriver frit", men der står dit force-ord. Brug det, når de ikke kigger på skærmen, mens de skriver.

## Tjek før show

- Fuld adgang er slået til (ellers ingen peek, live-force eller haptik).
- SecretKeys er det aktive tastatur (sidst valgte tastatur huskes af iOS).
- Forstyr ikke til. Prøv hele rutinen 3 gange.
- Outs: virker nettet ikke, har force og spøgelse ikke brug for det.

Teknik og regler for agenter: se [CLAUDE.md](CLAUDE.md).
