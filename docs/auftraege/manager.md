# Auftrag: Managermodus

Arbeitsordner `/home/max/Floorballspiel-wt/ui`, Zweig `ui`. Beginn erst, wenn der zusammengeführte Stand grün ist und der offene Auftrag abgeschlossen ist. Merge zuerst `refs/heads/main`. Lies `docs/MASTERPLAN.md` und `docs/REFERENZ.md`.
Dein Bereich: `src/ui/*`, `src/core/game_state.gd`, neu `src/core/manager*.gd`, `assets/data/manager*.json`, `README.md`.

## Festlegung

Eigener Spielmodus neben Karriere und Saison. Du übernimmst als frei benannte Trainerfigur einen echten Verein aus einer der vier Ligen und führst ihn über mehrere Saisons. Karriere und Manager teilen sich Saisonablauf, Transfermarkt, Marktwerte und Auf- und Abstieg in `career.gd`, statt sie doppelt zu bauen. Spielstände bleiben getrennt.

## Pflicht

1. **Start:** Name, Liga und Verein wählen, die Stärke des Vereins bestimmt Budget und Saisonziel.
2. **Partie:** Vor jedem Spiel wählbar: selbst spielen, von der Bank coachen oder nur das Ergebnis simulieren. Beim Coachen läuft die echte Partie, du greifst mit Reihenwechsel, Taktik, Time-out und herausgenommenem Torwart ein. Die Simulation nutzt `MatchSim` schnell und ohne Bild, damit Stärken und Strafen dieselben Folgen haben wie im gespielten Spiel.
3. **Kader:** Aufstellung, Reihen, Überzahl und Unterzahl aus dem bestehenden Kader-Bildschirm, zusätzlich Rollen, Tribüne, Verträge, Moral, Form, Verletzungen und Sperren.
4. **Taktik:** Pressing-Höhe, Tempo, Risiko, Grundordnung, Fokus Flügel oder Mitte, eigene Vorgaben für Überzahl und Unterzahl. Jede Einstellung wirkt messbar in der Simulation.
5. **Transfers:** Budget, Gehaltsrahmen, Scouting, Angebote für andere Vereine, Verkäufe, Leihen, Vertragsverlängerungen, Sommer- und Winterfenster. Die KI-Vereine handeln ebenfalls. Kader ändern sich nur im Spielstand.
6. **Verein:** Training mit Schwerpunkten, Einnahmen aus Zuschauern und Sponsoren, Vorstand mit Saisonzielen, Vertrauen, Entlassung und neue Jobangebote.
7. **Nachwuchs:** Nur frei erfundene Talente mit erfundenen Namen. Echte Jugendspieler bleiben außen vor.
8. **Medien:** Pressekonferenzen mit Fragen und Antworten nach dem Muster der Karriere-Interviews, wirksam auf Moral, Vorstand und Fans.
9. **Oberfläche:** Eigene Managerzentrale mit Kalender, Postfach, Tabelle, Kader, Taktik, Transfers und Finanzen, bedienbar mit Tastatur, Maus, Gamepad und Touch.

## Grenzen bei echten Personen

Vereine und Spieler sind echt, Trainer, Vorstände, Sponsoren, Scouts und Reporter sind frei erfunden. Echte Spieler sagen nichts und bekommen keine erfundenen Skandale, Gründe, Gehälter als Tatsache oder Verletzungsmeldungen außerhalb der Spielsimulation. Finanzzahlen sind Spielwerte und werden als solche benannt. Die Grenzen aus `docs/auftraege/karriere.md` gelten weiter.

## Nachweis

Automatischer Lauf über drei Saisons mit simulierten Spielen ohne Fehler, Speichern und Laden in jeder Phase, Rundgang im `--uitest`, Touch-Prüfung der neuen Bildschirme, Messung: Taktikeinstellungen ändern Kennzahlen über mindestens 30 Partien, eine starke Mannschaft gewinnt im Simulationsmodus etwa so oft wie in der gespielten Bot-Partie. Bericht mit Standbildern und neuen Schnittstellen.
