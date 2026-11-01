# Auftrag: Karrieremodus

Arbeitsordner `/home/max/Floorballspiel-wt/ui`, Zweig `ui`. Merge zuerst `refs/heads/main`. Lies `docs/MASTERPLAN.md` und `docs/REFERENZ.md`.
Dein Bereich: `src/ui/*`, `src/game/hud.gd`, `src/core/game_state.gd`, neu `src/core/career*.gd`, `assets/data/career*.json`, `README.md`.

## Festlegung

Spielerkarriere über mehrere Saisons. Der Spieler erstellt eine eigene Figur (Name, Nummer, Position, Schusshand, Aussehen) und beginnt bei einem Verein der 2. FBL, Männer oder Frauen.

## Pflicht

1. **Saisonablauf:** Spieltage aus der vorhandenen Saison, Auf- und Abstieg, mehrere Saisons nacheinander, robustes Speichern, Rückkehr ins Menü jederzeit.
2. **Spiele:** Der Spieler steuert standardmäßig nur die eigene Figur, wählbar auch das ganze Team. Lege dafür `cfg.career_player` an, die Master-Session verdrahtet die Steuerung. Eiszeit hängt von Leistung, Form und Trainervertrauen ab.
3. **Interviews:** Nach Spielen, vor Derbys, nach Toren, bei Krisen und Rekorden. Eine Reporterfigur stellt Fragen, der Spieler wählt aus mehreren Antworten mit Ton (bescheiden, selbstbewusst, angriffslustig, teamorientiert). Antworten wirken auf Moral, Trainer, Mitspieler und Fans. Mindestens 120 Fragen und 300 Antworten als Datei, abhängig von Ergebnis, Gegner, Rolle und Vorgeschichte, ohne Wiederholungen in kurzer Folge. Keine KI zur Laufzeit.
4. **Entwicklung:** Training zwischen den Spielen mit Schwerpunkten, Attribute steigen und altern, Formkurve, Verletzungen, neue Moves freischalten.
5. **Karriere-Welt:** Vertragsangebote, Vereinswechsel, Berater-Nachrichten, Wechsel in stärkere Ligen, ein fiktives Ausland als Ziel, Berufung in die Nationalmannschaft, Auszeichnungen, Rekorde, Karriere-Statistik, Karriereende.
6. **Oberfläche:** Eigene Karrierezentrale im bestehenden Design mit Kalender, Postfach, Schlagzeilen, Spielerprofil, alles mit Tastatur, Maus, Gamepad und später Touch.

7. **Spieler-Editor:** Gesicht, Hautton, Frisur, Haarfarbe, Bart, Größe, Statur, Mann oder Frau, Nummer, Schusshand, Schläger, Schuhe, Stutzen, Jubel, mit drehbarer 3D-Vorschau und später änderbar.
8. **Kader:** In Schnellspiel, Saison und Karriere stellst du aus dem echten Kader selbst auf: Einsatz, Tribüne, Reihen, Positionen, Überzahl, Unterzahl, Torwart, automatisch per Knopf, speicherbar je Team.
9. **Spielerauswahl:** Vor der Partie wählbar: ganzes Team oder ein bestimmter echter Spieler über `cfg.career_player`.
10. **Transfers:** Transferphase in jeder Sommerpause und ein Winterfenster. Angebote für die eigene Figur mit Verhandlung über Gehalt, Laufzeit, Rolle und Eiszeit, Leihe, Ablöse, Marktwert aus Stärke, Alter und Leistung, Scouting-Interesse nach guten Spielen, eigener Wechselwunsch, Kaderplanung des Vereins. Vereine transferieren auch andere Spieler nach Bedarf, die Kader ändern sich nur im Spielstand, die Originaldaten bleiben. Transferliste und Marktwerte einsehbar.

## Grenzen bei echten Personen

Vereine und Spieler sind echt. Darum sagen und tun echte Personen nichts Erfundenes außerhalb der Spielsimulation: Interviews führt nur die eigene Figur, Reporter, Berater, Trainer und Funktionäre sind frei erfunden, ebenso Skandale, Verletzungsmeldungen und Gerüchte, die sich nur auf die eigene Figur beziehen dürfen. Schlagzeilen über andere geben nur simulierte Spielergebnisse und simulierte Transfers ohne erfundene Gründe oder Aussagen wieder, klar als Teil der Spielwelt.

## Nachweis

Automatischer Lauf über drei Saisons ohne Fehler, Speichern und Laden in jeder Phase, Rundgang im `--uitest`, Standbilder, Bericht mit neuen Schnittstellen.
