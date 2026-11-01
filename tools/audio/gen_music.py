#!/usr/bin/env python3
"""menu_music_loop: 130 BPM, a-Moll, 36 Takte, nahtlos (alles zirkulär in den Puffer gemischt,
auch Nachhall und Delay). Stems: Drums, Bass, Pad, Arp, Lead, Power-Akkorde."""
from synth import *

BPM = 130
SPB = int(round(SR * 60 / BPM))     # Samples pro Viertel
BARS = 36
N = BARS * 4 * SPB
r = rnd(2027)


def mtof(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def pos(bar, beat=0.0):
    return int(round((bar * 4 + beat) * SPB))


CACHE = {}


def saw_add(f, n, cut_env, detune=(0.0,), seed=0):
    """Bandbegrenzter Sägezahn additiv; cut_env: Grenzfrequenz über Zeit (Hz)."""
    t = tv(n)
    y = np.zeros(n)
    for dt in detune:
        ff = f * 2 ** (dt / 1200)
        hmax = int(min(14000, np.max(cut_env) * 3) / ff)
        for h in range(1, max(2, hmax + 1)):
            g = 1 / np.sqrt(1 + (h * ff / cut_env) ** 4)
            if np.max(g) < .004:
                continue
            y += g * np.sin(2 * np.pi * h * ff * t + (h * (seed + dt)) % 6.28) / h
    return y / len(detune) ** .5


# ------------------------------------------------- Drums
def kick():
    n = secs(.38)
    t = tv(n)
    f = 46 + 120 * np.exp(-t / .028) + 500 * np.exp(-t / .003)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / .13)
    c = spec(noise(n, 5), band(3500, 1)) * np.exp(-t / .002) * .4
    return softclip((x + c) * 1.25, 1.4)


def snare():
    n = secs(.3)
    t = tv(n)
    b = (np.sin(2 * np.pi * 186 * t) + .6 * np.sin(2 * np.pi * 330 * t)) * np.exp(-t / .05)
    nz = spec(noise(n, 6), bandpass(1400, 9500, 1)) * np.exp(-t / .085)
    return softclip(b * .55 + nz / nz.std() * .34, 1.2)


def clap():
    n = secs(.22)
    t = tv(n)
    e = sum(np.exp(-np.maximum(t - d, 0) / .006) * (t >= d) for d in (0, .011, .023)) + .6 * np.exp(-np.maximum(t - .03, 0) / .08) * (t >= .03)
    x = spec(noise(n, 7), band(1500, .9)) * e
    return x / np.abs(x).max()


def hat(open_=False, seed=8):
    n = secs(.35 if open_ else .07)
    t = tv(n)
    x = spec(noise(n, seed), bandpass(7000, 15000))
    x = x / x.std() * np.exp(-t / (.11 if open_ else .014))
    return x * .5


def crash():
    n = secs(2.4)
    t = tv(n)
    x = spec(noise(n, 9), bandpass(3200, 14000, 1))
    return x / x.std() * np.exp(-t / .8) * .5


def tom(f):
    n = secs(.32)
    t = tv(n)
    ff = f * (1 + .55 * np.exp(-t / .03))
    return np.sin(2 * np.pi * np.cumsum(ff) / SR) * np.exp(-t / .13)


def noise_riser(bars=4):
    n = pos(bars)
    t = tv(n) / (n / SR)
    x = noise(n, 10)
    a = spec(x, band(1800, .6))
    b = spec(x, band(5500, .5))
    y = a * (1 - t) + b * t
    return y / y.std() * t ** 2.4 * .5


# ------------------------------------------------- Melodie
# Akkorde: a-Moll Grundtöne (je 2 Takte)
A, F, C, G, D, E_ = 45, 41, 48, 43, 50, 40
PROG_V = [A, A, F, G]          # Strophe, 4 x 2 Takte = 8 Takte
PROG_C = [F, G, A, A]          # Refrain-Variation
TRIADS = {A: (0, 3, 7), F: (0, 4, 7), C: (0, 4, 7), G: (0, 4, 7), D: (0, 3, 7), E_: (0, 4, 7)}


def section_of(bar):
    """0 A Intro-Groove, 1 B Aufbau, 2 C Lift, 3 D Refrain, 4 Turnaround."""
    if bar < 8: return 0
    if bar < 16: return 1
    if bar < 24: return 2
    if bar < 32: return 3
    return 4


def chord_at(bar):
    s = section_of(bar)
    if s == 4:
        return [D, D, E_, E_][bar - 32]
    return (PROG_C if s in (2, 3) else PROG_V)[(bar // 2) % 4] if s != 3 else [F, G, A, C][(bar // 2) % 4]


def bass_note(m, ln, vel):
    k = (m, ln, vel)
    if k not in CACHE:
        n = int(ln * SPB * 1.05)
        t = tv(n)
        cut = 240 + 1500 * vel * np.exp(-t / .07)
        x = saw_add(mtof(m), n, cut, (-6, 6), 1.3) * .8 + np.sin(2 * np.pi * mtof(m) * t) * .85
        e = np.minimum(1, t / .003) * np.minimum(1, (n / SR - t) / .012)
        CACHE[k] = softclip(x * e * 1.1, 1.3) * vel
    return CACHE[k]


def pluck(m, vel):
    k = ("p", m, vel)
    if k not in CACHE:
        n = secs(.38)
        t = tv(n)
        cut = 900 + 5200 * np.exp(-t / .06)
        x = saw_add(mtof(m), n, cut, (-7, 7), .7)
        x += .5 * np.sign(np.sin(2 * np.pi * mtof(m) * t)) * .15 * np.exp(-t / .1)
        CACHE[k] = x * np.exp(-t / .13) * np.minimum(1, t / .002) * vel
    return CACHE[k]


def pad_chord(root, ln):
    k = ("pad", root, ln)
    if k not in CACHE:
        n = int(ln * SPB)
        t = tv(n)
        ly, ry = np.zeros(n), np.zeros(n)
        notes = [root + 24 + i for i in TRIADS[root]] + [root + 36 + TRIADS[root][1], root + 12]
        for i, m in enumerate(notes):
            c = 900 + 700 * np.sin(np.pi * t / t[-1]) ** 2
            ly += saw_add(mtof(m), n, c, (-11, 3, 13), i * .9 + .2)
            ry += saw_add(mtof(m), n, c, (-13, -4, 10), i * .7 + 1.1)
        e = np.minimum(1, t / .22) * np.minimum(1, (t[-1] - t) / .3 + .02)
        CACHE[k] = np.vstack((ly * e, ry * e)) * .32
    return CACHE[k]


def lead_note(m, ln, vel, glide_from=None):
    k = ("l", m, ln, vel, glide_from)
    if k not in CACHE:
        n = int(ln * SPB * 1.02) + secs(.09)
        t = tv(n)
        f0 = mtof(m)
        f = np.full(n, f0)
        if glide_from is not None:
            f = mtof(m) * 2 ** ((glide_from - m) / 12 * np.exp(-t / .025))
        vib = 1 + .0055 * np.sin(2 * np.pi * 5.6 * t) * np.clip((t - .14) / .1, 0, 1)
        f = f * vib
        y = np.zeros(n)
        for dt in (-9, 0, 9):
            ph = np.cumsum(f * 2 ** (dt / 1200)) / SR + .13 * dt
            for h in range(1, int(9000 / f0) + 1):
                g = 1 / np.sqrt(1 + (h * f0 / (2600 + 1500 * vel)) ** 4) / h
                y += g * np.sin(2 * np.pi * h * ph)
        d = ln * 60 / BPM
        e = np.minimum(1, t / .007) * np.clip((d + .08 - t) / .08, 0, 1) * (.8 + .2 * np.exp(-t / .1))
        CACHE[k] = y * e * vel / 1.7
    return CACHE[k]


def power(root, ln):
    k = ("pw", root, ln)
    if k not in CACHE:
        n = int(ln * SPB)
        t = tv(n)
        y = sum(saw_add(mtof(root + o), n, np.full(n, 3200.0), (-8, 8), o * .3 + .4) for o in (12, 19, 24))
        e = np.minimum(1, t / .003) * np.minimum(1, (t[-1] - t) / .02) * (.72 + .28 * np.exp(-t / .1))
        x = softclip(y * 1.8, 2.2)
        CACHE[k] = spec(x, lambda f: bandpass(130, 4500)(f) * (1 + .7 * gauss_band(f, 1300, .6))) * e
    return CACHE[k]


# Hook in Sechzehntel-nahen Vierteln: (Taktoffset in Vierteln, Länge, MIDI)
HOOK = [(0, 1.5, 76), (1.5, .5, 74), (2, 1, 72), (3, 1, 74),
        (4, 1.5, 76), (5.5, .5, 79), (6, 2, 81),
        (8, 1.5, 79), (9.5, .5, 77), (10, 1, 76), (11, 1, 74),
        (12, 1.5, 76), (13.5, .5, 72), (14, 2, 69)]
HOOK_V = [(0, .75, 69), (.75, .75, 72), (1.5, 1.0, 76), (2.5, 1.5, 74), (4, .75, 72), (4.75, .75, 74), (5.5, 2.5, 76),
          (8, .75, 69), (8.75, .75, 72), (9.5, 1.0, 76), (10.5, 1.5, 79), (12, 1, 77), (13, 1, 76), (14, 2, 74)]

stems = {k: np.zeros((2, N)) for k in ("kick", "snare", "hats", "fx", "bass", "pad", "arp", "lead", "power")}


def put(st, start, x, pan=0.0, g=1.0):
    if x.ndim == 1:
        l, rr_ = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        x = np.vstack((x * l, x * rr_)) * 1.41
    add_circ(stems[st], start, x * g)


K, S, CL, HC, HO, CR = kick(), snare(), clap(), hat(), hat(True), crash()
for bar in range(BARS):
    sec = section_of(bar)
    root = chord_at(bar)
    # ---- Drums
    four = sec != 2 or bar >= 20
    for b in range(4):
        if four or b in (0, 2.5):
            put("kick", pos(bar, b), K, 0, 1.0)
    if sec in (1, 3, 4) and bar % 2 == 1:
        put("kick", pos(bar, 3.5), K, 0, .7)
    if sec != 2 or bar >= 22:
        for b in (1, 3):
            put("snare", pos(bar, b), S, 0, .85)
            if sec >= 3:
                put("snare", pos(bar, b), CL, 0, .5)
    for i in range(16):
        beat = i / 4
        accent = (1.0 if i % 4 == 2 else .72 if i % 2 == 0 else .42)
        if sec == 0 and i % 2:
            continue
        if sec == 2 and bar < 20 and i % 2:
            continue
        put("hats", pos(bar, beat), HC, .22 * (1 if i % 2 else -1), accent * .62)
    if sec >= 1:
        for b in (.5, 1.5, 2.5, 3.5):
            put("hats", pos(bar, b), HO, -.15, .25)
    # Crashes an Abschnittsanfängen
    if bar in (0, 8, 16, 24, 28, 32):
        put("fx", pos(bar), CR, .2, .75)
    # ---- Bass: Achtel mit Oktavsprung
    for i in range(8):
        m = root - 12 + (12 if i in (3, 6) else 0) + 12
        if sec == 2 and bar < 20 and i % 4:
            continue
        put("bass", pos(bar, i / 2), bass_note(m - 12, .46 if sec != 2 else .9, 1.0 if i % 4 == 0 else .82))
    # ---- Pad je 2 Takte
    if bar % 2 == 0 and sec >= 1:
        put("pad", pos(bar), pad_chord(root, 8 if sec != 4 else 4))
    if sec == 4 and bar % 2 == 1:
        pass
    # ---- Arpeggio
    if sec in (0, 1, 2, 3):
        tri = TRIADS[root]
        patt = [0, 2, 1, 2, 12, 2, 1, 2]
        for i in range(16):
            p = patt[i % 8]
            m = root + 36 + (12 if p == 12 else tri[p])
            if sec == 0 and bar < 4 and i % 2:
                continue
            put("arp", pos(bar, i / 4), pluck(m, 1.0 if i % 4 == 0 else .7), .35 if i % 2 else -.35, .55)
    # ---- Power-Akkorde im Refrain
    if sec == 3 or sec == 4:
        for b, ln in ((0, .75), (.75, .75), (1.5, 1.0), (2.5, 1.5)):
            put("power", pos(bar, b), power(root, ln), -.4)
            put("power", pos(bar, b), power(root, ln), .4)
# Lead: Aufbau (8..15) Variante, Lift (16..23) Variante eine Oktave höher dünn, Refrain Hook doppelt
for start, phrase, gain, oct_ in ((8, HOOK_V, .55, 0), (16, HOOK_V, .4, 12), (24, HOOK, 1.0, 0), (28, HOOK, 1.0, 0)):
    prev = None
    for b, ln, m in phrase:
        mm = m + oct_
        put("lead", pos(start, b), lead_note(mm, ln, 1.0, prev), 0, gain)
        if start >= 24:
            put("lead", pos(start, b), lead_note(mm + 12, ln, .8, None), .18, gain * .38)
            put("lead", pos(start, b), lead_note(mm - 5 if m % 2 else mm - 12, ln, .8, None), -.18, gain * .3)
        prev = mm
# Turnaround-Fill
for i, f in enumerate((220, 196, 165, 146, 130, 110, 98, 82)):
    put("fx", pos(35, 2 + i * .25), tom(f), -.4 + i * .12, .55)
put("fx", pos(20), noise_riser(4), 0, .34)
put("fx", pos(34), noise_riser(2), 0, .3)


def delay(x, beats, fb, rep=4):
    y = np.zeros_like(x)
    d = int(beats * SPB)
    for i in range(1, rep + 1):
        y += np.roll(x[::(-1 if False else 1)], d * i, axis=-1) * fb ** i
    return y


# Sidechain-Pumpen von der Kick (zirkulär)
duck = np.ones(N)
tp = tv(N)
beat_ph = (np.arange(N) % SPB) / SPB
pt = beat_ph * SPB / SR
sc = 1 - .55 * np.exp(-pt / .085) * (1 - np.exp(-pt / .0035))   # 3,5 ms Anstieg, sonst Knackser auf jedem Schlag
for st, amt in (("pad", 1.0), ("bass", .55), ("arp", .4), ("power", .35)):
    stems[st] *= 1 - amt * (1 - sc)

print("Stems gemischt", flush=True)
stems["bass"] = spec(stems["bass"], hp(32), pad=False)
stems["pad"] = spec(stems["pad"], hp(180), pad=False)
stems["arp"] = spec(stems["arp"], hp(260), pad=False)
stems["arp"] = stems["arp"] + delay(stems["arp"], .75, .34)[::-1, :] * .8    # Delay kreuzt L/R
stems["lead"] = spec(stems["lead"], hp(240), pad=False)
stems["lead"] = stems["lead"] + delay(stems["lead"], .75, .3)[::-1, :] * .6
stems["hats"] = spec(stems["hats"], hp(5000), pad=False)

GAIN = dict(kick=.66, snare=.95, hats=.60, fx=.5, bass=.25, pad=.28, arp=.48, lead=.42, power=.16)
mix = sum(stems[k] * g for k, g in GAIN.items())
send = sum(stems[k] * GAIN[k] * s for k, s in dict(snare=.25, pad=.4, arp=.3, lead=.5, power=.15, fx=.3).items())
h = [impulse_response(1.5, seed=31, lo=250, hi=7000, early=False), impulse_response(1.5, seed=32, lo=250, hi=7000, early=False)]
wet = np.vstack((convolve_circ(send[0], h[0]), convolve_circ(send[1], h[1])))
master = mix + wet * .9
# Mastering: dezente Höhen/Tiefen-Kurve, Soft-Limiter
master = spec(master, lambda f: hp(28, 2)(f) * (1 + .18 * gauss_band(f, 70, .6) + .16 * gauss_band(f, 9000, 1.0)), pad=False)
master = master / np.abs(master).max() * 1.2
master = softclip(master, .9)
for k in stems:
    print(k, "rms dB", round(20 * np.log10(np.sqrt(np.mean((stems[k] * GAIN[k]) ** 2)) + 1e-9), 1))
save("menu_music_loop", master, q=7)
