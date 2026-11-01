#!/usr/bin/env python3
"""Schneidet echte Floorball-Schläge aus CC0-Aufnahmen und misst die Zielwerte für das Modell.

Aufruf (Rohdaten liegen außerhalb des Repos, gelesen wird nur dekodiertes PCM):
  ffmpeg -i in.mp3 -ar 44100 -ac 1 -f f32le <ordner>/<id>.f32
  python3 -I tools/audio/hol_material.py <ordner>
Ergebnis: tools/audio/material/*.wav (nur Abtastwerte), tools/audio/referenz/ziel.json
"""
import json, os, site, sys, wave
sys.path.insert(0, site.getusersitepackages())
import numpy as np

SR = 44100
HERE = os.path.dirname(os.path.abspath(sys.argv[0]))
MAT = os.path.join(HERE, "material")
REF = os.path.join(HERE, "referenz")
EDGES = [150 * 2 ** (i / 3) for i in range(21)]          # Terzbänder 150 Hz .. 15 kHz
WIN = ((0.0, .005), (.005, .02), (.02, .06), (.06, .12))


def lade(d, id_):
    return np.fromfile(f"{d}/{id_}.f32", np.float32).astype(np.float64)


def schreibe(path, x):
    d = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(d.tobytes())


def onsets(x, thr_db=-40.0, gap=.05):
    e = np.convolve(x ** 2, np.ones(44) / 44, "same")
    db = 10 * np.log10(e + 1e-14)
    k = int(.006 * SR)
    dd = np.zeros_like(db)
    dd[k:] = db[k:] - db[:-k]
    top = db.max()
    out, i, g = [], 0, int(gap * SR)
    while i < len(x):
        if db[i] > top + thr_db and dd[i] > 12:
            j = i + int(np.argmax(np.abs(x[i:i + int(.008 * SR)])))
            out.append(j)
            i = j + g
        else:
            i += 1
    return out


def anfang(x, o):
    """Erster Abtastwert des Schlags: Rückwärts bis 3 % der Spitze."""
    s = np.abs(x[o - int(.004 * SR):o + 1])
    k = np.where(s < .03 * np.abs(x[o]))[0]
    return o - int(.004 * SR) + (k[-1] if len(k) else 0)


def hp(x, fc):
    n = len(x) * 2
    X = np.fft.rfft(x, n)
    f = np.fft.rfftfreq(n, 1 / SR)
    return np.fft.irfft(X / np.sqrt(1 + (fc / np.maximum(f, 1)) ** 4), n)[:len(x)]


def terz(x, o):
    t = []
    for a, b in WIN:
        s = x[o + int(a * SR):o + int(b * SR)]
        w = np.hanning(2 * len(s))[len(s):] if a == 0 else np.hanning(len(s))
        P = np.abs(np.fft.rfft(s * w, 1 << 16)) ** 2 / len(s)
        f = np.fft.rfftfreq(1 << 16, 1 / SR)
        t.append([float(P[(f >= e) & (f < e * 2 ** (1 / 3))].sum()) for e in EDGES])
    return np.array(t)


def schnitt(x, o, a=.002, b=.085, ein=.0006, aus=.05):
    """Ausschnitt ab vor dem Anschlag; die Halle der Aufnahme wird ausgeblendet."""
    n0, n1 = o - int(a * SR), o + int(b * SR)
    s = hp(x[n0:n1], 95.0)
    n = len(s)
    e = np.ones(n)
    k = int(ein * SR)
    e[:k] = np.linspace(0, 1, k)
    m = int(aus * SR)
    e[int((a + aus * .3) * SR):int((a + aus * .3) * SR) + m] *= np.cos(np.linspace(0, np.pi / 2, m)) ** 2
    e[int((a + aus * .3) * SR) + m:] = 0
    return s * e


if __name__ == "__main__":
    d = sys.argv[1]
    os.makedirs(MAT, exist_ok=True)
    os.makedirs(REF, exist_ok=True)
    x = lade(d, "378362")
    o_all = onsets(x)
    pk = np.array([np.abs(x[o]) for o in o_all])
    # Hauptschläge haben mindestens 0,4 s Abstand zum vorherigen Hauptschlag.
    hart = [o for o, p in zip(o_all, pk) if p > .25]
    weich = [o for o, p in zip(o_all, pk) if .02 < p <= .25]
    print(len(o_all), "Anschläge, hart", len(hart), "weich", len(weich), "Clips", int((np.abs(x) > .995).sum()))
    meta = []
    for name, liste in (("hart", hart), ("weich", weich)):
        T = []
        for i, o in enumerate(liste):
            s = anfang(x, o)
            T.append(terz(x, s))
            c = schnitt(x, s)
            p = float(np.abs(c).max())
            schreibe(f"{MAT}/schlag_{name}_{i + 1:02d}.wav", c / p * .95)
            P = np.abs(np.fft.rfft(c[:int(.012 * SR)] * np.hanning(int(.012 * SR)), 8192)) ** 2
            fr = np.fft.rfftfreq(8192, 1 / SR)
            meta.append({"datei": f"schlag_{name}_{i + 1:02d}.wav", "quelle": "378362", "zeit_s": round(o / SR, 3),
                         "spitze": round(p, 4), "schwerpunkt_hz": int((P * fr).sum() / P.sum())})
        T = np.array(T)
        T = T / T[:, 0].sum(1, keepdims=True)[:, None]
        m = 10 * np.log10(T.mean(0) + 1e-14)
        s = 10 * np.log10(T + 1e-14).std(0)
        json.dump({"terz_hz": [round(e) for e in EDGES], "fenster_s": WIN, "mittel_db": np.round(m, 2).tolist(),
                   "streuung_db": np.round(s, 2).tolist(), "anzahl": len(liste)}, open(f"{REF}/ziel_{name}.json", "w"), indent=0)
    json.dump(meta, open(f"{MAT}/material.json", "w"), indent=0, ensure_ascii=False)
    # Einzelreferenzen: Golf-Schlag und Zug-Schuss
    for id_, nm in (("418536", "golf"), ("418535", "zug")):
        y = lade(d, id_)
        o = int(np.argmax(np.abs(y)))
        s = anfang(y, o)
        a, b = (.03, .25) if nm == "golf" else (.42, .3)
        c = hp(y[s - int(a * SR):s + int(b * SR)], 45.0)
        e = np.ones(len(c))
        k = int(.1 * SR)
        e[-k:] = np.cos(np.linspace(0, np.pi / 2, k)) ** 2
        e[:int(.002 * SR)] = np.linspace(0, 1, int(.002 * SR))
        schreibe(f"{MAT}/{nm}.wav", c * e / np.abs(c * e).max() * .95)
        print(nm, "bei", round(o / SR, 3), "s")
