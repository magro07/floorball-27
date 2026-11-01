#!/usr/bin/env python3
"""Misst einen Mitschnitt: integrierte Lautheit (BS.1770), Spitzen, Klipp, Abstand Vorgrund zu Teppich,
Schwankung der Lautheit über Sekunden und Pumpen (Teppich direkt nach lauten Treffern)."""
import sys, site, wave
sys.path.insert(0, site.getusersitepackages())
import numpy as np


def lies(p):
    w = wave.open(p)
    n = w.getnframes()
    x = np.frombuffer(w.readframes(n), "<i2").astype(float) / 32768
    return x.reshape(-1, w.getnchannels()).T, w.getframerate()


def k_gew(y, sr):
    Y = np.fft.rfft(y)
    f = np.fft.rfftfreq(y.size, 1 / sr)
    g = 1.0 + (10 ** (4 / 20) - 1) / (1 + (1500 / np.maximum(f, 1)) ** 2)
    g = g * (1 / (1 + (38 / np.maximum(f, 1)) ** 4)) ** .5
    return np.fft.irfft(Y * g, y.size)


def lufs(x, sr):
    z = sum(k_gew(c, sr) ** 2 for c in x)
    h = int(.4 * sr)
    s = int(.1 * sr)
    b = np.array([z[i:i + h].mean() for i in range(0, z.size - h, s)])
    l = -.691 + 10 * np.log10(b + 1e-14)
    k = b[l > -70]
    tor = -.691 + 10 * np.log10(k.mean()) - 10
    return -.691 + 10 * np.log10(b[l > tor].mean()), l


if __name__ == "__main__":
    x, sr = lies(sys.argv[1])
    start = float(sys.argv[2]) if len(sys.argv) > 2 else 0.0
    x = x[:, int(start * sr):]
    i, kurz = lufs(x, sr)
    sp = np.abs(x).max()
    print("Dauer %.1f s, %d Hz" % (x.shape[1] / sr, sr))
    print("integriert %.1f LUFS, Spitze %.2f dBFS, Klipp ab -0,1 dBFS: %d Proben" % (i, 20 * np.log10(sp + 1e-9), (np.abs(x) > .989).sum()))
    print("Kurzzeit: 10. Perzentil %.1f, Median %.1f, 95. %.1f LUFS, Spanne %.1f LU" % (*np.percentile(kurz, [10, 50, 95]), np.percentile(kurz, 95) - np.percentile(kurz, 10)))
    m = x.mean(0)
    h = int(.01 * sr)
    r = np.sqrt((m[:m.size // h * h] ** 2).reshape(-1, h).mean(1))
    d = 20 * np.log10(r + 1e-9)
    tep = np.percentile(d, 20)
    tr = (d[1:] > tep + 12) & (d[:-1] <= tep + 12)
    print("Teppich (20. Perzentil) %.1f dB, Treffer je Minute %.0f, Treffer über Teppich: Median %.1f dB" % (tep, tr.sum() / (x.shape[1] / sr) * 60, np.median(d[np.where(tr)[0] + 2]) - tep))
    # Pumpen: Der Teppich 150–400 ms nach lauten Treffern gegen den Teppich davor, nur Tiefton unter 250 Hz
    Y = np.fft.rfft(m)
    f = np.fft.rfftfreq(m.size, 1 / sr)
    Y[(f > 250)] = 0
    t = np.fft.irfft(Y, m.size)
    q = np.sqrt((t[:t.size // h * h] ** 2).reshape(-1, h).mean(1))
    w = []
    for i_ in np.where(d > tep + 20)[0]:
        if 40 < i_ < q.size - 50:
            w.append(20 * np.log10((q[i_ + 15:i_ + 40].mean() + 1e-9) / (q[i_ - 40:i_ - 5].mean() + 1e-9)))
    if w:
        print("Tiefton-Teppich nach lauten Treffern gegen davor: %.2f dB (Median, %d Stellen)" % (np.median(w), len(w)))
