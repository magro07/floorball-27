#!/usr/bin/env python3
"""Spielgeräusche: Tabelle KLAENGE unten nimmt neue Klänge auf (Name, Anzahl, Funktion, Pegel).

Alles trocken: den Hall legt das Spiel über Busse darüber. Kurze Klänge als WAV ohne Datenreduktion,
denn Vorbis verschmiert den Anschlag. Aufruf: tools/audio/gen_sfx.py [name ...]
"""
import sys, wave as _wave
from ball import *

MAT = os.path.join(HERE, "material")
META = json.load(open(os.path.join(MAT, "material.json")))
HART = [m["datei"] for m in META if "hart" in m["datei"]]
WEICH = [m["datei"] for m in META if "weich" in m["datei"]]
_cache = {}


def lies(name):
    if name not in _cache:
        with _wave.open(os.path.join(MAT, name)) as w:
            d = np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(np.float64) / 32767
        _cache[name] = d
    return _cache[name]


def pegel(x, n=.012):
    """Effektivwert der ersten 12 ms ab dem Anschlag."""
    o = anfang(x)
    return np.sqrt(np.mean(x[o:o + secs(n)] ** 2)) + 1e-12


def pad(x, n):
    return np.concatenate((x, np.zeros(max(0, n - x.size))))[:n]


def setze(y, x, t):
    i = secs(t)
    k = min(x.size, y.size - i)
    y[i:i + k] += x[:k]
    return y


def echt(r, liste, tilt=0.0):
    """Echter Schlag aus den CC0-Aufnahmen, Anschlag auf Abtastwert 5."""
    x = lies(liste[r.integers(len(liste))]).copy()
    o = anfang(x)
    x = x[max(0, o - 5):]
    if tilt:
        x = spec(x, lambda f: 10 ** (tilt * np.log2(np.maximum(f, 60.0) / 2000) / 20))
    return x / pegel(x)


def stockschlag(v, seed, mix=.62, liste=None, **kw):
    """Schaufel trifft Ball: Modell und echter Anschlag gemeinsam.

    mix ist der Leistungsanteil der Aufnahme. Das Modell liefert Stärke, Länge und Vielfalt,
    die Aufnahme die Feinstruktur des Anschlags, die keine Modenliste trifft.
    """
    r = rnd(seed + 77)
    m = schlag(v, seed, **kw)
    g = pegel(m)
    # Lautstärke und Helligkeit der Aufnahme folgen der Stärke wie beim Modell
    p_db = 20 * np.log10(stoss(max(v, .3))[2] / stoss(V_REF)[2])
    liste = liste or (HART if v >= 11 else WEICH + HART)
    e = echt(r, liste, tilt=.3 * p_db / 3.5 + kw.get("tilt", 0.0) or 0.0) * g
    n = m.size
    return m * np.sqrt(1 - mix) + pad(e, n) * np.sqrt(mix)


def luftzug(n, r, t0, breite, lo=500, hi=4200):
    t = tv(n)
    return spec(noise(n, r=r), bandpass(lo, hi)) * np.exp(-((t - t0) / breite) ** 2)


# ------------------------------------------------- Schaufel gegen Ball
def pass_leicht(s):
    r = rnd(s)
    return stockschlag(r.uniform(6.0, 10.0), s)


def pass_hart(s):
    r = rnd(s)
    return stockschlag(r.uniform(13.0, 19.0), s)


def annahme(s):
    # Schaufel gibt nach: längerer Kontakt, weniger Höhen, Ball liegt danach am Stock
    r = rnd(s)
    x = stockschlag(r.uniform(3.5, 7.0), s, mix=.4, liste=WEICH, tilt=-2.2, kugel=.8, breite=1.8, k_serie=6e4)
    return x + spec(x, lp(900)) * .25


def dribbel(s):
    r = rnd(s)
    v = r.uniform(1.4, 3.2)
    x = stockschlag(v, s, mix=.5, liste=WEICH, tilt=r.uniform(-1.2, .2), spaet=.5)
    n = secs(.09)
    return fade(x[:n], 0, .03)


def dehne(x, k):
    """Wiedergabe mit Faktor k: wie Pitch, nur vor dem Mischen."""
    i = np.arange(0, x.size - 1, k)
    return np.interp(i, np.arange(x.size), x)


def zug_kern(s):
    """Zug-Schuss nach Aufnahme 418535: kein harter Anfangsklick, das Wischen wächst bis zum Lösen des Balls."""
    r = rnd(s)
    n = secs(.42)
    t = tv(n)
    z = dehne(lies("zug.wav"), r.uniform(.9, 1.14))
    p0 = int(np.argmax(np.convolve(z ** 2, np.ones(400) / 400, "same")))
    t0 = .2
    y = np.zeros(n)
    i0 = secs(t0) - p0
    if i0 >= 0:
        k = min(z.size, n - i0)
        y[i0:i0 + k] += z[:k]
    else:
        k = min(z.size + i0, n)
        y[:k] += z[-i0:-i0 + k]
    y = y / np.abs(y).max()
    wisch_ = spec(noise(n, r=r), band(r.uniform(3200, 4800), .8)) * np.clip((t - t0 + .09) / .09, 0, 1) ** 2 * (t < t0 + .012)
    return y + wisch_ / np.abs(wisch_).max() * .3, t0, r


def schuss_handgelenk(s, tilt=-.6):
    # Beginnt 12 ms vor dem Lösen: Das Spiel startet den Klang beim Abschuss, das Wischen läuft schon.
    y, t0, r = zug_kern(s)
    h = stockschlag(r.uniform(12.0, 18.0), s, mix=.5, k_serie=9e4, breite=1.5, tilt=r.normal(tilt, .7), dauer=.2)
    h = h / pegel(h) * .085
    setze(y, h, t0 + .012)
    return fade(y[secs(t0 - .012):], .004, .06)


def schuss_rueckhand(s):
    return schuss_handgelenk(s, -2.0)


def wisch(s, lang=.115):
    """Anlauf des Handgelenkschusses bis zum Lösen, läuft in den Schuss hinein."""
    y, t0, _ = zug_kern(s)
    return fade(y[secs(t0 - lang):secs(t0 + .03)], .004, .03)


def wisch_lang(s):
    return wisch(s, .19)


def schuss_schlag(s):
    # Zuerst die Schaufel auf den Hallenboden, direkt danach der Ball. Tiefer Stoß und trockener Klick
    # wie in Aufnahme 418536, nur mit hörbarem Abstand von 14 bis 24 ms: So gibt es die Referenz vor.
    r = rnd(s)
    n = secs(.3)
    dv = r.uniform(.014, .024)
    h = stockschlag(r.uniform(27.0, 35.0), s, mix=.6, tilt=r.normal(1.0, .7), dauer=.26)
    pg = pegel(h)
    y = np.zeros(n)
    y = setze(y, stock_boden_kern(r, 1.0) * 3.0 * pg, .001)
    y = setze(y, h, .001 + dv)
    return fade(y, .0003, .06)


def direktschuss(s):
    # Ball kommt an, kein Anlauf: reiner harter Klack, leichter Bodenkontakt
    r = rnd(s)
    h = stockschlag(r.uniform(20.0, 28.0), s, mix=.65, tilt=r.normal(.6, .6), dauer=.24)
    y = setze(np.zeros(h.size), stock_boden_kern(r, .8) * .9 * pegel(h), .001)
    return fade(y + h, .0003, .06)


def ausholen(s):
    r = rnd(s)
    n = secs(.3)
    y = luftzug(n, r, .24, .05, 300, 2600)
    return fade(y / np.abs(y).max(), .004, .03)


# ------------------------------------------------- Moves
def zorro_heben(s):
    # Schaufel fährt unter den Ball: kurzes Schaben am Boden, Ball kippt, rastet mit zwei Klacks ein
    r = rnd(s)
    n = secs(.26)
    t = tv(n)
    sch = spec(noise(n, r=r), bandpass(900, 6000, 1)) * np.exp(-((t - .05) / .03) ** 2)
    y = sch / np.abs(sch).max() * .25
    for z, g in ((.085, 1.0), (.13 + r.uniform(0, .03), .6)):
        k = schlag(r.uniform(1.5, 2.6), s + int(z * 1000), .1, schaufel=1.4, kugel=.8, spaet=.3)
        y = setze(y, k / pegel(k) * .16 * g, z)
    return fade(y, .003, .04)


def zorro_klack(s):
    # Ball im Haken der Schaufel: wackelt beim Tragen, klappert fein gegen den Kunststoff
    r = rnd(s)
    x = schlag(r.uniform(.8, 1.8), s, .08, schaufel=1.5, kugel=.7, spaet=.25, tilt=r.uniform(-.5, .8), tief=620.0)
    return fade(x, .0002, .025)


def zorro_schuss(s):
    # Abschluss aus der Hand: Peitschen durch die Luft, Ball löst sich mit leichtem Klack, kein Boden
    r = rnd(s)
    n = secs(.3)
    y = luftzug(n, r, .03, .03, 500, 3800)
    y = y / np.abs(y).max() * .3
    h = schlag(r.uniform(7.0, 11.0), s, .2, schaufel=1.2, kugel=.9, spaet=.4)
    return fade(setze(y, h / pegel(h) * .12, .05), .002, .05)


def finte(s):
    # Schussfinte: Schaufel setzt auf und bricht ab
    r = rnd(s)
    x = stock_boden_kern(r, .6)[:secs(.12)]
    return fade(x * .6, .0002, .04)


def schritt(s):
    # Hallenschuh: weicher Gummiauftritt, fast nur Tiefton
    r = rnd(s)
    n = secs(.11)
    k = r.uniform(.85, 1.15)
    x = modal_ir(n, [(92 * k, 1.0, .016), (165 * k, .7, .011), (310 * k, .35, .006)], r, .08, .2)
    x = x + spec(noise(n, r=r) * np.exp(-tv(n) / .006), bandpass(500, 3000)) * .12
    return fade(x, .001, .03)


def stock_boden_kern(r, st):
    """Schaufel auf Hallenboden: Tiefton aus Boden und Stock, mittlerer Anteil aus der Schaufel."""
    n = secs(.2)
    k = r.uniform(.92, 1.08)
    tief = modal_ir(n, [(112 * k, 1.0, .018), (168 * k, 1.1, .016), (236 * k, .8, .013), (345 * k, .5, .01), (480 * k, .35, .008)], r, .03, .2)
    mitte = modal_ir(n, [(f, .3, ta / 1000) for f, ta in SCHAUFEL[4:14]], r, .01, .3)
    klick = spec(noise(n, r=r) * np.exp(-tv(n) / .0007), bandpass(900, 9000, 1)) * .9
    x = tief + mitte * st + klick * st
    return x / np.abs(x).max()


def stock_boden(s):
    r = rnd(s)
    return fade(stock_boden_kern(r, r.uniform(.6, 1.0))[:secs(.16)] * r.uniform(.5, .8), .0002, .04)


# ------------------------------------------------- Ball gegen Boden, Bande, Tor
# Gemessen an Aufnahme 418559: Spitzen bei 125, 211, 313, 418, 508, 606, 716, 1119 Hz
BODEN = [(125, 1.0, .014), (211, .8, .012), (313, 1.25, .012), (418, .9, .010), (508, .85, .009), (606, .65, .008), (716, .7, .007), (1119, .35, .005)]


def boden_kern(v, s):
    r = rnd(s)
    n = secs(.16)
    k = r.uniform(.95, 1.05)
    st = np.clip(v / 8, .1, 1.2)
    f, tau, _, _ = stoss(v, 1.5e5)
    d = falte(modal_ir(n, [(a * k, b, c) for a, b, c in BODEN], r, .025, .25), f)[:n]
    return d / np.abs(d).max(), r


def boden(s, v=None):
    r0 = rnd(s + 5)
    v = v or r0.uniform(2.5, 8.0)
    d, r = boden_kern(v, s)
    b = schlag(v, s, .16, schaufel=0.0, kugel=1.0, tilt=r.normal(-1.0, .8), spaet=.4)
    b = b / (pegel(b) + 1e-9) * .16
    x = d * .55 + pad(b, d.size) * np.clip(v / 6, .4, 1.3)
    return fade(x, .0002, .05)


def platten_moden(k, r, h=.008, fmax=1300.0):
    """Bandenelement 2 × 0,5 m aus HDPE. Abstrahlung: unter 150 Hz Kurzschluss, darüber Glocke um 400 Hz."""
    ms = []
    for f, m_, n_, tau in platte_moden(2.0, .5, h, E_PE, RHO_PE, NU_PE, .1, fmax):
        f *= k
        if f < 55:
            continue
        # Lage des Treffers entlang der Platte, Höhe nahe der Oberkante
        x0, y0 = r.uniform(.15, .85), r.uniform(.15, .55)
        form = np.sin(np.pi * m_ * x0) * np.sin(np.pi * n_ * y0)
        a = abs(form) * (f / 400) ** .5 / (1 + (f / 500) ** 2) / (1 + (120 / f) ** 2)
        if a > .02:
            ms.append((f, a, tau))
    return ms


def bande(s, stark=None):
    r = rnd(s)
    st = stark if stark is not None else r.uniform(.3, 1.0)
    n = secs(.46)
    k = r.uniform(.92, 1.08)
    v = 4 + 22 * st
    f, tau, _, _ = stoss(v, 2.2e5)
    p = falte(modal_ir(n, platten_moden(k, r), r, .012, .25), f)[:n]
    p /= np.abs(p).max()
    # Klappern der Verbinder und Rücksprung der Platte auf dem Fuß
    kl = np.zeros(n)
    for i in range(r.integers(2, 5)):
        z = secs(r.uniform(.006, .05))
        m = secs(.012)
        c = spec(noise(m, r=r) * np.exp(-tv(m) / .0016), bandpass(600, 3200))
        kl[z:z + m] += c * r.uniform(.3, 1.0)
    kl /= np.abs(kl).max() + 1e-9
    b = schlag(v, s, .2, schaufel=0.0, kugel=1.0, tilt=-1.8 + 1.2 * st, spaet=.4, k_serie=2.2e5)
    b = pad(b / (pegel(b) + 1e-9) * .10, n)
    x = p * (.45 + .55 * st) + kl * .10 * st + b * (.5 + .6 * st)
    return fade(x, .0002, .08) * (.55 + .45 * st)


def bande_hart(s):
    return bande(s, rnd(s).uniform(.72, 1.0))


def bande_weich(s):
    return bande(s, rnd(s).uniform(.2, .5))


def rohr(s, laenge, st=None):
    """Torrahmen aus Stahlrohr, 50 mm: Biege- und Ovalmoden, lackiert und vom Netz bedämpft."""
    r = rnd(s)
    st = st if st is not None else r.uniform(.5, 1.0)
    bieg, oval = rohr_moden(laenge, .05, .002)
    # t60 in s je Frequenz: tiefe Moden gehen in den Rahmen, hohe in die Lackschicht
    ms = []
    for f in bieg + oval:
        f *= r.uniform(.985, 1.015)
        t60 = float(np.interp(f, [200, 700, 2000, 4500, 7000], [.16, .32, .55, .36, .2])) * r.uniform(.85, 1.15)
        a = (f / 1500) ** .7 / (1 + (f / 3200) ** 2)
        ms.append((f, a * r.uniform(.5, 1.3), t60 / 6.91))
        ms.append((f * 1.0035, a * r.uniform(.2, .6), t60 / 6.91))      # Doppelmode, leichte Schwebung
    n = secs(.95)
    v = 10 + 18 * st
    f_, tau, _, _ = stoss(v)
    lo_ = [m for m in ms if m[0] < GRENZE]
    hi_ = [m for m in ms if m[0] >= GRENZE]
    x = falte(modal_ir(n, lo_, r, .0, .15), f_)[:n] * .5 + falte(modal_ir(n, hi_, r, .0, .15), flanke(tau))[:n]
    x = x / np.abs(x).max() * .42
    b = schlag(v, s, .2, schaufel=0.0, tilt=r.normal(.3, .6), spaet=.25)
    b = pad(b / (pegel(b) + 1e-9) * .16, n)
    return fade(x * (.55 + .45 * st) + b, .0001, .25)


def pfosten(s):
    return rohr(s, 1.15)


def latte(s):
    return rohr(s, 1.6)


def netz(s):
    r = rnd(s)
    n = secs(.75)
    t = tv(n)
    # Leinen spannen sich, dann läuft die Bewegung durch das Netz und klingt raschelnd aus
    hub = np.clip(t / .05, 0, 1) * np.exp(-t / .16)
    mod = 1 + .6 * np.sin(2 * np.pi * r.uniform(18, 26) * t + r.uniform(0, 6))
    x = spec(noise(n, r=r), bandpass(380, 4200, 1)) * hub * mod
    x = x / np.abs(x).max()
    w = schlag(r.uniform(7, 14), s, .2, schaufel=0.0, tilt=-3.0, kugel=.5, spaet=.2)
    w = pad(w / (pegel(w) + 1e-9) * .12, n)
    tief = spec(noise(n, r=r) * np.exp(-t / .04), bandpass(110, 380))
    tief = tief / np.abs(tief).max()
    ra = modal_ir(n, [(f * r.uniform(.97, 1.03), .15, .05) for f in (780, 1180, 1660, 2430)], r, .01, .3)
    return fade(x * .5 + w + tief * .3 + ra * .22, .001, .2)


def parade(s):
    # Weste und Hose des Torwarts: Schaum nimmt die Höhen, es bleibt ein kurzer dumpfer Schlag
    r = rnd(s)
    n = secs(.3)
    t = tv(n)
    k = r.uniform(.9, 1.1)
    thud = modal_ir(n, [(135 * k, 1.0, .03), (215 * k, .9, .022), (320 * k, .6, .014), (520 * k, .3, .009)], r, .03, .2)
    thud /= np.abs(thud).max()
    v = r.uniform(12, 26)
    b = schlag(v, s, .2, schaufel=0.0, tilt=-3.6, kugel=.8, spaet=.2, breite=1.6, k_serie=5e4)
    b = pad(b / (pegel(b) + 1e-9) * .13, n)
    st = spec(noise(n, r=r), bandpass(800, 5200, 1)) * np.exp(-((t - .03) / .03) ** 2)
    st = st / np.abs(st).max()
    return fade(thud * .8 + b + st * .05, .0002, .08)


def fangen(s):
    r = rnd(s)
    n = secs(.32)
    t = tv(n)
    patsch = spec(noise(n, r=r) * np.exp(-t / .006), bandpass(320, 3000, 1))
    patsch /= np.abs(patsch).max()
    tief = modal_ir(n, [(180, 1.0, .018), (270, .7, .014), (430, .4, .01)], r, .05, .2)
    tief /= np.abs(tief).max()
    b = schlag(r.uniform(9, 18), s, .2, schaufel=0.0, tilt=-4.2, kugel=.7, spaet=.2, breite=1.8, k_serie=4e4)
    b = pad(b / (pegel(b) + 1e-9) * .1, n)
    ri = spec(noise(n, r=r), bandpass(900, 5200, 1)) * np.exp(-((t - .09) / .05) ** 2)
    ri = ri / np.abs(ri).max()
    return fade(patsch * .5 + tief * .55 + b + ri * .05, .0002, .08)


def stock_stock(s):
    # Schaft aus Kohlefaser, 23 mm, gegen Schaft oder Schaufel: trockenes hohles Klacken
    r = rnd(s)
    n = secs(.24)
    bieg, oval = rohr_moden(1.0, .023, .0016, c=6000.0, anzahl=8)
    ms = []
    for f in bieg[1:] + oval[:1]:
        f *= r.uniform(.97, 1.03)
        t60 = float(np.interp(f, [400, 1500, 4000, 7000], [.09, .07, .05, .03]))
        ms.append((f, (f / 1600) ** .4 / (1 + (f / 5000) ** 2), t60 / 6.91))
    a = modal_ir(n, ms, r, .0, .35)
    b = modal_ir(n, [(fr, .5, ta / 1000) for fr, ta in SCHAUFEL[6:16]], r, .01, .3)
    a /= np.abs(a).max()
    b /= np.abs(b).max()
    k = spec(noise(n, r=r) * np.exp(-tv(n) / .0006), bandpass(1200, 12000, 1))
    k /= np.abs(k).max()
    y = a * .7 + b * r.uniform(.2, .7) + k * .75
    if r.random() < .55:                     # zweiter Kontakt beim Abrutschen
        setze(y, (a * .35 + k * .3)[:secs(.1)], r.uniform(.03, .08))
    return fade(y, .0001, .07)


# ------------------------------------------------- Rollen
def rollen_loop():
    """Rollender Lochball bei 8 m/s: Lochränder tasten den Boden ab.

    Um 7 Löcher je Umdrehung auf der Laufbahn, also 31 Hz je m/s. Das Spiel zieht die Tonhöhe mit
    der Geschwindigkeit. Zirkulär, damit der Loop nahtlos läuft.
    """
    r = rnd(4242)
    T = 2.4
    n = secs(T)
    y = np.zeros(n)
    v = 8.0
    rev = 2 * np.pi * BALL_R / v
    moden = [(helmholtz() * 1.04, 1.0, .0035), (1500, .5, .002), (640, .8, .004), (410, .9, .005), (300, .6, .006), (3400, .35, .0012)]
    t = 0.0
    bahn = r.uniform(0, 1, 9)
    while t < T - .004:
        for i, b in enumerate(bahn):
            z = t + (i + .25 * b) * rev / bahn.size
            m = secs(.014)
            c = modal_ir(m, moden, r, .03, .4) * r.uniform(.35, 1.0)
            add_circ(y, secs(z), c)
        t += rev
        if r.random() < .25:        # Ball eiert, die Bahn wandert über die Lochreihe
            bahn = np.clip(bahn + r.normal(0, .15, bahn.size), 0, 1)
    gr = spec(noise(n, r=r), bandpass(300, 3600), pad=False)
    y = y / y.std() + gr / gr.std() * .28
    return spec(y, hp(160), pad=False)


# ------------------------------------------------- Tabelle: Name, Varianten, Funktion, Spitzenpegel in dBFS
# Pegel sind festgelegt, damit die Stärken zueinander stimmen. Fein geregelt wird zur Laufzeit.
KLAENGE = [
    ("pass_leicht", 10, pass_leicht, -14.0),
    ("pass_hart", 10, pass_hart, -8.5),
    ("annahme", 10, annahme, -16.0),
    ("dribbel", 12, dribbel, -21.0),
    ("schuss_handgelenk", 8, schuss_handgelenk, -5.0),
    ("schuss_schlag", 8, schuss_schlag, -2.5),
    ("schuss_rueckhand", 6, schuss_rueckhand, -7.0),
    ("direktschuss", 8, direktschuss, -3.5),
    ("wisch", 6, wisch, -16.0),
    ("wisch_lang", 4, wisch_lang, -16.0),
    ("ausholen", 4, ausholen, -26.0),
    ("zorro_heben", 6, zorro_heben, -16.0),
    ("zorro_klack", 10, zorro_klack, -20.0),
    ("zorro_schuss", 6, zorro_schuss, -9.0),
    ("finte", 4, finte, -15.0),
    ("schritt", 8, schritt, -18.0),
    ("stock_boden", 8, stock_boden, -12.0),
    ("stock_stock", 10, stock_stock, -11.0),
    ("boden", 12, boden, -12.0),
    ("bande_weich", 8, bande_weich, -11.0),
    ("bande_hart", 8, bande_hart, -5.0),
    ("pfosten", 6, pfosten, -5.0),
    ("latte", 6, latte, -5.0),
    ("netz", 6, netz, -9.0),
    ("parade", 8, parade, -6.0),
    ("fangen", 8, fangen, -9.0),
]


def wav16(name, x, peak_db):
    os.makedirs(OUT, exist_ok=True)
    x = spec(np.asarray(x, np.float64), hp(32))
    x = fade(x, .0, .012)
    x = x * 10 ** (peak_db / 20) / np.abs(x).max()
    # 16 Bit mit leichtem Dither, damit leise Ausklänge nicht körnig werden
    d = rnd(len(name)).triangular(-1, 0, 1, x.size) / 32767 * np.minimum(1, tv(x.size)[::-1] / .01)
    write_wav(os.path.join(OUT, name + ".wav"), x + d)
    print(f"{name:26s} {x.size / SR:5.2f} s  Spitze {peak_db:+.1f} dBFS", flush=True)


if __name__ == "__main__":
    wahl = set(sys.argv[1:])
    for name, anzahl, fn, pk in KLAENGE:
        if wahl and name not in wahl:
            continue
        vorlage = None
        for i in range(anzahl):
            x = fn(sum(map(ord, name)) * 7 + i * 31)
            # Stärke innerhalb der Familie bleibt erhalten: alle Varianten mit demselben Faktor
            if i == 0:
                vorlage = pk - 20 * np.log10(np.abs(x).max())
            p = 20 * np.log10(np.abs(x).max()) + vorlage
            wav16(f"{name}_{i + 1:02d}", x, min(p, pk + 2.5))
    if not wahl or "rollen" in wahl:
        y = rollen_loop()
        y = y / np.abs(y).max() * 10 ** (-9 / 20)
        write_wav(os.path.join(OUT, "rollen_loop.wav"), y)
        print("rollen_loop", y.size / SR)
