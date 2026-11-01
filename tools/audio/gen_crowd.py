#!/usr/bin/env python3
"""Publikum: alles aus Gruppen synthetischer Stimmen, Rauschbändern und Klatschern."""
from synth import *

VOWEL = {"a": [(800, .42, 1.0), (1250, .35, .7), (2600, .3, .22)], "e": [(530, .36, 1.0), (1850, .3, .6), (2500, .3, .3)],
         "o": [(450, .36, 1.0), (850, .32, .55), (2500, .3, .1)], "u": [(320, .34, 1.0), (760, .32, .3), (2400, .3, .05)],
         "ae": [(660, .4, 1.0), (1700, .32, .6), (2500, .3, .3)]}


def formant(x, v, pad_=True):
    F = VOWEL[v]
    return spec(x, lambda f: sum(a * gauss_band(f, f0, w) for f0, w, a in F) * hp(90, 1)(f), pad=pad_)


def voices(n, f0s, env_fn, r, glide=None, vib=.012):
    """Gruppe von Sägezahnstimmen; f0s: Grundfrequenzen; env_fn(i)->Hüllkurve oder None; glide: Faktor über Zeit."""
    t = tv(n)
    y = np.zeros(n)
    g = glide if glide is not None else 1.0
    for i, f0 in enumerate(f0s):
        vr = r.uniform(4.2, 6.5)
        vd = r.uniform(.4, 1.0) * vib
        wob = 1 + vd * np.sin(2 * np.pi * vr * t + r.uniform(0, 6.28)) + .012 * np.sin(2 * np.pi * r.uniform(.3, 1.2) * t + r.uniform(0, 6.28))
        ph = np.cumsum(f0 * wob * g) / SR + r.random()
        s = 2 * (ph % 1) - 1
        e = env_fn(i) if env_fn is not None else 1.0
        y += s * e * r.uniform(.6, 1.0)
    return y


def clap_one(r, bright=1.0):
    n = secs(.05)
    x = noise(n, r=r) * env_exp(n, .0075 * r.uniform(.7, 1.3))
    return spec(x, band(r.uniform(1100, 2300) * bright, .9))


def claps(buf, times, per, sigma, r, gain=1.0):
    """Viele Menschen klatschen; buf zirkulär, Länge N."""
    for tm in times:
        for _ in range(per):
            s = secs(tm + r.normal(0, sigma))
            add_circ(buf, s, clap_one(r) * gain * r.uniform(.4, 1.0))


def periodic_env(n, fc, r):
    """Periodische positive Sprach-Hüllkurve."""
    e = spec(noise(n, r=r), lp(fc, 2), pad=False)
    e = (e / e.std()) * .9
    return np.maximum(e - .25, 0) ** 1.3


def crowd_loop(T=20.0):
    n = secs(T)
    r = rnd(101)
    out = np.zeros((2, n))
    t = tv(n)
    bands = [(320, .45, 1.0), (620, .45, 1.0), (1150, .45, .72), (2100, .45, .38), (3700, .5, .14)]
    for ch in (0, 1):
        for b, w, a in bands:
            base = spec(noise(n, r=r), band(b, w), pad=False)
            base /= base.std()
            mod = sum(periodic_env(n, r.uniform(3.5, 7.0), r) for _ in range(16))
            mod = mod / mod.mean()
            # gleichmäßiges Rauschen + langsam atmende Sprachanteile
            out[ch] += a * base * (.55 + .45 * mod)
    # gepitchte Einzelstimmen, ganzzahlige Perioden damit zirkulär
    for k in range(60):
        cycles = int(r.uniform(115, 290) * T)
        ph = (cycles * t / T + .012 * cycles / T * .05 * np.sin(2 * np.pi * r.integers(1, 4) * t / T + r.uniform(0, 6)) + r.random()) % 1
        s = 2 * ph - 1
        s = formant(s, r.choice(list(VOWEL)), pad_=False)
        e = periodic_env(n, r.uniform(2.5, 6.0), r) ** 1.3
        e /= e.max()
        pan = r.uniform(.1, .9)
        v = s / s.std() * e * .42
        out[0] += v * np.sqrt(1 - pan)
        out[1] += v * np.sqrt(pan)
    # vereinzelte Rufe und Klatscher, Rascheln
    for k in range(10):
        d = r.uniform(.25, .6)
        m = secs(d)
        e = np.sin(np.pi * tv(m) / d) ** .7
        f = r.uniform(240, 520)
        g = 1 + .10 * np.sin(np.pi * tv(m) / d)
        s = formant(voices(m, [f], None, r, glide=g), r.choice(("a", "e", "o", "ae"))) * e
        s = s / np.abs(s).max() * 1.8
        pan = r.uniform(.1, .9)
        st = r.integers(0, n)
        add_circ(out, st, np.vstack((s * np.sqrt(1 - pan), s * np.sqrt(pan))))
    clp = np.zeros((2, n))
    for ch in (0, 1):
        claps(clp[ch], r.uniform(0, T, 26), 1, .002, r, 1.0)
    out += clp * 2.0
    # Halle (zirkulär), wenig Direktanteil: viele Stimmen, weit weg
    h = [impulse_response(2.2, seed=21), impulse_response(2.2, seed=22)]
    wet = np.vstack((convolve_circ(out[0], h[0]), convolve_circ(out[1], h[1])))
    y = out * .45 + wet * 3.2
    rumble = spec(noise(n, r=r), bandpass(50, 170), pad=False)
    y += rumble / rumble.std() * y.std() * .28     # Hallengrundton
    y = spec(y, hp(55) , pad=False) * 1.0
    # Mitten-Seiten: bewusst breit
    return y


def crowd_cheer():
    T = 6.0
    n = secs(T + 1.5)
    r = rnd(202)
    t = tv(n)
    swell = np.interp(t, [0, .25, 1.1, 2.2, 3.6, 5.0, 6.0, T + 1.5], [.06, .22, .68, 1.0, .95, .62, .22, 0.0]) ** 1.15
    out = np.zeros((2, n))
    for ch in (0, 1):
        roar = (spec(noise(n, r=r), band(750, 1.1)) * 1.0 + spec(noise(n, r=r), band(1900, .9)) * .55 + spec(noise(n, r=r), band(3600, .7)) * .18)
        roar /= roar.std()
        grit = 1 + .3 * spec(noise(n, r=r), lp(11)) / spec(noise(n, r=rnd(3)), lp(11)).std()
        out[ch] += roar * swell * grit * .8
        for v, cnt, lo, hi in (("a", 26, 170, 330), ("ae", 26, 260, 520), ("e", 16, 330, 640)):
            f0s = r.uniform(lo, hi, cnt)
            def e_fn(i):
                on = r.uniform(.0, 1.8)
                off = r.uniform(3.5, 6.0)
                return np.clip((t - on) / .25, 0, 1) * np.clip((off - t) / .7, 0, 1)
            gl = 1 + .10 * np.clip(t / 2.2, 0, 1) - .10 * np.clip((t - 3.6) / 3, 0, 1)
            s = formant(voices(n, f0s, e_fn, r, glide=gl, vib=.03), v)
            out[ch] += s / s.std() * swell * .42
    clp = np.zeros((2, n))
    tmes = lambda: np.sort(r.uniform(.5, 6.0, 260))
    for ch in (0, 1):
        claps(clp[ch], tmes(), 1, .002, r, 1.0)
    clp = clp * np.minimum(1, swell * 1.3)
    out += clp * 1.1
    # Pfiffe
    for k in range(5):
        d = r.uniform(.35, .7)
        m = secs(d)
        f = r.uniform(1800, 2900)
        g = 1 + .12 * np.sin(np.pi * tv(m) / d)
        w = np.sin(2 * np.pi * np.cumsum(f * g) / SR) * np.sin(np.pi * tv(m) / d)
        pan = r.uniform(.15, .85)
        add_circ(out, secs(r.uniform(.8, 4.2)), np.vstack((w * (1 - pan), w * pan)) * .35)
    h = [impulse_response(2.4, seed=23), impulse_response(2.4, seed=24)]
    wet = np.vstack((convolve(out[0], h[0])[:n], convolve(out[1], h[1])[:n]))
    y = out * .55 + wet * 2.6
    y = spec(y, hp(70))
    return fade(y[:, :secs(T)], .01, .9)


def crowd_ooh():
    T = 2.0
    n = secs(T + 1.0)
    r = rnd(303)
    t = tv(n)
    env = np.interp(t, [0, .12, .4, .9, 1.5, 2.0, 3.0], [0, .45, 1.0, .9, .4, .08, 0])
    gl = np.interp(t, [0, .35, .8, 2.0, 3.0], [.93, 1.07, 1.0, .82, .78])
    out = np.zeros((2, n))
    for ch in (0, 1):
        for v, cnt, lo, hi in (("o", 40, 120, 210), ("u", 30, 170, 300), ("o", 18, 240, 400)):
            f0s = r.uniform(lo, hi, cnt)
            def e_fn(i):
                d = r.uniform(0, .18)
                return np.clip((t - d) / .1, 0, 1)
            s = formant(voices(n, f0s, e_fn, r, glide=gl, vib=.02), v)
            out[ch] += s / s.std() * .55
        out[ch] += spec(noise(n, r=r), band(600, .9)) * .012 * 0 + spec(noise(n, r=r), band(520, .8)) / 28
    out *= env
    h = [impulse_response(2.2, seed=25), impulse_response(2.2, seed=26)]
    wet = np.vstack((convolve(out[0], h[0])[:n], convolve(out[1], h[1])[:n]))
    y = spec(out * .6 + wet * 2.4, hp(80))
    return fade(y[:, :secs(T)], .005, .35)


def crowd_chant():
    bpm = 112
    beat = 60 / bpm
    bars = 8
    n = int(round(beat * 4 * bars * SR))
    T = n / SR
    r = rnd(404)
    out = np.zeros((2, n))
    # Muster je 2 Takte: Klatscher auf 1,2 | 1,2,3-und, Gesang "oh-oh oh-oh-oh" darüber
    clap_beats = [0, 1, 2, 3, 4, 5, 6, 6.5, 7]
    sung = [(0, 1.8, 196.0, "o"), (2, .9, 196.0, "o"), (3, .9, 220.0, "o"), (4, 1.7, 246.9, "a"), (6, .45, 220.0, "o"), (6.5, .45, 220.0, "o"), (7, .9, 196.0, "o")]
    for rep in range(bars // 2):
        off = rep * 8 * beat
        for ch in (0, 1):
            claps(out[ch], [off + b * beat for b in clap_beats], 70, .016, r, .9)
        high = rep % 2 == 1
        for b, ln, f, v in sung:
            d = ln * beat
            m = secs(d + .25)
            tt = tv(m)
            e = np.clip(tt / .05, 0, 1) * np.clip((d + .2 - tt) / .2, 0, 1) ** 1.5 * (1 - .25 * tt / (d + .25))
            for ch in (0, 1):
                f0s = np.concatenate((f * (1 + r.normal(0, .014, 34)), 2 * f * (1 + r.normal(0, .014, 14))))
                if high:
                    f0s = np.concatenate((f0s, f * 1.5 * (1 + r.normal(0, .014, 12))))
                def e_fn(i):
                    return np.clip((tt - r.uniform(0, .05)) / .05, 0, 1)
                s = formant(voices(m, f0s, e_fn, r, vib=.018), v)
                s = s / s.std() * e * .45
                add_circ(out[ch], off + 0 + b * beat * SR if False else int((off + b * beat) * SR), s)
    # Gemurmel darunter (zirkulär, passend auf Länge)
    r2 = rnd(405)
    bed = np.zeros((2, n))
    for ch in (0, 1):
        for b, a in ((420, 1.0), (900, .8), (1900, .35)):
            x = spec(noise(n, r=r2), band(b, .55), pad=False)
            bed[ch] += a * x / x.std()
    out += bed * .10
    h = [impulse_response(2.3, seed=27), impulse_response(2.3, seed=28)]
    wet = np.vstack((convolve_circ(out[0], h[0]), convolve_circ(out[1], h[1])))
    return spec(out * .55 + wet * 2.6, hp(70), pad=False)


if __name__ == "__main__":
    a = crowd_loop()
    c = crowd_chant()
    # Loops: Lautheit stimmig – über RMS statt Spitze angleichen (Murmeln leiser als Gesang)
    def lvl(x, db):
        x = x - x.mean(axis=-1, keepdims=True)
        rms = np.sqrt(np.mean(x ** 2))
        x = x * 10 ** (db / 20) / rms
        return softclip(x, 1.0)
    A = lvl(a, -20.0)
    C = lvl(c, -17.0)
    pa, pc = 20 * np.log10(np.abs(A).max()), 20 * np.log10(np.abs(C).max())
    save("crowd_loop", A, peak_db=min(-1.0, pa))
    save("crowd_chant_loop", C, peak_db=min(-1.0, pc))
    save("crowd_cheer", crowd_cheer())
    save("crowd_ooh", crowd_ooh())
