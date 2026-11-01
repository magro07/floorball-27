# Floorball 27

3D-Floorball-Sportspiel in Godot 4.7: 5 gegen 5 plus Torwart, IFF-Feldmaße, TV-Präsentation.

## Starten

```bash
./spielen.sh
```

## Modi

- Schnellspiel: 1 Spieler, 2 Spieler (Tastatur + Gamepad) oder CPU gegen CPU
- Liga-Saison: 8 Teams, Hin- und Rückrunde, Tabelle, Spielstand bleibt erhalten
- Penaltyschießen
- Training ohne Uhr und Fouls

Die Steuerung steht im Spiel unter „Steuerung“.

## Regeln im Spiel

Drei Drittel, Überzahl nach 2-Minuten-Strafen (endet beim Gegentor), Freischlag, Einschlag, Bully,
Verlängerung mit Golden Goal und Penaltyschießen. Liga-Punkte: Sieg 3, Sieg n. V. 2, Niederlage n. V. 1.

## Aufbau

- `src/sim/`: Spiellogik ohne Grafik (Ball, Spieler, Regeln, KI)
- `src/game/`: Halle, Figuren, Kamera, Anzeigen, Wiederholung, Eingabe
- `src/ui/`: Menüs
- `src/core/`: Teams, Saison, Ton
- `tools/`: Blender-, Textur- und Audio-Generatoren, Tests

Tests ohne Grafik:

```bash
godot --headless --path . --script tools/tests/sim_test.gd
```

```bash
godot --headless --path . --script tools/tests/human_test.gd
```
