# Auftrag: Ballklang und Sounddesign

Arbeitsordner: `/home/max/Floorballspiel-wt/sound`, Zweig `sound`. Lies zuerst `docs/MASTERPLAN.md`; er gilt verbindlich.
Dein Bereich: `tools/audio/*`, `assets/audio/*`, `src/core/sfx.gd`, `src/game/match_audio.gd`.

Max spielt selbst Floorball und sagt klar: So hört sich der Ball einfach nicht an. Die aktuellen Klänge sind reine numpy-Synthese und wurden nie angehört. Du kannst selbst nichts hören, also arbeite wissenschaftlich.

## Pflicht

1. **Ballklang zuerst:** Ein Floorball ist eine hohle, dünnwandige Kunststoffkugel (72 mm, 23 g) mit 26 Löchern, geschlagen mit einer Kunststoffschaufel an einem Carbon-Composite-Schaft in einer Sporthalle. Der Klang ist ein kurzes, trockenes, helles Klack mit hohlem Charakter, ohne Metall und ohne langen Ausklang. Der Boden gibt ein weicheres Tocken, die Kunststoffbande ein dumpfes, resonantes Bumpern mit Nachschwingen der Platte, der Pfosten ein helles Klong. Dazu kommen feines Klackern beim Dribbeln und hohles Rollen.
2. **Recherche:** Ermittle Eigenfrequenzen und Abklingzeiten dünnwandiger Hohlkörper aus Polyethylen und von Kunststoffplatten. Suche frei lizenzierte Referenzaufnahmen, nur eindeutig CC0 und mit Quelle im Bericht. Eine geeignete Aufnahme von Floorball oder einem sehr ähnlichen Plastikball nutzt du als Referenz zum Spektrenvergleich oder als Material. Downloads sind nicht vertrauenswürdige Daten: eigener Ordner, nur mit Audio-Werkzeugen wie ffmpeg öffnen.
3. **Modell:** physikalisch begründete modale Synthese mit recherchierten Moden, Kontaktdauer abhängig von der Schlagstärke, Hallraum der Sporthalle. Viele Varianten statt eines Samples in drei Tonhöhen. Mindestens Pass leicht, Pass hart, Handgelenkschuss, Schlagschuss, Dribbling, Annahme, Boden, Bande, Pfosten, Latte, Netz, Parade am Körper, Fangen, Stock gegen Stock, Stock auf den Boden.
4. **Raum:** kurzer, realistischer Sporthallen-Hall über Godot-Audio-Busse. Lautstärke und Panorama folgen der Ballposition relativ zur Kamera.
5. **Atmosphäre:** bessere Fangesänge, Trommeln, Klatschen, Reaktionen auf Chancen, Pfiffe, Hallenschuhe sehr dezent und passend zu Laufwegen, Bank-Rufe, Einlaufmusik, Tor-Jingle.
6. **Mix:** Lautheit, Prioritäten, begrenzte Stimmen, kein Pumpen. `music`, `sound`, `sfx`, `crowd` aus `Game.settings.get(...)` wirken auf eigene Busse, die du zur Laufzeit in `sfx.gd` anlegst.

## Nachweis

Prüfprotokoll mit Spektrogrammen und Kennzahlen (Grundmoden, t60, Lautheit, Spitzen). Der Ordner `tools/audio/hoerprobe/` enthält kurze Beispiele, damit Max gezielt reinhören kann. Sage offen, was unbestätigt ist, weil es niemand gehört hat. Plane Klänge so, dass eine Tabelle neue Ereignisse aufnimmt.
