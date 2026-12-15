# SecretKeys Ur – installation med WatchBridge (Windows)

"SecretKeys Ur" er en lille iPhone-app med ur-appen indeni. Uret viser tilskuerens tekst stort og vibrerer to gange, når de er færdige (retur eller et valgt forslag). Uret henter selv fra relæet, så det virker, også når iPhonen er låst op.

SideStore og SecretKeys-tastaturet røres ikke. Ur-appen bruger det 3. app-slot på en gratis Apple ID.

## Det skal du have klar

- Windows 10 22H2 / 11 (64-bit) med **Apple Devices** (Microsoft Store) eller iTunes
- **WatchBridge**: `watchbridge-windows.zip` fra https://github.com/AdminZachary/WatchBridge/releases/latest (pak ud; SmartScreen advarer første gang → "Kør alligevel")
- USB-C-kabel, der kan overføre data
- iPhone med **Udviklertilstand** slået til (Indstillinger → Anonymitet & sikkerhed)
- Uret: opladet, på håndleddet, låst op, kun ét ur parret
- Apple ID + telefonen til to-faktor-koden
- `SecretKeys-Ur.ipa` fra den nyeste Release: https://github.com/Thyxo/SecretKeys/releases/latest

## Første gang (ca. 30 min)

1. Sæt iPhonen i laptoppen med kablet. Tryk **Har tillid** på iPhonen.
2. Start `WatchBridge.exe`, og vælg din iPhone.
3. **Udviklertilstand på uret:** følg WatchBridge. Tryk **Har tillid** på uret, når det spørger. Gå på uret til Indstillinger → Anonymitet & sikkerhed → **Udviklertilstand** → slå til → uret genstarter → bekræft. Tryk "Tjek igen" i WatchBridge.
4. Log ind med din Apple ID i WatchBridge.
5. Vælg `SecretKeys-Ur.ipa` → **Signér og installér**. Først kommer iPhone-appen, så ur-appen (det tager et par minutter).
6. På iPhonen: Indstillinger → Generelt → VPN og enhedsadministration → din Apple ID → **Hav tillid**.
7. Åbn **SecretKeys Ur** på iPhonen, og skriv dit rum (samme som i SecretKeys). Det sendes selv til uret.
8. Åbn **SecretKeys** på uret én gang. Øverst står rummet og en grøn prik.

## Test

1. Skriv med SecretKeys-tastaturet, og tryk retur.
2. "SecretKeys Ur" på iPhonen viser teksten under **Test**, og uret vibrerer to gange og viser den stort.

## Under showet

- Åbn SecretKeys på uret. Øjet øverst (orange) betyder, at appen holdes i gang (op til 1 time). Ét lille tik, når timen er ved at gå.
- Hold fingeren på urets skærm: rum og "Hold i gang".
- Sæt evt. uret til at blive i appen: Indstillinger → Generelt → Vend tilbage til ur → SecretKeys → 1 time.

## Hver 7. dag

En gratis Apple ID udløber efter 7 dage. WatchBridge fornyer selv over Wi-Fi, når laptoppen er tændt og på samme net (efter første gang med kabel). Ellers: sæt kablet i og tryk forny.

## Hvis noget fejler

- **"Kan ikke læse urets oplysninger"**: lås uret op, og hold det tæt på telefonen. Se WatchBridge-loggen ("Indstillinger og logs").
- **App på uret ✗** i SecretKeys Ur: installér igen fra WatchBridge.
- **Rød prik på uret**: forkert rum, eller uret har ikke net (iPhone eller Wi-Fi).
- Send et screenshot af WatchBridge-loggen, så retter vi det.
