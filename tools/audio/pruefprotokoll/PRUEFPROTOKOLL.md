# Prüfprotokoll Ton

Stand: Zweig `sound`. Nichts davon wurde angehört. Alle Aussagen beruhen auf Messungen, offene Punkte stehen am Ende.
Neu erzeugen: `verify_audio.py <mitschnitt.wav>` (Kennzahlen, Spektrogramme, Hörproben), `mix_mess.py <mitschnitt.wav>`,
Tonlogik: `godot --headless --path . --script res://tools/audio/ton_test.gd`.

## Ball

Referenz sind 41 echte Schläge Stock auf Floorball aus Freesound 378362. Das Ziel sind Terzspektren in vier Zeitfenstern.

Abstand zum Mittel der Referenz, RMS in dB über 400 Hz bis 14 kHz, Fenster 0–5 und 5–20 ms:

| Klang | 0–5 ms | 5–20 ms |
|---|---:|---:|
| Echte Schläge untereinander | 4,32 | 4,05 |
| Modell pur | 5,13 | 6,15 |
| Hybrid (62 % Leistung echter Anschlag, Rest Modell) | 4,51 | 4,08 |
| `pass_hart` | 4,04 | 3,75 |
| `pass_leicht` | 4,93 | 4,56 |
| ALT `ball_hit` | 5,90 | 17,01 |
| ALT `shot` | 5,50 | 6,77 |

Zeitverlauf, Median je Gruppe, Datei `vergleich_referenz.csv`, Bild `ball_echt_modell_hybrid_alt.png`.
Pegel im Band 1,5–12 kHz, bezogen auf die ersten 3 ms:

| Klang | Anstieg ms | 12 dB Abfall 2–8 kHz ms | 10–20 ms | 20–40 ms | 40–80 ms | Schwerpunkt 50 ms |
|---|---:|---:|---:|---:|---:|---:|
| echt 378362 | 0,40 | 1,8 | −15 | −22 | −39 | 2834 Hz |
| Modell pur | 0,86 | 4,4 | −20 | −36 | −59 | 3038 Hz |
| `pass_hart` | 0,24 | 2,1 | −15 | −23 | −41 | 3377 Hz |
| ALT `ball_hit` | 0,07 | 4,9 | −16 | −19 | −23 | 3969 Hz |

Der alte Klang klang bei 40–80 ms um 16 dB zu lange nach. Darum wirkte er wie ein Ton und nicht wie ein Klack.

Vergleich mit den ungeprüften Werten der gestoppten Sitzung: Anstieg 0,2–0,7 ms passt (echt 0,40). 12 dB in etwa 3 ms liegt
in der Größenordnung, ich messe 1,8 ms mit kürzerem Fenster. Hohlraumlinie 1,76–2,15 kHz deckt sich mit meinen Polen
1792–2109 Hz. Schalenwolke ab 3,26 kHz deckt sich mit dem ersten Pol 3506 Hz. Es gab keinen Grund, mein Modell zu ändern.

Grundmoden, gemessene Pole gegen Theorie dünne Kugelschale, n = 2 bis 11:
Pole 3506/4176/4630/5050/5880/6607/7080/8320/9689/11109 Hz, Theorie 3564/4324/4753/5167/5693/6393/7296/8414/9746/11286 Hz,
Abstand 1–4 %. Das ist verträglich, aber kein Beweis, denn die Pole wurden an Stock und Ball gemeinsam gemessen.

Kontaktdauer aus Reissner-Steifigkeit und Hertz: 0,95–1,23 ms, oberhalb von 14 m/s (Beulung ab 2 Wandstärken) wieder länger.
Stärkeabhängigkeit gemessen: Schwerpunkt +65 Hz je dB, Korrelation nur 0,33–0,42.

## Schlagschuss

Acht Varianten, Hüllkurven einzeln gemessen: Schaufel auf Boden beginnt nach 1,0 ms, Spitze des Balls danach im Abstand
von 12,4 bis 20,6 ms (Tiefband bis 700 Hz gegen Hochband ab 1,5 kHz). `tools/audio/hoerprobe/03_schlagschuss_boden_dann_ball.ogg`.
Unbestätigt: Der Abstand ist gewählt, nicht gemessen. Er soll zweiteilig hörbar sein. Aufnahme 418536 zeigt den Bodenschlag dichter am Ball.

## Raum

Referenz: 418559 (Floorball-Halle, nachbearbeitet) 1,05–1,3 s, 218318 (Turnhalle, Pfiffausklang) 2,3–2,7 s bei 1–4 kHz.
Ziel Schulhalle 1,8 s bei 1 kHz. Messung über die echten Godot-Busse mit Movie Maker und einem 2-ms-Knack:

| Parameter | 250–500 Hz | 800–1250 Hz | 1–2 kHz | 2–4 kHz | 4–8 kHz |
|---|---:|---:|---:|---:|---:|
| Nachhall `HallNah`, `HallFern`, room 0,62, damp 0,5 | 1,8 s | 1,9 s | 1,4 s | 1,1 s | 0,6 s |

Raumanteil, Energie 80–300 ms gegen 0–20 ms, Band 500 Hz bis 4 kHz:
`HallNah` wet 0,3 −9,3 dB. Echte Aufnahmen: 378362 Nahmikrofon −25 dB, 418535 −17 dB, 418559 −1 dB, 498554 und 498563 über 0 dB, dort aber durch Stimmen verfälscht.
Der gewählte Wert liegt bewusst zwischen Nahaufnahme und Hallenmikrofon, weil der Ball vorn stehen soll.

Der Hall von Godot verlängert bei größerem `damping` die Höhen. Das widerspricht dem Namen, die Tabelle oben zeigt den echten Wert.

## Panorama und Abstand

Gemessen mit Movie Maker, Kamera folgt wie im Spiel (`x` mal 0,62), 2-ms-Knack über `Game`:

| Ball | Rechts minus links |
|---|---:|
| Bandenende links | −5,7 dB |
| Mitte | 0,0 dB |
| x = 10 m, z = 5 m | +3,3 dB |
| Bandenende rechts | +5,7 dB |

Die TV-Kamera schwenkt mit dem Ball, darum liefert ihr Blick fast kein Panorama (gemessen 0,2 dB). Das Ohr sitzt daher an der Kamera und blickt zur Hallenmitte.
Pegel: 3,5 dB je Abstandsverdopplung, Bezug 30 m, begrenzt auf −7 bis +5 dB. Ab 33 m läuft der Klang über `HallFern`.

## Mix

Mitschnitt von 119 s aus `--demo`, direkt am Master, Lautheit nach BS.1770 mit eigenem Filter, Abweichung von `ebur128` nicht geprüft:

| Kennzahl | Wert |
|---|---:|
| Integrierte Lautheit | −25,4 LUFS |
| Spitze | −3,9 dBFS |
| Klipp | 0 Proben |
| Kurzzeit 10. / 50. / 95. Perzentil | −34,8 / −29,7 / −21,5 LUFS |
| Treffer über Teppich, Median | 12,1 dB |
| Tiefton-Teppich nach lauten Treffern gegen davor | +0,05 dB, also kein Pumpen |
| Stimmen, Demo | höchstens 9, im Mittel 2,3 von 28 |
| Stimmen, Belastung `ton_test` | höchstens 27 von 28, mit neuer Spiellogik 28 von 28 |

Der Limiter auf dem Master liegt bei −0,5 dBFS und greift im Mitschnitt nicht ein.

Alle Klangfamilien mit Spitze, Lautheit, Schwerpunkt, t60, Anstieg, Moden und Schleifennaht stehen in `kennzahlen.csv`.
Bei Einzelklängen sagt `t60_s` wenig, weil die Dateien kürzer als die Abklingzeit sein können und Rauschen am Ende mitzählt.

## Prüfungen

`ton_test.gd`: 115 Klangnamen aus allen Tabellen vorhanden, alle Busse da, Regler `sound`, `music`, `sfx`, `crowd` wirken auf eigene Busse,
alle Moves, Schussarten und Ereignisse laufen durch, unbekannte Namen bleiben still. Ebenso im Probelauf gegen Stand `05eb6af` des Zweigs `spiellogik`.

## Unbestätigt

- Angehört wurde nichts. Ob es nach 1. FBL klingt, kann nur Max sagen.
- Für Bande, Pfosten, Latte, Netz, Parade, Fangen gibt es keine echte Floorball-Referenz. Sie folgen dem Modell (Platte, Rohr) und ihre Pegel sind Schätzungen.
- Modi unter 1,5 kHz gelten als Stock, das wurde nicht getrennt gemessen. Die Einordnung der Hohlraumlinie ist eine Hypothese.
- Aufgezeichnet ist nur die Sendeperspektive. Der Klang in den anderen Kameras wurde nicht gemessen.
- Der Mitschnitt läuft auf dem Stand von `sound`. Die neue Spiellogik wurde nur 40 s geprüft (−26,0 LUFS, Spitze −7,3 dBFS).
- Stimmen von Rufen stammen aus Einzelaufnahmen. Sprache, Herkunft und Eignung des Wortlauts sind nicht geprüft.
