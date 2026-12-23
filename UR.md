# SecretKeys med ur – installation med WatchBridge (Windows)

`SecretKeys-Watch.ipa` er den almindelige SecretKeys (app + tastatur) med ur-appen indeni. Uret viser tilskuerens tekst stort og vibrerer to gange, når de er færdige (retur eller et valgt forslag). Uret henter selv fra relæet, så det virker, også når iPhonen er låst op.

Den bruger **ingen ekstra app-plads** (iPhonen tillader 3 apps med gratis profil i alt, uanset Apple ID). Til gengæld installeres og fornyes SecretKeys nu med WatchBridge på laptoppen i stedet for SideStore.

## Det skal du have klar

- Windows 10 22H2 / 11 (64-bit) med **Apple Devices** (Microsoft Store) eller iTunes
- **WatchBridge**: `watchbridge-windows.zip` fra https://github.com/AdminZachary/WatchBridge/releases/latest (pak ud; SmartScreen advarer første gang → "Kør alligevel")
- USB-C-kabel, der kan overføre data
- iPhone med **Udviklertilstand** slået til (Indstillinger → Anonymitet & sikkerhed)
- Uret: opladet, på håndleddet, låst op, kun ét ur parret
- Apple ID + telefonen til to-faktor-koden
- `SecretKeys-Watch.ipa` fra den nyeste Release: https://github.com/Thyxo/SecretKeys/releases/latest

## Første gang (ca. 30 min)

1. **Slet SecretKeys** på iPhonen (og "SecretKeys Ur", hvis den kom ind). Skriv dit rum ned først.
2. Sæt iPhonen i laptoppen med kablet. Tryk **Har tillid** på iPhonen.
3. Start `WatchBridge.exe`, og vælg din iPhone.
4. **Udviklertilstand på uret:** følg WatchBridge. Tryk **Har tillid** på uret, når det spørger. Gå på uret til Indstillinger → Anonymitet & sikkerhed → **Udviklertilstand** → slå til → uret genstarter → bekræft. Tryk "Tjek igen" i WatchBridge.
5. Log ind med din Apple ID i WatchBridge.
6. Vælg `SecretKeys-Watch.ipa` → **Signér og installér**. Først kommer iPhone-appen, så ur-appen (et par minutter).
7. På iPhonen: Indstillinger → Generelt → VPN og enhedsadministration → din Apple ID → **Hav tillid**.
8. Åbn **SecretKeys**, sæt dit rum ind igen (Peek-fanen: tryk på "rum" øverst), og slå tastaturet til igen (Indstillinger → Generelt → Tastatur → Tastaturer → Dansk (SecretKeys) → Tillad fuld adgang).
9. SecretKeys → **Perform** → tryk **Sync til uret**.
10. Åbn **SecretKeys** på uret én gang. Øverst står rummet og en grøn prik.

## Test

1. Skriv med SecretKeys-tastaturet, og tryk retur.
2. Uret vibrerer to gange og viser teksten stort (Peek-fanen viser det samme).
3. Klar-fanen: er alt grønt? Står der noget om synk, så brug synk-koden (se nedenfor).

## Under showet

- Åbn SecretKeys på uret. Øjet øverst (orange) betyder, at appen holdes i gang (op til 1 time). Ét lille tik, når timen er ved at gå.
- ✕ ved siden af Perform fjerner den gamle tekst før næste tilskuer.
- Hold fingeren på urets skærm: rum, "Hold i gang", vibration, "Start i urskiven" og "Hent fra iPhone".
- Sæt evt. uret til at blive i appen: Indstillinger → Generelt → Vend tilbage til ur → SecretKeys → 1 time.

## Hver 7. dag

En gratis Apple ID udløber efter 7 dage. WatchBridge fornyer selv over Wi-Fi, når laptoppen er tændt og på samme net (efter første gang med kabel). Ellers: sæt kablet i og tryk forny.

Ny version af SecretKeys: hent den nye `SecretKeys-Watch.ipa` og installér den med WatchBridge (indstillingerne bliver).

## Alternativ: SideStore med Watch-understøttelse (uden WatchBridge)

SideStore-sourcen peger på `SecretKeys-Watch.ipa`. Almindelig SideStore signerer ikke ur-appen, så brug en Watch-udgave af SideStore (fx `SideStore-Watch` fra https://github.com/9andmoai/Fairway). Uofficiel; brug gerne et separat Apple ID.

1. Læg `SideStore-Watch-….ipa` ind via SideStore → My Apps → + (oven på den gamle).
2. Én gang på Windows: `Fairway-WatchInfo.exe` viser urets UDID.
3. SideStore → Indstillinger → Developer Portal Services → Watch Support: UDID → Verify Watch registration → Prepare Watch pairing (uret på håndleddet, godkend på uret).
4. Slet SecretKeys, og installér den fra sourcen (eller My Apps → + med `SecretKeys-Watch.ipa`). Ur-appen sendes bagefter til uret. Fejl står i View Error Log under `[watch]`.

## Hvis noget fejler

- **Indstillinger når ikke tastaturet** (fx force-ord): WatchBridge kan have sprunget App Group over. Klar-fanen viser "Tryk Synk": tryk Synk, og skift til SecretKeys med globus-tasten efter hver ændring.
- **"Kan ikke læse urets oplysninger"**: lås uret op, og hold det tæt på telefonen. Se WatchBridge-loggen ("Indstillinger og logs").
- **App på uret ✗**: installér igen fra WatchBridge.
- **Rød prik på uret**: forkert rum, eller uret har ikke net (iPhone eller Wi-Fi).
- **Tilbage til SideStore**: slet SecretKeys, og installér den fra SideStore igen (uden ur).
- Send et screenshot af WatchBridge-loggen, så retter vi det.
