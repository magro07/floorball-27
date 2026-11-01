"""Physikalische Bausteine: gelochte Kugelschale, Kontaktkraft, Platte, Rohr.

Quellen der Zahlen stehen in tools/audio/QUELLEN.md. Gemessene Pole stammen aus echten
Floorball-Schlägen (CC0), Formeln liefern die Lage der Moden und ihre Abhängigkeiten.
"""
from synth import *

# Ball nach IFF: 72 mm, 23 g, 26 Löcher (11 mm), Polyethylen
BALL_R = .036
BALL_M = .023
LOCH_R = .0055
LOECHER = 26
RHO_PE = 950.0
NU_PE = .42
E_PE = 1.2e9            # dynamisch, 0,8 bis 1,5 GPa je nach Sorte
LUFT_C = 343.0


def wandstaerke():
    """Aus der Masse: Kugelfläche minus Löcher."""
    a = 4 * np.pi * BALL_R ** 2 - LOECHER * np.pi * LOCH_R ** 2
    return BALL_M / (RHO_PE * a)


BALL_H = wandstaerke()


def schalen_frequenz(n, e=E_PE, h=BALL_H, r=BALL_R, rho=RHO_PE, nu=NU_PE):
    """Untere Sphäroidal-Mode einer dünnen Kugelschale (Lamb, Baker, Wilkinson)."""
    lam = n * (n + 1.0)
    b2 = h ** 2 / (12 * r ** 2)
    a_ = lam + 1 + 3 * nu
    b_ = (lam - 2) * ((1 - nu ** 2) + b2 * lam * (lam - 1 + nu))
    om2 = .5 * (a_ - np.sqrt(max(a_ ** 2 - 4 * b_, 0.0)))
    return np.sqrt(om2 * e / (rho * (1 - nu ** 2))) / (2 * np.pi * r)


def helmholtz():
    """Luftvolumen mit 26 parallelen Löchern."""
    v = 4 / 3 * np.pi * (BALL_R - BALL_H) ** 3
    a = LOECHER * np.pi * LOCH_R ** 2
    l_ = BALL_H + 1.7 * LOCH_R
    return LUFT_C / (2 * np.pi) * np.sqrt(a / (v * l_))


def hohlraum_mode(ka=2.082):
    """Erste Dipolmode der Luft im starren Kugelraum."""
    return ka * LUFT_C / (2 * np.pi * (BALL_R - BALL_H))


def schale_steif(e=E_PE, h=BALL_H, r=BALL_R, nu=NU_PE):
    """Reissner: Punktlast auf der Kugelschale."""
    return 4 * e * h ** 2 / (r * np.sqrt(3 * (1 - nu ** 2)))


def schale_impedanz(e=E_PE, h=BALL_H, rho=RHO_PE, nu=NU_PE):
    """Punktimpedanz der Schale im ersten Moment, wie bei der unendlichen Platte."""
    d = e * h ** 3 / (12 * (1 - nu ** 2))
    return 8 * np.sqrt(d * rho * h)


def kontakt(v, m=BALL_M, k_serie=None, k_hertz=1.85e8, dt=2e-6):
    """Kontaktkraft zwischen Ball und hartem Gegenstück.

    Hertz (lokal) in Reihe mit der Schale: Dämpfer Z für die weglaufende Biegewelle, Feder k_R
    bis zur Beule. Ab Delle = 2 h beult die Schale ein (Pogorelov): die Kraft wächst nur noch
    mit der Wurzel, der Kontakt wird länger. k_serie: Nachgiebigkeit der Schaufel oder des Bodens.
    Ergebnis: Kraft je Abtastwert (normiert auf Fläche 1), Kontaktzeit in s, Spitze in N, Beule ja/nein.
    """
    z = schale_impedanz()
    k_r = schale_steif()
    y_b = 2 * BALL_H
    f_b = k_r * y_b
    d, w, y = 0.0, float(v), 0.0
    out = []
    t = 0.0
    fm = 0.0
    beule = False
    leer = 0
    while t < .03:
        s = 0.0
        u = d - y
        for _ in range(3):              # Serienfeder: Fixpunkt, F hängt schwach von s ab
            ff = k_hertz * max(u - s, 0.0) ** 1.5
            if k_serie:
                s = ff / k_serie
        rueck = k_r * y if y < y_b else f_b * np.sqrt(y / y_b)
        if y >= y_b:
            beule = True
        y += (ff - rueck) / z * dt
        if y < 0.0:
            y = 0.0
        w -= ff / m * dt
        d += w * dt
        out.append(ff)
        fm = max(fm, ff)
        t += dt
        if ff <= 0.0 and t > 1e-4:
            leer += 1
            if leer > 20:
                break
    f = np.array(out)
    tau = float(np.sum(f > .02 * fm) * dt)
    # auf das Abtastraster mitteln
    k = SR * dt
    idx = (np.arange(f.size) * k).astype(int)
    fs = np.bincount(idx, f)
    return fs / fs.sum(), tau, fm, beule


def platte_moden(a, b, h, e, rho, nu, eta, fmax=1800.0, kanten="frei-gelagert"):
    """Rechteckplatte, Lage (m, n) nach Kirchhoff. Dämpfung über den Verlustfaktor."""
    c = np.sqrt(e / (rho * (1 - nu ** 2))) * h / np.sqrt(12)
    res = []
    for m in range(1, 12):
        for n in range(1, 8):
            f = np.pi / 2 * c * ((m / a) ** 2 + (n / b) ** 2)
            if f < fmax:
                res.append((f, m, n, 2.2 / (f * eta) / 6.91))
    res.sort()
    return res


def rohr_moden(l_, d, t_w, c=5100.0, anzahl=7):
    """Stahlrohr, freie Biegemoden; dazu die Ovalmoden des Querschnitts."""
    a = (d - t_w) / 2
    kappa = np.sqrt(d ** 2 + (d - 2 * t_w) ** 2) / 4
    bieg = [np.pi / (8 * l_ ** 2) * kappa * c * (2 * i + 1) ** 2 for i in range(1, anzahl + 1)]
    bieg[0] *= (3.0112 / 3) ** 2
    ring = 5300 * t_w / np.sqrt(12) / a ** 2 / (2 * np.pi)
    oval = [ring * n * (n * n - 1) / np.sqrt(n * n + 1) for n in (2, 3)]
    return bieg, oval


def anhallen(x, tail):
    return np.concatenate((x, np.zeros(tail)))


def modal_ir(n, moden, r=None, streu_f=.0, streu_a=.0):
    """Summe abklingender Sinus: moden = [(f, a, tau)]. Phase zufällig, damit Anschläge sich unterscheiden."""
    t = tv(n)
    y = np.zeros(n)
    for f, a, tau in moden:
        if f >= SR * .47:
            continue
        ph = 0.0
        if r is not None:
            f = f * (1 + r.normal(0, streu_f))
            a = a * np.exp(r.normal(0, streu_a))
            ph = r.uniform(0, 2 * np.pi)
        y += a * np.sin(2 * np.pi * f * t + ph) * np.exp(-t / tau)
    return y


def falte(x, h):
    n = x.size + h.size
    return np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(h, n), n)


def glatt_kurve(kf, kdb):
    """Stützstellen in dB über log f -> Betrag als Funktion von f."""
    lk = np.log(np.asarray(kf, float))
    kd = np.asarray(kdb, float)
    return lambda f: 10 ** (np.interp(np.log(np.maximum(f, 1.0)), lk, kd) / 20)
