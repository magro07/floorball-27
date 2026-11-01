# Referenz: echte 1. FBL

Max hat als Vorbild für Halle, Feld, Bänke und Moves dieses Spiel genannt: <https://www.youtube.com/watch?v=r3M2WoO0Fnc> (ETV Piranhhas Hamburg gegen Floor Fighters Chemnitz, 1. FBL Herren, 24.10.26). Diese Datei hat Vorrang vor älteren Aussagen in den Aufträgen. Standbilder aus dem Stream liegen lokal unter `/tmp/claude-1000/-home-max-Floorballspiel/7f5d6d08-8bf6-4032-b608-57df2024aca6/scratchpad/referenz/stream_1.png` bis `stream_5.png`. Sie bleiben außerhalb des Repos und werden nie als Spielgrafik benutzt.

## Halle

- Keine Arena, sondern eine normale Sporthalle einer Schule. Die 4624 Sitze entfallen als Standard. Zuschauer sitzen in kleiner Zahl auf einer Galerie an einer Längsseite. Wände und Decke sind der Hintergrund.
- Wände hell beige bis creme, darunter ein Holz- oder Prallschutz-Streifen, Türen, Basketballkörbe mit Brett an Wänden und Decke, Vereinsfahnen, Sponsorenbanner mit Fantasienamen statt echter Marken.
- Licht gleichmäßig, hell und neutral wie Hallen-LED. Keine Flutlichtfelder, keine harten Schatten, keine Dramatik. Das ersetzt den Punkt „Flutlichtfelder“ im Auftrag.

## Feld

- Hallenboden aus grau-blauem Sportbelag, mittig dunkleres Blau für ein Volleyball- oder Basketballfeld. Der Boden trägt ein dichtes Gewirr fremder Sportlinien in Grün, Rot, Weiß und Gelb mit Bögen und Kreisen. Darüber liegen die Floorball-Markierungen: weiße gestrichelte Mittellinie, Torraum, Torwartraum, Bully-Punkte.
- Niedrige schwarze Bande, etwa 50 cm hoch, abgerundete Ecken, kleine weiße Sponsorenschrift, schmale Bauweise. Davor und dahinter ist echter Hallenboden sichtbar.
- Kleine rote Tore, Torwart in Schwarz kniet im Torraum.

## Bänke

- Beide Teams sitzen an derselben Längsseite direkt hinter der Bande.
- Die Bänke sind echte Schulsportbänke aus hellem Holz, niedrig, mit Holzfüßen, frei auf den Hallenboden gestellt, also keine Kabinen, kein Dach, keine Schalensitze.
- Dazu gehören Betreuer im Stehen, Trinkflaschen, Handtücher, Ersatzschläger, ein Zeitnehmertisch zwischen den Bänken.

## Personen

- Zwei Schiedsrichter in gelbem Hemd und schwarzer Hose.
- Spieler in Trikot, kurzer Hose und Stutzen, keine Helme. Bunte Schaufeln, oft pink oder rot, gut sichtbar.

## Kamera

- Sendeperspektive `tv`: eine Kamera steht auf der Galerie an der Mittellinie, hinter den Bänken, erhöht, und schwenkt mit dem Spiel. Vorn im Bild sind Bande und Teile der Bank zu sehen. Sie erfasst etwa zwei Drittel des Feldes.

## Einblendungen

- Oben links: Drittel `P1`, Wappen, `ETV 0 : 0 FFC`, Uhr. Die Uhr zählt aufwärts bis 20:00.
- Tor: unten eine Bauchbinde mit rotem Feld `TOR`, Schütze groß, darunter `Vorlage #7 Name`, rechts der neue Spielstand.
- Drittelpause: Einblendung mit dem Spielplan des Spieltags und Zwischenständen.

## Ton

- Kleines Publikum in einer halligen Halle: Ballklack, Schläger, Rufe der Spieler und Pfiffe stehen im Vordergrund. Keine Stadionatmosphäre. Einzelne Rufe, Klatschen, gelegentlich Trommel.

## Moves

Max verlangt ausdrücklich, dass Moves sehr gut eingebaut sind. Jeder Move ist eine eigene Aktion mit eigener Animation, eigener Ballphysik, eigenem Risiko und gezielter Eingabe. KI-Spieler nutzen sie nach Fertigkeit. Diese Aktionsnamen gelten für `SimPlayer.action` und die Clip-Tabelle:

| Aktion | Was passiert |
|---|---|
| `slap` | Schlagschuss: Ausholen, Schaufel trifft kurz vor dem Ball den Boden, volle Kraft, langer Anlauf des Abschlusses, langsam, verwundbar |
| `wrist` | Handgelenkschuss, schnell und ansatzlos |
| `sweep` | Schlenzer, Ball bleibt lange an der Schaufel |
| `one_timer` | Direktschuss aus dem Pass |
| `backhand` | Rückhand |
| `shot_fake` | Schussfinte, ausholen und abbrechen |
| `zorro_lift` | Zorro Teil 1: Ball vom Boden in die Schaufelspitze heben und halten |
| `zorro_carry` | Zorro Teil 2: Ball auf der Schaufel tragen, S- oder Z-Bewegung des Schlägers |
| `zorro_shot` | Zorro Teil 3: Abschluss aus der Hand, klassisch von hinter dem Tor |
| `tunnel` | Ball durch die eigenen Beine führen |
| `spin` | Drehung um den Gegner mit Ball |
| `drag` | Ball seitlich vorbeiziehen, Vorhand zu Rückhand |
| `bauer` | Von hinter dem Tor den Ball direkt neben dem Pfosten reinlegen, meist in einer Kreisbewegung um den Pfosten, sehr nah daran. Fängt der Torwart den Pfosten nicht ab, liegt der Ball drin. |

Regeln sind verbindlich: Ausholen und Durchschwung beim Schlagschuss bleiben unter Hüfthöhe (hoher Stock), und das Spiel des Balls über Kniehöhe ist zu prüfen, auch für den Zorro. Die Spiellogik schlägt das in den IFF-Regeln nach und bildet es nach dem Wortlaut ab.
