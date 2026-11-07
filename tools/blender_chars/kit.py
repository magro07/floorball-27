"""Spielkleidung: Trikot, Hose, Stutzen. Dicht modelliert, Falten als Verschiebung, dann reduziert.
Die UV-Lage steht hier und in tex_chars.py (gleiche Bereiche)."""
import math
import numpy as np
import bpy, bmesh
from mathutils import Vector
from chars_lib import *
from chars_lib import _sm
from parts import *

KS = 0.8333                      # UV je Meter auf Brust und Ruecken
Z0 = 0.85                        # Hoehe von v = 0.40
UV_SLEEVE_L = (0.00, 0.22, 0.25, 0.40)
UV_SLEEVE_R = (0.25, 0.22, 0.50, 0.40)
UV_SOCK = (0.00, 0.00, 0.25, 0.22)
UV_TRIM = (0.25, 0.00, 0.50, 0.22)
UV_SHORTS_F = (0.50, 0.00, 0.75, 0.40)
UV_SHORTS_B = (0.75, 0.00, 1.00, 0.40)

NECK_N = (0, -0.30, 0.95)

TORSO = {
    "m": [(0, 0.012, 0.88, 0.203, 0.150, 0.158, 2.3), (0, 0.008, 0.98, 0.200, 0.144, 0.152, 2.3),
          (0, 0.005, 1.08, 0.190, 0.134, 0.141, 2.3), (0, 0.002, 1.18, 0.188, 0.134, 0.134, 2.3),
          (0, 0.000, 1.30, 0.204, 0.141, 0.132, 2.3), (0, 0.004, 1.385, 0.206, 0.126, 0.130, 2.3),
          (0, 0.010, 1.450, 0.166, 0.100, 0.112, 2.2), (0, 0.014, 1.495, 0.098, 0.078, 0.090, 2.1),
          (0, 0.016, 1.530, 0.074, 0.068, 0.074, 2.0)],
    "f": [(0, 0.012, 0.88, 0.196, 0.143, 0.164, 2.3), (0, 0.008, 0.98, 0.190, 0.134, 0.158, 2.3),
          (0, 0.005, 1.08, 0.166, 0.120, 0.135, 2.3), (0, 0.004, 1.16, 0.156, 0.118, 0.124, 2.3),
          (0, 0.000, 1.27, 0.172, 0.146, 0.122, 2.3), (0, 0.004, 1.36, 0.182, 0.136, 0.122, 2.3),
          (0, 0.010, 1.445, 0.150, 0.098, 0.104, 2.2), (0, 0.014, 1.495, 0.090, 0.074, 0.084, 2.1),
          (0, 0.016, 1.530, 0.068, 0.064, 0.070, 2.0)],
}
SLEEVE = {
    "m": [(-0.05, 0.056, 0.058, 0.060), (0.0, 0.068, 0.066, 0.068), (0.05, 0.068, 0.068, 0.066),
          (0.12, 0.0645, 0.066, 0.062), (0.25, 0.061, 0.0615, 0.058)],
    "f": [(-0.05, 0.048, 0.050, 0.052), (0.0, 0.058, 0.057, 0.059), (0.05, 0.058, 0.058, 0.057),
          (0.12, 0.0555, 0.057, 0.054), (0.25, 0.053, 0.0535, 0.051)],
}
YOKE = {
    "m": [(-0.255, 0.002, 1.418, 0.030, 0.042, 0.042), (-0.205, 0.002, 1.425, 0.072, 0.068, 0.070),
          (-0.12, 0.004, 1.428, 0.056, 0.086, 0.096), (0.0, 0.010, 1.436, 0.050, 0.092, 0.104),
          (0.12, 0.004, 1.428, 0.056, 0.086, 0.096), (0.205, 0.002, 1.425, 0.072, 0.068, 0.070),
          (0.255, 0.002, 1.418, 0.030, 0.042, 0.042)],
    "f": [(-0.235, 0.002, 1.418, 0.026, 0.036, 0.036), (-0.190, 0.002, 1.425, 0.062, 0.058, 0.060),
          (-0.11, 0.004, 1.428, 0.052, 0.080, 0.088), (0.0, 0.010, 1.436, 0.046, 0.086, 0.096),
          (0.11, 0.004, 1.428, 0.052, 0.080, 0.088), (0.190, 0.002, 1.425, 0.062, 0.058, 0.060),
          (0.235, 0.002, 1.418, 0.026, 0.036, 0.036)],
}


def torso_arc(x, y, a=0.195, b=0.135):
    """Bogenlaenge von der vorderen/hinteren Mittellinie: Brust und Ruecken werden unverzerrt abgewickelt."""
    t = np.linspace(0, np.pi, 361)
    r = 1 / np.sqrt(np.sin(t) ** 2 / a ** 2 + np.cos(t) ** 2 / b ** 2)
    px, py = r * np.sin(t), r * np.cos(t)
    S = np.concatenate([[0], np.cumsum(np.hypot(np.diff(px), np.diff(py)))])
    th = np.arctan2(np.abs(x), -y)                 # 0 vorn, pi hinten
    s = np.interp(th, t, S)
    return np.sign(x) * s, np.sign(x) * (S[-1] - s), th


def jersey_uv(ob):
    me = ob.data
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    V = verts(ob)
    sf, sb, th = torso_arc(V[:, 0], V[:, 1])
    vv = 0.40 + (V[:, 2] - Z0) * KS
    for poly in me.polygons:
        ids = list(poly.vertices)
        c = V[ids].mean(0)
        s = 1 if c[0] > 0 else -1
        ad = ARM_DIR_L * (s, 1, 1)
        v_ = c - arm_point(s, 0)
        t = v_ @ ad
        rad = np.linalg.norm(v_ - ad * t)
        sleeve = abs(c[0]) > 0.19 and t > 0.015 and rad < 0.105
        if sleeve:
            r = UV_SLEEVE_L if s > 0 else UV_SLEEVE_R
            e1 = np.cross(ad, (0, 1, 0)); e1 /= np.linalg.norm(e1)
            e2 = np.cross(ad, e1)
            W = V[ids] - arm_point(s, 0)
            tt = W @ ad
            ph = np.arctan2(W @ e2 * 1.0, W @ e1 * s)
            ph = (ph + 2 * np.pi) % (2 * np.pi)
            if ph.max() - ph.min() > np.pi:
                ph = np.where(ph < np.pi, ph + 2 * np.pi, ph)
                ph = ph - 2 * np.pi * (ph.mean() > 2 * np.pi)
            for li, a, b in zip(poly.loop_indices, tt, ph):
                uu = r[0] + (r[2] - r[0]) * np.clip((a + 0.02) / 0.25, 0, 1)
                wv = r[1] + (r[3] - r[1]) * (b / (2 * np.pi))
                uv.data[li].uv = (float(uu), float(wv))
            continue
        front = c[1] < 0.004
        for li, i in zip(poly.loop_indices, ids):
            if front:
                uu = 0.25 + sf[i] * KS
            else:
                uu = 0.75 - sb[i] * KS
            uv.data[li].uv = (float(np.clip(uu, 0.002, 0.998)), float(np.clip(vv[i], 0.40, 0.998)))


def shorts_uv(ob):
    me = ob.data
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    V = verts(ob)
    for poly in me.polygons:
        ids = list(poly.vertices)
        c = V[ids].mean(0)
        r = UV_SHORTS_F if c[1] < 0.006 else UV_SHORTS_B
        for li, i in zip(poly.loop_indices, ids):
            p = V[i]
            vv = r[1] + (r[3] - r[1]) * np.clip((p[2] - 0.60) / 0.47, 0, 1)
            k = 1 if r is UV_SHORTS_F else -1
            uu = 0.5 * (r[0] + r[2]) + k * (r[2] - r[0]) * np.clip(p[0] / 0.62, -0.5, 0.5)
            uv.data[li].uv = (float(uu), float(vv))


def jersey_folds(V, N, k=1.0):
    """Faltenfeld (Meter entlang der Normalen). Fall vom Brustkorb zum Saum, Zug von der Achsel
    zur Huefte, Stauchung ueber der Taille. Rundliche Bergruecken, scharfe Taeler wie echter Stoff."""
    x, y, z = V.T
    a = np.arctan2(x, -y)
    w1 = 1.1 * np.sin(2.3 * a + 6.0 * z + 1.3) + 0.7 * np.sin(4.1 * a - 7.0 * z)
    drape = np.abs(np.sin(2.8 * a + 0.55 * w1)) * 0.80 + np.abs(np.sin(4.9 * a + 1.9 + 0.8 * w1)) * 0.42
    # Weiche Funktionsfaser: flache Falten, sonst wirkt das Trikot im Spiel fleckig und beulig.
    d = 0.012 * (drape - 0.72) * _sm(1.34, 0.98, z)
    # Zug von den Achseln nach innen unten
    for s in (1, -1):
        A = np.array((s * 0.17, 0.0, 1.31))
        rx, rz = x - A[0], z - A[2]
        r = np.hypot(rx, rz)
        ph = np.arctan2(rz, rx * s)
        fan = np.abs(np.sin(7.5 * ph + 1.1 * np.sin(r * 18) + 0.7 * s))
        e = _sm(0.03, 0.09, r) * (1 - _sm(0.16, 0.32, r)) * (rz < 0.01) * (x * s > -0.03)
        d += 0.0060 * (fan - 0.6) * e
    # Stauchung an der Taille, vor allem seitlich
    wst = np.exp(-((z - 1.10) / 0.075) ** 2)
    roll = np.abs(np.sin(32 * z + 1.7 * np.sin(2.7 * a) + 1.2 * np.sin(5.1 * a + 2)))
    d += 0.0045 * (roll - 0.62) * wst * (0.45 + 0.55 * np.abs(np.sin(a)))
    # Schulterblaetter ziehen quer ueber den Ruecken
    bk = _sm(0.02, 0.09, y) * np.exp(-((z - 1.33) / 0.08) ** 2)
    d += 0.0045 * (np.abs(np.sin(20 * z + 5 * x)) - 0.6) * bk
    return d * k


def make_jersey(g, target=2700):
    p = [loft(TORSO[g], n=36, sub=3)]
    for s in (1, -1):
        p.append(arm_loft(s, SLEEVE[g], n=20, sub=3))
    p.append(loft(YOKE[g], n=16, sub=2, fwd=(0, -1, 0)))
    ob = merged("jersey", p)
    remesh(ob, 0.0062, smooth=26, factor=0.55)
    keep_largest(ob)
    if g == "f":
        V, N = verts(ob), normals(ob)
        # Brust: weiche Woelbung im Stoff statt Einschnitt
        for s in (1, -1):
            r2 = ((V[:, 0] - s * 0.085) / 0.082) ** 2 + ((V[:, 2] - 1.285) / 0.078) ** 2
            V = V + N * (0.018 * np.exp(-r2) * _sm(-0.02, -0.08, V[:, 1]))[:, None]
        set_verts(ob, V)
    V, N = verts(ob), normals(ob)
    d = jersey_folds(V, N)
    # Saum faellt unregelmaessig
    a = np.arctan2(V[:, 0], -V[:, 1])
    hem = 0.012 * (np.sin(3 * a + 0.5) * 0.6 + np.sin(5.3 * a + 1.8) * 0.4)
    V2 = V + N * d[:, None]
    set_verts(ob, V2)
    cutz = 0.925
    me = ob.data
    Vz = verts(ob)
    Vz[:, 2] += hem * _sm(1.02, 0.92, Vz[:, 2])
    set_verts(ob, Vz)
    cut(ob, (0, 0, cutz), (0, 0, -1))
    cut_mask(ob, (0, 0.014, 1.507), NECK_N, lambda c: abs(c[0]) < 0.135 and c[2] > 1.40)
    for s in (1, -1):
        Sh, ad = arm_point(s, 0), ARM_DIR_L * (s, 1, 1)
        def mask(c, Sh=Sh, ad=ad, s=s):
            v = c - Sh
            t = v @ ad
            return c[0] * s > 0.13 and np.linalg.norm(v - ad * t) < 0.115 and t > 0.05
        cut_mask(ob, Sh + ad * 0.215, ad, mask)
    hi = bpy.data.objects.new("jersey_hi", ob.data.copy())
    bpy.context.scene.collection.objects.link(hi)
    decimate(ob, target)
    transfer_normals(ob, hi)
    bpy.data.objects.remove(hi)
    rim(ob, depth=0.016)
    jersey_uv(ob)
    # Kragen und Aermelsaum als eigene Baender
    nc = np.array((0, 0.014, 1.507)); nn = np.array(NECK_N) / np.linalg.norm(NECK_N)
    def cs(k, rx, rf, rb):
        return (*(nc + nn * k), rx, rf, rb, 2.1)
    w = 1.0 if g == "m" else 0.95
    col = loft_ob("collar", [cs(-0.004, 0.088 * w, 0.0795, 0.086), cs(0.004, 0.0795 * w, 0.0735, 0.0795), cs(0.012, 0.0725 * w, 0.0695, 0.0750)],
                  n=18, sub=1, mat="kit", wmode=BODY, rect=(UV_TRIM[0], UV_TRIM[1] + 0.11, UV_TRIM[2], UV_TRIM[3]), cap0=False, cap1=False, fwd=(0, -1, -0.3))
    rim(col, depth=0.01, inset=0.002)
    out = [finish(ob, "kit", BODY), col]
    sl = SLEEVE[g]
    r0 = sl[-1][1]; f0 = sl[-1][2]; b0 = sl[-1][3]
    for s in (1, -1):
        c = arm_ob(s, [(0.185, r0 - 0.0035, f0 - 0.0035, b0 - 0.0035), (0.200, r0 + 0.0005, f0 + 0.0005, b0 + 0.0005),
                       (0.2155, r0 - 0.0025, f0 - 0.0025, b0 - 0.0025)], "cuff", "kit", rect=(UV_TRIM[0], UV_TRIM[1], UV_TRIM[2], UV_TRIM[1] + 0.11),
                   n=14, sub=1, cap0=False, cap1=False)
        rim(c, depth=0.01, inset=0.002)
        out.append(c)
    return out


def make_shorts(g, target=800):
    w = 1.0 if g == "m" else 1.0
    if g == "m":
        pel = [(0, 0.006, 1.075, 0.170, 0.112, 0.122, 2.4), (0, 0.008, 1.00, 0.182, 0.118, 0.134, 2.4),
               (0, 0.010, 0.92, 0.188, 0.122, 0.142, 2.4), (0, 0.010, 0.86, 0.184, 0.116, 0.128, 2.4)]
        legs = lambda s: [(s * 0.094, 0.006, 0.93, 0.094, 0.110, 0.124), (s * 0.106, 0.002, 0.80, 0.097, 0.110, 0.114),
                          (s * 0.118, -0.001, 0.68, 0.094, 0.104, 0.106), (s * 0.122, -0.002, 0.58, 0.094, 0.106, 0.108)]
    else:
        pel = [(0, 0.006, 1.075, 0.158, 0.106, 0.124, 2.4), (0, 0.008, 1.00, 0.180, 0.112, 0.144, 2.4),
               (0, 0.010, 0.92, 0.192, 0.118, 0.150, 2.4), (0, 0.010, 0.86, 0.188, 0.112, 0.134, 2.4)]
        legs = lambda s: [(s * 0.096, 0.006, 0.93, 0.096, 0.108, 0.128), (s * 0.106, 0.002, 0.80, 0.094, 0.100, 0.110),
                          (s * 0.114, -0.001, 0.70, 0.087, 0.092, 0.098), (s * 0.118, -0.002, 0.60, 0.085, 0.090, 0.095)]
    p = [loft(pel, n=28, sub=3)]
    for s in (1, -1):
        p.append(loft(legs(s), n=24, sub=3))
    ob = merged("shorts", p)
    remesh(ob, 0.0068, smooth=10, factor=0.5)
    keep_largest(ob)
    V, N = verts(ob), normals(ob)
    a = np.arctan2(V[:, 0] - np.sign(V[:, 0]) * 0.1, -V[:, 1])
    fall = np.abs(np.sin(3.1 * a + 1.3 * np.sin(4.5 * V[:, 2]) + 0.5)) * 0.8 + np.abs(np.sin(5.2 * a + 1.5)) * 0.35
    d = 0.015 * (fall - 0.6) * _sm(0.88, 0.70, V[:, 2])
    # Zug aus dem Schritt zur Beinvorderseite
    r = np.hypot(V[:, 0], V[:, 2] - 0.84)
    ph = np.arctan2(V[:, 2] - 0.84, np.abs(V[:, 0]))
    d += 0.0065 * (np.abs(np.sin(9 * ph + 3 * r)) - 0.6) * _sm(0.03, 0.08, r) * (1 - _sm(0.16, 0.26, r)) * _sm(0.0, -0.06, V[:, 1])
    set_verts(ob, V + N * d[:, None])
    cut(ob, (0, 0, 1.055), (0, 0, 1))
    Vz = verts(ob)
    a = np.arctan2(Vz[:, 0], -Vz[:, 1])
    Vz[:, 2] += 0.008 * np.sin(4 * a + 1) * _sm(0.72, 0.64, Vz[:, 2])
    set_verts(ob, Vz)
    cut(ob, (0, 0, 0.635 if g == "m" else 0.665), (0, 0, -1))
    hi = bpy.data.objects.new("shorts_hi", ob.data.copy())
    bpy.context.scene.collection.objects.link(hi)
    decimate(ob, target)
    transfer_normals(ob, hi)
    bpy.data.objects.remove(hi)
    rim(ob, depth=0.014)
    shorts_uv(ob)
    return finish(ob, "kit", BODY)


def make_legs(g):
    out = []
    skin = LEG_SKIN_M if g == "m" else LEG_SKIN_F
    k = 1.0 if g == "m" else 0.92
    for s in (1, -1):
        out.append(leg_ob(s, skin, "leg", "body", rect=UV_LEG, n=12, sub=1, cap0=False, cap1=False))
        sock = [(0.432, 0.0495, 0.0465, 0.0555), (0.425, 0.0545, 0.0505, 0.0620), (0.385, 0.0562, 0.0505, 0.0725),
                (0.35, 0.0555, 0.0495, 0.0740), (0.30, 0.0510, 0.0485, 0.0650), (0.23, 0.0420, 0.0445, 0.0500),
                (0.17, 0.0350, 0.0395, 0.0400), (0.125, 0.0320, 0.0360, 0.0385), (0.10, 0.0335, 0.0405, 0.0430), (0.075, 0.0345, 0.0440, 0.0470)]
        sock = [(z, a * k, b * k, c * k) for z, a, b, c in sock]
        out.append(leg_ob(s, sock, "sock", "kit", rect=UV_SOCK, n=12, sub=1, cap0=False, cap1=False))
        out += shoe(s)
    return out


def make_arms(arm, g):
    out = []
    skin = ARM_SKIN_M if g == "m" else ARM_SKIN_F
    k = 1.0 if g == "m" else 0.9
    for s, tag in ((1, "L"), (-1, "R")):
        out.append(arm_ob(s, skin, "arm", "body", rect=UV_ARM, n=10, sub=1, cap0=False, cap1=False))
        Rm = arm.data.bones["hand_" + tag].matrix_local
        ob = merged("hand", hand_geo(s, Rm, scale=1.0 if g == "m" else 0.93))
        uv_flat(ob, UV_HAND, (1, 2))
        out.append(finish(ob, "body", HAND))
    return out
