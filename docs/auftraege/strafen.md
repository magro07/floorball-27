# Auftrag: Besseres Strafensystem

Arbeitsordner `/home/max/Floorballspiel-wt/spiellogik`, Zweig `spiellogik`. Lies die IFF-Regeln und bilde sie nach dem Wortlaut ab.

## Pflicht

1. **Strafarten:** 2 Minuten, 2+2, 5 Minuten, persönliche 10 Minuten, Matchstrafen der Stufen nach IFF, Strafschuss. Jedes Vergehen führt nach Schwere und Absicht zur passenden Stufe.
2. **Ablauf:** Vorteil mit Pfiff bei Ballverlust, Spieler fährt zur Strafbank und sitzt dort, Zeit läuft nur bei laufender Uhr, Strafe endet nach IFF je Art bei einem Gegentor oder nicht, gestaffelte Strafen mit Warteschlange, Mindestzahl an Feldspielern, Ersatzspieler nimmt bei Torwartstrafen oder persönlichen Strafen die Bank ein.
3. **Spiel:** Eigene Formationen und KI für 5 gegen 4, 5 gegen 3, 4 gegen 4. Der Trainer stellt Überzahl- und Unterzahlreihen auf. Gezielte Provokation ist kein Thema.
4. **Folgen:** Sperren nach Matchstrafen, Strafstatistik je Spieler und Team, Wert für die Saison und die Karriere, Disziplin als Attribut, Fehlentscheidungen der Schiedsrichter in kleinem Maß nach Schwierigkeit.
5. **Darstellung:** Ereignisse für HUD und Ton (`penalty` mit Art, Dauer, Spieler, Grund, Handzeichen) und klare Regie: Pfiff, Zeichen, Gang zur Bank. Figuren haben `r_penalty` und `r_freehit`.

## Nachweis

Bot-Tests zu jeder Strafart, Warteschlangen, Gegentor-Regeln und Sperren, Kennzahlen aus mindestens 30 Partien (Strafen je Spiel, Überzahlquote).
