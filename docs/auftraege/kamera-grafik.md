# Auftrag: Kameras, Präsentation und Grafik

Arbeitsordner: `/home/max/Floorballspiel-wt/kamera-grafik`, Zweig `kamera-grafik`. Lies zuerst `docs/MASTERPLAN.md`; er gilt verbindlich.
Dein Bereich: `src/game/match.gd`, `src/game/match_camera.gd`, `src/game/arena_stage.gd`, `src/game/crowd.gdshader`, `tools/arena/*`, `assets/models/arena.glb`, `goal.glb`, `fan.glb`, Hallen-Texturen außer `crest_*`.

Das Aussehen des Spiels hat für Max höchste Priorität. Baue Sichtbares in Blender (`tools/arena/`), nicht als grobe Godot-Grundformen.

## Pflicht

1. **Kameras:** `Game.settings.get("camera", "tv")` mit `tv` (Sendeperspektive, besser geführt), `tief` (nah und tiefer), `hinter_tor` (Längsachse, folgt dem Angriff). Keine Sprünge beim Seitenwechsel, keine ruckartige Nachführung, vorausschauende Bewegung, leichter Zoom bei Torchancen. Der Ball bleibt immer im Bild und gut sichtbar. Eigene ruhige Einstellungen bei Standards, Bullys und Penaltys.
2. **Präsentation:** Einlauf und Vorstellung vor der Partie, Bully-Nahaufnahme, Tor-Sequenz mit Kamerafahrt auf den Schützen und Jubel, Wiederholung mit mehreren Perspektiven, Zeitlupe, Überblendung und automatischer Rückkehr. Wichtige Paraden und Pfostenschüsse bekommen kurze Wiederholungen. Alles überspringbar, `Game.settings.get("replays", true)` schaltet Wiederholungen ab.
3. **Ball:** echter Lochball als Blender-Modell mit sichtbaren Löchern, Rotation aus der Bewegung, Bewegungsunschärfe oder dezente Spur bei harten Schüssen, Bodenkontakt-Schatten. Bleibt gut sichtbar.
4. **Grafik:** Licht wie in einer echten Halle (mehrere Flutlichtfelder, weiche Kontaktschatten unter Spielern, Bodenreflexion der Lichter). Netz bewegt sich bei Toren. Die Banner zeigen noch die alten erfundenen Vereine: Tausche sie gegen neutrale Liga-Motive oder Heimteam-Inhalte. Heimteam-Farben in Videowürfel, Bannern und Publikum (`Game.teams[i].c1`). Publikum reagiert sichtbarer. `team.arena` als Hallenname im Videowürfel, wenn sinnvoll.
5. **Qualitätsstufen:** `Game.settings.get("quality", 2)` (0, 1, 2) steuert SSR, SSAO, Glow, Schatten, Publikumsdichte. Stufe 2 hält in Full HD stabil 60 fps auf der RTX 4050, Stufe 0 ist auf der Intel-Grafik spielbar.
6. **Aufbau:** Halte `match.gd` als schlanken Verteiler und lagere die Wiederholung in `src/game/match_replay.gd` aus. Plane eine Stelle für den Ballbezug an der Schaufel ein; die Figuren-Session liefert dafür eine Funktion.

## Nachweis

Standbilder aus dem echten Spiel, harsch gegen den Eindruck einer TV-Übertragung bewertet. Gemessene fps auf dem echten Display, nur wenige Sekunden lang.
