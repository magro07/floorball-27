# Mobile Veröffentlichung

Stand der technischen Vorbereitung für Android und iOS. Kein Store-Eintrag, keine Konten, keine Veröffentlichung, keine Signaturschlüssel im Repo.

## Aufbau

- `src/core/platform.gd` (Autoload `Platform`): erkennt Mobilgeräte, setzt die Mobilstufe, Safe Area, Bildrate, Verhalten im Hintergrund. Auf dem Desktop ohne Schalter tut die Datei nichts.
- `src/ui/touch_pad.gd`: virtuelles Gamepad in der Partie. Alles läuft als Joypad-Ereignis über `Input.parse_input_event`, `human_controller.gd` bleibt unverändert.
- `src/ui/touch_menu.gd`: Tippen, Scrollen und Fangradius in Menüs.
- `src/ui/touch_editor.gd`, `src/ui/touch_help.gd`: Tasten anordnen, Hilfe unter „Steuerung“.
- `src/ui/touch_selftest.gd`: Rundgang mit simulierten Fingern.
- `src/mobile/*.gdshader`: Boden und Publikum für Mobilgeräte.
- `export_presets.cfg`, `tools/mobil/`, `.github/workflows/android.yml`: Export.

## Schalter am Desktop

| Schalter | Wirkung |
|---|---|
| `--touch` | Touch-Oberfläche und Mobilstufe, die Maus wirkt als Finger |
| `--mobil` | nur Mobilstufe, für Vergleichsbilder |
| `--safe=l,o,r,u` | Notch in Fensterpixeln vortäuschen |
| `--touchtest` | Rundgang, zusammen mit `--human --profil=<pfad>` |
| `--touchboot` | Erster Start ohne Entwicklermodus und ohne Hover, mit leerem `--profil=<pfad>` |

```bash
xvfb-run -a -s "-screen 0 2400x1080x24" godot --path . --rendering-driver vulkan --rendering-method mobile --resolution 2400x1080 -- --human --touch --touchtest --profil=/tmp/fb --shotdir=/tmp/fb
```

## Renderer und Stufen

`project.godot` setzt für das Merkmal `mobile` den Mobile-Renderer (Vulkan), bei fehlendem Vulkan greift `rendering_device/fallback_to_opengl3` auf GL Compatibility zurück.

Die Mobilstufe ist Grafikstufe -1 („Mobil“, nur auf Mobilgeräten wählbar) und ist beim ersten Start gesetzt. `Platform.TIER` legt sie fest: 30 Bilder pro Sekunde, 3D mit höchstens 600 Zeilen, Publikum 30 %, LOD-Schwelle 4 Pixel, FXAA, kein MSAA. Der Boden verzichtet auf die Normal Map und nutzt eine Lampenprobe, das Publikum verzichtet auf Klatschen und Einzelstile. Hält ein Gerät 26 Bilder pro Sekunde über 6 Sekunden nicht, sinkt die 3D-Auflösung in Stufen bis auf 62 %, das fängt auch Drosselung durch Wärme ab.

![Vergleich](mobil/vergleich_desktop_mobil.jpg)

Oben Desktop, unten Mobilstufe bei 600 Zeilen, gleiche Sekunde, aber je Lauf eine andere Spielszene. Gemessen im laufenden Spiel bei 2400 × 1080:

| | Desktop Hoch | Mobilstufe |
|---|---|---|
| Zeichenaufrufe | 216 | 121 |
| Dreiecke | 233 584 | 50 009 |
| 3D-Zeilen | 1080 | 600 |
| Publikum | 100 % | 30 % |

Die Bildrate auf echten Geräten ist nicht gemessen, unter Xvfb sind die Werte falsch. Grafikspeicher im Spiel rund 330 MB, davon 114 MB Texturen.

## Touch

Stick links, er folgt dem Daumen im linken Bereich. Tasten rechts: Schuss, Pass, Lupfer, Steil, Sprint, Move. Links Wechsel, oben Pause. Die Beschriftung folgt dem Ballbesitz. Wischen im rechten Bereich schießt: Die Länge gibt die Härte, oben oder unten die Ecke. Die Move-Taste dreht beim Tippen, beim Ziehen wirkt sie wie der rechte Stick.

![Touch](mobil/touch_2400x1080.jpg)

Menüs: `touch_menu.gd` gibt einen Tipp erst beim Loslassen als Touch-Ereignis an die GUI, Ziehen scrollt. Debug-Pakete zeigen oben eine Diagnosezeile mit Tippzähler, Position, Fokus, Bildschirm, fps und Fenstergröße. Ein Tipp bis 44 virtuelle Pixel neben einer Schaltfläche zählt für sie.

Die Oberfläche skaliert nach `Platform.UI_MIN` (1790 × 870, darunter laufen Menüs über). Die Safe Area rückt Menüs und feste Einblendungen ein. Geprüft bei 16:9, 20:9 mit Notch, 21:9 und 2556 × 1179 mit Notch.

Unter „Steuerung“ lassen sich Lage, Größe und Deckkraft ändern, gespeichert in `Game.settings["touch"]`.

## Android bauen

Voraussetzungen außerhalb des Repos: SDK unter `~/.local/opt/android-sdk`, JDK 17 unter `~/.local/opt/jdk-17`, Exportvorlagen 4.7.2 in `~/.local/share/godot/export_templates/4.7.2.stable`. Der Debug-Schlüssel entsteht beim ersten Bau in `~/.cache/floorball-mobil`.

```bash
~/.cache/brise-test/build.sh tools/mobil/export.sh apk /tmp/fb-android
```

```bash
~/.cache/brise-test/build.sh tools/mobil/export.sh aab /tmp/fb-android
```

Das AAB nutzt den Gradle-Bau und braucht die Pakete `platform-tools`, `build-tools;35.0.1`, `platforms;android-36`. Beim ersten Lauf lädt Gradle etwa 1,2 GB nach `~/.gradle`. Ohne eigenen Release-Schlüssel signiert der Debug-Schlüssel, so ein AAB taugt zum Messen, nicht für den Store.

Die Version steht nur in `project.godot` unter `application/config/version`. `tools/mobil/version.py` rechnet daraus den Android-Code.

GitHub: Actions, „Android bauen“, Run workflow. Ohne Secrets signiert ein Debug-Schlüssel, der nur für diesen Lauf entsteht.

Test-Release: `.github/workflows/release.yml` läuft bei einem Tag `v*` (etwa `v0.1.0-debug.4`) oder bei einem Push, der `docs/releases/<tag>.md` ändert. Dann nimmt er die höchste Version ohne Release und setzt das Tag selbst. Der Lauf prüft die Ballphysik, baut die Debug-APK und legt einen Vorab-Release mit APK und SHA-256 an. Text und Titel kommen aus `docs/releases/<tag>.md`. Der Debug-Schlüssel entsteht bei jedem Lauf neu, eine ältere Testversion muss vorher vom Telefon.

## Größe

`tools/mobil/groesse.sh <ordner>` gibt die Größen aus. Stand 0.1.0, nur arm64:

| Paket | Größe |
|---|---|
| AAB (Release, mit Debug-Schlüssel signiert) | 70,1 MB |
| Debug-APK | 105,6 MB |
| iOS-Spieldaten (`.pck`) | 82,7 MB |

Ziel unter 500 MB ist erfüllt. `tools/mobil/vram_texturen.py` stellt 3D-Texturen auf VRAM-Kompression und WAV auf QOA. Oberfläche, Wappen und Schrift bleiben verlustfrei. `tools/`, `docs/` und Skripte sind vom Export ausgeschlossen.

## Schritte bis zur Einreichung

1. Max: Entwicklerkonten anlegen (siehe unten).
2. Endgültiges Symbol und Startbild ergänzen. `src/mobile/icon.png` ist nur das Logo auf dunklem Grund (`launcher_icons/*` im Preset, Größen 192, 432, iOS 1024).
3. Debug-APK auf echten Geräten prüfen: Bildrate, Wärme nach 20 Minuten, Touch-Gefühl, Safe Area.
4. Release-Schlüssel erzeugen und außerhalb des Repos sichern, für Play App Signing hochladen.
5. Android: AAB bauen, zuerst in den internen Test in der Play Console.
6. iOS: Am Mac Team ID eintragen, das Preset „iOS Xcode“ exportieren, in Xcode öffnen, auf TestFlight hochladen. Unter Linux entstand das Xcode-Projekt testweise mit Platzhalter-Team, gebaut wurde es nicht.
7. Store-Texte, Bilder, Datenschutz und Altersfreigabe eintragen, einreichen.

## Nur Max kann erledigen

- Google-Play-Entwicklerkonto und Apple Developer Program, jeweils mit Identitätsprüfung und Gebühr.
- Release-Signaturschlüssel und Apple-Zertifikate erzeugen und verwahren, Secrets in GitHub setzen (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_USER`, `ANDROID_KEYSTORE_PASSWORD`).
- Apple Team ID im Preset eintragen, einen Mac mit Xcode bereitstellen.
- Datenschutzerklärung mit öffentlicher Adresse, Angaben zur Datensicherheit in den Stores.
- Altersfreigabe: IARC-Fragebogen bei Google, Altersangaben bei Apple.
- **Rechte klären, das ist der größte offene Punkt:** Die Teamdaten enthalten echte Wappen, Vereins-, Liga- und Spielernamen. Ohne Lizenz dürfen sie nicht in den Store. Entweder Rechte von Verband, Vereinen und Spielern einholen oder vor der Einreichung auf erfundene Teams umstellen.
- Echte Geräte für den Abschlusstest, Entscheidung über Preis und Vertrieb.
