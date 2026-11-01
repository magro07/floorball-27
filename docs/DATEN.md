# Daten und Stärken

**Alle Spieler- und Teamwerte sind Schätzungen.** Sie stammen aus öffentlich sichtbaren Ergebnissen und Statistiken von saisonmanager.de. Es sind keine offiziellen Werte, keine Bewertungen durch Vereine oder Verband und keine Aussagen über echte Fähigkeiten einzelner Personen. Im Spiel müssen sie ebenfalls so benannt werden.

## Herkunft

Die Daten werden im normalen Seitenkontext gelesen (`tools/data/harvest.js`), nacheinander und mit rund einem Abruf pro Sekunde. Direkte Aufrufe von außen antworten mit 401 („public_session_required“). Diese Sperre wird nicht umgangen, bei 401 oder 403 stoppt der Lauf.

Was nicht gespeichert wird: Schiedsrichter, Trainer, Adressen, Geschlecht, Lizenzdaten und Geburtsdaten. Die Seite liefert in den genutzten Daten keine Geburtsdaten.

Jugendspieler bleiben außen vor. Wer in einem Spielbericht die Jugend-Kennzeichnung trägt, verliert alle Zeilen bis einschließlich dieser Saison, auch in `teams.json` und `players_history.json`. Im Archiv steht von solchen Spielern nur noch eine anonyme Kennung, weil Tore in Spielberichten über die Rückennummer laufen.

Aktualisieren:

1. Im Browser `harvest.js` ausführen, Rohzeilen sammeln (`S.tsv`, `C.tsv`, `T.tsv`, `R.tsv`).
2. `python3 -I tools/data/pack_raw.py <rohordner>` erzeugt `tools/data/saisonmanager_archiv.json.gz`.
3. `python3 -I tools/data/build_teams.py --bericht --tune` erzeugt `assets/data/teams.json` und `assets/data/players_history.json` und druckt die Prüfwerte.

Stadt, Halle, Kürzel und Logo kommen weiter aus `tools/data/saisonmanager_2026-11-01.txt`.

@UMFANG@

## Team-Modell (`tools/data/strength_model.py`)

**Elo** läuft über alle Partien in zeitlicher Folge, getrennt für Herren und Damen, weil beide nie gegeneinander spielen.

- Heimvorteil, Gewicht nach Tordifferenz mit Dämpfung für klare Favoriten, Verlängerung und Penaltys zählen 0,75 zu 0,25.
- Zeitgewichtung: Zum Saisonwechsel läuft jedes Team zum Mittel seiner neuen Klasse zurück (Übertrag). Alte Ergebnisse verlieren so laufend an Gewicht.
- Ligaübergänge: Auf- und Absteiger werden auf das Mittel ihrer neuen Klasse bezogen. Neulinge starten knapp darunter. Pokal, Relegation und Regionalligen verbinden die Klassen.
- Stauchung im Quervergleich: Das Elo trennt die Klassen zu stark, die 1. Liga gewann im Pokal seltener als erwartet. Darum wird der Abstand in Querspielen gestaucht. Für die gemeinsame Skala eines Pools rücken tiefere Klassen entsprechend auf.
- Forfaits zählen nicht.

@PARAMETER@

**Angriff und Abwehr** kommen aus einem zeitgewichteten Poisson-Modell der Tore (Halbwertszeit 420 Tage), geglättet Richtung Elo-Einordnung. Pro Saisonende gibt es einen eigenen Stand, damit Spielerwerte die Mannschaft jener Saison einrechnen.

Felder in `team.strength`:

| Feld | Bedeutung |
|---|---|
| `elo` | Elo auf der gemeinsamen Skala des Pools |
| `attack`, `defense` | Teamniveau aus dem Poisson-Modell, 30 bis 99 |
| `goalkeeper` | OVR des Stammtorhüters |
| `depth` | mittlerer OVR der acht besten Bankspieler |
| `form` | letzte sechs Ligaspiele gegen die Elo-Erwartung, 50 ist neutral |
| `discipline` | Strafminuten je Spiel der letzten zwei Saisons, geglättet |
| `overall` | Gesamtwert, entspricht `rating` × 100 |

`rating` bleibt 0 bis 1 und ist das Teamniveau aus dem Elo. Herren und Damen haben jeweils eine eigene Skala: Eine 80 bei den Damen ist nicht mit einer 80 bei den Herren vergleichbar.

`team.history` enthält den Ligaverlauf: Saison, Liga, Platz, Punkte und `move` (`auf`, `ab` oder leer).

## Spieler-Modell (`tools/data/player_model.py`)

1. **Pro-Spiel-Werte** je Saison aus Liga, Playoffs und Playdowns: Tore, Vorlagen, Strafminuten, dazu Alleingänge (reguläre Tore ohne Vorlage, nur aus Spielberichten).
2. **Liga- und Teamstärke:** Scorerwerte werden auf die 1. Liga umgerechnet. Der Ligafaktor ist gemessen an Spielern, die zwischen den Ligen gewechselt sind. Die halbe Offensivstärke der eigenen Mannschaft wird herausgerechnet, denn in einem starken Team punktet man leichter, ist aber meist auch besser.
3. **Saisons gewichten:** Jede Saison Abstand zählt das 0,65-Fache.
4. **Bayes-Glättung:** Der Wert wird zum Mittel von Liga und Position gezogen. Die Stärke k stammt aus dem Verhältnis von wahrer Streuung zu Zufallsstreuung (Gamma-Poisson), mit Untergrenzen von 6 bis 10 Spielen.
5. **Skala:** z-Wert im Pool, dazu ein Anteil des Teamniveaus. Der OVR ist ein nach Position gewichtetes Mittel der Attribute, geklemmt auf 40 bis 99.

Rolle und Position kommen aus den Startaufstellungen der Spielberichte (`center`, `defender1/2`, `forward1/2`, `goal`), zuerst aus der laufenden Saison. Die Startsechs folgt ebenfalls den echten Starts. Ist die Position nicht ableitbar, steht `pos_est: true` und der Spieler gilt als Stürmer.

Torhüter: Gegentore als Startender gegen die Erwartung aus der Angriffskraft der Gegner, geglättet mit 45 Pseudo-Erwartungstoren und nach Einsätzen gedämpft. Schussdaten gibt es nicht, deshalb steckt in dem Wert auch die Abwehr davor.

| Feld (0 bis 99) | Quelle | Art |
|---|---|---|
| `ovr` | gewichtetes Mittel | abgeleitet |
| `shot` | Tore je Spiel | gemessen |
| `passing` | Vorlagen je Spiel | gemessen |
| `dribbling` | Scorerpunkte und Alleingänge | Näherung aus Messwerten |
| `discipline` | Strafminuten je Spiel | gemessen |
| `reflexes` | Gegentore gegen Erwartung | gemessen, ohne Schussdaten |
| `pace` | Teamniveau und Rolle | Schätzwert |
| `shot_power` | Teamniveau, leicht nach `shot` | Schätzwert |
| `tackling` | Abwehr des Teams und Rolle | Schätzwert |
| `stamina` | Teamniveau und Einsatzquote | Schätzwert |
| `positioning`, `catching` | `reflexes`, Abwehr, Teamniveau | Schätzwert |
| `throwing` | Teamniveau, Vorlagen des Torhüters | Schätzwert |

Das Feld `est` listet je Spieler alle Schätzwerte. Sie enthalten einen festen, kleinen Versatz je Spieler (aus der Kennung, also bei jedem Lauf gleich), damit ein Kader nicht aus gleichen Zahlen besteht. Gemessene Werte enthalten keinen Zufall. Die Oberfläche soll Schätzwerte als solche zeigen.

Die alten Felder `spd, sho, pas, tkl, dri, kpr` bleiben als 0 bis 1 erhalten (`pace`, `shot`, `passing`, `tackling`, `dribbling` geteilt durch 100). Die Simulation läuft dadurch unverändert. Weitere neue Spielerfelder: `pid`, `pos` (`G`, `D`, `C`, `F`), `pim`, bei Platzhaltern `placeholder`.

## Verlauf

`assets/data/players_history.json`: `{stand, players: {pid: {name, seasons: [{s, c, l, gp, g, a, pim}]}}}`, neueste Saison zuerst. `s` Saison, `c` Mannschaft, `l` Wettbewerb, `gp` Spiele, `g` Tore, `a` Vorlagen, `pim` Strafminuten. Mehr steht dort nicht. Matchstrafen zählen 20 Minuten.

@PRUEFUNG@

## Bekannte Grenzen

@GRENZEN@
