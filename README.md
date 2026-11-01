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

Rundgang durch Menüs, Partie, Pause, Saison und Einführung (braucht Grafik). `--profil=` legt
Einstellungen und Spielstand in einen eigenen Ordner, die echten bleiben unberührt:

```bash
godot --path . -- --profil=/tmp/fb27 --uitest
```

Die Schrift Barlow Condensed steht unter der SIL Open Font License (`assets/fonts/OFL.txt`).
