#!/usr/bin/env python3
"""Numerische Prüfung aller OGGs: Spitze, RMS, Schwerpunkt, Bänder, Abklingzeit, Loop-Naht."""
import glob, os, subprocess, re
from synth import *

LOOPS = {"crowd_loop", "crowd_chant_loop", "menu_music_loop"}
print(f"{'datei':20s} {'s':>6} ch {'peak':>6} {'rms':>6} {'centroid':>8} {'<200':>5} {'.2-2k':>5} {'2-8k':>5} {'>8k':>5} {'t-20dB':>6}  rate clip")
for p in sorted(glob.glob(os.path.join(OUT, "*.ogg"))):
    n = os.path.basename(p)[:-4]
    x = decode(p)
    rate = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries", "stream=sample_rate", "-of", "csv=p=0", p], capture_output=True, text=True).stdout.strip().rstrip(",")
    m = x.mean(0)
    pk = 20 * np.log10(np.abs(x).max())
    rms = 20 * np.log10(np.sqrt(np.mean(x ** 2)))
    P = np.abs(np.fft.rfft(m * np.hanning(m.size))) ** 2
    f = freqs(m.size)
    tot = P.sum()
    c = (P * f).sum() / tot
    bs = [P[(f >= a) & (f < b)].sum() / tot * 100 for a, b in ((0, 200), (200, 2000), (2000, 8000), (8000, 30000))]
    e = np.abs(m)
    i0 = e.argmax()
    idx = np.where(e > e.max() * .1)[0]
    t20 = (idx[-1] - i0) / SR
    clip = int((np.abs(x) > .999).sum())
    print(f"{n:20s} {x.shape[1] / SR:6.2f} {x.shape[0]:2d} {pk:6.2f} {rms:6.1f} {c:8.0f} {bs[0]:5.1f} {bs[1]:5.1f} {bs[2]:5.1f} {bs[3]:5.1f} {t20:6.2f}  {rate} {clip}")
    if n in LOOPS:
        for ch in range(x.shape[0]):
            d = abs(x[ch, 0] - x[ch, -1])
            typ = np.abs(np.diff(x[ch])).mean()
            mx = np.abs(np.diff(x[ch])).max()
            print(f"   Naht ch{ch}: Sprung {d:.5f}, typ. Schritt {typ:.5f}, max Schritt {mx:.4f}")
        w = secs(.5)
        rs = lambda a: np.sqrt(np.mean(a ** 2))
        print(f"   RMS letzte/erste 0,5 s: {20 * np.log10(rs(x[:, -w:]) / rs(x[:, :w])):+.2f} dB; Länge Samples {x.shape[1]}")
        # Klick-Test: 2. Differenz im Fenster über die Naht gegen zufällige Fenster und gegen die Schlagraster
        c2 = np.concatenate((x[0, -256:], x[0, :256]))
        seam = np.abs(np.diff(c2, 2)).max()
        rr_ = rnd(1)
        o = [np.abs(np.diff(x[0, s:s + 512], 2)).max() for s in rr_.integers(0, x.shape[1] - 512, 400)]
        print(f"   Klick-Test: Naht {seam:.4f}, Fenster Median {np.median(o):.4f}, P99 {np.percentile(o, 99):.4f}, Max {np.max(o):.4f}")
    r = subprocess.run(["ffmpeg", "-hide_banner", "-i", p, "-af", "ebur128=framelog=quiet", "-f", "null", "-"], capture_output=True, text=True).stderr if x.shape[1] > SR * 3 else ""
    mm = re.findall(r"I:\s+(-?[\d.]+) LUFS", r)
    if mm:
        print(f"   integrierte Lautheit {mm[-1]} LUFS")
