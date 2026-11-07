# Floorball 27

3D-Floorball-Sportspiel in Godot 4.7: 5 gegen 5 plus Torwart, IFF-Feldmaße, TV-Präsentation.

## Starten

```bash
./spielen.sh
```

## Modi

- Schnellspiel: 1 Spieler, 2 Spieler (Tastatur + Gamepad) oder CPU gegen CPU
- Liga-Saison: 1. FBL Herren, 1. FBL Damen, 2. FBL Herren Nord/West und Süd/Ost, je Hin- und
  Rückrunde oder ab dem echten Tabellenstand, mit Tabelle, Spielplan, Ergebnissen und Scorern
- Penaltyschießen
- Training ohne Uhr und Fouls
- Einführung: läuft beim ersten Start einmal und ist im Hauptmenü wieder erreichbar

Aufstellung und Reihen lassen sich vor dem Spiel und in der Pause ändern. Alles ist mit Tastatur,
Maus und Gamepad bedienbar.

## Karriere

Eigene Figur im Editor (Gesicht, Körper, Ausrüstung, Jubel) mit drehbarer 3D-Vorschau, Start bei einem Verein der 2. Liga. Die Zentrale zeigt Kalender, Postfach, Schlagzeilen, Transfers, Profil und Tabelle. Training zwischen den Spieltagen, Interviews mit Ton (Daten in `assets/data/career_interviews.json`, 166 Fragen, 480 Antworten), Auf- und Abstieg, Sommer- und Winterfenster mit Verhandlung, Leihe, Ablöse und Marktwert, Nationalteam, Auszeichnungen, Karriereende. Trainer, Reporter, Berater, Funktionäre und das Ausland (Nordavia) sind erfunden (`assets/data/career_world.json`). Interviews, Gerüchte und Verletzungsmeldungen gibt es nur zur eigenen Figur. Transfers anderer Vereine ändern nur den Spielstand und erscheinen als „Spielwelt-Transfer“ ohne Gründe oder Aussagen.

Aufstellung in Schnellspiel, Saison und Karriere: Reihen, Tribüne, Überzahl, Unterzahl, Torwart, automatisch per Knopf, gespeichert je Team. Vor der Partie wählbar: ganzes Team oder ein bestimmter echter Spieler über `cfg.career_player`, ohne Interviews oder Karrierefolgen.

## Steuerung

Tasten und Gamepad sind unter Einstellungen frei belegbar, die Moves haben einen eigenen Reiter.
Liegt eine Eingabe schon auf einer anderen Aktion, tauschen beide. Die aktuelle Belegung steht im
Spiel unter „Steuerung“. Standard auf der Tastatur: WASD Laufen, Umschalt Sprint, J Pass, K Schuss,
L Lupfer, U Steilpass, Q Wechsel, Esc Pause.

## Regeln im Spiel

Drei Drittel, Überzahl nach 2-Minuten-Strafen (endet beim Gegentor), Freischlag, Einschlag, Bully,
Verlängerung mit Golden Goal und Penaltyschießen. Liga-Punkte: Sieg 3, Sieg n. V. 2, Niederlage n. V. 1.

## Aufbau

- `src/sim/`: Spiellogik ohne Grafik (Ball, Spieler, Regeln, KI)
- `src/game/`: Halle, Figuren, Kamera, Anzeigen, Wiederholung, Eingabe
- `src/ui/`: Menüs, Einblendungen, Einstellungen, Einführung
- `src/core/`: Teams, Saison, Einstellungen, Ton
- `tools/`: Blender-, Textur- und Audio-Generatoren, Tests

Tests ohne Grafik:

```bash
godot --headless --path . --script tools/tests/sim_test.gd
```

```bash
godot --headless --path . --script tools/tests/human_test.gd
```

```bash
godot --headless --path . --script tools/tests/modes_test.gd
```

```bash
godot --headless --path . --script tools/tests/aim_test.gd
```

Rundgang durch Menüs, Partie, Pause, Saison und Einführung (braucht Grafik). `--profil=` legt
Einstellungen und Spielstand in einen eigenen Ordner, die echten bleiben unberührt:

```bash
godot --path . -- --profil=/tmp/fb27 --uitest
godot --headless --path . -- --profil=/tmp/fb27 --careertest
```

Die Schrift Barlow Condensed steht unter der SIL Open Font License (`assets/fonts/OFL.txt`).
