# Masterplan Floorball 27

Ziel: Aus dem Prototyp wird ein richtig gutes, spielbares Spiel auf dem Niveau eines kleinen EA-FC-/NHL-Ablegers.
Die Master-Session plant, prüft jeden Zweig selbst und führt die Ergebnisse auf `main` zusammen. Sub-Sessions liefern nur auf ihrem eigenen Zweig.

## Festlegungen von Max

- Engine bleibt Godot, Open Source ist ausdrücklich gewollt. Kein Wechsel zu Unity oder Unreal.
- Blender ist das Werkzeug für alles Sichtbare in 3D: Modelle, Rigging, Animationen, Halle, Ball. Nichts Sichtbares wird als grobe Godot-Grundform gelöst, wenn es als Blender-Asset besser wird.
- Oberste Priorität haben Animationen, Aussehen und Verhalten der Spieler. Das reicht im Prototyp noch nicht. Maßstab ist, wie Floorball in echt aussieht und wie EA FC oder NHL sich anfühlen.

## Arbeitsordner

Jede Session arbeitet ausschließlich in `/home/max/Floorballspiel-wt/<session>` auf dem gleichnamigen Zweig. Der Ordner `/home/max/Floorballspiel` gehört der Master-Session und wird von Sub-Sessions nie verändert. Alle Pfade im Auftrag gelten relativ zum eigenen Arbeitsordner, und jeder Godot-Aufruf nutzt `--path` auf diesen Ordner. Der Shell-Ordner wird zwischen Befehlen zurückgesetzt, also absolute Pfade verwenden.

## Bereiche und Dateihoheit

Jede Datei gehört genau einer Session. Fremde Dateien werden nicht angefasst. Wer dort etwas braucht, schreibt es in den Abschlussbericht unter „Bedarf an andere Bereiche“ oder fragt die Master-Session.

| Session | Darf ändern |
|---|---|
| `spiellogik` | `src/sim/*`, `src/game/human_controller.gd`, `tools/tests/*` |
| `figuren` | `tools/blender_chars/*`, `assets/models/player*.glb`, `assets/models/goalie*.glb`, `src/game/player_visual.gd` |
| `sound` | `tools/audio/*`, `assets/audio/*`, `src/core/sfx.gd`, `src/game/match_audio.gd` |
| `kamera-grafik` | `src/game/match.gd`, `src/game/match_camera.gd`, `src/game/arena_stage.gd`, `src/game/crowd.gdshader`, `tools/arena/*`, `assets/models/arena.glb`, `assets/models/goal.glb`, `assets/models/fan.glb`, Hallen-Texturen in `assets/textures/` außer `crest_*` |
| `ui` | `src/ui/*`, `src/game/hud.gd`, `src/core/game_state.gd`, `project.godot`, `default_bus_layout.tres`, `README.md` |
| Master | `docs/*`, `tools/data/*`, `assets/data/teams.json`, `assets/textures/crest_*`, `spielen.sh`, `.gitignore` |

## Feste Schnittstellen

- Simulation und Darstellung bleiben getrennt: `src/sim` kennt keine Nodes, Kameras oder Töne.
- Die Simulation meldet alles über `MatchSim.event(kind, data)` und `SimBall.bounced(kind, strength)`. Bestehende Ereignisse bleiben gültig, neue dürfen dazukommen und stehen im Bericht.
- Alle Darstellungsbereiche (`figuren`, `sound`, `kamera-grafik`, `ui`) reagieren nur auf diese Ereignisse und auf Lesezugriffe auf `sim`.
- Teamdaten: `Game.teams[i]` hat `id, league, name, city, abbr, arena, c1, c2, rating, table, players, bench, spare_keepers`. `players` steht in der Reihenfolge von `SimPlayer.Role` (G, LD, RD, C, LW, RW). Spieler haben `num, name, last, gp, goals, assists, spd, sho, pas, tkl, dri, kpr`.
- Wappen: `res://assets/textures/crest_<team.id>.png`, 512 × 512, transparent.
- Einstellungen: `Game.settings` ist ein Dictionary. Gelesen wird mit `Game.settings.get(key, standard)`, damit Bereiche unabhängig bleiben. Reservierte Schlüssel: `camera` (`tv`, `tief`, `hinter_tor`), `quality` (0 niedrig, 1 mittel, 2 hoch), `replays` (bool), `assist_shot` (0..1), `assist_pass` (0..1), `music`, `sound`, `sfx`, `crowd`.
- Damen-Teams: `int(team.league) == 2448`. Kader in dieser Liga sollen mit Frauen-Figuren erscheinen.

## Regeln für alle Sessions

- Max nicht fragen. Entscheidungen selbst treffen und begründen. Bei echten Sperren der Master-Session schreiben.
- Ressourcengrenze: Der Laptop wird nie über 75 % belastet (9 Kerne, 11 GB über den Slice). Godot-Importe und Blender-Builds nur mit `~/.cache/brise-test/build.sh <befehl>` (nacheinander per Sperre). Tests und Standbilder mit `~/.cache/brise-test/run.sh <befehl>`. Nichts Schweres, solange Roblox Studio läuft. Keine Dauerläufe, keine Bilderfarmen.
- Max arbeitet eventuell am Rechner: Keine sichtbaren Fenster öffnen. Standbilder nur über `xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --resolution 1280x720 -- --demo --shot=<pfad> --at=<sekunden>`. Unter Xvfb sind die FPS-Werte falsch.
- Ein neuer Worktree hat keinen `.godot`-Ordner: Zuerst `godot --headless --path . --import` über `build.sh`.
- Fremde Assets nur mit eindeutiger CC0-Lizenz und Quellenangabe in `docs/QUELLEN.md`-Abschnitt des Berichts. Kein Rippen aus kommerziellen Spielen.
- Die Teamdaten enthalten echte Namen und echte Logos. Das Repo ist privat und wird nur auf Max' Wunsch geändert: Nur Arbeitszweige pushen, keine Store-Veröffentlichung, keine Geheimnisse oder Personendaten committen. Jugendspieler bleiben außen vor.
- Kommentare auf Deutsch, knapp, im Stil des vorhandenen Codes. Keine Fremdbibliotheken ohne Not.
- Häufig auf dem eigenen Zweig committen, jede Commit-Nachricht endet mit `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Nie pushen, nie nach `main` mergen.

## Abnahme

Vor dem Abschlussbericht müssen fehlerfrei laufen:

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
godot --headless --path . --fixed-fps 60 --quit-after 24000 -- --demo
```

Der Abschlussbericht enthält: Zweigname, was sich sichtbar oder spielbar geändert hat, was wirklich geprüft wurde (mit Zahlen), was unbestätigt ist, neue Ereignisse und Einstellungen, Bedarf an andere Bereiche.
Die Master-Session prüft jeden Zweig selbst und schickt ihn zurück, wenn etwas fehlt oder nur behauptet ist.
