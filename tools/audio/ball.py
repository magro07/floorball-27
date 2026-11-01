"""Ballklang: modale Synthese, auf echte Floorball-Schläge kalibriert.

Schaufel-Moden und Abklingzeiten sind gemessene Pole (ESPRIT über 22 Schläge), die Schalen-Moden
kommen aus der Theorie und liegen 1 bis 4 % neben den gemessenen Polen. Die Bandgewichte G_MOD
und G_RES bestimmt kalibriere.py aus dem Terzspektrum der echten Schläge.
"""
import json
from modal import *

HERE = os.path.dirname(os.path.abspath(__file__))
KAL = os.path.join(HERE, "referenz", "ball_kalibrierung.json")
EDGES = np.array([150 * 2 ** (i / 3) for i in range(21)])
MITTE = EDGES * 2 ** (1 / 6)
V_REF = 14.0        # Relativgeschwindigkeit der Referenzschläge in m/s (Schätzung)

# Gemessene Pole unter 3 kHz: (f, tau in ms). Schaufel und Schaft.
SCHAUFEL = [(222, 3.4), (312, 9.4), (375, 9.1), (438, 6.2), (530, 6.6), (575, 7.7), (624, 7.0), (680, 8.3), (734, 4.8), (796, 5.4),
            (883, 8.1), (970, 7.0), (1046, 8.0), (1142, 9.0), (1262, 6.5), (1392, 6.7), (1792, 6.1), (2715, 2.6), (2967, 5.3)]


def ball_moden():
    """Hohlraum und Schale. tau gemessen: bis 5 kHz um 6 ms, darüber 2,5 bis 3,5 ms."""
    m = [(helmholtz() * 1.04, 6.8), (1961, 8.1), (2294, 3.3), (hohlraum_mode(), 3.9), (hohlraum_mode(3.342), 3.9), (hohlraum_mode(4.493), 2.8)]
    for n in range(2, 13):
        f = schalen_frequenz(n)
        tau = 6.0 if f < 5000 else 3.0 if f < 10000 else 2.0
        # Löcher heben die Entartung auf: je Ordnung ein Bündel statt einer Linie
        for s in (-.014, .0, .016):
            m.append((f * (1 + s), tau))
    return m


def lade_kal():
    if os.path.exists(KAL):
        d = json.load(open(KAL))
        return np.array(d["mod"]), np.array(d["res"]), np.array(d["spaet"])
    return np.zeros(21) - 20, np.zeros(21) - 20, np.zeros(21) - 30


G_MOD, G_RES, G_SPAET = lade_kal()
TAU_RES = .0011     # Anschlagrauschen
TAU_SPAET = .0075   # Nahreflexionen und dichte, nicht aufgelöste Moden
GRENZE = 1500.0     # Darunter wirkt die volle Kontaktdauer, darüber zählen die Flanken


def kurve(g, tilt):
    return glatt_kurve(MITTE, g + tilt * np.log2(MITTE / 2000))


def flanke(tau, weich=2.5e-5):
    """Kraftflanken an Beginn und Ende des Kontakts, geglättet durch den Hertz-Anstieg."""
    n = secs(tau + .0006)
    t = tv(n)
    y = np.exp(-.5 * ((t - .00015) / weich) ** 2) + .55 * np.exp(-.5 * ((t - .00015 - tau) / (weich * 1.6)) ** 2)
    return y / y.sum()


def stoss(v, k_serie=None):
    return kontakt(max(v, .3), k_serie=k_serie)


def schlag(v, seed, dauer=.2, k_serie=None, gm=None, gr=None, gs=None, tilt=None, schaufel=1.0, kugel=1.0, streu=.3, spaet=1.0, rest=1.0, breite=1.0, tief=520.0):
    """Ein Anschlag bei Relativgeschwindigkeit v (m/s).

    Unter GRENZE faltet die volle Kontaktkraft, darüber regen die Kraftflanken an. Lautstärke folgt
    der Kraftspitze, Höhen wachsen um 0,3 dB je dB (gemessen an 50 echten Anschlägen).
    """
    r = rnd(seed)
    gm_ = (G_MOD if gm is None else gm) + r.normal(0, 2.2, 21)
    gr_ = (G_RES if gr is None else gr) + r.normal(0, 2.2, 21)
    gs_ = (G_SPAET if gs is None else gs) + r.normal(0, 2.2, 21)
    if tilt is None:
        tilt = r.normal(0, 1.2)
    n = secs(dauer)
    f, tau, fmax, beule = stoss(v, k_serie)
    _, _, f_ref, _ = stoss(V_REF, k_serie)
    pegel = 20 * np.log10(fmax / f_ref)
    tilt = tilt + .3 * pegel / 3.5           # 0,3 dB je dB über etwa 3,5 Oktaven verteilt
    lo, hi = [], []
    for tab, g_ in ((SCHAUFEL, schaufel), (ball_moden(), kugel)):
        for fr, ta in tab:
            if g_ <= 0:
                continue
            db = np.interp(np.log(fr), np.log(MITTE), gm_) + tilt * np.log2(fr / 2000)
            (lo if fr < GRENZE else hi).append((fr, g_ * 10 ** (db / 20), ta / 1000))
    t = tv(n)
    y_lo = modal_ir(n, lo, r, .006, streu)
    y_hi = modal_ir(n, hi, r, .006, streu)
    nf = spec(noise(n, r=r) * np.exp(-t / TAU_RES), kurve(gr_, tilt)) * rest
    ns = spec(noise(n, r=r) * (np.exp(-t / TAU_SPAET) - np.exp(-t / .0012)), kurve(gs_, tilt)) * spaet
    y = falte(y_lo, f)[:n] + falte(y_hi + nf + ns, flanke(tau * breite))[:n]
    # Kleiner Strahler: unterhalb ka = 1 sinkt die Abstrahlung, gemessen fällt das Spektrum unter 500 Hz.
    y = spec(y, hp(tief, 2))
    return y * 10 ** (pegel / 20)


def anfang(x):
    """Wie bei den echten Schlägen: Rückwärts von der Spitze bis 3 %."""
    o = int(np.argmax(np.abs(x)))
    s = np.abs(x[max(0, o - secs(.004)):o + 1])
    k = np.where(s < .03 * np.abs(x[o]))[0]
    return max(0, o - secs(.004)) + (int(k[-1]) if len(k) else 0)


FENSTER = ((0.0, .005), (.005, .02), (.02, .06), (.06, .12))


def terz(x, o=None):
    if o is None:
        o = anfang(x)
    t = []
    for a, b in FENSTER:
        s = x[o + int(a * SR):o + int(b * SR)]
        s = np.concatenate((s, np.zeros(max(0, int((b - a) * SR) - s.size))))
        w = np.hanning(2 * s.size)[s.size:] if a == 0 else np.hanning(s.size)
        P = np.abs(np.fft.rfft(s * w, 1 << 16)) ** 2 / s.size
        f = np.fft.rfftfreq(1 << 16, 1 / SR)
        t.append([float(P[(f >= e) & (f < e * 2 ** (1 / 3))].sum()) for e in EDGES])
    return np.array(t)
