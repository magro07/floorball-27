#!/usr/bin/env python3
"""Hallenanlage: einlauf_loop und tor_jingle. Schlichte Rockfigur, durch einen kleinen Lautsprecher
gerechnet. Der Raum kommt aus dem Godot-Bus HallPA, hier bleibt alles trocken und schmal."""
from synth import *

BPM = 128
SPB = int(round(SR * 60 / BPM))
TON = 8 * 4 * SPB       # acht Takte
r = rnd(4101)


def kick(g=1.0):
    n = secs(.22)
    t = tv(n)
    f = 58 * (1 + 2.2 * np.exp(-t / .03))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / .07) * g


def snare():
    n = secs(.2)
    t = tv(n)
    return (np.sin(2 * np.pi * 196 * t) * np.exp(-t / .05) * .6
            + spec(noise(n, r=r), bandpass(1200, 6000)) * np.exp(-t / .07) * .9)


def hat():
    n = secs(.06)
    return spec(noise(n, r=r), hp(6000)) * np.exp(-tv(n) / .012) * .5


def saege(f, n):
    t = tv(n)
    y = sum(np.sin(2 * np.pi * f * k * t + k) / k for k in range(1, 9))
    return y * np.minimum(1, t / .004) * np.exp(-t / (n / SR))


def lautsprecher(x):
    """Kleine Hallen-Boxen: nichts unter 140 Hz, Höhen fallen ab 6 kHz, Mitten leicht nach vorn."""
    k = lambda f: bandpass(140, 6000, 2)(f) * (1 + .5 * gauss_band(f, 1400, .8))
    return softclip(spec(x, k, pad=False), 1.2)


def einlauf():
    y = np.zeros(TON)
    tief = [45, 45, 41, 43]     # A, A, F, G
    for t_ in range(8):
        wurzel = tief[t_ % 4]
        for s in range(8):
            p = t_ * 4 * SPB + s * SPB // 2
            if s in (0, 3, 4):
                add_circ(y, p, kick())
            if s in (2, 6):
                add_circ(y, p, snare() * .8)
            add_circ(y, p, hat() * (1 if s % 2 else .6))
            f = 440 * 2 ** ((wurzel - 69) / 12)
            add_circ(y, p, saege(f, SPB // 2) * .32)
            add_circ(y, p, saege(f * 2, SPB // 2) * .14)
            add_circ(y, p, saege(f * 3, SPB // 2) * .1)
    return lautsprecher(y)


def jingle():
    # Drei Akkordschläge und ein Ausklang, 3 s
    n = secs(3.2)
    y = np.zeros(n)
    for b, wurzel, ln in ((0, 57, .4), (1, 57, .4), (1.5, 60, .4), (2, 62, .4), (3, 64, 1.6)):
        p = int(b * SPB)
        for hb in (0, 7, 12):
            f = 440 * 2 ** ((wurzel + hb - 69) / 12)
            x = saege(f, secs(ln)) * .25
            y[p:p + x.size] += x[:max(0, n - p)]
        k = kick()
        y[p:p + k.size] += k
        s = snare()
        y[p:p + s.size] += s * .7
    return fade(lautsprecher(y), .002, .3)


if __name__ == "__main__":
    e = einlauf()
    save("einlauf_loop", np.vstack((e, np.roll(e, secs(.011)))), peak_db=-3.0, q=5)
    j = jingle()
    save("tor_jingle", np.vstack((j, np.roll(j, secs(.011)))), peak_db=-3.0, q=5)
