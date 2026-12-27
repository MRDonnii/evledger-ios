# EV Ledger – Smart Charge (iOS)

Native iOS-app (iPhone & iPad, iOS 17+) til **EV Ledger – Smart Charge** med Face ID, widgets i fire Tesla-designs (Garagen, Showroom, Ladeporten og Bilens skærm), låseskærm-widgets, Dynamic Island, iOS 18 Kontrolcenter-knapper, Apple Maps og fuld styring af bil og ladeboks.

## Funktioner
- **Overblik**: Live bilstatus (*Ude at køre*, *Lader nu*, *Venter på billig strøm*, *Færdig*, *Hjemme*), bilbillede, batteriring, bilkommandoer (lås/lås op, klima + temperatur, afrimning, Sentry, ladeloft, væk/opdatér), kontekstbevidst ladestyring (skjuler plug-in-knapper når bilen ikke er sat til), *"Bilen er færdig"*-rapport, Lade-assistent (*Billig opfyldning* Ja/Nej), samt interaktiv 24t/30t Swift Charts elpris-graf.
- **Face ID & Sikkerhed**: Eget låsevindue over alt (inkl. app-skifter-sløring), valgfri låsetid (Straks / 1 / 5 / 15 min), adgangskode-reserve, og Face ID-krav på følsomme handlinger (oplåsning af bil og Zaptec-kommandoer).
- **Hjemme / Udefra automatisk**: Hurtig LAN-forbindelse hjemme og automatisk skift til ekstern HTTPS/Tailscale-URL udefra via `NWPathMonitor`.
- **Widgets & Kontrolcenter**: Widgets kun med information (et tryk åbner appen) i fire designs (Garagen, Showroom, Ladeporten og Bilens skærm): "Bilens batteri" (lille–ekstra stor + låseskærm), "Næste ladning" (lille, mellem), "Elpriser" (lille, mellem, stor), "Rækkevidde" (lille), "Alle biler" (mellem, stor) og "Elpris nu" på låseskærmen. Dertil Dynamic Island Live Activity og iOS 18 Kontrolcenter-knapper.
- **Kort & Ladere**: Apple MapKit med bilens live GPS-position, aktiv kørerute og offentlige ladestandere i nærheden med direkte navigation.
- **Regnskab & Kørebog**: Månedsoverblik, 6-måneders graf, alle ladninger med batteriprocent (`start% → slut%`), kørebog med privat/erhverv-skift og CSV-deling.
- **Biler, Ladere & Fuld Web-portal**: Ladeboksstatus, Zaptec-kommandoer med dobbelt-bekræftelse, sundhedstjek med *Ret*-knapper, samt integreret autentificeret web-portal til Katalog, Brugerstyring, Backup og Hændelseslog.

## Widget-design
Åbn Indstillinger → Widget-design, og vælg mellem **Garagen** (mørk), **Showroom** (lys), **Ladeporten** (mørk) eller **Bilens skærm** (lys). Hold fingeren på en widget og vælg Rediger widget for at vælge bil eller design for den enkelte widget. Efter opdatering fra 1.0.1 eller 1.0.2 skal appen åbnes én gang for at dele de gemte indstillinger med widgets.

## Byg & installation (macOS + Xcode)
```bash
chmod +x tools/reinstall.sh
./tools/reinstall.sh --unsigned   # tjek at koden bygger uden signering
./tools/reinstall.sh --test       # kør enhedstests i iOS-simulator
./tools/reinstall.sh              # byg, signér og installér på tilsluttet iPhone/iPad
```

Egne værdier (team, bundle-id, App Group) kan lægges i `.local.env` (ignoreret af git) som `EV_TEAM_ID`, `EV_BUNDLE_ID` og `EV_APP_GROUP`. Kan App Group ikke signeres, bygger scriptet uden, og app og widgets deler så via Keychain (`EV_NO_APP_GROUP=1` tvinger det).
