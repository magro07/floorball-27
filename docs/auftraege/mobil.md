# Auftrag: Mobile Veröffentlichung vorbereiten

Arbeitsordner `/home/max/Floorballspiel-wt/mobil`, Zweig `mobil`. Lies `docs/MASTERPLAN.md`.
Dein Bereich: `export_presets.cfg`, `.github/workflows/*`, neu `src/core/platform.gd`, `src/ui/touch_*.gd`, `docs/MOBIL.md`, in `project.godot` nur plattformbezogene Einträge.

## Ziel

Android und iOS technisch vorbereiten. Kein Store-Eintrag, keine Konten, keine Veröffentlichung, keine Signaturschlüssel im Repo.

## Pflicht

1. **Renderer:** Mobile-Renderer als Plattformvorgabe (Vulkan, Rückfall GL Compatibility), angepasste Materialien und Shader, sichtbarer Vergleich zur Desktop-Fassung.
2. **Touch-Steuerung:** Virtueller Stick und Tasten für Pass, Schuss, Sprint, Wechsel, Moves, auch Wischgesten für Schüsse. Touch als virtuelles Gamepad über `Input.parse_input_event`, damit `human_controller.gd` unverändert bleibt. Anpassbare Größe und Position, nur auf Touch-Geräten sichtbar. Menüs und Pause mit Touch bedienbar, ausreichend große Ziele.
3. **Bildschirm:** Querformat, Safe Area, Notch, Seitenverhältnisse 16:9 bis 21:9, Lesbarkeit des HUD auf 6 Zoll.
4. **Leistung:** Eigene Stufe unter 0 für Mobilgeräte, Zielwert 30 fps auf Mittelklassegeräten, 12 Figuren mit Auto-LOD, Publikum reduziert, Wärme und Akku beachtet, Pause bei Hintergrund, Speichern beim Verlassen.
5. **Größe:** Texturkompression ETC2 und ASTC, Musik und Ton komprimiert. Ziel unter 500 MB Download. Ausgabe der aktuellen Größe.
6. **Export:** `export_presets.cfg` für Android (AAB und Debug-APK) und iOS (Xcode-Projekt), Paketname `de.grohmann.floorball27`, Version aus einer Stelle. Android-Build kann lokal laufen, sobald die Werkzeuge da sind. iOS braucht einen Mac.
7. **Automatisierung:** GitHub-Action, die bei Bedarf Android baut, ohne Geheimnisse im Repo.
8. **Doku:** `docs/MOBIL.md` mit allen Schritten bis zur Einreichung, Liste aller Dinge, die nur Max erledigen kann (Entwicklerkonten, Signaturen, Datenschutzerklärung, Altersfreigabe, Rechte an Wappen, Liga- und Spielernamen).

## Grenzen

Godot-Exportvorlagen darfst du von den offiziellen Godot-Releases laden. Das Android-SDK verlangt die Annahme von Google-Lizenzen: Akzeptiere sie nicht selbst. Baue alles bis dorthin und melde an `main`, wenn dieser Punkt erreicht ist.

## Nachweis

Simulierter Touch-Test auf dem Desktop mit `--touch`, Mobile-Renderer unter Xvfb, Standbilder bei 2400 × 1080, Bericht mit Größen und offenen Punkten.
