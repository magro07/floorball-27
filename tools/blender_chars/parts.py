"""Koerperteile, die Feldspieler und Torwart teilen."""
import math
import numpy as np
import bpy, bmesh
from mathutils import Vector
from chars_lib import *
from chars_lib import _sm


def _gauss(V, cx, cz, sx, sz, sym=True):
    x = np.abs(V[:, 0]) if sym else V[:, 0]
    return np.exp(-((x - cx) / sx) ** 2 - ((V[:, 2] - cz) / sz) ** 2)


def head_dense():
    """Dichter Kopf inkl. Hals, Nase, Ohren, Mimik-Relief."""
    sk = [(0, -0.052, 1.560, 0.016, 0.014, 0.018),
          (0, -0.044, 1.570, 0.042, 0.030, 0.045),
          (0, -0.026, 1.595, 0.0625, 0.052, 0.075),
          (0, -0.014, 1.630, 0.0715, 0.069, 0.088),
          (0, -0.004, 1.672, 0.0745, 0.082, 0.095),
          (0, 0.000, 1.715, 0.077, 0.089, 0.098),
          (0, 0.002, 1.750, 0.070, 0.079, 0.089),
          (0, 0.002, 1.775, 0.050, 0.056, 0.065),
          (0, 0.002, 1.788, 0.022, 0.024, 0.030)]
    parts = [loft(sk, n=28, sub=3)]
    parts.append(loft([(0, 0.022, 1.40, 0.105, 0.090, 0.095), (0, 0.020, 1.455, 0.090, 0.082, 0.086), (0, 0.016, 1.50, 0.0675, 0.0635, 0.069),
                       (0, 0.014, 1.56, 0.059, 0.055, 0.062), (0, 0.012, 1.62, 0.056, 0.05, 0.060)], n=20, sub=2))
    nose = [(0, -0.076, 1.692, 0.0085, 0.005, 0.012), (0, -0.081, 1.670, 0.0085, 0.0065, 0.012),
            (0, -0.0925, 1.648, 0.0105, 0.0085, 0.012), (0, -0.0885, 1.636, 0.0150, 0.0080, 0.014),
            (0, -0.076, 1.630, 0.0110, 0.005, 0.012)]
    parts.append(loft(nose, n=12, sub=3, fwd=(0, -1, 0.3)))
    for s in (1, -1):
        ear = [(s * 0.0765, 0.018, 1.625, 0.0045, 0.008, 0.008),
               (s * 0.0815, 0.014, 1.645, 0.0065, 0.014, 0.015),
               (s * 0.0835, 0.016, 1.668, 0.0065, 0.017, 0.018),
               (s * 0.0835, 0.020, 1.690, 0.0055, 0.014, 0.016),
               (s * 0.0805, 0.024, 1.702, 0.0035, 0.006, 0.006)]
        parts.append(loft(ear, n=10, sub=2, fwd=(0, -1, 0)))
    ob = merged("head", parts)
    remesh(ob, 0.0035, smooth=5, factor=0.5)
    keep_largest(ob)
    cut(ob, (0, 0, 1.405), (0, 0, -1))
    V, N = verts(ob), normals(ob)
    front = _sm(-0.015, -0.05, V[:, 1])
    d = np.zeros(len(V))
    d += -0.0085 * _gauss(V, 0.034, 1.682, 0.020, 0.0125)      # Augenhoehlen
    d += 0.0042 * _gauss(V, 0.035, 1.702, 0.030, 0.0065)       # Brauenbogen
    d += 0.0040 * _gauss(V, 0.052, 1.645, 0.022, 0.018)        # Wangenknochen
    d += 0.0035 * _gauss(V, 0.0, 1.609, 0.019, 0.0055, False)  # Oberlippe
    d += 0.0040 * _gauss(V, 0.0, 1.5945, 0.016, 0.0048, False) # Unterlippe
    d += -0.0030 * _gauss(V, 0.0, 1.6015, 0.024, 0.0016, False)
    d += -0.0020 * _gauss(V, 0.0, 1.585, 0.018, 0.004, False)
    d += 0.0045 * _gauss(V, 0.0, 1.5665, 0.019, 0.010, False)  # Kinn
    d += -0.0025 * _gauss(V, 0.028, 1.625, 0.007, 0.022)       # Nasolabial
    V = V + N * (d * front)[:, None]
    set_verts(ob, V)
    return ob


def surface_y(V, x, z):
    k = np.argmin((V[:, 0] - x) ** 2 + (V[:, 2] - z) ** 2 + 400 * (V[:, 1] > -0.02))
    return V[k, 1]


def eyes_brows(V):
    out = []
    for s in (1, -1):
        y = surface_y(V, s * 0.034, 1.681)
        out.append(loft([(s * 0.0335, y - 0.0006, 1.6725, 0.0035, 0.002, 0.002),
                         (s * 0.0335, y - 0.0006, 1.6775, 0.0125, 0.0038, 0.0038),
                         (s * 0.0335, y - 0.0006, 1.6825, 0.0135, 0.0040, 0.0040),
                         (s * 0.0335, y - 0.0006, 1.6875, 0.0105, 0.0038, 0.0038),
                         (s * 0.0335, y - 0.0006, 1.692, 0.0025, 0.002, 0.002)], n=6, sub=1))
        pts = []
        for x, z, r in ((0.013, 1.6995, 0.0034), (0.027, 1.7055, 0.0045), (0.043, 1.7050, 0.0040), (0.057, 1.6960, 0.0018)):
            pts.append((s * x, surface_y(V, s * x, z) - 0.0012, z, r, r * 0.9, r * 0.9))
        out.append(loft(pts, n=5, sub=1, fwd=(0, 0, 1)))
    return out


HAIRLINE = ([0, 25, 55, 78, 95, 110, 124, 150, 180], [1.742, 1.738, 1.722, 1.702, 1.708, 1.702, 1.632, 1.600, 1.592])


def hair_cap(head, target=500, seed=4):
    me = head.data.copy()
    ob = bpy.data.objects.new("hair", me)
    bpy.context.scene.collection.objects.link(ob)
    V, N = verts(ob), normals(ob)
    phi = np.degrees(np.abs(np.arctan2(V[:, 0], -V[:, 1])))
    h = np.interp(phi, *HAIRLINE)
    keep = V[:, 2] > h
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep[v.index]], context="VERTS")
    bm.to_mesh(me)
    bm.free()
    me.update()
    V, N = verts(ob), normals(ob)
    phi = np.degrees(np.abs(np.arctan2(V[:, 0], -V[:, 1])))
    h = np.interp(phi, *HAIRLINE)
    bm = bmesh.new()
    bm.from_mesh(me)
    bnd = np.array([v.index for v in bm.verts if v.is_boundary])
    bm.free()
    V[bnd, 2] = h[bnd]                 # Haarlinie exakt auf die Kurve -> keine Treppen
    edge = _sm(0.0, 0.016, V[:, 2] - h)
    rng = np.random.default_rng(seed)
    C = rng.normal(size=(70, 3))
    C /= np.linalg.norm(C, axis=1, keepdims=True)
    C = C * (0.09, 0.10, 0.10) + (0, 0, 1.685)
    tuft = np.zeros(len(V))
    for c in C:
        tuft += np.exp(-np.sum((V - c) ** 2, axis=1) / 0.016 ** 2)
    thick = 0.0085 + 0.0065 * _sm(1.70, 1.77, V[:, 2])
    V = V + N * ((thick + 0.0035 * tuft) * edge)[:, None] - N * (1 - edge)[:, None] * 0.001
    set_verts(ob, V)
    s = ob.modifiers.new("s", "SMOOTH"); s.iterations = 2; s.factor = 0.4
    apply_mod(ob, s)
    decimate(ob, target)
    return ob


def arm_point(s, t):
    return SHOULDER_L * (s, 1, 1) + ARM_DIR_L * (s, 1, 1) * t


def arm_loft(s, secs, n=12, sub=2, **kw):
    out = []
    for t, rx, rf, rb, *e in secs:
        p = arm_point(s, t)
        out.append((*p, rx, rf, rb, *(e or [2.0])))
    return loft(out, n=n, sub=sub, fwd=(0, -1, 0), **kw)


ARM_SKIN = [(0.06, 0.050, 0.047, 0.047), (0.14, 0.0475, 0.050, 0.045), (0.22, 0.043, 0.046, 0.041),
            (0.285, 0.039, 0.038, 0.042), (0.335, 0.044, 0.041, 0.040), (0.40, 0.043, 0.040, 0.036),
            (0.49, 0.031, 0.029, 0.027), (0.552, 0.0265, 0.022, 0.022), (0.585, 0.027, 0.021, 0.021)]


def leg_point(s, z):
    """Beinachse zwischen Huefte, Knie, Knoechel."""
    zs = [ANKLE_L[2], KNEE_L[2], HIPJ_L[2]]
    return (s * np.interp(z, zs, [ANKLE_L[0], KNEE_L[0], HIPJ_L[0]]),
            np.interp(z, zs, [ANKLE_L[1], KNEE_L[1], HIPJ_L[1]]))


def leg_loft(s, secs, n=14, sub=2, **kw):
    out = []
    for z, rx, rf, rb, *rest in secs:
        x, y = leg_point(s, z)
        out.append((x, y, z, rx, rf, rb, *(rest or [2.0])))
    return loft(out, n=n, sub=sub, fwd=(0, -1, 0), **kw)


LEG_SKIN = [(0.715, 0.070, 0.074, 0.074), (0.66, 0.068, 0.074, 0.070),
            (0.575, 0.058, 0.061, 0.056), (0.525, 0.050, 0.056, 0.049), (0.49, 0.047, 0.052, 0.047),
            (0.44, 0.049, 0.047, 0.059), (0.38, 0.049, 0.041, 0.064)]


def shoe(s, target=380):
    def X(y):
        return s * (0.108 - 0.03 * y)
    up = [( 0.082, 0.020, 0.052, 0.022, 0.028, 0.032, 2.6),
          ( 0.065, 0.034, 0.052, 0.040, 0.050, 0.050, 2.6),
          ( 0.020, 0.044, 0.058, 0.046, 0.075, 0.058, 2.7),
          (-0.035, 0.047, 0.056, 0.048, 0.056, 0.056, 2.8),
          (-0.090, 0.051, 0.048, 0.052, 0.036, 0.048, 2.8),
          (-0.145, 0.052, 0.042, 0.052, 0.028, 0.042, 2.8),
          (-0.190, 0.043, 0.038, 0.040, 0.024, 0.038, 2.6),
          (-0.216, 0.018, 0.034, 0.016, 0.012, 0.032, 2.2)]
    secs = [(X(y), y, z, rx, ru, rd, e) for y, rx, z, _, ru, rd, e in
            [(a, b, c, d, f, g, h) for a, b, c, d, f, g, h in up]]
    A = loft(secs, n=20, sub=3, fwd=(0, 0, 1))
    A[0][:, 2] = np.clip(A[0][:, 2], 0.006, None)
    sole = loft([(a, b, 0.012, c * 1.07, 0.011, 0.012, 3.0) for a, b, _, c, *_ in
                 [(X(y), y, z, rx) for y, rx, z, *_ in up]], n=20, sub=3, fwd=(0, 0, 1))
    collar = loft([(X(0.0), 0.004, 0.07, 0.039, 0.05, 0.05), (X(0.0), 0.006, 0.105, 0.038, 0.046, 0.05),
                   (X(0.0), 0.008, 0.132, 0.0365, 0.043, 0.048)], n=14, sub=2)
    ob = merged("shoe", [A, sole, collar])
    remesh(ob, 0.0042, smooth=4, factor=0.5)
    V = verts(ob)
    V[:, 2] = np.clip(V[:, 2], 0.0, None)
    set_verts(ob, V)
    decimate(ob, target)
    return finish(ob, "shoes", FOOT)


def stick_mesh(R):
    """R: 4x4 Ruhe-Matrix des Knochens stick. Rueckgabe: Shaft-, Blade-Objekt."""
    R = np.array(R)
    def xf(V):
        return (R[:3, :3] @ V.T).T + R[:3, 3]
    shaft = [(0, -STICK_TOP - 0.004, 0, 0.0115, 0.0115, 0.0115), (0, -STICK_TOP, 0, 0.0165, 0.0165, 0.0165),
             (0, -STICK_TOP + 0.012, 0, 0.0155, 0.0155, 0.0155), (0, 0.33, 0, 0.0150, 0.0150, 0.0150),
             (0, 0.345, 0, 0.0128, 0.0128, 0.0128), (0, STICK_LEN_GRIP, 0, 0.0108, 0.0108, 0.0108),
             (0, STICK_LEN_GRIP + 0.05, 0, 0.0115, 0.0115, 0.0115)]
    V, F = loft(shaft, n=10, sub=1, fwd=(0, 0, 1))
    ob_s = new_obj("stick_shaft", xf(V), F)
    finish(ob_s, "stick_shaft", STICK)
    # Schaufel: Gitter mit Durchbruechen, in Ebene (b, h), Dicke entlang X
    la = math.radians(LIE_DEG)
    b = np.array((0, -math.cos(la), math.sin(la)))
    h = np.array((0, -math.sin(la), -math.cos(la)))  # senkrecht zu b, zum Griff hin
    x_ax = np.array((1.0, 0, 0))
    o = np.array((0, STICK_LEN_GRIP, 0.0)) - h * 0.012
    cols, rows = 15, 5
    su = np.linspace(-0.012, BLADE_LEN, cols + 1)
    def pos(i, j, th):
        s = su[i]
        u = s / BLADE_LEN
        hh = 0.068 + 0.012 * math.sin(min(max(u, 0), 1) * math.pi * 0.85)
        hh *= (0.72 + 0.28 * _sm(-0.02, 0.05, s)) * (1 - 0.40 * _sm(0.90, 1.0, u) )
        v = j / rows - 0.5
        vshift = -0.5 * 0.074
        sx = s + (j - rows / 2) * 0.006
        p = o + b * sx + h * (v * hh + vshift)
        w = 0.016 * max(u, 0) ** 2 - 0.004 * math.sin(max(u, 0) * math.pi)  # Krummung
        return p + x_ax * (w + th)
    def is_hole(i, j):
        if j == 0 or j == rows - 1 or i < 2 or i >= cols - 1:
            return False
        return (i + (j % 2)) % 2 == 0
    V, F, idx = [], [], {}
    t = 0.0032
    def vid(i, j, side):
        k = (i, j, side)
        if k not in idx:
            idx[k] = len(V)
            V.append(pos(i, j, t if side else -t))
        return idx[k]
    kept = {(i, j) for i in range(cols) for j in range(rows) if not is_hole(i, j)}
    for (i, j) in kept:
        a = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
        F.append(tuple(vid(*c, 1) for c in a))
        F.append(tuple(vid(*c, 0) for c in reversed(a)))
        for (di, dj), (p, q) in (((0, -1), (a[0], a[1])), ((1, 0), (a[1], a[2])), ((0, 1), (a[2], a[3])), ((-1, 0), (a[3], a[0]))):
            if (i + di, j + dj) not in kept:
                F.append((vid(*q, 1), vid(*p, 1), vid(*p, 0), vid(*q, 0)))
    ob_b = new_obj("stick_blade", xf(np.array(V)), F)
    bm = bmesh.new(); bm.from_mesh(ob_b.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob_b.data); bm.free()
    finish(ob_b, "stick_blade", STICK)
    return ob_s, ob_b
