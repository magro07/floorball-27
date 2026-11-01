#!/usr/bin/env python3
"""Spektrogramm-Bögen als PNG: spektro.py <ausgabe.png> <fensterdauer_s> datei[:start] ..."""
import sys
import numpy as np
from PIL import Image, ImageDraw
from synth import decode, SR, secs

FMIN, FMAX = 60.0, 18000.0


def bild(x, dauer, w=520, h=190, boden=-72.0, titel="", ref=None):
    n = 512
    hop = max(1, int(dauer * SR / w))
    fen = np.hanning(n)
    x = np.concatenate((np.zeros(n // 2), x, np.zeros(max(0, secs(dauer) + n))))
    S = np.array([np.abs(np.fft.rfft(x[i * hop:i * hop + n] * fen, n * 2)) for i in range(w)]).T
    f = np.fft.rfftfreq(n * 2, 1 / SR)
    fy = FMIN * (FMAX / FMIN) ** (np.arange(h)[::-1] / (h - 1))
    z = np.interp(fy, f, np.arange(f.size)).astype(int)
    db = 20 * np.log10(S[z] / (S.max() if ref is None else ref) + 1e-9)
    v = np.clip((db - boden) / -boden, 0, 1)
    rgb = np.stack((np.clip(v * 2.4 - 1, 0, 1), np.clip(v * 2 - .25, 0, 1) * np.clip(2.4 - v * 2, 0, 1), np.clip(1 - np.abs(v * 3 - 1), 0, 1) * .9), -1)
    im = Image.fromarray((rgb * 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    for ft in (100, 300, 1000, 3000, 10000):
        y = int((1 - np.log(ft / FMIN) / np.log(FMAX / FMIN)) * (h - 1))
        d.line([(0, y), (w, y)], fill=(255, 255, 255), width=1)
        d.text((3, y - 11), f"{ft}", fill=(255, 255, 255))
    d.text((48, 2), titel, fill=(255, 255, 0))
    for i in range(0, 20):
        xx = int(i * .05 / dauer * w)
        if xx < w:
            d.line([(xx, h - 5), (xx, h)], fill=(255, 255, 255))
    return im


def wellenbild(x, dauer, w=520, h=70):
    im = Image.new("RGB", (w, h), (14, 14, 22))
    d = ImageDraw.Draw(im)
    n = secs(dauer)
    s = np.concatenate((x, np.zeros(max(0, n - x.size))))[:n]
    s = s / (np.abs(s).max() + 1e-9)
    b = np.array_split(s, w)
    for i, c in enumerate(b):
        a, e = c.min(), c.max()
        d.line([(i, int(h / 2 - e * h * .47)), (i, int(h / 2 - a * h * .47))], fill=(100, 230, 255))
    return im


def bogen(eintraege, aus, dauer=.2, spalten=2):
    bilder = []
    for name, x in eintraege:
        a = bild(x, dauer, titel=name)
        b = wellenbild(x, dauer)
        c = Image.new("RGB", (a.width, a.height + b.height))
        c.paste(a, (0, 0))
        c.paste(b, (0, a.height))
        bilder.append(c)
    w, h = bilder[0].size
    z = (len(bilder) + spalten - 1) // spalten
    im = Image.new("RGB", (w * spalten + 6 * (spalten - 1), h * z + 6 * (z - 1)), (40, 40, 40))
    for i, b in enumerate(bilder):
        im.paste(b, ((i % spalten) * (w + 6), (i // spalten) * (h + 6)))
    im.save(aus)


if __name__ == "__main__":
    aus, dauer = sys.argv[1], float(sys.argv[2])
    e = []
    for a in sys.argv[3:]:
        p, _, s = a.partition(":")
        x = decode(p).mean(0).astype(np.float64)
        if s:
            x = x[secs(float(s)):]
        e.append((p.rsplit("/", 1)[-1], x))
    bogen(e, aus, dauer)
