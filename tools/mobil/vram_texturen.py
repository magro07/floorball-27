#!/usr/bin/env python3
"""Setzt die 3D-Texturen auf VRAM-Kompression. Das Projekt erzeugt dazu S3TC/BPTC und ETC2/ASTC
(rendering/textures/vram_compression/import_etc2_astc). Boden und Normalen behalten mit
high_quality BPTC und ASTC 4x4, weil Linien und Normalen unter ETC2 und BC1 sichtbar leiden.
Oberfläche, Wappen, Logo und Schrift bleiben verlustfrei. Aufruf aus dem Projektordner."""
import glob, re

HOCH = ("floor_albedo", "floor_normal", "player_kit_normal", "boards_atlas")
AUSLASSEN = ("crest_", "logo", "icon")
n = 0
for f in glob.glob("assets/textures/*.import") + glob.glob("assets/models/*.import"):
    name = f.rsplit("/", 1)[1]
    if name.split(".")[-2].lower() not in ("png", "jpg") or name.startswith(AUSLASSEN):
        continue
    s = open(f).read()
    neu = re.sub(r"compress/mode=\d", "compress/mode=2", s)
    if name.startswith(HOCH):
        neu = neu.replace("compress/high_quality=false", "compress/high_quality=true")
    neu = neu.replace("mipmaps/generate=false", "mipmaps/generate=true")
    if neu != s:
        open(f, "w").write(neu)
        n += 1
print(n, "Importdateien geändert")

# Ton: WAV als QOA, Musik und Hallenschleifen sind schon Ogg Vorbis.
n = 0
for f in glob.glob("assets/audio/*.wav.import"):
    s = open(f).read()
    neu = s.replace("compress/mode=0", "compress/mode=2")
    if neu != s:
        open(f, "w").write(neu)
        n += 1
print(n, "Tondateien auf QOA gestellt")
