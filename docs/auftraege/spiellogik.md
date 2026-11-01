# Auftrag: Spiellogik, Verhalten und Spielgefühl

Arbeitsordner: `/home/max/Floorballspiel-wt/spiellogik`, Zweig `spiellogik`. Lies zuerst `docs/MASTERPLAN.md`; er gilt verbindlich.
Dein Bereich: `src/sim/*`, `src/game/human_controller.gd`, `tools/tests/*`.

Max spielt selbst Floorball. Das Verhalten der Spieler reicht ihm noch nicht. Ein Mensch muss das Spiel mit Freude spielen können, Maßstab ist echtes Floorball.

## Pflicht

1. **Verhalten der Spieler:** Spieler müssen wie Floorballer wirken, nicht wie Punkte auf Zielkoordinaten. Bewegung mit Antritt, Abbremsen und Körpermasse, sinnvolle Laufwege, Freilaufen, Absichern, Blick zum Ball. Niemand hängt fest, läuft gegen die Bande oder dreht auf der Stelle.
2. **Schussmodell:** klar unterscheidbare Schussarten (Handgelenk, Schlenzer, Schlagschuss, Direktschuss aus dem Pass, Rückhand). Ziel über Stickrichtung und Timing statt Zufall, spürbarer Unterschied zwischen starken und schwachen Schützen, realistischer Luftwiderstand des Lochballs. Direktabnahme mit gutem Timing belohnen.
3. **Penaltys:** echter Ablauf nach Floorball-Regeln (Start vom Mittelpunkt, Ball darf nicht zurückgespielt werden, Nachschuss verboten). Finten des Schützen, die der Torwart lesen muss, und als Mensch echte Kontrolle. Auch Strafstöße im laufenden Spiel bei Foul in klarer Chance.
4. **Torwart:** bessere Stellung, Winkel, Abpraller, Fangen, Abwurf als Spielzug, Reaktion abhängig von `kpr`, nachvollziehbare Paraden statt reiner Würfel. Prüfe, ob der Mensch den Abwurf steuern kann.
5. **Reihenwechsel:** Teams haben `bench`. Fliegende Wechsel über drei Reihen, Ausdauer wirkt sich sichtbar aus, Wechsel durch KI und vom Menschen auslösbar, Spieler laufen wirklich zur Bank.
6. **KI:** echte Systeme (2-1-2, 2-2-1 im Pressing, Mittelzone), Überzahl und Unterzahl mit eigener Formation, Torwart ziehen in der Schlussphase, Laufwege hinter das Tor, Doppelpässe. Schwierigkeitsstufen unterscheiden sich sauber.
7. **Regeln:** Stockschlag, hoher Stock, Sperren, Fußspiel, Spiel im Liegen, Wechselfehler, Vorteil, 2+2, Bully-Punkte nach Unterbrechungen. Halte dich an die IFF-Regeln und recherchiere sie.
8. **Ballführung und Pässe:** Annahme mit Risiko je nach Ballhärte und Fertigkeit, Ball klebt nicht magnetisch, Schaufelseite beachten (Figuren sind Linksschützen: Schaufel links vom Körper). Bandenpässe als gezielte Option.
9. **Steuerung:** Eingabe wird nie verschluckt, Spielerwechsel ist vorhersehbar und schnell. Passhilfe liest `Game.settings.get("assist_pass", 0.7)`, Schusshilfe `assist_shot`.

## Nachweis

Baue für jede Kennzahl einen Bot-Test: Torquote, Schüsse pro Partie, Passquote, Fouls, Stärkeunterschied, Einhaltung der Stufen. Ziel je Partie mit 3 × 3 Minuten: 15 bis 30 Schüsse, 3 bis 8 Tore. Ein starkes 1.-FBL-Team schlägt ein schwaches 2.-FBL-Team in deutlich mehr als 80 % der Partien. Berichte gemessene Werte aus mindestens 30 Partien. Neue Ereignisse und Aktionsnamen stehen im Bericht.
