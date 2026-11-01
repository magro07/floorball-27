# Auftrag: Menüs, HUD und Einstellungen

Arbeitsordner: `/home/max/Floorballspiel-wt/ui`, Zweig `ui`. Lies zuerst `docs/MASTERPLAN.md`; er gilt verbindlich.
Dein Bereich: `src/ui/*`, `src/game/hud.gd`, `src/core/game_state.gd`, `project.godot`, `default_bus_layout.tres`, `README.md`.

Die Menüs sind ein schlichter Prototyp ohne eigene Schrift. Es gibt jetzt 38 echte Teams in vier Ligen (`Game.teams`, `Game.leagues`, `Game.league_teams()`, Logos unter `crest_<id>.png`).

## Pflicht

1. **Visuelles System:** klare, hochwertige Gestaltung wie in einem aktuellen Sportspiel, mit eigener frei lizenzierter Schrift (Lizenz im Bericht), Karten, Übergängen, Fokus-Animationen und Hintergrund aus der echten Halle. Kein generisches Dunkelblau mit Gold und Standard-Buttons.
2. **Teamauswahl:** Liga wählen, dann Team über Karten mit Wappen, Farben, Stärke, Tabellenplatz und Top-Scorern. Komplett bedienbar mit Tastatur, Maus und Gamepad. Schnellspiel, Penaltyschießen, Training, 2 Spieler.
3. **Aufstellung:** Reihen und Positionen vor der Partie und in der Pause tauschen, Spielerwerte, Saisonstatistik. Die Reihenfolge in `team.players` plus `bench` ergibt die Aufstellung. Stimme dich über Daten in `Game.match_cfg` ab, ohne Spiellogik-Dateien zu ändern; die Spiellogik baut gleichzeitig drei Reihen.
4. **Liga-Saison:** alle vier Ligen, Tabelle, Spielplan, Ergebnisse anderer Spiele, Scorerliste, Saisonende, robustes Speichern. Wählbar: neue Saison oder ab dem echten Tabellenstand aus `team.table` weiterspielen.
5. **Einstellungen, die wirklich wirken:** Kamera (`camera`), Grafikstufe (`quality`), Wiederholungen (`replays`), Schuss- und Passhilfe (`assist_shot`, `assist_pass`), `music`, `sfx`, `crowd`, `sound`, Schwierigkeit, Drittellänge, Vollbild, Auflösung, freie Tastenbelegung für Tastatur und Gamepad mit Konfliktprüfung. Die Belegung liegt in `Game.settings`; dokumentiere das Format im Bericht, die Master-Session verdrahtet es mit `human_controller.gd`.
6. **HUD:** Spielstand und Uhr im Stil einer Sendung mit Wappen, Strafzeiten und Überzahl-Anzeige, Spielername über dem aktiven Spieler, Stamina, Schusskraft als gut lesbare Leiste, Passziel-Anzeige, Radar. Einblendungen zu Toren mit Schütze und Vorlage, Spieler des Spiels, Pausen- und Endstatistik. Eine kurze interaktive Einführung beim ersten Start.
7. **Pause:** Aufstellung, Statistik, Steuerung, Einstellungen, Aufgeben. Alles mit Gamepad.
8. **README** aktualisieren, Startzeit prüfen.

`_season_new` zeigt derzeit nur die 1. FBL Herren, das ist ein Provisorium aus Commit `65e9337`.

## Nachweis

Standbilder aus dem echten Spiel bei 1280 × 720 und 1920 × 1080, selbstkritisch bewertet.
