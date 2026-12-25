# SecretKeys – plan og overblik

Et hemmeligt dansk iOS 26-tastatur til mentalisme plus en ledsagerapp. Bygget efter https://github.com/Thyxo/Thyxo.
Opdateres efter hver runde. ✅ = færdig · 🔜 = næste · ⏳ = venter på dig · 💭 = idé, ikke besluttet.

## Status nu: v2.6.2

| Version | Indhold |
|---|---|
| 1.0 | Tastatur (dansk, lys/mørk), peek, force, spøgelse, genvej, app med 3 faner |
| 1.1 | Swipe-greb på forslagsbjælken, værktøjslinje, info-menu, note-liste, ægte tast-ikoner, hurtigere skrivning |
| 1.2 | Notifikation til ur (ntfy), øvetilstand |
| 1.3 | Ny app-UI i Thyxo-designsystemet: Klar, Peek, Indstillinger |
| 1.4 | Swipe-skrivning, præcis skrivning (kant-tryk vælger det sandsynlige bogstav), bogstav-rutine, vibrationer kan slås fra, emoji-tastatur som iOS (søgning + kategorier), info-menu uden klip, SecretKeys i Thyxo-kataloget |

| 1.4.1 | Ingen vibration når peeket sendes (retur, Peek-fanen og uret følger "Vibration ved peek") |
| 1.4.2 | Hurtigere skrivning (bogstav ved tryk ned, stavekontrol i baggrunden, touch-forsinkelse fjernes ved hver visning), forslags-pille som iOS 26, glas-farver, ⓘ-knappen "Vibration" = kun peek, mål i ⓘ-menuen |
| 1.4.3 | Tryk mellem tasterne vælger det bogstav, der fortsætter et kendt ord (egen ordliste + iOS-ordbog), ellers det mest sandsynlige efter forrige bogstav |
| 1.4.4 | Ingen død plads mellem tasterne (gennemsigtig baggrund slugte trykkene, nu næsten usynlig fyldfarve) |
| 1.4.5 | Send til Fake Google: tilskuerens færdige ord (retur, eller retur/luk) sendes som inject, så Fake Google på en anden telefon søger det |
| 1.4.6 | Fyldfarven bag tasterne er sort i stedet for grå (den grå gav en lys bar over tastaturet) |
| 1.4.7 | Forslagsteksten står hvor Apples gør (var 6,5 pt for lav under iOS' kant); valg af appens eget forslag tæller som færdig (peek + inject) |
| 1.4.8 | Forslags-pillen fuld højde nedad (ordet centreres i den); peek/inject når appen tømmer feltet ved forslag (sidst sete tekst, iOS giver tid til at sende); flere mål i ⓘ (vindue, far, y, sikker) for at finde iOS' skiftende kant |
| 1.5.0 | **SecretKeys Ur**: iPhone-app med ur-app (egen IPA, installeres med WatchBridge på Windows, se UR.md). Uret henter fra relæet hvert sekund, viser teksten stort, vibrerer 2× når tilskueren er færdig, holder sig i gang op til 1 time |
| 1.5.1 | Uret bygget ind i SecretKeys (`SecretKeys-Watch.ipa`, WatchBridge): iPhonen tillader kun 3 gratis apps i alt, uanset Apple ID, så en separat ur-app kunne ikke være der. Appen sender rummet til uret (Indstillinger → Ur) |
| 1.5.2 | App Group findes også, når WatchBridge har omdøbt den (navnet læses fra signatur-profilen). Ellers: synk-kode eller tastaturets Rum… |
| 1.6.0 | **Tastaturet forbinder altid**: standardrum `keys`, så det kun kræver Fuld adgang. Appen lægger indstillingerne i rummet, og tastaturet henter dem via relæet, når det åbnes, eller med Hent i ⓘ-menuen (App Group og synk-kode er ikke længere nødvendige). Gamle automatiske `keys-…`-rum flyttes til `keys` |
| 2.2.0 | **Fuldt navn** (valgfrit, fra som standard): skrev de kun en del af et navn, finder Peek de mest kendte personer. Peek viser bud og alternativer, uret viser det sikre bud med "?", nyt felt i urskive-designeren |
| 2.1.0 | **Sync virker om**: uret henter selv skiverne (direkte fra iPhonen, ellers krypteret gennem relæet), "Tjek igen" og tydelig status. Designeren: skygge, glød, emboss, kant, gradient, grupper, vælg flere og ret ind, kopiér stil, pile der stopper ved linjerne, lag aldrig større end skærmen, flere visninger af tid, dato og analogt ur, måler, "vis kun med peek". Uret: hent fra iPhone, ryd teksten, vibration til/fra, start i urskiven |
| 2.3.0 | **Låseskærm-editor** som Apples egen (live, træk i uret, skrift og farve, Liquid Glass i cifrene, dybde, udsnit, knapper, top) i stedet for de mange indstillinger. **ClockPlus** på låseskærmen og på egne urskiver: forskudt tid, forudsigelse eller tilskuerens klokkeslæt |
| 2.5.0 | **Glasset rettet** efter samme billede på ægte og falsk låseskærm (styrke, lysstribe lige oppefra, glatte kanter, tynd yderlinje, blød baggrund bag uret). **Notifikationer**: ses altid i Perform ("Notifikation", til ordet kommer), banner på hjemmeskærmen, Tidsfølsom, eget panel i editoren, så låseskærmen bliver stående, mens der skrives. **Dine ikoner**: klippes ud af et screenshot af hjemmeskærmen, uden røde tal. Face ID ved den store island står fri. |
| 2.5.1 | **Fejl fra testen rettet**: panelet falder ikke ned efter "Færdig", intet hul over tastaturet, kortet dækker ikke uret, ingen tabte bogstaver ved hurtig skrivning, ikonudklip finder hele docken og fjerner røde tal helt, "Slet" viser navnet på låseskærmen |
| 2.5.2 | Hjælpeteksten på siden "Fundet" (ikonudklip) står over ikonerne i stedet for bag dem |
| 2.5.3 | **"…" på hvert kort** i stedet for langt tryk (menuen kunne gælde den forkerte låseskærm eller urskive), slettede låseskærme kan hentes tilbage under Ny, ingen pletter efter røde tal, rammen om Dynamic Island passer |
| 2.6.0 | **Vælg selv, hvad der starter nedtællingen** (ClockPlus): 1–3 tryk, hold eller 2 fingre, hvor du vil på skærmen (træk rammen på plads), lydstyrkeknap, Action-knap (kun mens Perform er åben) eller af sig selv |
| 2.6.1 | **Fuldt navn som eget peek** på urskiverne: læg det på skiven ved siden af ordet. Uret slår selv op |
| 2.6.2 | **Ventetid efter tryk** (ClockPlus på låseskærmen): tryk, vent 4 sek. (eller lige det, du vil), og så tæller uret selv ned |
| 2.4.0 | **Ægte glas i uret**: regnet efter punkt for punkt mod ejerens iOS 26-screenshots (egen Metal-tegning, lyset følger telefonen). **Notifikationer** på låseskærmen (liste, stak, antal, Notifikationscenter) med tilskuerens ord flettet ind. **Flere låseskærme**. **Uret følger låseskærmens tid**. Rettet: låseskærmen hang halvvejs, når man gik ud og ind af appen |
| 2.0.0 | **Urskive-designer**: egne skiver med lag, flere peeks på samme skive, gitter, hjælpelinjer, live-visning, skabeloner og Sync til uret. Ny fane **Perform** til låseskærm, hjemmeskærm, røde tal og ur |
| 1.9.0 | **Musik-urskive**: lydafspiller med sangen, der høres på Hypnotisk lyd (melder siden selv), "Næste: …" mens den skifter, én vibration når den er inde |
| 1.7.0 | **Falsk låseskærm (Perform)**: iOS 26-låseskærm med din baggrund og ur-skrifterne, stryg op til kode-skærmen med Liquid Glass-taster. Hvert ciffer går til relæet (uret og Peek). Din kode, tilskuerens tal eller forsøg nr. N låser op til den falske hjemmeskærm. Omregning til dato (110410 = 11. april 2010) eller kort. **3 falske urskiver** på uret med peek: Aktivitet, Orange, Modulær |
| 1.7.1 | Ægte statuslinje, ud = hold 1 sek. øverst til højre, oplåsning "Samme tal anden gang", ur: hold 1 sek. = tilbage |
| 1.8.0 | **Røde tal på ikonerne**: notifikationstal på den falske hjemmeskærm, læst fra venstre = tilskuerens tal (fra relæet, koden eller et fast tal; skifter live). Vælg ikonerne ved at trykke, træk for at flytte alle, størrelse. Ud-zonen er så stor som et app-ikon. Dynamic Island-pillen kan slås fra. Guiden har låseskærm, ur og Fake Google |

**Ikke testet på telefon endnu:** 1.4. Swipe-skrivning og emoji-søgning er de nye, store dele.

## Hvad jeg skal bruge fra dig

| # | Hvad | Hvorfor | Status |
|---|---|---|---|
| 1 | **Test 1.4 på telefonen**: swipe-skriv "Hej jeg hedder Daniel", skriv hurtigt, åbn emoji + søg, åbn ⓘ-menuen | Swipe og præcis skrivning er bygget uden en iPhone. Tallene skal justeres efter din test | ⏳ |
| ✓ | Video af rutinen (KeyFX Acrostic) | Bygget som Akrostikon | ✅ |
| 3 | **Screenshot af ⓘ-menuen i Beskeder og i Instagram** (målelinjen nederst: skærm, tastatur, plads over) | iOS 26 lægger kun en kant over tredjepartstastaturer i Apples egne apps. Med målene kan Topafstand stilles automatisk pr. app | ⏳ |
| 4 | **Video af dig, der holder på en tast** (e, a, o) | Skabelon til accenter | ⏳ |
| 6 | **Test 2.5.1** (skriv en notifikation, tryk Færdig, klip ikoner igen): sammenlign glasset med din rigtige låseskærm igen (samme baggrund), og prøv notifikationerne | Tegnet efter dine billeder, men ikke set på en iPhone endnu | ⏳ |
| 5 | **Vælg fase** nedenfor (eller byt om på rækkefølgen) | Så jeg bygger det, du vil bruge først | ⏳ |
| ✓ | Lyde | Ikke vigtige (din besked 14-12) | ✅ |
| ✓ | Skriveadgang til Thyxo | SecretKeys står nu i projects.json med ikon | ✅ |
| ✓ | iPhone 15 Pro + Apple Watch SE (1. gen., watchOS 10.6.2) | Har Action-knap (fase D kan bruge den, ud over Tilbagetryk og Siri). Ur-appen bygges til watchOS 10 | ✅ |

## Faser (forslag)

### A. Rettelser efter din test 🔜
Alt fra punkt 1–3 ovenfor. Altid først.

### A2. Bogstav-rutinen ✅ (1.4)
- **Akrostikon** (standard, som i videoen): du skriver en demo-linje, tilskuerne maser bogstaver linje for linje (retur = ny linje). På deres tal (fx 3) står force-ordet lodret: HS**A**…, SH**N**…, WB**D**…, OO**Y**… = ANDY
- Ordet = force-ordet, eller sendt live fra Peek (Send → Force) mens rutinen kører. Tallet vælges diskret med 1–9 i ⓘ-menuen
- Faste pladser (3 = K, 7 = A …) som alternativ, eller "Lav" ud fra et ord (hvert n'te tegn)
- Slås til i værktøjslinjen (ABC-ikonet), info-menuen eller via et greb
- Mellemrum tæller med eller ej · Kun én gang · Slet går en plads tilbage

### B. Ægthed: tastaturet må ikke kunne skelnes fra Apples
- Hold på en tast for accenter (é, ö, å …)
- Bedre danske forslag (ordhyppighed, lærer tilskuerens ord)
- ✅ Emoji-tastatur med kategorier og søgning (1.4)
- ✅ Swipe-skrivning (1.4, finjusteres efter test)

### C. Stærkere effekter
- **Skift ved retur:** tilskueren ser sit eget ord, men retur skriver dit force-ord
- **Forslags-force:** dit ord dukker op som forslag, tilskueren vælger det "selv"
- Force-lister pr. kategori (kort, byer, navne, sange)
- Peek → force i ét tryk fra Peek-fanen

### D. Styring for dig
- **Rutiner:** gem en hel opsætning ("Spotify-sang", "Kortet") og skift med ét tryk eller greb
- Siri, Action-knap og Tilbagetryk (Back Tap, iPhone 15 Pro): "Sæt force-ord til Paris", force til/fra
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
- Tastelyde er ikke vigtige (14-12-2026).
- Vibrationer: tastetryk og hemmelige signaler kan slås fra hver for sig; Peek-telefonen har sin egen.
- Al styring på tastaturet sker med swipes på forslagsbjælken. Ingen hold-greb på taster.
- App-UI følger designsystemet fra Penge Trick, MindTrace og Peek.
- Alt udgives via main → SideStore-sourcen.

## Pris og risiko

- Widgets, Kontrolcenter og Live Activity kræver ekstra app-mål = ekstra App ID'er (gratis konto: 10 pr. 7 dage, 3 aktive apps). Siri og Action-knappen bør kunne laves uden.
- Swipe-skrivning afhænger af iOS' danske ordbog på telefonen. Ord, den ikke kender, kan ikke swipes (skriv dem med tryk).
- Peek kræver net og Fuld adgang. Force og spøgelse virker uden net (outs).

## Peek-modtagere

| Hvor | Adresse / app |
|---|---|
| SecretKeys' Peek-fane | Samme rum som tastaturet |
| Peek-appen (Fake Google) | Samme rum |
| Web | https://soeg.vercel.app/peek.html?r=DIT-RUM |
| Ur | ntfy-appen på telefon 2 (Indstillinger → Notifikation) |
