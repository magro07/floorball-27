#!/usr/bin/env python3
"""Baut Halle, Publikum, Pfiffe, Schuhe und Bank-Rufe aus CC0-Aufnahmen (Quellen: QUELLEN.md).

Aufruf: python3 -I tools/audio/hol_publikum.py <ordner>
<ordner> enthält je Aufnahme <id>.f32: Stereo, 44,1 kHz, von ffmpeg dekodiert. Gelesen werden nur Abtastwerte.
"""
import os, re, site, subprocess, sys, tempfile
sys.path.insert(0, site.getusersitepackages())
sys.path.insert(0, os.path.dirname(os.path.abspath(sys.argv[0])))
from synth import *

D = sys.argv[1] if len(sys.argv) > 1 else "."
WAHL = set(sys.argv[2:])
_q = {}


def q(id_):
    if id_ not in _q:
        _q[id_] = np.fromfile(f"{D}/{id_}.f32", np.float32).reshape(-1, 2).T.astype(np.float64)
    return _q[id_]


def teil(id_, t0, t1):
    return q(id_)[:, secs(t0):secs(t1)].copy()


def lufs(x):
    """Integrierte Lautheit nach EBU R128, kurze Klänge über den lautesten 400-ms-Abschnitt."""
    with tempfile.TemporaryDirectory() as td:
        p = os.path.join(td, "a.wav")
        y = x
        if y.shape[-1] < secs(3.2):
            k = int(np.ceil(secs(3.2) / y.shape[-1]))
            y = np.tile(y, k)
        write_wav(p, np.clip(y, -1, 1))
        r = subprocess.run(["ffmpeg", "-hide_banner", "-i", p, "-af", "ebur128=framelog=quiet", "-f", "null", "-"], capture_output=True, text=True).stderr
    m = re.findall(r"I:\s+(-?[\d.]+) LUFS", r)
    return float(m[-1])


def filt(x, lo=None, hi=None, ord_=2):
    if lo:
        x = spec(x, hp(lo, ord_))
    if hi:
        x = spec(x, lp(hi, ord_))
    return x


def norm(x, ziel):
    """Auf Ziel-Lautheit, Spitzen sanft unter -1 dBFS halten."""
    g = 10 ** ((ziel - lufs(np.atleast_2d(x))) / 20)
    y = x * g
    pk = np.abs(y).max()
    if pk > .85:
        y = softclip(y / .85, 1.0) * .85 if pk < 1.3 else y * .85 / pk
    return y


def schleife(x, kreuz):
    """Nahtlos: Das Ende blendet über den Anfang. kreuz in s."""
    k = secs(kreuz)
    n = x.shape[-1] - k
    a = np.sin(np.linspace(0, np.pi / 2, k))
    y = x[..., :n].copy()
    y[..., :k] = x[..., :k] * a + x[..., n:n + k] * a[::-1]
    return y


def schreibe_ogg(name, x, q_=5):
    p = os.path.join(OUT, name + ".ogg")
    encode(x, p, q_)
    print(f"{name:24s} {x.shape[-1] / SR:6.2f} s  {lufs(np.atleast_2d(x)):6.1f} LUFS  Spitze {20 * np.log10(np.abs(x).max()):5.1f} dBFS", flush=True)


def schreibe_wav(name, x):
    write_wav(os.path.join(OUT, name + ".wav"), x)
    print(f"{name:24s} {x.shape[-1] / SR:6.2f} s  Spitze {20 * np.log10(np.abs(x).max()):5.1f} dBFS", flush=True)


def ereignisse(x, lo, hi, gap=.12, schwelle=-22.0):
    """Starts einzelner Laute in einem Band."""
    m = spec(x.mean(0), bandpass(lo, hi))
    k = secs(.01)
    e = np.sqrt(np.convolve(m ** 2, np.ones(k) / k, "same"))
    db = 20 * np.log10(e / e.max() + 1e-9)
    an = db > schwelle
    res = []
    i = 0
    while i < an.size:
        if an[i]:
            j = i
            while j < an.size and an[j:j + secs(gap)].any():
                j += 1
            res.append((i, j))
            i = j
        else:
            i += 1
    return res


# ------------------------------------------------- Halle als Schleifen
# Vorbild ist die 1. FBL in einer Schulsporthalle: wenige Zuschauer, viel Raum, einzelne Stimmen.
HALLE_T60 = 1.8


def in_die_halle(x, wet=1.0, kreis=False):
    """Stereo in die Halle setzen. Die Aufnahmen sind nah, das Spiel hört sie von der Galerie."""
    h = [impulse_response(HALLE_T60, seed=91), impulse_response(HALLE_T60, seed=92)]
    if kreis:
        w = np.vstack((convolve_circ(x[0], h[0]), convolve_circ(x[1], h[1])))
    else:
        w = np.vstack((convolve(x[0], h[0])[:x.shape[1]], convolve(x[1], h[1])[:x.shape[1]]))
    return x * .7 + w * wet


def crowd_loop():
    # Kleine Halle (381411, Mono, Stimmen weit weg). Zwei getrennte Abschnitte ergeben echte Breite.
    l_ = teil("381411", 5.0, 44.0)[0]
    r_ = teil("381411", 219.0, 258.0)[0]
    x = filt(np.vstack((l_, r_)), 170, 8000, 2)
    return norm(schleife(x, 2.0), -24.0)


def crowd_erregt_loop():
    # Kleine Gruppe feuert an (264377), weit in die Halle gesetzt
    l_ = teil("264377", .3, 22.0)[0]
    r_ = teil("264377", 2.0, 23.7)[0]
    x = filt(np.vstack((l_, r_)), 220, 6000, 2)
    return norm(schleife(in_die_halle(x, 1.6), 1.6), -24.0)


def klatscher(n_):
    """Einzelne gemeinsame Klatscher kleiner Gruppen (488472, 208433), trocken herausgeschnitten."""
    res = []
    for id_, t0, t1 in (("488472", 13.0, 19.0), ("488472", 27.0, 31.0), ("208433", 0.0, 30.0)):
        x = teil(id_, t0, t1)
        for a, b in ereignisse(x, 500, 5000, .03, -16):
            c = x[:, max(0, a - secs(.002)):a + secs(.16)]
            if c.shape[1] > secs(.1):
                res.append(fade(filt(c, 220), .001, .05))
    print("  Klatscher:", len(res))
    return res[:n_]


def klatsch_loop():
    """Gemeinsames Klatschen auf gleichmäßigem Raster, mit Hallfahne, nahtlos."""
    bt = 60 / 104.0
    n = int(round(bt * 16 * SR))
    g = klatscher(40)
    r = rnd(991)
    y = np.zeros((2, n))
    for k in range(16):
        c = g[r.integers(len(g))]
        add_circ(y, secs(k * bt + r.normal(0, .006)), c / np.abs(c).max() * r.uniform(.75, 1.0))
    return norm(spec(in_die_halle(y, 1.5, True), hp(180), pad=False), -24.0)


def trommel_schlag(g, r):
    m_ = secs(.7)
    tt = tv(m_)
    f = 74 * (1 + .3 * np.exp(-tt / .018))
    y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / .15)
    y += .6 * np.sin(2 * np.pi * 121 * tt + 1) * np.exp(-tt / .09) + .35 * np.sin(2 * np.pi * 197 * tt) * np.exp(-tt / .05)
    y += spec(noise(m_, r=r) * np.exp(-tt / .006), bandpass(700, 3600)) * .35
    return y * g


def trommel_loop():
    """Eine große Trommel auf der Galerie, modal gerechnet. Bewusst schlicht."""
    bt = 60 / 104.0
    n = int(round(bt * 16 * SR))
    r = rnd(997)
    y = np.zeros(n)
    for tk in range(4):
        for b, g in ((0, 1.0), (1, .75), (2, .95), (2.5, .7), (3, .8)):
            add_circ(y, secs((tk * 4 + b) * bt + r.normal(0, .005)), trommel_schlag(g * r.uniform(.9, 1.0), r))
    x = np.vstack((y, y))
    return norm(spec(in_die_halle(x, 1.5, True), hp(45), pad=False), -24.0)


# ------------------------------------------------- Reaktionen
def einzel(id_, t0, t1, ein=.05, aus=.6, lo=150, hi=None, ziel=-22.0, k=1.0, hall=1.0):
    x = fade(filt(teil(id_, t0, t1), lo, hi, 1), ein, aus)
    if k != 1.0:
        x = np.vstack([np.interp(np.arange(0, x.shape[1] - 1, k), np.arange(x.shape[1]), c) for c in x])
    if hall:
        x = np.hstack((x, np.zeros((2, secs(1.2)))))
        x = in_die_halle(x, hall)
    return norm(fade(x, 0, .3), ziel)


REAKT = {
    # Enttäuschtes Raunen weniger Leute
    "reakt_ooh_1": ("752708", 0.0, 2.3, .03, .5, 1.0),
    "reakt_ooh_2": ("752708", 0.0, 2.3, .03, .5, .9),
    "reakt_ooh_3": ("488472", 0.2, 2.2, .03, .4, 1.0),
    "reakt_ooh_4": ("488472", 3.3, 5.2, .03, .4, 1.0),
    "reakt_ooh_5": ("488472", 6.4, 8.6, .03, .4, 1.0),
    # Anschwellen beim Abschluss
    "reakt_chance_1": ("752708", 0.0, 1.1, .03, .35, 1.0),
    "reakt_chance_2": ("752708", 0.0, 1.1, .03, .35, 1.08),
    "reakt_chance_3": ("488472", 10.0, 11.6, .03, .4, 1.0),
    # Torjubel: Heimtor, Gästetor aus der kleinen Gruppe
    "reakt_jubel_1": ("863035", 0.0, 4.6, .03, 1.0, 1.0),
    "reakt_jubel_2": ("752709", 0.0, 3.0, .03, .8, 1.0),
    "reakt_jubel_3": ("859009", 0.0, 6.1, .03, 1.5, 1.0),
    "reakt_jubel_gast_1": ("264377", 3.0, 7.0, .1, 1.2, 1.0),
    "reakt_jubel_gast_2": ("752709", 0.0, 3.0, .03, .8, .93),
    # Unmut
    "reakt_buh_1": ("480742", .2, 7.0, .1, 1.5, 1.0),
    "reakt_buh_2": ("480745", .1, 6.0, .1, 1.5, 1.0),
    # Applaus
    "reakt_applaus_1": ("462362", 0.0, 4.4, .05, 1.0, 1.0),
    "reakt_applaus_2": ("858309", 0.0, 5.6, .05, 1.2, 1.0),
    "reakt_applaus_3": ("488472", 19.0, 24.4, .1, 1.5, 1.0),
}


# ------------------------------------------------- Pfiffe, Hupe, Schuhe, Rufe
def pfiffe():
    x = teil("218318", 0.0, 1.5).mean(0)
    schreibe_wav("pfiff_1", fade(filt(x, 800), .002, .5) * .8)
    x = teil("538422", 0.0, .53).mean(0)
    schreibe_wav("pfiff_2", fade(filt(x, 800), .002, .09) * .8)
    y = teil("499386", 0.0, 3.8).mean(0)
    st = ereignisse(np.vstack((y, y)), 2000, 5000, .05)
    print("  499386:", [(round(a / SR, 2), round(b / SR, 2)) for a, b in st])
    a, b = st[0]
    schreibe_wav("pfiff_3", fade(filt(y[a:min(b + secs(.25), y.size)], 800), .004, .2) * .8 / np.abs(y[a:b]).max() * .9)
    z = teil("418564", 0.0, 2.47).mean(0)
    st = ereignisse(np.vstack((z, z)), 2000, 5000, .05)
    print("  418564:", [(round(a / SR, 2), round(b / SR, 2)) for a, b in st])
    a, b = st[0]
    s = fade(filt(z[a:min(b + secs(.3), z.size)], 800), .004, .25)
    schreibe_wav("pfiff_lang_1", s * .85 / np.abs(s).max())
    a, b = ereignisse(np.vstack((y, y)), 2000, 5000, .05)[-1]
    s = fade(filt(y[a:min(b + secs(.3), y.size)], 800), .004, .25)
    schreibe_wav("pfiff_lang_2", s * .85 / np.abs(s).max())


def horn():
    # Summer der Hallenuhr am Zeitnehmertisch (828060), keine Arena-Hupe
    x = teil("828060", 0.0, .98).mean(0)
    i = np.where(np.abs(x) > .05 * np.abs(x).max())[0]
    x = x[i[0]:i[-1]]
    m = x[secs(.15):secs(.75)]
    k = secs(.03)
    a = np.linspace(0, 1, k)
    y = x[:secs(.75)].copy()
    for _ in range(2):
        z = m.copy()
        z[:k] = z[:k] * a + y[-k:] * a[::-1]
        y = np.concatenate((y[:-k], z))
    y = np.concatenate((y[:-k], x[secs(.75):]))
    schreibe_wav("horn", fade(filt(y, 120), .004, .03) * .8 / np.abs(y).max())


def quietscher():
    n = 0
    for id_, sw, br in (("88502", -18, .22), ("68247", -16, .16)):
        x = q(id_)
        for a, b in ereignisse(x, 1800, 6000, .04, sw):
            if b - a < secs(.04):
                continue
            s = filt(x[:, max(0, a - secs(.003)):min(a + secs(br + .1), x.shape[1])].mean(0), 900)
            s = fade(s, .002, .05)
            n += 1
            if n > 12:
                return
            schreibe_wav(f"quietsch_{n:02d}", s * .7 / np.abs(s).max())


def rufe():
    """Rufe von Spielern und Bank. Mehr Stimmen durch leicht versetzte Tonhöhe."""
    roh = []
    for id_ in ("57204", "527740", "188488", "188489"):
        x = q(id_).mean(0)
        i = np.where(np.abs(x) > .05 * np.abs(x).max())[0]
        roh.append(x[max(0, i[0] - secs(.01)):i[-1] + secs(.05)])
    y = q("557375")
    for a, b in ereignisse(y, 350, 3000, .08, -14)[:3]:
        roh.append(y[:, max(0, a - secs(.01)):min(b + secs(.08), y.shape[1])].mean(0))
    y = q("480805")
    for a, b in ereignisse(y, 350, 3000, .1, -12)[:3]:
        roh.append(y[:, max(0, a - secs(.01)):min(b + secs(.08), y.shape[1], a + secs(1.2))].mean(0))
    n = 0
    for s_ in roh:
        for k in (1.0, .9, 1.1):
            if n >= 16:
                return
            z = np.interp(np.arange(0, s_.size - 1, k), np.arange(s_.size), s_)
            z = filt(z, 170, 7000, 1)
            n += 1
            schreibe_wav(f"ruf_{n:02d}", fade(z, .004, .05) * .8 / np.abs(z).max())


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for fn in (crowd_loop, crowd_erregt_loop, klatsch_loop, trommel_loop):
        if not WAHL or fn.__name__ in WAHL:
            schreibe_ogg(fn.__name__, fn())
    for name, (id_, t0, t1, ein, aus, k) in REAKT.items():
        if not WAHL or name in WAHL or "reakt" in WAHL:
            schreibe_ogg(name, einzel(id_, t0, t1, ein, aus, k=k))
    for fn in (pfiffe, horn, quietscher, rufe):
        if not WAHL or fn.__name__ in WAHL:
            fn()
