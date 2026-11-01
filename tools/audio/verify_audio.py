#!/usr/bin/env python3
"""Prüfprotokoll: Kennzahlen je Klangfamilie (CSV), Spektrogramme, Vergleich mit der Referenz, Hörproben.
Aufruf: python3 verify_audio.py [mitschnitt.wav]   Altbestand kommt aus der Git-Geschichte."""
import csv, glob, os, re, subprocess, sys, tempfile
from synth import *
import ball
import spektro

HIER = os.path.dirname(os.path.abspath(__file__))
PP = os.path.join(HIER, "pruefprotokoll")
HP = os.path.join(HIER, "hoerprobe")
MAT = os.path.join(HIER, "material")
ALT = "7ddbb78"
os.makedirs(PP, exist_ok=True)
os.makedirs(HP, exist_ok=True)


def lade(p):
    return decode(p).astype(np.float64)


def alt(name):
    with tempfile.TemporaryDirectory() as td:
        p = os.path.join(td, name)
        with open(p, "wb") as f:
            f.write(subprocess.run(["git", "-C", HIER, "show", f"{ALT}:assets/audio/{name}"], capture_output=True).stdout)
        return lade(p).mean(0)


def bandpass_z(x, lo, hi):
    X = np.fft.rfft(x)
    f = freqs(x.size)
    X[(f < lo) | (f > hi)] = 0
    return np.fft.irfft(X, x.size)


def huelle(x, ms=.25):
    h = max(1, int(ms * 1e-3 * SR))
    return np.sqrt(np.convolve(x ** 2, np.ones(h) / h, "same"))


def anstieg(x):
    e = huelle(x, .1)
    p = int(np.argmax(e))
    a = np.argmax(e[:p + 1] >= e[p] * .1)
    b = np.argmax(e[:p + 1] >= e[p] * .9)
    return (b - a) / SR * 1e3


def abfall12(x):
    """Zeit vom Maximum bis 12 dB darunter im Band 2–8 kHz."""
    e = huelle(bandpass_z(x, 2000, 8000), .5)
    p = int(np.argmax(e))
    k = np.argmax(e[p:] < e[p] * .25)
    return k / SR * 1e3


def t60(x, lo=500, hi=8000):
    z = bandpass_z(x, lo, hi)
    p = int(np.argmax(np.abs(z)))
    e = np.cumsum((z[p:] ** 2)[::-1])[::-1]
    d = 10 * np.log10(e / e[0] + 1e-12)
    a, b = int(np.argmax(d < -5)), int(np.argmax(d < -25))
    if b <= a:
        b = int(np.argmax(d < -15))
        return (b - a) / SR * 6 if b > a else float("nan")
    return (b - a) / SR * 3


def fenster(x, a, b):
    """Pegel 1,5–12 kHz im Fenster a..b s nach dem Treffer, bezogen auf die ersten 3 ms."""
    z = bandpass_z(x, 1500, 12000)
    p = int(np.argmax(np.abs(z)))
    e = z ** 2
    return 10 * np.log10(e[p + secs(a):p + secs(b)].mean() / e[max(0, p - 20):p + secs(.003)].mean() + 1e-12)


def moden(x, n=4):
    w = x[:min(x.size, secs(.2))]
    P = np.abs(np.fft.rfft(w * np.hanning(w.size), 1 << 16))
    f = freqs((1 << 16))[:P.size] if False else np.fft.rfftfreq(1 << 16, 1 / SR)
    m = (P[1:-1] > P[:-2]) & (P[1:-1] > P[2:]) & (f[1:-1] > 90)
    i = np.where(m)[0] + 1
    i = i[np.argsort(P[i])[::-1]]
    aus = []
    for k in i:
        if all(abs(f[k] / g - 1) > .08 for g in aus):
            aus.append(f[k])
        if len(aus) == n:
            break
    return "/".join(f"{g:.0f}" for g in aus)


def schwerpunkt(x):
    P = np.abs(np.fft.rfft(x)) ** 2
    f = freqs(x.size)
    return (P * f).sum() / P.sum()


def lufs(p):
    r = subprocess.run(["ffmpeg", "-hide_banner", "-stream_loop", "6", "-i", p, "-af", "ebur128=framelog=quiet", "-f", "null", "-"], capture_output=True, text=True).stderr
    m = re.findall(r"I:\s+(-?[\d.]+) LUFS", r)
    return float(m[-1]) if m else float("nan")


def familien():
    fam = {}
    for p in sorted(glob.glob(os.path.join(OUT, "*.wav")) + glob.glob(os.path.join(OUT, "*.ogg"))):
        n = os.path.basename(p).rsplit(".", 1)[0]
        fam.setdefault(re.sub(r"_\d+$", "", n), []).append(p)
    return fam


def kennzahlen():
    z = []
    for name, liste in familien().items():
        d = []
        for p in liste:
            x = lade(p)
            m = x.mean(0)
            naht = abs(m[0] - m[-1]) / (np.abs(np.diff(m)).mean() + 1e-9) if name.endswith("_loop") else float("nan")
            d.append((m.size / SR, 20 * np.log10(np.abs(x).max() + 1e-9), schwerpunkt(m), t60(m), anstieg(m), naht))
        a = np.array(d)
        z.append(dict(familie=name, varianten=len(liste), dauer_s=round(a[:, 0].mean(), 2), spitze_dbfs=round(a[:, 1].max(), 1),
                      lufs=lufs(liste[0]), schwerpunkt_hz=int(a[:, 2].mean()), t60_s=round(float(np.nanmedian(a[:, 3])), 3),
                      anstieg_ms=round(float(np.median(a[:, 4])), 2), moden_hz=moden(lade(liste[0]).mean(0)),
                      naht_faktor=round(float(a[0, 5]), 2) if name.endswith("_loop") else ""))
    with open(os.path.join(PP, "kennzahlen.csv"), "w", newline="") as f:
        w = csv.DictWriter(f, z[0].keys())
        w.writeheader()
        w.writerows(z)
    return z


def vergleich():
    hart = [lade(p).mean(0) for p in sorted(glob.glob(os.path.join(MAT, "schlag_hart_*.wav")))]
    neu = [lade(p).mean(0) for p in sorted(glob.glob(os.path.join(OUT, "pass_hart_*.wav")))]
    mod = [ball.schlag(14.0, s, .2) for s in range(10)]
    aus = []
    for n, g in (("echt 378362", hart), ("Modell pur", mod), ("pass_hart Hybrid", neu), ("ALT ball_hit", [alt(f"ball_hit_{i}.ogg") for i in range(1, 4)])):
        aus.append((n, np.median([anstieg(x) for x in g]), np.median([abfall12(x) for x in g]), np.median([fenster(x, .01, .02) for x in g]), np.median([fenster(x, .02, .04) for x in g]), np.median([fenster(x, .04, .08) for x in g]), np.median([schwerpunkt(x[:secs(.05)]) for x in g])))
    with open(os.path.join(PP, "vergleich_referenz.csv"), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["klang", "anstieg_ms", "abfall_12db_2_8khz_ms", "pegel_10_20ms_db", "pegel_20_40ms_db", "pegel_40_80ms_db", "schwerpunkt_50ms_hz"])
        for r in aus:
            w.writerow([r[0]] + [round(float(v), 3) for v in r[1:]])
    for r in aus:
        print("%-20s Anstieg %.2f ms  12 dB in %.1f ms  10-20 ms %.0f, 20-40 ms %.0f, 40-80 ms %.0f dB  Schwerpunkt %.0f Hz" % r)
    spektro.bogen([("echt 378362", hart[2]), ("Modell pur", mod[0]), ("pass_hart Hybrid", neu[0]), ("ALT ball_hit_1", alt("ball_hit_1.ogg"))],
                  os.path.join(PP, "ball_echt_modell_hybrid_alt.png"), .12, 2)


def bogen(namen, datei, dauer):
    e = []
    for n in namen:
        p = glob.glob(os.path.join(OUT, n + "*"))
        p = [q for q in sorted(p) if not q.endswith(".import")]
        e.append((n, lade(p[0]).mean(0)))
    spektro.bogen(e, os.path.join(PP, datei), dauer, 4)


def kette(namen, pause=.5, stereo=False):
    t = []
    for n in namen:
        x = n if isinstance(n, np.ndarray) else lade(sorted(q for q in glob.glob(os.path.join(OUT, n + "*")) if not q.endswith(".import"))[0]).mean(0)
        t += [x / (np.abs(x).max() + 1e-9) * .7, np.zeros(secs(pause))]
    return np.concatenate(t)


def schreibe(name, x):
    pfad = os.path.join(HP, name + ".ogg")
    y = np.vstack((x, x)) if x.ndim == 1 else x
    with tempfile.TemporaryDirectory() as td:
        w = os.path.join(td, "a.wav")
        write_wav(w, y)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", w, "-c:a", "libvorbis", "-q:a", "6", pfad])


def hoerproben(mit):
    hart = lade(os.path.join(MAT, "schlag_hart_03.wav")).mean(0)
    schreibe("01_ball_echt_modell_hybrid", kette([hart, ball.schlag(14.0, 1, .2), "pass_hart_01"]))
    schreibe("02_alt_gegen_neu", kette([alt("ball_hit_1.ogg"), "pass_hart_01", alt("shot_1.ogg"), "schuss_handgelenk_01", "schuss_schlag_01"]))
    schreibe("03_schlagschuss_boden_dann_ball", kette(["schuss_schlag_0%d" % i for i in (1, 3, 5, 8)]))
    schreibe("04_moves", kette(["zorro_heben_01", "zorro_klack_01", "zorro_klack_02", "zorro_schuss_01", "finte_01", "direktschuss_01", "schuss_rueckhand_01"]))
    schreibe("05_kategorien", kette(["pass_leicht_01", "pass_hart_01", "annahme_01", "dribbel_01", "boden_01", "bande_weich_01", "bande_hart_01",
                                     "pfosten_01", "latte_01", "netz_01", "parade_01", "fangen_01", "stock_stock_01", "stock_boden_01"], .6))
    schreibe("06_halle_schichten", kette([lade(os.path.join(OUT, n)).mean(0)[:secs(7)] for n in ("crowd_loop.ogg", "crowd_erregt_loop.ogg", "klatsch_loop.ogg", "trommel_loop.ogg")], .3))
    if mit:
        x = lade(mit)
        schreibe("07_spiel_mitschnitt", x[:, :secs(60)])
        spektro.bild(x.mean(0)[secs(10):secs(70)], 60, titel="Spiel 60 s").save(os.path.join(PP, "mix_60s.png"))


if __name__ == "__main__":
    vergleich()
    kennzahlen()
    bogen(["pass_leicht", "pass_hart", "annahme", "dribbel", "boden", "bande_weich", "bande_hart", "pfosten", "latte", "netz", "parade", "fangen",
           "stock_stock", "stock_boden", "schuss_handgelenk", "schuss_schlag"], "kategorien.png", .25)
    bogen(["zorro_heben", "zorro_klack", "zorro_schuss", "finte", "direktschuss", "schuss_rueckhand", "wisch_01", "ausholen"], "moves.png", .3)
    hoerproben(sys.argv[1] if len(sys.argv) > 1 else None)
