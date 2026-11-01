# Auftrag: Unterschiedliche Hallen

Arbeitsordner `/home/max/Floorballspiel-wt/kamera-grafik`, Zweig `kamera-grafik`. Merge zuerst `refs/heads/main`. Lies `docs/MASTERPLAN.md` und `docs/REFERENZ.md`.
Dein Bereich wie bisher, neu `assets/data/halls.json`.

## Pflicht

1. **Hallentypen:** Mindestens sechs klar verschiedene Typen, in Blender gebaut und parametrisch: Schulhalle wie im Stream, Dreifachhalle mit Trennvorhängen, moderne Vereinshalle mit Tribüne an einer Seite, alte Halle mit Holzdecke und Fenstern, Halle mit Parkett oder grünem oder rotem Belag, große Finalarena aus der Git-Historie (Commit `65e9337`) für Finalspiele.
2. **Unterschiede:** Grundriss, Decke, Fenster und Tageslicht, Bodenfarbe und Fremdlinien, Bandenfarbe, Zuschauerzahl und Zuschauerplätze, Bankseite, Anzeigetafel, Lichtton, Hallklang-Vorgabe für die Tonseite.
3. **Zuordnung:** Jedes der 38 Teams bekommt fest eine Halle in `assets/data/halls.json`, passend zu `team.arena`, wobei es keine Nachbildung echter Gebäude sein muss. Spiele laufen beim Heimteam. Auswahl im Schnellspiel über `cfg.hall`, die Oberfläche ergänzt die Master-Session.
4. **Strafbank:** Jede Halle hat Strafbänke für beide Teams neben dem Zeitnehmertisch. Bestrafte Spieler sitzen dort sichtbar, die Position steht in `halls.json`.
5. **Kameras:** Die drei Kameras funktionieren in jeder Halle, kein Blick durch Wände.
6. **Größe:** Gemeinsame Bauteile und Texturen wiederverwenden, Hallen nach Bedarf laden. Zielwert für die mobile Fassung: alle Hallen zusammen unter 150 MB. Die 14 MB große `floor_albedo.png` entfällt zugunsten eines Shaders oder kleiner Texturen.

## Nachweis

Standbild je Halle, fps je Halle auf Stufe 2 und 0, Demo in jeder Halle ohne Fehler, Bericht.
