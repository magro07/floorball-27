"""Abstandsfeld des Kopfes. Reines numpy: Blender-Skripte und der Textur-Maler nutzen dasselbe Feld."""
import numpy as np


HEAD_C = np.array((0.0, -0.004, 1.672))
EYE = (0.0335, 1.678)          # x, z der Augenmitte; tex_chars.py malt dort die Augen
MORPHS = ("jaw", "chin", "nose", "cheek", "brow", "lips", "fem")


def _e(p, c, r):
    q = (p - np.asarray(c)) / np.asarray(r)
    k0 = np.linalg.norm(q, axis=1)
    k1 = np.linalg.norm(q / np.asarray(r), axis=1)
    return k0 * (k0 - 1) / (k1 + 1e-9)


def _cap(p, a, b, ra, rb):
    a, b = np.asarray(a, float), np.asarray(b, float)
    ab = b - a
    t = np.clip(((p - a) @ ab) / (ab @ ab), 0, 1)
    d = np.linalg.norm(p - (a + np.outer(t, ab)), axis=1)
    return d - (ra + (rb - ra) * t)


def _su(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def _ss(a, b, k):
    """b aus a herausnehmen."""
    h = np.clip(0.5 - 0.5 * (a + b) / k, 0, 1)
    return a * (1 - h) - b * h + k * h * (1 - h)


def head_field(p, m=None):
    m = dict(m or {})
    jaw, chin, nose, cheek, brow, lips, fem = [m.get(k, 0.0) for k in MORPHS]
    # jaw: breiter Unterkiefer, chin: langes Kinn, nose: grosse Nase, cheek: volle Wangen,
    # brow: schwere Stirn, lips: volle Lippen, fem: weichere, schmalere Gesichtszuege
    jx = 0.0595 + 0.0080 * jaw - 0.0060 * fem
    f = _e(p, (0, 0.006, 1.690), (0.0765 - 0.0015 * fem, 0.098, 0.098))
    f = _su(f, _e(p, (0, -0.030, 1.628), (0.0650 - 0.002 * fem + 0.003 * jaw, 0.060, 0.075 + 0.003 * chin)), 0.022)
    f = _su(f, _e(p, (0, -0.018, 1.592 - 0.003 * chin), (jx, 0.066 - 0.002 * fem, 0.038 + 0.002 * jaw)), 0.020)
    # Unterkieferwinkel: traegt die Gesichtskontur bis zum Kinn, sonst laeuft das Gesicht spitz zu.
    for s in (1, -1):
        f = _su(f, _e(p, (s * (0.035 + 0.004 * jaw - 0.004 * fem), -0.040, 1.576 - 0.002 * chin), (0.018, 0.031, 0.019)), 0.018)
    f = _su(f, _e(p, (0, -0.0735 - 0.002 * chin, 1.5665 - 0.006 * chin + 0.003 * fem),
                  (0.0265 + 0.005 * jaw - 0.004 * fem, 0.0160, 0.0170 + 0.002 * chin)), 0.018)
    for s in (1, -1):
        f = _su(f, _e(p, (s * 0.046, -0.060 - 0.002 * cheek, 1.650), (0.0255 + 0.004 * cheek, 0.026 + 0.003 * cheek, 0.021 + 0.003 * cheek)), 0.020)
        f = _su(f, _e(p, (s * 0.030, -0.0815 - 0.0025 * brow + 0.002 * fem, 1.7040), (0.030, 0.0095 + 0.002 * brow - 0.0015 * fem, 0.0085 + 0.0015 * brow)), 0.014)
    f = _su(f, _e(p, (0, -0.0865 - 0.002 * brow, 1.701), (0.013, 0.0075, 0.009)), 0.012)
    # Augenhoehlen, dann Augapfel und Lider
    for s in (1, -1):
        f = _ss(f, _e(p, (s * EYE[0], -0.0925, EYE[1] + 0.001), (0.0180, 0.0110, 0.0115)), 0.012)
        f = _su(f, _e(p, (s * EYE[0], -0.0752, EYE[1]), (0.0128, 0.0118, 0.0120)), 0.0055)
    # Nase
    nz = 0.0012 * nose
    f = _su(f, _cap(p, (0, -0.0880, 1.697), (0, -0.1020 - 0.003 * nose + 0.003 * fem, 1.646), 0.0072 + 0.0008 * nose, 0.0088 + 0.0012 * nose), 0.013)
    f = _su(f, _e(p, (0, -0.1050 - 0.0035 * nose + 0.003 * fem, 1.6385), (0.0120 + 0.0016 * nose, 0.0118, 0.0108 + 0.0008 * nose)), 0.011)
    for s in (1, -1):
        f = _su(f, _e(p, (s * (0.0140 + 0.0016 * nose), -0.0940 - nz, 1.6345), (0.0085, 0.0095, 0.0072)), 0.008)
    # Mund
    lf = 1 + 0.25 * lips + 0.18 * fem
    f = _su(f, _e(p, (0, -0.0880, 1.6090), (0.0205, 0.0088, 0.0058 * lf)), 0.0095)
    f = _su(f, _e(p, (0, -0.0868, 1.5915), (0.0175, 0.0090, 0.0066 * lf)), 0.0095)
    f = _ss(f, _e(p, (0, -0.0965, 1.5995), (0.0240, 0.0115, 0.0010)), 0.0026)
    return f


HEAD_TOP = np.array((0.0, 0.006, 1.7875))
HEAD_BOTTOM = np.array((0.0, -0.028, 1.546))


def radial_surface(az, z, m=None):
    """Flaechenpunkte: in jeder Hoehe waagerecht von der Achse nach aussen gesucht."""
    a, zz = np.asarray(az).reshape(-1), np.asarray(z).reshape(-1)
    D = np.stack([np.sin(a), -np.cos(a), np.zeros_like(a)], 1)
    O = np.stack([np.zeros_like(a), np.full_like(a, 0.004), zz], 1)
    r = np.full(len(a), 0.16)
    done = np.zeros(len(a), bool)
    for _ in range(46):
        f = head_field(O + D * r[:, None], m)
        done |= f < 0
        if done.all():
            break
        r = np.where(done, r, r - 0.0035)
    lo, hi = np.maximum(r, 0.0), r + 0.0035
    for _ in range(10):
        mid = 0.5 * (lo + hi)
        f = head_field(O + D * mid[:, None], m)
        lo = np.where(f < 0, mid, lo)
        hi = np.where(f < 0, hi, mid)
    return O + D * (0.5 * (lo + hi))[:, None]


def _project(D, m=None, C=HEAD_C):
    """Radius des Feldes entlang der Richtungen D, von aussen nach innen gesucht."""
    n = len(D)
    r = np.full(n, 0.20)
    step = 0.006
    done = np.zeros(n, bool)
    for _ in range(40):
        p = C + D * r[:, None]
        f = head_field(p, m)
        ins = f < 0
        done |= ins
        if done.all():
            break
        r = np.where(done, r, r - step)
    lo, hi = r.copy(), r + step
    for _ in range(14):
        mid = 0.5 * (lo + hi)
        f = head_field(C + D * mid[:, None], m)
        lo = np.where(f < 0, mid, lo)
        hi = np.where(f < 0, hi, mid)
    return 0.5 * (lo + hi)


