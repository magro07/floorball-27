# Auftrag: Figuren, Trikots und Animationen in Blender

Arbeitsordner: `/home/max/Floorballspiel-wt/figuren`, Zweig `figuren`. Lies zuerst `docs/MASTERPLAN.md`; er gilt verbindlich.
Dein Bereich: `tools/blender_chars/*`, `assets/models/player*.glb`, `assets/models/goalie*.glb`, `src/game/player_visual.gd`.

Du bist der 3D-Spezialist, Blender (`blender`, Version 5.2) ist dein Hauptwerkzeug. Animationen und Aussehen sind für Max die wichtigsten Punkte, und sie sind noch nicht gut genug. Die vorhandenen Figuren entstehen per Python (`tools/blender_chars/build_all.sh`). Clip- und Bone-Namen stehen in den Skripten. Godot entfernt beim Import das Suffix `-loop`.

## Pflicht

1. **Modelle:** deutlich bessere Proportionen, Gesichter, Kleidungsfalten, Hallenschuhe und ein echter Floorball-Schläger mit erkennbarer Schaufel. Prüfe Knie, Ellbogen, Schultern und Hüfte in allen Clips auf Knicke. Mehrere Gesichter und Frisuren pro Spieler, gesteuert über einen stabilen Wert aus dem Namen.
2. **Frauen-Figur:** eigenes Modell oder Formvariante für die 1. FBL Damen (`int(team.league) == 2448`) mit gleichem Skelett und allen Clips, dazu eine Torhüterin.
3. **Trikots:** Vereinsfarben aus `c1` und `c2`, Wappen auf der Brust aus `crest_<team.id>.png`, Rückennummer und Nachname (`last`) sauber auf dem Rücken statt schwebendem Label, etwa über eine zur Laufzeit erzeugte Textur oder einen Shader. Muss bei 38 Teams funktionieren, auch bei weißen und schwarzen Trikots.
4. **Animationen:** Lege sie als echte Pose-zu-Pose-Animation an, nicht als Sinuskurven. Arbeite mit klaren Schlüsselposen, Timing und Spacing, Vorbereitung, Durchschwung, Nachschwingen, Gewichtsverlagerung und Rumpfdrehung. Recherchiere die echte Floorball-Technik. Nötig sind: Schlagschuss, Handgelenkschuss, Schlenzer, Direktschuss, Rückhand; kurze Pässe rechts und links; Ballannahme; Dribbling; Antritt, Abbremsen, Richtungswechsel; Jubel in mehreren Varianten; Penalty-Anlauf und Finten; Torwart: Grundstellung, Seitwärtsrutschen, Paraden tief und hoch, Fangen, Abwurf, Aufstehen. Alle Clips nahtlos, keine rutschenden Füße bei normaler Laufgeschwindigkeit.
5. **Übergänge und Kontakt:** `player_visual.gd` überblendet flüssig zwischen Clips, stimmt die Laufanimation auf die echte Geschwindigkeit ab, neigt die Figur im Kurvenlauf leicht und richtet den Oberkörper zum Ball aus. Schaufel und Ball müssen sichtbar zusammenpassen: Lege den Ballbezug als Funktion fest, die die Master-Session verdrahten kann, etwa über die Weltposition des Bones `stick_blade`.
6. **Optimierung:** LODs oder gestufte Modelle. 12 Figuren plus Publikum bei stabilen 60 fps auf der RTX 4050. Unter 12k Tris je Figur in der Nahansicht.

## Schnittstelle

Die Spiellogik erzeugt neue Aktionsnamen in `SimPlayer.action`. Bis dahin gelten `pass, shot, slap, tackle, block, stumble, celebrate, faceoff, save, g_throw`. Neue Namen dürfen nur eine Tabelle erweitern.

## Nachweis

Prüfe mit kleinen Vorschaubildern und Standbildern aus dem echten Spiel, nicht nur im Viewport, und bewerte sie harsch. Prüfe Schüsse als Bildfolge mehrerer Frames. Bericht mit Tris-Zahlen, Clip-Liste und bekannten Mängeln.
