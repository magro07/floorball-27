# Auftrag: Spieler- und Teamstärken aus dem Saisonmanager

Arbeitsordner `/home/max/Floorballspiel-wt/daten`, Zweig `daten`. Lies `docs/MASTERPLAN.md`.
Dein Bereich: `tools/data/*`, `assets/data/teams.json`, neu `assets/data/players_history.json`, `tools/tests/daten_test.gd`, `docs/DATEN.md`.

## Ausgangslage

`tools/data/build_teams.py` schätzt Werte grob aus acht Spieltagen einer Saison mit Zufallsanteil. Quelle ist `tools/data/saisonmanager_2026-11-01.txt`. Das reicht nicht.

## Pflicht

1. **Mehr Daten:** Lies auf saisonmanager.de öffentlich sichtbare Daten der aktuellen und möglichst vieler vergangener Saisons: Spielergebnisse, Tabellen, Scorer, Strafen, Torhüterwerte, Spielberichte mit Toren und Strafen, wo vorhanden. Alle Ligen unserer vier Wettbewerbe, zusätzlich Auf- und Abstiegs-Vorgeschichte.
2. **Team-Stärken:** Elo aus allen Spielergebnissen mit Zeitgewichtung, Heimvorteil und Ligaübergängen. Daraus Angriff, Abwehr, Torwart, Tiefe, Form, Disziplin, Gesamt.
3. **Spieler-Stärken:** Werte wie in EA FC. Gesamtwert OVR 40–99, dazu Schuss, Schusskraft, Passen, Dribbling, Tempo, Zweikampf, Disziplin, Ausdauer, und bei Torhütern Reflexe, Stellung, Fangen, Abwurf. Die bisherigen Felder `spd, sho, pas, tkl, dri, kpr` bleiben als Werte 0 bis 1 erhalten, damit die Simulation unverändert läuft.
4. **Modell:** Pro-Spiel-Werte mit Bayes-Glättung Richtung Ligamittel, gewichtet über Saisons, Liga- und Teamstärke eingerechnet, Rolle und Position wo ableitbar. Keine Zufallswerte für Messbares. Wo die Daten nichts hergeben (etwa Tempo), bleibt der Wert ein markierter, stabiler Schätzwert nah am Mittel.
5. **Verlauf:** `assets/data/players_history.json` mit Statistik je Spieler und Saison für die Oberfläche. Nur Spiele, Tore, Vorlagen, Strafminuten, Verein, Liga.
6. **Nachweis der Plausibilität:** Rangfolgen je Liga prüfen, Top 10 je Liga, Verteilung der OVR-Werte, Rückrechnung: Elo sagt vergangene Ergebnisse besser voraus als die Tabelle allein. Ein starkes 1.-FBL-Team schlägt ein schwaches 2.-FBL-Team in der Simulation weiter in mehr als 80 % der Partien, Tore je Partie bleiben im Zielbereich.

## Grenzen

Nur öffentlich sichtbare Daten im normalen Seitenkontext. Direkte API-Aufrufe antworten mit 401 („public_session_required“), diese Sperre wird nicht umgangen. Lies langsam, keine Massenabrufe parallel. Spieler mit Jugend-Kennzeichnung bleiben außen vor. Keine Geburtsdaten, Adressen oder Lizenzdaten speichern. Die Werte sind Schätzungen und werden im Spiel und in `docs/DATEN.md` so benannt.

## Abschluss

`sim_test`, `modes_test`, Demo fehlerfrei, Bericht mit Quellenumfang, Modell, Prüfwerten und neuen Feldern für die Oberfläche.
