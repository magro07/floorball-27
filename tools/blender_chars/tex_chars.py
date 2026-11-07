#!/usr/bin/env python3
"""Malt alle Figuren-Texturen: python3 tex_chars.py   (Ausgabe assets/models/player_*.png)
kit_detail  RGB Stoffzeichnung, Naehte, Faltenschatten (Graustufen zum Multiplizieren)
kit_normal  Normalmap fuer Stoff und Falten
kit_zones   RGBA: Anteil der Zweitfarbe in Design 0..3
body_albedo RGB neutral, body_mask R Haut, G Haar, B Akzent, A Schlaeger
head_albedo RGB neutral, head_mask R Haut, G Brauen, B Bart, A Stoppelhaar
glyphs      Rueckentext als weiches Feld, dazu glyphs.json"""
import json, math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from headfield import head_field, radial_surface, EYE

OUT = os.path.join(HERE, "..", "..", "assets", "models")
KS, Z0 = 0.8333, 0.85
rng = np.random.default_rng(7)


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def grid(n):
    v, u = np.mgrid[0:n, 0:n]
    return (u + 0.5) / n, 1 - (v + 0.5) / n


def rect(U, V, r):
    return (U >= r[0]) & (U < r[2]) & (V >= r[1]) & (V < r[3])


def noise2(U, V, f, seed=0):
    """Glattes Wert-Rauschen, periodisch, U und V duerfen beliebig gross sein."""
    r = np.random.default_rng(seed)
    n = max(int(f), 2)
    g = r.random((n, n))
    x, y = U * n, V * n
    i, j = np.floor(x).astype(int), np.floor(y).astype(int)
    a, b = x - i, y - j
    a, b = a * a * (3 - 2 * a), b * b * (3 - 2 * b)
    i0, i1, j0, j1 = i % n, (i + 1) % n, j % n, (j + 1) % n
    return (g[j0, i0] * (1 - a) + g[j0, i1] * a) * (1 - b) + (g[j1, i0] * (1 - a) + g[j1, i1] * a) * b


def fbm(U, V, f, seed=0, oct=4):
    o, a, t = 0.0, 1.0, 0.0
    for k in range(oct):
        o = o + a * noise2(U, V, f * 2 ** k, seed + k)
        t += a
        a *= 0.5
    return o / t


def save(a, name, mode=None):
    a = np.clip(a, 0, 1)
    im = Image.fromarray((a * 255 + 0.5).astype(np.uint8), mode)
    p = os.path.join(OUT, name)
    im.save(p, optimize=True)
    print(name, im.size, os.path.getsize(p) // 1024, "KB")


def to_normal(H, k):
    gy, gx = np.gradient(H)
    # Zeilen laufen nach unten, v nach oben: Vorzeichen fuer OpenGL-Normalmaps
    nx, ny = -gx * k, gy * k
    nz = np.ones_like(H)
    l = np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.dstack([nx / l * 0.5 + 0.5, ny / l * 0.5 + 0.5, nz / l * 0.5 + 0.5])


# ---------------------------------------------------------------------------
# Trikot, Hose, Stutzen
# ---------------------------------------------------------------------------
UV_SLEEVE_L = (0.00, 0.22, 0.25, 0.40)
UV_SLEEVE_R = (0.25, 0.22, 0.50, 0.40)
UV_SOCK = (0.00, 0.00, 0.25, 0.22)
UV_TRIM = (0.25, 0.00, 0.50, 0.22)
UV_SHORTS_F = (0.50, 0.00, 0.75, 0.40)
UV_SHORTS_B = (0.75, 0.00, 1.00, 0.40)


def raglan(s, z):
    """Abstand zur Raglan-Naht vom Kragen zur Achsel (positiv = Schulterseite)."""
    return z - (1.515 - 1.9 * (np.abs(s) - 0.075))


def kit_textures(n=1024):
    U, V = grid(n)
    H = np.zeros((n, n))              # Hoehe fuer die Normalmap
    D = np.ones((n, n))               # Graustufen-Zeichnung
    Z = np.zeros((n, n, 4))           # Zweitfarb-Anteil je Design
    front = rect(U, V, (0, 0.40, 0.5, 1.0))
    back = rect(U, V, (0.5, 0.40, 1.0, 1.0))
    s = np.where(front, (U - 0.25) / KS, (U - 0.75) / KS)
    z = Z0 + (V - 0.40) / KS
    tor = front | back
    # Falten: feine Zuglinien, in der Hoehe begrenzt, leicht verwirbelt
    w = 2.5 * fbm(U, V, 7, 3) + 1.3 * fbm(U, V, 17, 5)
    fine = np.abs(np.sin(46 * s + 1.8 * w + 2.1 * np.sin(5 * z))) ** 0.8
    fine2 = np.abs(np.sin(31 * z + 2.2 * w + 18 * s)) ** 0.8
    fine3 = np.abs(np.sin(61 * s - 21 * z + 2.6 * w)) ** 0.8
    e1 = sm(1.30, 1.02, z)
    e2 = np.exp(-((z - 1.11) / 0.09) ** 2) * (0.35 + 0.65 * sm(0.06, 0.20, np.abs(s)))
    e3 = np.exp(-((np.abs(s) - 0.14) / 0.07) ** 2 - ((z - 1.29) / 0.09) ** 2)
    fold = (fine - 0.6) * 1.1 * e1 + (fine2 - 0.6) * 1.2 * e2 + (fine3 - 0.6) * 0.9 * e3
    # Leichte Funktionsfaser: Falten nur angedeutet, sonst wirkt das Trikot im Spiel fleckig
    H += np.where(tor, fold * 1.7, 0)
    D *= np.where(tor, 1 - 0.06 * np.clip(0.6 - fold * 1.2 - 0.35, 0, 1) * (e1 + e2 + e3).clip(0, 1), 1)
    # Grossflaechige Stoffunruhe
    D *= 0.965 + 0.05 * fbm(U, V, 9, 11, 3)
    # Naehte: Raglan, Seite, Saum
    rg = raglan(s, z)
    gr = np.exp(-(rg / 0.0028) ** 2) * tor * (np.abs(s) > 0.06)
    side = np.exp(-((np.abs(s) - 0.255) / 0.003) ** 2) * tor
    hem = np.exp(-((z - 0.948) / 0.0024) ** 2) * tor
    nape = np.exp(-((z - 1.475) / 0.0024) ** 2) * back * (np.abs(s) < 0.09)
    seam = np.clip(gr + side + hem + nape, 0, 1)
    H -= seam * 1.5
    D *= 1 - 0.20 * seam
    # Stoff: Luftloch-Gewebe, an den Seiten groeber
    ph = n / 4.0 * 2 * np.pi
    H += 0.10 * np.sin(U * ph) * np.sin(V * ph)
    side_mesh = tor & (np.abs(s) > 0.17)
    ph2 = n / 3.0 * 2 * np.pi
    H += np.where(side_mesh, 0.22 * np.sign(np.sin(U * ph2)) * np.sign(np.sin(V * ph2)), 0)
    # Designs: Trikot (Anteil Zweitfarbe)
    shoulder = sm(-0.002, 0.002, rg)
    d0 = np.maximum(shoulder, sm(0.178, 0.186, np.abs(s)))
    stripes = sm(0.30, 0.34, np.abs(np.sin(s * math.pi / 0.085)) ** 3)
    d1 = np.maximum(stripes * 0.0 + (np.abs(((s + 0.0425) % 0.085) - 0.0425) < 0.0165) * 1.0, sm(0.205, 0.213, np.abs(s)))
    sash = np.abs((s + (z - 1.22) * 0.72)) if False else None
    sf = np.where(front, s, -s)
    d2 = (np.abs(sf + (z - 1.20) * 0.72) < 0.058) * 1.0
    d2 = np.maximum(d2, sm(-0.002, 0.002, z - 1.462))
    ch = z - (1.27 - 0.62 * np.abs(s))
    d3 = ((ch > -0.05) & (ch < 0.035)) * 1.0
    d3 = np.maximum(d3, sm(0.214, 0.222, np.abs(s)))
    # An der Schulternaht treffen Vorder- und Rueckenteil: Muster enden davor, sonst zackt die Kante
    top = 1 - sm(1.405, 1.425, z)
    d1 = d1 * top
    d3 = d3 * top
    for k, d in enumerate((d0, d1, d2, d3)):
        Z[..., k] = np.where(tor, d, Z[..., k])
    # Aermel
    for r in (UV_SLEEVE_L, UV_SLEEVE_R):
        m = rect(U, V, r)
        t = (U - r[0]) / (r[2] - r[0]) * 0.25 - 0.02
        ph_ = (V - r[1]) / (r[3] - r[1])
        wv = 2.0 * fbm(U, V, 15, 21)
        fl = np.abs(np.sin(44 * t + 7 * np.sin(ph_ * 6.28) + wv)) ** 0.8
        H += np.where(m, (fl - 0.6) * 1.5 * sm(0.0, 0.05, t), 0)
        H -= np.where(m, 1.2 * np.exp(-((t - 0.178) / 0.0026) ** 2), 0)
        D *= np.where(m, 1 - 0.18 * np.exp(-((t - 0.178) / 0.0026) ** 2), 1)
        Z[..., 0] = np.where(m, 1.0, Z[..., 0])
        Z[..., 1] = np.where(m, sm(0.15, 0.154, t), Z[..., 1])
        Z[..., 2] = np.where(m, np.maximum(sm(0.13, 0.134, t) * (1 - sm(0.155, 0.159, t)), sm(0.195, 0.2, t)), Z[..., 2])
        Z[..., 3] = np.where(m, sm(0.075, 0.08, t) * (1 - sm(0.125, 0.13, t)), Z[..., 3])
    # Stutzen: oben Zierstreifen, gerippt
    m = rect(U, V, UV_SOCK)
    t = (V - UV_SOCK[1]) / (UV_SOCK[3] - UV_SOCK[1])       # 0 Oberkante, 1 Knoechel
    rib = np.sin(U * 2 * np.pi * 96)
    H += np.where(m, 0.45 * rib, 0)
    D *= np.where(m, 0.965 + 0.035 * rib, 1)
    band = (sm(0.09, 0.095, t) * (1 - sm(0.135, 0.14, t))) + (sm(0.16, 0.165, t) * (1 - sm(0.205, 0.21, t)))
    D *= np.where(m, 1 - 0.32 * sm(0.0, 0.015, 0.03 - t), 1)
    for k in range(4):
        Z[..., k] = np.where(m, band, Z[..., k])
    # Besatz (Kragen, Aermelsaum): Rippe, immer Zweitfarbe
    m = rect(U, V, UV_TRIM)
    H += np.where(m, 0.8 * np.sin(U * 2 * np.pi * 150), 0)
    for k in range(4):
        Z[..., k] = np.where(m, 1.0, Z[..., k])
    # Hose: Seitenstreifen, Bund, Faltenlinien; Grundfarbe setzt der Shader
    for r, k_ in ((UV_SHORTS_F, 1), (UV_SHORTS_B, -1)):
        m = rect(U, V, r)
        cx = 0.5 * (r[0] + r[2])
        x = (U - cx) / (r[2] - r[0]) * 0.62 * k_
        hz = 0.60 + (V - r[1]) / (r[3] - r[1]) * 0.47
        wv = 2.2 * fbm(U, V, 13, 31)
        fl = np.abs(np.sin(40 * x + wv + 4 * np.sin(hz * 7))) ** 0.8
        H += np.where(m, (fl - 0.6) * 1.4 * sm(0.92, 0.72, hz), 0)
        H += np.where(m, -0.9 * sm(1.018, 1.022, hz) * np.abs(np.sin(U * 2 * np.pi * 260)), 0)
        H -= np.where(m, 1.3 * np.exp(-((hz - 0.668) / 0.0026) ** 2), 0)
        D *= np.where(m, 1 - 0.18 * sm(1.018, 1.022, hz) * 0.0 - 0.16 * np.exp(-((hz - 0.668) / 0.0026) ** 2), 1)
        stripe = sm(0.206, 0.212, np.abs(x)) * (1 - sm(0.262, 0.268, np.abs(x)))
        for k in range(4):
            Z[..., k] = np.where(m, stripe, Z[..., k])
    # Nebenbei: Kanten der Inseln etwas ausweiten waere fuer Mipmaps nett, die Farben sind aber flach.
    N = to_normal(H, 1.1)
    save(np.repeat(D[..., None], 3, 2), "player_kit_detail.png", "RGB")
    save(N, "player_kit_normal.png", "RGB")
    save(Z, "player_kit_zones.png", "RGBA")


# ---------------------------------------------------------------------------
# Koerper-Atlas
# ---------------------------------------------------------------------------
UV_ARM = (0.00, 0.75, 0.25, 1.00)
UV_LEG = (0.25, 0.75, 0.50, 1.00)
UV_HAND = (0.50, 0.75, 0.625, 1.00)
UV_BLADE = (0.625, 0.75, 1.00, 1.00)
UV_HAIR = (0.00, 0.50, 0.50, 0.75)
UV_SHOE = (0.50, 0.50, 1.00, 0.75)
UV_SOLE = (0.50, 0.40, 1.00, 0.50)
UV_SHAFT = (0.00, 0.40, 0.50, 0.50)
UV_PAD = (0.00, 0.20, 0.50, 0.40)
UV_MASK = (0.50, 0.20, 1.00, 0.40)
UV_GLOVE = (0.00, 0.00, 0.50, 0.20)
UV_BAND = (0.50, 0.00, 1.00, 0.20)


def body_textures(n=1024):
    U, V = grid(n)
    A = np.ones((n, n, 3)) * 0.82
    M = np.zeros((n, n, 4))
    def put(r, rgb=None, mask=None):
        m = rect(U, V, r)
        if rgb is not None:
            for c in range(3):
                A[..., c] = np.where(m, rgb[..., c] if isinstance(rgb, np.ndarray) else rgb[c], A[..., c])
        if mask is not None:
            for c in range(4):
                if mask[c] is not None:
                    M[..., c] = np.where(m, mask[c] if not isinstance(mask[c], (int, float)) else float(mask[c]), M[..., c])
        return m
    # Haut: neutral mit leichter Tonungleichheit, Tint uebernimmt die Farbe
    sk = 0.93 + 0.07 * fbm(U, V, 30, 41, 3)
    skin = np.dstack([sk, sk * 0.985, sk * 0.97])
    # Haut und Gelenke: leicht rosiger an Knie und Ellbogen
    for r in (UV_ARM, UV_LEG, UV_HAND):
        put(r, skin, (1, 0, 0, 0))
    v_ = (V - UV_LEG[1]) / (UV_LEG[3] - UV_LEG[1])
    knee = np.exp(-((v_ - 0.62) / 0.13) ** 2) * rect(U, V, UV_LEG)
    A[..., 1] *= 1 - 0.05 * knee
    A[..., 2] *= 1 - 0.07 * knee
    # Haar: Straehnen laufen entlang v
    f1 = fbm(U * 60, V * 3, 6, 51, 4)
    f2 = fbm(U * 19, V * 2, 7, 57, 3)
    st = 0.58 + 0.75 * (f1 - 0.5) + 0.38 * (f2 - 0.5)
    r0 = rect(U, V, UV_HAIR)
    put(UV_HAIR, np.dstack([st, st, st]), (0, 1, 0, 0))
    # Schuh: Mesh-Obermaterial, Akzent-Streifen, Zehenkappe, Schnuerung
    r = UV_SHOE
    su, sv = (U - r[0]) / (r[2] - r[0]), (V - r[1]) / (r[3] - r[1])     # su: Ferse 0..Spitze 1; sv: Ring, 0.25 oben
    mesh = 0.86 + 0.09 * np.sign(np.sin(U * n * 1.6)) * np.sign(np.sin(V * n * 1.6))
    col = np.dstack([mesh, mesh, mesh * 1.0])
    top = np.exp(-((sv - 0.25) / 0.085) ** 2)
    toe = sm(0.76, 0.84, su)
    heel = sm(0.20, 0.13, su)
    lace_zone = (np.abs(sv - 0.25) < 0.055) & (su > 0.40) & (su < 0.78)
    lace = (np.sin(su * 92) > 0.15) * lace_zone
    col = col * (1 - 0.0 * top[..., None])
    ac = np.zeros_like(su)
    # Seitenstreifen beidseits, schraeg
    for c0 in (0.10, 0.40):
        q = (sv - c0) * (1 if c0 < 0.25 else -1) + (su - 0.52) * 0.34
        ac = np.maximum(ac, (np.abs(q) < 0.038) * (su > 0.26) * (su < 0.76))
    ac = np.maximum(ac, heel)
    ac = np.maximum(ac, toe * sm(0.06, 0.11, np.abs(sv - 0.25)) * 0.0)
    cap = toe * 0.9
    col = col * (1 - cap[..., None]) + 0.92 * cap[..., None]
    col = col * (1 - lace_zone[..., None] * 0.55)
    col = col * (1 - lace[..., None]) + 0.97 * lace[..., None]
    put(UV_SHOE, col, (0, 0, ac, 0))
    put((0.875, 0.70, 1.0, 0.75), np.ones((n, n, 3)) * 0.32, (0, 0, 0, 0))
    # Sohle: heller Gummi mit dunkler Trittkante
    r = UV_SOLE
    sv = (V - r[1]) / (r[3] - r[1])
    so = 0.90 - 0.45 * (np.abs(sv - 0.75) < 0.22)
    so = so - 0.35 * np.exp(-((np.abs(sv - 0.75) - 0.25) / 0.02) ** 2)
    put(UV_SOLE, np.dstack([so, so * 0.97, so * 0.92]), (0, 0, 0, 0))
    # Schaft: Griffband oben, darunter Karbon mit Zierstreifen; A = Schlaegerfarbe
    r = UV_SHAFT
    su, sv = (U - r[0]) / (r[2] - r[0]), (V - r[1]) / (r[3] - r[1])
    L = su * 1.05
    tape = sm(0.335, 0.33, L)
    wrap = 0.17 + 0.05 * (np.sin((su * 90 + sv * 6.28) * 1.0) > 0.0)
    carbon = 0.11 + 0.035 * ((np.sin(U * n * 1.5) * np.sin(V * n * 1.5)) > 0)
    col = carbon * (1 - tape) + wrap * tape
    deco = (np.abs((L - 0.46) - (sv * 0.08)) < 0.05) * 1.0 + (np.abs((L - 0.72) + (sv * 0.08)) < 0.035) * 1.0 + (L > 0.965)
    deco = np.clip(deco, 0, 1)
    colr = col * (1 - deco) + 0.92 * deco
    put(UV_SHAFT, np.dstack([colr, colr, colr]), (0, 0, 0, deco))
    # Schaufel: glatter Kunststoff, leichte Glanzlinie
    r = UV_BLADE
    su, sv = (U - r[0]) / (r[2] - r[0]), (V - r[1]) / (r[3] - r[1])
    b = 0.90 + 0.05 * np.sin(su * 40) * 0.2
    put(UV_BLADE, np.dstack([b, b, b]), (0, 0, 0, 1))
    # Torwart: Schaumpolster mit Steppung, helle Schale, Handschuh
    r = UV_PAD
    su, sv = (U - r[0]) / (r[2] - r[0]), (V - r[1]) / (r[3] - r[1])
    q = np.abs(np.sin(su * 3.14 * 10)) ** 0.5 * np.abs(np.sin(sv * 3.14 * 6)) ** 0.5
    put(UV_PAD, np.dstack([0.55 + 0.4 * q] * 3), (0, 0, 1, 0))
    put(UV_MASK, np.ones((n, n, 3)) * 0.92, (0, 0, 0, 0))
    r = UV_GLOVE
    su, sv = (U - r[0]) / (r[2] - r[0]), (V - r[1]) / (r[3] - r[1])
    put(UV_GLOVE, np.dstack([0.62 + 0.3 * (np.sin(su * 60) > 0) * 0.3] * 3), (0, 0, 1, 0))
    put(UV_BAND, np.ones((n, n, 3)) * 0.9, (0, 0, 1, 0))
    save(A, "player_body_albedo.png", "RGB")
    save(M, "player_body_mask.png", "RGBA")


# ---------------------------------------------------------------------------
# Kopf: zylindrische Abwicklung (Azimut, Hoehe). Feldgestuetzt, damit Schatten und
# Gesichtszuege dort liegen, wo die Geometrie sie hat.
# ---------------------------------------------------------------------------
def head_surface(az, z):
    """Oberflaechenpunkte und Normalen in der Abwicklung."""
    sh = az.shape
    P = radial_surface(az, z)
    e = 0.0012
    g = np.zeros_like(P)
    for k in range(3):
        d = np.zeros(3); d[k] = e
        g[:, k] = head_field(P + d) - head_field(P - d)
    g /= np.linalg.norm(g, axis=1, keepdims=True) + 1e-9
    return P.reshape(*sh, 3), g.reshape(*sh, 3)


def head_textures(n=1024):
    U, V = grid(n)
    az = (U - 0.5) * 2 * np.pi
    z = 1.40 + V * 0.42
    P, N = head_surface(az, z)
    x, y = P[..., 0], P[..., 1]
    ax = np.abs(x)
    # Verdeckung aus dem Feld: Punkte entlang der Normalen sollten frei werden
    occ = np.zeros_like(x)
    for dist, w in ((0.004, 0.5), (0.009, 0.3), (0.016, 0.2)):
        Q = (P + N * dist).reshape(-1, 3)
        occ += w * np.clip(1 - head_field(Q).reshape(x.shape) / dist, 0, 1)
    ao = 1 - 0.72 * occ
    A = np.ones((n, n, 3)) * ao[..., None]
    M = np.zeros((n, n, 4))
    M[..., 0] = 1.0
    grain = 0.97 + 0.05 * fbm(U, V, 80, 61, 3)
    A *= grain[..., None]
    # Durchblutung: Wangen, Nase, Ohren, Lippenrand
    blush = np.exp(-(((ax - 0.050) / 0.024) ** 2 + ((z - 1.640) / 0.022) ** 2)) * 0.8
    blush += np.exp(-((x / 0.016) ** 2 + ((z - 1.640) / 0.018) ** 2)) * 0.7
    blush += sm(0.072, 0.082, ax) * sm(1.60, 1.625, z) * (1 - sm(1.685, 1.70, z)) * 0.8
    blush = np.clip(blush, 0, 1) * (y < 0.03)
    A[..., 1] *= 1 - 0.075 * blush
    A[..., 2] *= 1 - 0.10 * blush
    # Lippen
    uz = 1.6095; lz = 1.5910; mz = 1.5995
    up = np.exp(-((x / 0.0225) ** 4)) * sm(mz, mz + 0.0015, z) * (1 - sm(1.6115 - 0.0045 * np.exp(-(x / 0.008) ** 2) * 0 + 0.003 * (1 - (x / 0.022) ** 2).clip(0, 1), 1.617, z))
    lo = np.exp(-((x / 0.0195) ** 4)) * sm(mz - 0.0145, mz - 0.0095, z) * (1 - sm(mz - 0.0015, mz, z))
    lip = np.clip(up + lo, 0, 1) * (y < -0.06)
    A[..., 0] = A[..., 0] * (1 - 0.10 * lip)
    A[..., 1] = A[..., 1] * (1 - 0.30 * lip)
    A[..., 2] = A[..., 2] * (1 - 0.26 * lip)
    ml = np.exp(-((z - mz) / 0.0011) ** 2) * np.exp(-(x / 0.0265) ** 4) * (y < -0.06)
    A *= (1 - 0.72 * ml)[..., None]
    # Augen
    for s in (1, -1):
        ex = (x - s * EYE[0]) / 0.0122
        ez = z - EYE[1] - 0.0007
        # Mandelform: Oberlid gewoelbt, Unterlid flacher, aeusserer Winkel hoeher
        tilt = 0.0009 * ex * s
        top = 0.0060 * (1 - ex ** 2).clip(0, 1) ** 0.62 + tilt
        bot = -0.0042 * (1 - ex ** 2).clip(0, 1) ** 0.75 + tilt
        eye = (ez - tilt < top - tilt) & (ez > bot) & (np.abs(ex) < 1) & (y < -0.04)
        soft = sm(0.0, 0.0009, top - ez) * sm(0.0, 0.0007, ez - bot) * (np.abs(ex) < 1) * (y < -0.04)
        ir = np.hypot((x - s * (EYE[0] - 0.0005)) / 0.0058, (z - EYE[1] - 0.0003) / 0.0058)
        sclera = np.array((0.90, 0.88, 0.85))
        iris = np.stack([0.20 + 0.10 * (ir < 0.75), 0.13 + 0.05 * (ir < 0.75), 0.09 + 0.02 * (ir < 0.75)], -1)
        col = sclera * (1 - sm(0.95, 0.85, ir))[..., None] + iris * sm(0.95, 0.85, ir)[..., None]
        col = col * (1 - sm(0.42, 0.34, ir))[..., None] + np.array((0.02, 0.02, 0.025)) * sm(0.42, 0.34, ir)[..., None]
        hl = np.exp(-(((x - s * EYE[0] + 0.0018) / 0.0011) ** 2 + ((z - EYE[1] - 0.0022) / 0.0011) ** 2))
        col = col + 0.75 * hl[..., None]
        shade = 1 - 0.38 * sm(0.0, 0.0045, ez + 0.0002)            # Oberlid wirft Schatten
        col = col * shade[..., None]
        for c in range(3):
            A[..., c] = A[..., c] * (1 - soft) + col[..., c] * soft
        M[..., 0] = M[..., 0] * (1 - soft)
        # Wimpernkante und Lidfalte
        lash = np.exp(-((ez - top - 0.0003) / 0.00085) ** 2) * (np.abs(ex) < 1.14) * (y < -0.04)
        A *= (1 - 0.86 * lash)[..., None]
        low = np.exp(-((ez - bot + 0.0002) / 0.0006) ** 2) * (np.abs(ex) < 1.0) * (y < -0.04)
        A *= (1 - 0.30 * low)[..., None]
        crease = np.exp(-((ez - top - 0.0040) / 0.0009) ** 2) * (np.abs(ex) < 1.0) * (y < -0.04)
        A *= (1 - 0.26 * crease)[..., None]
        # Braue
        bx = (x * s)
        t = np.clip((bx - 0.010) / 0.050, 0, 1)
        cz = 1.7005 + 0.0078 * np.sin(np.clip(t, 0, 1) ** 0.72 * np.pi) - 0.0030 * t
        th = 0.0040 * (1 - t ** 1.6) + 0.0009
        strand = 0.65 + 0.7 * (fbm(U * 90, V * 22, 6, 71 + s, 3) - 0.5)
        br = sm(th, th * 0.55, np.abs(z - cz)) * (bx > 0.009) * (bx < 0.062) * (y < -0.03) * np.clip(strand + 0.35, 0, 1)
        M[..., 1] = np.maximum(M[..., 1], br)
    # Bart: Kinn, Oberlippe, Kieferlinie bis zum Ohr, ausgespart um Mund und Wange
    jaw = sm(1.640, 1.606, z - np.where(ax > 0.03, (ax - 0.03) * 0.75, 0)) * (y < 0.03)
    cheek = 1 - np.exp(-(((ax - 0.040) / 0.022) ** 2 + ((z - 1.626) / 0.020) ** 2))
    lipgap = 1 - np.exp(-((x / 0.0285) ** 4 + ((z - mz) / 0.0145) ** 4))
    below = sm(1.530, 1.555, z)
    b = jaw * cheek * lipgap * below * (0.80 + 0.9 * (noise2(U, V, 420, 81) * 0.6 + noise2(U, V, 260, 83) * 0.4 - 0.5))
    M[..., 2] = np.clip(b, 0, 1)
    # Stoppelhaar: bis zur Haarlinie, weich auslaufend
    hl_az = [0, 25, 55, 78, 95, 110, 124, 150, 180]
    hl_z = [1.750, 1.746, 1.730, 1.702, 1.702, 1.696, 1.624, 1.586, 1.580]
    deg = np.degrees(np.abs(az))
    hline = np.interp(deg, hl_az, hl_z)
    sc = sm(0.0, 0.006, z - hline + 0.0035 * (fbm(U, V, 120, 91, 2) - 0.5) * 2)
    M[..., 3] = np.clip(sc, 0, 1) * (0.86 + 0.14 * fbm(U, V, 200, 95, 2))
    save(A, "player_head_albedo.png", "RGB")
    save(M, "player_head_mask.png", "RGBA")


# ---------------------------------------------------------------------------
# Rueckentext: Glyphen als weiches Feld (Alpha), Zellgroesse fest, Laufweiten in JSON
# ---------------------------------------------------------------------------
GLYPHS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÜÉÈÁÀÅČŠŽŘĚŇĎŤŮÝÍÓÚÑØÆŁĆŃŚ-. '"


def glyph_atlas():
    path = None
    for c in ("/usr/share/fonts/julietaula-montserrat-fonts/Montserrat-ExtraBold.otf",
              "/usr/share/fonts/open-sans/OpenSans-ExtraBold.ttf", "/usr/share/fonts/open-sans/OpenSans-Bold.ttf"):
        if os.path.exists(c):
            path = c
            break
    size, cell, cols = 96, 128, 12
    font = ImageFont.truetype(path, size)
    rows = math.ceil(len(GLYPHS) / cols)
    im = Image.new("L", (cols * cell, rows * cell), 0)
    d = ImageDraw.Draw(im)
    adv = {}
    for i, ch in enumerate(GLYPHS):
        x, y = (i % cols) * cell, (i // cols) * cell
        w = font.getlength(ch)
        d.text((x + (cell - w) / 2, y + cell * 0.91), ch, fill=255, font=font, anchor="ls")
        adv[ch] = round(w / cell, 4)
    blur = np.asarray(im.filter(ImageFilter.GaussianBlur(3.2)), float) / 255
    rgba = np.ones((im.height, im.width, 4))
    rgba[..., 3] = np.clip(blur, 0, 1)
    save(rgba, "player_glyphs.png", "RGBA")
    with open(os.path.join(OUT, "player_glyphs.json"), "w") as f:
        json.dump({"chars": GLYPHS, "cell": cell, "cols": cols, "adv": adv}, f, ensure_ascii=False)


if __name__ == "__main__":
    which = sys.argv[1:] or ["kit", "body", "head", "glyph"]
    if "kit" in which:
        kit_textures()
    if "body" in which:
        body_textures()
    if "head" in which:
        head_textures()
    if "glyph" in which:
        glyph_atlas()
