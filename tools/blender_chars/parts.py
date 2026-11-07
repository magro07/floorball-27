"""Koerperteile, die Feldspieler und Torwart teilen."""
import math
import numpy as np
import bpy, bmesh
from mathutils import Vector
from chars_lib import *
from chars_lib import _sm
from headfield import *
from headfield import _project

# Bereiche im Koerper-Atlas (u0, v0, u1, v1), v zeigt nach oben. tex_chars.py malt dieselben Bereiche.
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

# ---------------------------------------------------------------------------
# Kopf: Abstandsfeld aus weichen Ellipsoiden, auf Strahlen vom Kopfmittelpunkt
# abgetastet. Dadurch teilen alle Formvarianten Topologie und UV (Blend Shapes).
# ---------------------------------------------------------------------------
def head_uv_of(P):
    az = np.arctan2(P[:, 0], -(P[:, 1] - 0.004))
    return az / (2 * np.pi) + 0.5, np.clip((P[:, 2] - 1.40) / 0.42, 0, 1)


def _set_uv_seam(ob, uvfn):
    me = ob.data
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    V = verts(ob)
    u, v = uvfn(V)
    for poly in me.polygons:
        ls = list(poly.loop_indices)
        ids = [me.loops[l].vertex_index for l in ls]
        us = u[ids].copy()
        if us.max() - us.min() > 0.5:
            us = np.where(us < 0.5, us + 1.0, us)
        for l, uu, vi in zip(ls, us, ids):
            uv.data[l].uv = (float(uu), float(v[vi]))


HEAD_AZ = (0, 4, 8, 12, 16, 20, 25, 30, 36, 43, 52, 62, 75, 90, 110, 135, 160)
HEAD_Z = (1.550, 1.558, 1.568, 1.578, 1.586, 1.592, 1.597, 1.6015, 1.606, 1.612, 1.620, 1.629, 1.638, 1.646, 1.654, 1.662,
          1.669, 1.675, 1.681, 1.687, 1.694, 1.703, 1.714, 1.728, 1.745, 1.760, 1.772, 1.781)


def _head_grid():
    a = np.radians(sorted(set(HEAD_AZ) | {-x for x in HEAD_AZ} | {180}))[:-1]   # -180 .. <180
    az, zz = np.meshgrid(a, np.array(HEAD_Z), indexing="xy")
    return az.reshape(-1), zz.reshape(-1), len(a), len(HEAD_Z)


def head_grid_points(m=None):
    az, zz, na, nz = _head_grid()
    P = radial_surface(az, zz, m)
    return _smooth_head(P, az, zz, na, nz), na, nz


def _smooth_head(P, az, zz, na, nz, iters=5, lam=0.5, mu=-0.53):
    """Glaettet das Ring-Gitter: Die waagerechten Strahlen treffen Kinn und Kieferunterseite schraeg,
    das gab eine zackige Kontur und Dellen. Augen, Nase und Mund bleiben fast unberuehrt,
    Kiefer, Kinnunterseite, Seiten und Hinterkopf werden geglaettet. Gilt fuer jede Formvariante gleich."""
    # Taubin: abwechselnd glaetten und zurueckschieben, damit der Kopf nicht schrumpft.
    a = np.abs(np.degrees(az))
    face = _sm(52, 30, a) * _sm(1.586, 1.600, zz) * _sm(1.726, 1.712, zz)
    w = (1.0 - 0.95 * face).reshape(nz, na, 1)
    G = P.reshape(nz, na, 3).copy()
    for _ in range(iters):
        for k in (lam, mu):
            L = (np.roll(G, 1, axis=1) + np.roll(G, -1, axis=1)) * 0.5
            V = G.copy()
            V[1:-1] = (G[:-2] + G[2:]) * 0.5
            V[0] = G[0] * 0.5 + G[1] * 0.5
            V[-1] = G[-1]
            N = (L + V) * 0.5
            G = G + (N - G) * w * k
    # Kinnunterseite: Dort liegen die Strahlen fast parallel zur Flaeche, die Ringe brauchen mehr Ruhe.
    low = _sm(1.600, 1.575, zz).reshape(nz, na, 1)
    for _ in range(8):
        for k in (lam, mu):
            L = (np.roll(G, 1, axis=1) + np.roll(G, -1, axis=1)) * 0.5
            G = G + (L - G) * low * k
    return G.reshape(-1, 3)


def head_mesh():
    """Neutraler Kopf als Ring-Gitter (Azimut, Hoehe): Blend Shapes haben dieselbe Topologie."""
    P, na, nz = head_grid_points()
    F = []
    for j in range(nz - 1):
        for i in range(na):
            a, b = j * na + i, j * na + (i + 1) % na
            F.append((a, a + na, b + na, b))
    top = len(P)
    bottom = top + 1
    P = np.vstack([P, HEAD_TOP, HEAD_BOTTOM])
    for i in range(na):
        F.append(((nz - 1) * na + i, top, (nz - 1) * na + (i + 1) % na))
        F.append((i, (i + 1) % na, bottom))
    ob = new_obj("head", P, F)
    bm = bmesh.new(); bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data); bm.free()
    ob.data.polygons.foreach_set("use_smooth", np.ones(len(ob.data.polygons), dtype=bool))
    _set_uv_seam(ob, head_uv_of)
    return ob, len(P)


def head_morphs(ob, n0):
    """Formvarianten als Shape Keys auf dem Ring-Gitter."""
    ob.shape_key_add(name="Basis", from_mix=False)
    co0 = verts(ob)
    for name in MORPHS:
        key = ob.shape_key_add(name=name, from_mix=False)
        Q = co0.copy()
        P, na, nz = head_grid_points({name: 1.0})
        Q[:len(P)] = P
        key.data.foreach_set("co", Q.reshape(-1))
    return ob


def ears(rect):
    out = []
    for s in (1, -1):
        e = [(s * 0.0740, 0.018, 1.620, 0.0035, 0.007, 0.006),
             (s * 0.0775, 0.017, 1.632, 0.0055, 0.0115, 0.011),
             (s * 0.0795, 0.019, 1.650, 0.0060, 0.0145, 0.014),
             (s * 0.0800, 0.022, 1.668, 0.0050, 0.0130, 0.0125),
             (s * 0.0775, 0.024, 1.681, 0.0030, 0.0065, 0.0060)]
        out.append(loft(e, n=8, sub=1, fwd=(0, -1, 0)))
    return out


def neck_part():
    # Kraeftiger Hals mit Nackenmuskel: Der Kragen liegt auf, statt um einen duennen Stiel zu schweben.
    secs = [(0, 0.020, 1.425, 0.074, 0.066, 0.072), (0, 0.016, 1.470, 0.0655, 0.059, 0.067),
            (0, 0.010, 1.530, 0.0600, 0.054, 0.062), (0, 0.006, 1.60, 0.056, 0.050, 0.058)]
    ob = loft_ob("neck", secs, n=12, sub=1, mat="head", wmode=BODY, rect=(0, 0, 1, 1), cap0=False, cap1=False)
    _set_uv_seam(ob, head_uv_of)
    return ob


def make_head():
    """Fertiger Kopf inkl. Ohren und Hals, alles Material head."""
    ob, n0 = head_mesh()
    V, F = zip(*ears(None))
    e = merged("ears", list(zip(V, F)))
    _set_uv_seam(e, head_uv_of)
    n = neck_part()
    for p in (ob, e):
        finish(p, "head", HEAD)
    return ob, e, n, n0


# ---------------------------------------------------------------------------
# Haare: Kappe plus Straehnen. Kappe folgt dem Schaedel, Straehnen tragen Silhouette.
# ---------------------------------------------------------------------------
HAIRLINE = ([0, 25, 55, 78, 95, 110, 124, 150, 180], [1.748, 1.744, 1.728, 1.700, 1.700, 1.694, 1.622, 1.585, 1.578])


def scalp_point(az_deg, el_deg, lift=0.0):
    """Schaedelpunkt: az 0 = vorn, + links; el 0 = horizontal, 90 = Scheitel."""
    a, e = np.radians(az_deg), np.radians(el_deg)
    d = np.array((np.sin(a) * np.cos(e), -np.cos(a) * np.cos(e), np.sin(e)))
    C = np.array((0, 0.006, 1.682))
    r = _project(d[None, :], None, C)[0]
    return C + d * (r + lift), d


def hair_cap(thick=0.0065, line_shift=0.0, seed=4, res=(28, 12), rect=None, top=0.004):
    """Kappe als Gitter (Azimut, Elevation)."""
    na, ne = res
    rng = np.random.default_rng(seed)
    V, F, UV = [], [], []
    az = np.linspace(-180, 180, na + 1)[:-1]
    for i, a in enumerate(az):
        hz = float(np.interp(abs(a), *HAIRLINE)) + line_shift
        # Elevation der Haarlinie bei diesem Azimut suchen
        el0 = None
        for e in np.arange(-60, 80, 2.0):
            p, _ = scalp_point(a, e)
            if p[2] >= hz:
                el0 = e
                break
        for j in range(ne + 1):
            t = j / ne
            e = el0 + (88 - el0) * t ** 0.9
            lift = (thick + top * t) * _sm(0.0, 0.16, t) + 0.0012 * rng.normal() * _sm(0.05, 0.3, t) - 0.0015 * (1 - _sm(0, 0.1, t))
            p, d = scalp_point(a, e, lift)
            V.append(p)
            UV.append((i / na, t))
    for i in range(na):
        for j in range(ne):
            a, b = i * (ne + 1) + j, ((i + 1) % na) * (ne + 1) + j
            F.append((a, b, b + 1, a + 1))
    # Scheitelpunkt schliesst die Kappe
    p, _ = scalp_point(0, 90, thick + top)
    V.append(p)
    tip = len(V) - 1
    for i in range(na):
        F.append((i * (ne + 1) + ne, ((i + 1) % na) * (ne + 1) + ne, tip))
    ob = new_obj("cap", np.array(V), F)
    bm = bmesh.new(); bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data); bm.free()
    uv = ob.data.uv_layers.new(name="UVMap")
    r = rect or UV_HAIR
    for poly in ob.data.polygons:
        for li in poly.loop_indices:
            vi = ob.data.loops[li].vertex_index
            if vi < len(UV):
                uu, vv = UV[vi]
            else:
                uu, vv = 0.5, 1.0
            uv.data[li].uv = (r[0] + (r[2] - r[0]) * (uu * 6 % 1.0), r[1] + (r[3] - r[1]) * vv)
    return ob


def lock(root, dirs, length, width, flat=0.55, seg=4, n=4, rng=None):
    """Straehne: abgeflachtes Rohr von root entlang der Kurve dirs."""
    secs = []
    p = np.array(root, float)
    dv = [np.array(d, float) / np.linalg.norm(d) for d in dirs]
    for i in range(seg + 1):
        t = i / seg
        w = width * (1 - t ** 3.2) * (0.8 + 0.35 * math.sin(min(t * 2.4, 1) * math.pi * 0.5)) + 0.0012
        secs.append((*p, w, w * flat, w * flat, 2.0))
        k = t * (len(dv) - 1)
        a = min(int(k), len(dv) - 2)
        d = dv[a] * (1 - (k - a)) + dv[a + 1] * (k - a)
        p = p + d * length / seg
    return secs


def locks_ob(specs, n=4, rect=None):
    parts = []
    for s in specs:
        V, F = loft(s, n=n, sub=1, cap0=True, cap1=True, fwd=(0.01, 0.02, 1))
        parts.append((V, F))
    ob = merged("locks", parts)
    r = rect or UV_HAIR
    uv = ob.data.uv_layers.new(name="UVMap")
    me = ob.data
    off = 0
    k = 0
    for sec, (V, F) in zip(specs, parts):
        m = len(V) // n
        for f in F:
            poly = me.polygons[k]
            for li in poly.loop_indices:
                vi = me.loops[li].vertex_index - off
                i, j = vi // n, vi % n
                uv.data[li].uv = (r[0] + (r[2] - r[0]) * (0.1 + 0.8 * j / n), r[1] + (r[3] - r[1]) * (i / max(m - 1, 1)))
            k += 1
        off += len(V)
    return ob


def _flow(style, a, e, rng):
    """Kammrichtung am Schaedelpunkt (az a, el e). Rueckgabe: drei Richtungsstuetzen."""
    an, en = np.radians(a), np.radians(e)
    out = np.array((np.sin(an) * np.cos(en), -np.cos(an) * np.cos(en), np.sin(en)))
    down = np.array((0, 0, -1.0))
    back = np.array((0, 1.0, 0))
    jit = rng.normal(size=3) * 0.16
    if style == "crop":
        return [out * 0.8 + back * 0.5 + jit, out * 0.3 + back + down * 0.3 + jit]
    if style == "spike":
        return [out * 1.1 + np.array((0, -0.2, 0.5)) + jit * 1.4, out * 0.9 + np.array((0, -0.35, 0.4)) + jit * 2]
    if style == "quiff":
        fr = _sm(60, 20, abs(a)) * _sm(35, 70, e)
        return [out + np.array((0, -0.5, 0.85)) * fr + back * (1 - fr) * 0.9 + jit,
                out * 0.3 + np.array((0, 0.5, 0.35)) * fr + back * (1 - fr) + down * 0.35 * (1 - fr) + jit]
    if style == "side":
        side = np.array((1.0, 0.05, -0.1))
        return [out * 0.7 + side + jit, out * 0.2 + side * 0.9 + down * 0.7 + jit]
    if style == "messy":
        return [out * 0.9 + jit * 2.0 + np.array((0, -0.25, 0)), out * 0.2 + down * 0.7 + jit * 2.5]
    if style == "long":
        return [out * 0.7 + down * 0.4 + back * 0.3 + jit, out * 0.25 + down + jit * 0.8, down + back * 0.1 + jit * 0.6]
    if style == "back":      # streng nach hinten, Sammelpunkt am Hinterkopf
        tgt = PONY_ROOT
        return [out * 0.55 + back * 0.9 + jit * 0.3, out * 0.2 + back + down * 0.2 + jit * 0.3]
    return [out + jit, out + down * 0.5 + jit]


# Wie weit Straehnen vom Schaedel abstehen (0 liegt an, 1 steht senkrecht): Kurze Schnitte liegen an,
# nur Spikes und die Tolle vorn stehen. Vorher standen alle Straehnen ab und wirkten wie Klumpen.
STAND = {"crop": 0.12, "spike": 0.55, "quiff": 0.22, "side": 0.1, "messy": 0.3, "long": 0.05, "back": 0.06}


def _lay(dirs, out, stand):
    res = []
    for d in dirs:
        d = np.asarray(d, float)
        t = d - out * (d @ out)
        n = np.linalg.norm(t)
        t = t / n if n > 1e-6 else d / np.linalg.norm(d)
        res.append(t * (1 - stand) + out * stand)
    return res


def hair_locks(style, count, length, width, seed, el=(25, 86), az=(-180, 180), lift=0.003, flat=0.5, rect=None):
    rng = np.random.default_rng(seed)
    specs = []
    tries = 0
    while len(specs) < count and tries < count * 40:
        tries += 1
        a = float(rng.uniform(*az))
        e = float(np.degrees(np.arcsin(rng.uniform(np.sin(np.radians(el[0])), np.sin(np.radians(el[1]))))))
        p, _ = scalp_point(a, e, lift)
        if p[2] < float(np.interp(abs(a), *HAIRLINE)) + 0.008:
            continue
        L = length * float(rng.uniform(0.72, 1.18))
        W = width * float(rng.uniform(0.75, 1.2))
        an, en = np.radians(a), np.radians(e)
        out = np.array((np.sin(an) * np.cos(en), -np.cos(an) * np.cos(en), np.sin(en)))
        st = STAND.get(style, 0.3)
        if style == "quiff":
            st += 0.45 * _sm(55, 15, abs(a)) * _sm(40, 70, e)  # Tolle vorn steht auf
        dirs = _lay(_flow(style, a, e, rng), out, st)
        specs.append(lock(p, dirs, L, W, flat=flat, seg=4))
    return locks_ob(specs, n=5, rect=rect)


def hair_curtain(length, thick, seed, a0=38.0, na=26, ne=5):
    """Offenes Haar als geschlossene Schale um Seiten und Hinterkopf, vorn frei fuer das Gesicht."""
    rng = np.random.default_rng(seed)
    az = np.linspace(a0, 360 - a0, na + 1)
    C = np.array((0, 0.006, 1.682))
    V, Fc, UV = [], [], []
    rag = rng.normal(size=na + 1) * 0.016
    rows = ne + 1
    for side in (0, 1):                    # aussen, innen
        for i, a in enumerate(az):
            aa = a if a <= 180 else a - 360
            p0, _ = scalp_point(aa, 22, 0.004)
            r0 = np.hypot(*(p0 - C)[:2])
            dirxy = (p0 - C)[:2] / r0
            front = _sm(90, 45, abs(aa))
            L = length * (1 - 0.34 * front) + rag[i]
            for j in range(rows):
                t = j / ne
                r = r0 + 0.012 * math.sin(math.pi * min(t * 1.3, 1)) - 0.012 * t * t - (thick if side else 0)
                z = p0[2] + 0.02 - L * t
                V.append((C[0] + dirxy[0] * r, C[1] + dirxy[1] * r, z))
                UV.append((0.1 + 0.8 * (i % 4) / 4, t))
    n = na + 1
    def vid(side, i, j):
        return side * n * rows + i * rows + j
    for i in range(na):
        for j in range(ne):
            Fc.append((vid(0, i, j), vid(0, i, j + 1), vid(0, i + 1, j + 1), vid(0, i + 1, j)))
            Fc.append((vid(1, i, j), vid(1, i + 1, j), vid(1, i + 1, j + 1), vid(1, i, j + 1)))
        Fc.append((vid(0, i, ne), vid(1, i, ne), vid(1, i + 1, ne), vid(0, i + 1, ne)))
    for j in range(ne):
        Fc.append((vid(0, 0, j), vid(1, 0, j), vid(1, 0, j + 1), vid(0, 0, j + 1)))
        Fc.append((vid(0, na, j), vid(0, na, j + 1), vid(1, na, j + 1), vid(1, na, j)))
    ob = new_obj("curtain", np.array(V), Fc)
    bm = bmesh.new(); bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data); bm.free()
    r = UV_HAIR
    uv = ob.data.uv_layers.new(name="UVMap")
    for li, l in enumerate(ob.data.loops):
        uu, vv = UV[l.vertex_index]
        uv.data[li].uv = (r[0] + (r[2] - r[0]) * uu, r[1] + (r[3] - r[1]) * vv)
    return ob


def ponytail():
    """Pferdeschwanz: haengt an pony_1/pony_2, Schwung kommt zur Laufzeit dazu."""
    R = PONY_ROOT
    secs = [(R[0], R[1] - 0.012, R[2] + 0.006, 0.020, 0.020, 0.020), (R[0], R[1] + 0.012, R[2] - 0.022, 0.024, 0.024, 0.024),
            (R[0], R[1] + 0.024, R[2] - 0.075, 0.034, 0.030, 0.030), (R[0], R[1] + 0.030, R[2] - 0.15, 0.034, 0.028, 0.028),
            (R[0], R[1] + 0.030, R[2] - 0.225, 0.024, 0.020, 0.020), (R[0], R[1] + 0.026, R[2] - 0.285, 0.008, 0.008, 0.008)]
    return loft_ob("pony", secs, n=8, sub=2, mat="body", wmode=PONY, rect=UV_HAIR)


def bun():
    R = PONY_ROOT
    secs = [(0, 0.082, 1.738, 0.016, 0.016, 0.016), (0, 0.098, 1.748, 0.034, 0.030, 0.030),
            (0, 0.115, 1.760, 0.036, 0.032, 0.032), (0, 0.130, 1.772, 0.024, 0.022, 0.022), (0, 0.138, 1.778, 0.006, 0.006, 0.006)]
    return loft_ob("bun", secs, n=8, sub=1, mat="body", wmode=HEAD, rect=UV_HAIR, fwd=(0, 0, 1))


HAIRS_M = ("buzz", "crop", "spike", "quiff", "side", "messy")
HAIRS_F = ("ponytail", "bun", "bob", "long", "braid")


def make_hair(style):
    """Eine Frisur als Teil-Liste (Material body, Tintkanal Haar). buzz ist nur Textur."""
    parts = []
    if style == "buzz":
        return []
    if style == "crop":
        parts = [hair_cap(0.0095, seed=4, top=0.006), hair_locks("crop", 22, 0.036, 0.017, 11, el=(36, 86), lift=0.007, flat=0.38)]
    elif style == "spike":
        parts = [hair_cap(0.0085, seed=5, top=0.006), hair_locks("spike", 26, 0.034, 0.012, 12, el=(42, 88), lift=0.006, flat=0.55)]
    elif style == "quiff":
        parts = [hair_cap(0.0090, line_shift=-0.002, seed=6, top=0.006), hair_locks("quiff", 24, 0.055, 0.018, 13, el=(38, 88), lift=0.007, flat=0.4)]
    elif style == "side":
        parts = [hair_cap(0.0105, seed=7, top=0.008), hair_locks("side", 22, 0.065, 0.019, 14, el=(38, 88), az=(-120, 110), lift=0.008, flat=0.36)]
    elif style == "messy":
        parts = [hair_cap(0.0115, line_shift=-0.004, seed=8, top=0.008), hair_locks("messy", 26, 0.050, 0.018, 15, el=(26, 86), lift=0.009, flat=0.42)]
    elif style == "ponytail":
        parts = [hair_cap(0.0090, seed=9), ponytail()]
    elif style == "bun":
        parts = [hair_cap(0.0090, seed=10), bun()]
    elif style == "bob":
        parts = [hair_cap(0.0125, line_shift=-0.003, seed=11, top=0.008), hair_curtain(0.135, 0.013, 18)]
    elif style == "long":
        parts = [hair_cap(0.0115, line_shift=-0.003, seed=12, top=0.008), hair_curtain(0.235, 0.012, 19)]
    elif style == "braid":
        parts = [hair_cap(0.0090, seed=13), braid()]
    out = []
    for p in parts:
        if "mat" not in p:
            finish(p, "body", HEAD)
        p["ao"] = 0.75
        out.append(p)
    return out


def braid():
    R = PONY_ROOT
    parts = []
    for i in range(7):
        t = i / 6
        c = np.array((0.005 * (-1) ** i, R[1] + 0.012 + 0.02 * t, R[2] - 0.035 - 0.26 * t))
        r = 0.020 * (1 - 0.45 * t)
        secs = [(c[0], c[1], c[2] + r * 1.1, r * 0.35, r * 0.35, r * 0.35), (c[0], c[1], c[2], r, r, r), (c[0], c[1], c[2] - r * 1.1, r * 0.35, r * 0.35, r * 0.35)]
        parts.append(loft(secs, n=6, sub=1))
    ob = merged("braid", parts)
    uv = ob.data.uv_layers.new(name="UVMap")
    for d in uv.data:
        d.uv = (UV_HAIR[0] + 0.1, UV_HAIR[1] + 0.1)
    return finish(ob, "body", PONY)


# ---------------------------------------------------------------------------
# Glieder
# ---------------------------------------------------------------------------
def arm_point(s, t):
    return SHOULDER_L * (s, 1, 1) + ARM_DIR_L * (s, 1, 1) * t


def arm_loft(s, secs, n=12, sub=2, **kw):
    out = []
    for t, rx, rf, rb, *e in secs:
        p = arm_point(s, t)
        out.append((*p, rx, rf, rb, *(e or [2.0])))
    return loft(out, n=n, sub=sub, fwd=(0, -1, 0), **kw)


def arm_ob(s, secs, name, mat, wmode=BODY, rect=None, n=12, sub=2, ao=1.0, **kw):
    out = []
    for t, rx, rf, rb, *e in secs:
        p = arm_point(s, t)
        out.append((*p, rx, rf, rb, *(e or [2.0])))
    return loft_ob(name, out, n=n, sub=sub, mat=mat, wmode=wmode, rect=rect, fwd=(0, -1, 0), ao=ao, **kw)


# t entlang des Arms, rx quer, rf vorn (Beuge), rb hinten (Ellbogen)
ARM_SKIN_M = [(0.06, 0.054, 0.052, 0.051), (0.14, 0.052, 0.056, 0.049), (0.22, 0.047, 0.052, 0.043),
              (0.272, 0.0415, 0.044, 0.042), (0.29, 0.040, 0.039, 0.044), (0.315, 0.0425, 0.039, 0.043), (0.355, 0.0465, 0.044, 0.041),
              (0.415, 0.0435, 0.043, 0.037), (0.49, 0.033, 0.031, 0.029), (0.538, 0.0285, 0.0235, 0.0235), (0.585, 0.0285, 0.0225, 0.0225)]
ARM_SKIN_F = [(0.06, 0.044, 0.043, 0.043), (0.14, 0.042, 0.045, 0.041), (0.22, 0.039, 0.042, 0.037),
              (0.272, 0.0355, 0.037, 0.036), (0.29, 0.0345, 0.034, 0.038), (0.315, 0.0365, 0.034, 0.037), (0.355, 0.0395, 0.037, 0.035),
              (0.415, 0.0365, 0.036, 0.032), (0.49, 0.0285, 0.027, 0.025), (0.538, 0.0255, 0.0205, 0.0205), (0.585, 0.0255, 0.0200, 0.0200)]


def leg_point(s, z):
    """Beinachse zwischen Huefte, Knie, Knoechel."""
    zs = [ANKLE_L[2], KNEE_L[2], HIPJ_L[2]]
    return (s * np.interp(z, zs, [ANKLE_L[0], KNEE_L[0], HIPJ_L[0]]),
            np.interp(z, zs, [ANKLE_L[1], KNEE_L[1], HIPJ_L[1]]))


def leg_ob(s, secs, name, mat, wmode=BODY, rect=None, n=14, sub=2, ao=1.0, **kw):
    out = []
    for z, rx, rf, rb, *rest in secs:
        x, y = leg_point(s, z)
        out.append((x, y, z, rx, rf, rb, *(rest or [2.0])))
    return loft_ob(name, out, n=n, sub=sub, mat=mat, wmode=wmode, rect=rect, fwd=(0, -1, 0), ao=ao, **kw)


# z, rx, rf (Kniescheibe vorn), rb (Kniekehle/Wade hinten)
LEG_SKIN_M = [(0.74, 0.081, 0.088, 0.085), (0.68, 0.077, 0.084, 0.079), (0.60, 0.066, 0.071, 0.066),
              (0.54, 0.056, 0.062, 0.054), (0.505, 0.052, 0.060, 0.048), (0.47, 0.051, 0.054, 0.050),
              (0.42, 0.053, 0.046, 0.062), (0.36, 0.054, 0.044, 0.068)]
LEG_SKIN_F = [(0.74, 0.080, 0.084, 0.086), (0.68, 0.075, 0.080, 0.080), (0.60, 0.063, 0.067, 0.065),
              (0.54, 0.052, 0.057, 0.051), (0.505, 0.048, 0.055, 0.045), (0.47, 0.047, 0.050, 0.046),
              (0.42, 0.048, 0.042, 0.056), (0.36, 0.049, 0.040, 0.061)]


# ---------------------------------------------------------------------------
# Hand (Faust um Griffachse). Lokale Achsen (pn, y, z): pn = Handflaeche,
# y = Handgelenk->Knoechel, z = Daumenseite.
# ---------------------------------------------------------------------------
def hand_geo(sgn, rest, scale=1.0, n_f=6):
    """rest: 4x4 (np) Ruhe-Matrix des Hand-Knochens. sgn +1 links, -1 rechts."""
    R = np.array(rest)
    def xf(V):
        L = V.copy() * scale
        L[:, 0] *= sgn
        return (R[:3, :3] @ L.T).T + R[:3, 3]
    parts = []
    # Handteller: Loft entlang y; "rx" -> pn, ry -> z
    pal = [(0.000, -0.015, 0.0, 0.021, 0.028, 0.028, 2.4),
           (0.002, 0.020, 0.0, 0.021, 0.036, 0.036, 2.6),
           (0.004, 0.060, 0.001, 0.018, 0.043, 0.043, 2.8),
           (0.004, 0.092, 0.001, 0.016, 0.043, 0.043, 2.8),
           (0.006, 0.106, 0.001, 0.010, 0.036, 0.036, 2.4)]
    V, F = loft(pal, n=10, sub=1, fwd=(0, 0, 1))
    parts.append((xf(V), F))
    # Finger um die Griffachse
    c = np.array((GRIP_PN, GRIP_Y))
    rr = 0.0235
    for z, r, ln in ((0.031, 0.0092, 1.0), (0.011, 0.0096, 1.05), (-0.009, 0.0092, 1.0), (-0.028, 0.0080, 0.9)):
        pts = [(-0.004, 0.096)]
        for a in np.radians((50, 95, 140, 185, 180 + 55 * ln)):
            pts.append((c[0] - rr * math.cos(a), c[1] + rr * math.sin(a)))
        sec = [(p[0], p[1], z, r, r, r, 2.0) for p in pts]
        sec[-1] = (*sec[-1][:3], r * 0.7, r * 0.7, r * 0.7, 2.0)
        V, F = loft(sec, n=n_f, sub=1, fwd=(0, 0, 1))
        parts.append((xf(V), F))
    # Daumen
    th = [(0.008, 0.020, 0.030, 0.015, 0.015, 0.015, 2.0),
          (0.024, 0.045, 0.043, 0.012, 0.012, 0.012, 2.0),
          (0.044, 0.063, 0.040, 0.0105, 0.0105, 0.0105, 2.0),
          (0.056, 0.077, 0.024, 0.0095, 0.0095, 0.0095, 2.0),
          (0.056, 0.084, 0.008, 0.008, 0.008, 0.008, 2.0)]
    V, F = loft(th, n=n_f, sub=1, fwd=(0, 1, 0))
    parts.append((xf(V), F))
    return parts


def uv_flat(ob, rect, axis=(0, 2)):
    """Einfache Planarprojektion in einen Atlas-Bereich."""
    me = ob.data
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    V = verts(ob)
    lo, hi = V.min(0), V.max(0)
    u0, v0, u1, v1 = rect
    for li, l in enumerate(me.loops):
        p = V[l.vertex_index]
        a = (p[axis[0]] - lo[axis[0]]) / (hi[axis[0]] - lo[axis[0]] + 1e-9)
        b = (p[axis[1]] - lo[axis[1]]) / (hi[axis[1]] - lo[axis[1]] + 1e-9)
        uv.data[li].uv = (u0 + (u1 - u0) * a, v0 + (v1 - v0) * b)


# ---------------------------------------------------------------------------
# Hallenschuh: Laufsohle mit Fersenkappe, Obermaterial, Kragen und Zunge
# ---------------------------------------------------------------------------
def shoe(s):
    def X(y):
        return s * (0.108 - 0.03 * y)
    # y (hinten -> vorn), Breite, Mitte z, Hoehe oben, Hoehe unten
    up = [( 0.088, 0.019, 0.058, 0.018, 0.034, 2.4),
          ( 0.072, 0.033, 0.062, 0.040, 0.046, 2.6),
          ( 0.030, 0.040, 0.066, 0.052, 0.052, 2.8),
          (-0.020, 0.043, 0.064, 0.051, 0.050, 2.9),
          (-0.075, 0.047, 0.059, 0.045, 0.044, 3.0),
          (-0.130, 0.049, 0.052, 0.037, 0.036, 2.8),
          (-0.175, 0.045, 0.046, 0.031, 0.029, 2.6),
          (-0.208, 0.031, 0.042, 0.023, 0.024, 2.3),
          (-0.224, 0.011, 0.038, 0.011, 0.016, 2.0)]
    secs = [(X(y), y, z, rx, ru, rd, e) for y, rx, z, ru, rd, e in up]
    upper = loft_ob("shoe_up", secs, n=14, sub=1, mat="body", wmode=FOOT, rect=UV_SHOE, along_u=True, fwd=(0, 0, 1))
    V = verts(upper)
    V[:, 2] = np.clip(V[:, 2], 0.022, None)
    set_verts(upper, V)
    so = []
    for y, rx, z, *_ in up:
        lift = 0.018 * _sm(-0.16, -0.225, y)       # Zehensprung
        # Sohle nur knapp breiter als der Schuh: Vorher stand sie wie eine Kufe ueber
        so.append((X(y), y, 0.0125 + lift, rx * 1.03 + 0.0015, 0.0125, 0.0125, 3.2))
    sole = loft_ob("shoe_sole", so, n=14, sub=1, mat="body", wmode=FOOT, rect=UV_SOLE, along_u=True, fwd=(0, 0, 1))
    V = verts(sole)
    V[:, 2] = np.clip(V[:, 2], 0.0, None)
    set_verts(sole, V)
    # Knoechelkragen und Zunge
    x0 = X(0.015)
    col = [(x0, 0.020, 0.100, 0.0385, 0.044, 0.046), (x0, 0.024, 0.122, 0.0375, 0.043, 0.047), (x0, 0.028, 0.136, 0.0355, 0.041, 0.046),
           (x0, 0.030, 0.142, 0.0325, 0.039, 0.043)]
    collar = loft_ob("shoe_col", col, n=12, sub=1, mat="body", wmode=FOOT, rect=(0.875, 0.70, 1.0, 0.75), cap0=False, cap1=True)
    return [upper, sole, collar]


# ---------------------------------------------------------------------------
# Schlaeger: ovaler Schaft mit Griffband, Schaufel mit Hakenform und Durchbruechen
# ---------------------------------------------------------------------------
def blade_hook(u):
    """Krümmung zur Vorhand in Metern, an der Spitze die erlaubten 30 mm."""
    return 0.030 * max(u, 0) ** 2.2 - 0.004 * math.sin(max(u, 0) * math.pi)


POCKET_S = 0.205      # Abstand Taschenmitte vom Schaftende entlang der Schaufel
POCKET_D = 0.006


def stick_mesh(R):
    """R: 4x4 Ruhe-Matrix des Knochens stick. Rueckgabe: Schaft- und Schaufel-Teil."""
    R = np.array(R)
    def xf(V):
        return (R[:3, :3] @ V.T).T + R[:3, 3]
    L = STICK_LEN_GRIP + 0.05
    shaft = [(0, -STICK_TOP - 0.003, 0, 0.0125, 0.0160, 0.0160), (0, -STICK_TOP, 0, 0.0150, 0.0185, 0.0185),
             (0, -STICK_TOP + 0.016, 0, 0.0140, 0.0172, 0.0172), (0, 0.30, 0, 0.0132, 0.0160, 0.0160),
             (0, 0.335, 0, 0.0120, 0.0145, 0.0145), (0, STICK_LEN_GRIP - 0.05, 0, 0.0100, 0.0120, 0.0120),
             (0, STICK_LEN_GRIP, 0, 0.0115, 0.0135, 0.0135), (0, L, 0, 0.0145, 0.0160, 0.0160)]
    V, F = loft(shaft, n=8, sub=1, fwd=(0, 0, 1))
    ob_s = new_obj("stick_shaft", xf(V), F)
    uv_rect_loft(ob_s, 8, len(V) // 8, UV_SHAFT, along_u=True)
    finish(ob_s, "body", STICK)
    # Schaufel: Rand plus schraege Stege, in Ebene (b, h), Dicke entlang X
    la = math.radians(LIE_DEG)
    b = np.array((0, -math.cos(la), math.sin(la)))
    h = np.array((0, -math.sin(la), -math.cos(la)))  # senkrecht zu b, zum Griff hin
    x_ax = np.array((1.0, 0, 0))
    o = np.array((0, STICK_LEN_GRIP, 0.0)) - h * 0.012
    cols, rows = 13, 4
    su = np.linspace(-0.018, BLADE_LEN, cols + 1)
    # Tasche fuer den Zorro: Mulde in der Spitze auf der Vorhand, 6 mm tief
    PS, PV = POCKET_S, 0.0
    def pos(i, j, th):
        s = su[i]
        u = s / BLADE_LEN
        hh = 0.064 + 0.012 * math.sin(min(max(u, 0), 1) * math.pi * 0.8)
        hh *= (0.72 + 0.28 * _sm(-0.02, 0.05, s)) * (1 - 0.40 * _sm(0.90, 1.0, u))
        v = j / rows - 0.5
        vshift = -0.5 * 0.074
        sx = s + (j - rows / 2) * 0.008
        p = o + b * sx + h * (v * hh + vshift)
        w = blade_hook(u)
        d2 = ((s - PS) / 0.040) ** 2 + (v / 0.42) ** 2
        w -= POCKET_D * math.exp(-d2)
        return p + x_ax * (w + th)
    def is_hole(i, j):
        if j == 0 or j == rows - 1 or i < 2 or i >= cols - 1:
            return False
        return (i + j) % 3 != 0
    V, F, idx, Vuv = [], [], {}, []
    t = 0.0034
    def vid(i, j, side):
        k = (i, j, side)
        if k not in idx:
            idx[k] = len(V)
            V.append(pos(i, j, t if side else -t))
            Vuv.append((i / cols, j / rows))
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
    uv = ob_b.data.uv_layers.new(name="UVMap")
    r = UV_BLADE
    for li, l in enumerate(ob_b.data.loops):
        a, c = Vuv[l.vertex_index]
        uv.data[li].uv = (r[0] + (r[2] - r[0]) * a, r[1] + (r[3] - r[1]) * c)
    finish(ob_b, "body", STICK)
    return ob_s, ob_b
