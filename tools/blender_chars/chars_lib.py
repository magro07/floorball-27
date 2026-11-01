"""Gemeinsame Bibliothek fuer player.glb / goalie.glb.

Koordinaten in Blender: Figur blickt nach -Y, oben +Z, linke Koerperseite +X.
Nach glTF-Export: blickt nach +Z, oben +Y, links +X.
"""
import bpy, bmesh, math, os
import numpy as np
from mathutils import Vector, Matrix, Quaternion
from mathutils.bvhtree import BVHTree

FPS = 30
HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.abspath(os.path.join(HERE, "..", ".."))
BUILD = os.environ.get("CHARS_BUILD", os.path.join(HERE, "_build"))
os.makedirs(BUILD, exist_ok=True)

# ---------------------------------------------------------------------------
# Skelett (Ruhepose: A-Pose, Arme 45 Grad, Blick -Y)
# ---------------------------------------------------------------------------
ARM_DIR_L = np.array((0.70, -0.08, -0.71)); ARM_DIR_L /= np.linalg.norm(ARM_DIR_L)
ARM_DIR_R = ARM_DIR_L * (-1, 1, 1)
SHOULDER_L = np.array((0.178, 0.0, 1.438))
SHOULDER_R = SHOULDER_L * (-1, 1, 1)
L_UP, L_FORE, L_HAND = 0.29, 0.265, 0.19
HIPJ_L = np.array((0.095, 0.0, 0.93))
KNEE_L = np.array((0.102, -0.005, 0.505))
ANKLE_L = np.array((0.108, 0.0, 0.092))
BALL_L = np.array((0.112, -0.135, 0.022))
TOE_L = np.array((0.116, -0.205, 0.024))
PONY_ROOT = np.array((0.0, 0.098, 1.725))
CLAV_L = np.array((0.032, -0.012, 1.442))
L_THIGH = float(np.linalg.norm(KNEE_L - HIPJ_L))
L_SHIN = float(np.linalg.norm(ANKLE_L - KNEE_L))
GRIP_PN, GRIP_Y = 0.030, 0.085      # Griffachse im Hand-Raum (Handflaeche, Laenge)

FRONT, BACK, UP = (0, -1, 0), (0, 1, 0), (0, 0, 1)


def mir(v):
    return np.asarray(v) * (-1, 1, 1)


def bone_table(with_stick=True):
    """name, parent, head, tail, z-hint.
    Helfer: clav_ (Schulterguertel), forearm_tw_ (Unterarmdrehung), elbow_/knee_ (halber
    Gelenkwinkel, halten das Volumen an der Beuge), toe_ (Abrollen ueber den Ballen)."""
    t = [
        ("root", None, (0, 0, 0), (0, 0, 0.12), FRONT),
        ("hips", "root", (0, 0, 0.96), (0, 0, 1.08), FRONT),
        ("spine", "hips", (0, 0, 1.08), (0, 0, 1.22), FRONT),
        ("chest", "spine", (0, 0, 1.22), (0, 0, 1.45), FRONT),
        ("neck", "chest", (0, 0.005, 1.455), (0, 0.0, 1.555), FRONT),
        ("head", "neck", (0, 0.0, 1.555), (0, 0, 1.78), FRONT),
        ("pony_1", "head", tuple(PONY_ROOT), tuple(PONY_ROOT + (0, 0.022, -0.125)), BACK),
        ("pony_2", "pony_1", tuple(PONY_ROOT + (0, 0.022, -0.125)), tuple(PONY_ROOT + (0, 0.026, -0.265)), BACK),
    ]
    for tag, s, sh, ad in (("L", 1, SHOULDER_L, ARM_DIR_L), ("R", -1, SHOULDER_R, ARM_DIR_R)):
        cl = CLAV_L * (s, 1, 1)
        el = sh + ad * L_UP
        wr = el + ad * L_FORE
        tip = wr + ad * L_HAND
        t += [
            ("clav_" + tag, "chest", tuple(cl), tuple(sh), FRONT),
            ("upper_arm_" + tag, "clav_" + tag, tuple(sh), tuple(el), FRONT),
            ("elbow_" + tag, "upper_arm_" + tag, tuple(el), tuple(el + ad * 0.05), FRONT),
            ("forearm_" + tag, "upper_arm_" + tag, tuple(el), tuple(wr), FRONT),
            ("forearm_tw_" + tag, "forearm_" + tag, tuple(el + ad * L_FORE * 0.5), tuple(wr), FRONT),
            ("hand_" + tag, "forearm_" + tag, tuple(wr), tuple(tip), FRONT),
        ]
        hp, kn, an, bl, tp = [p * (s, 1, 1) for p in (HIPJ_L, KNEE_L, ANKLE_L, BALL_L, TOE_L)]
        t += [
            ("thigh_" + tag, "hips", tuple(hp), tuple(kn), BACK),
            ("knee_" + tag, "thigh_" + tag, tuple(kn), tuple(kn + (an - kn) * 0.12), BACK),
            ("shin_" + tag, "thigh_" + tag, tuple(kn), tuple(an), BACK),
            ("foot_" + tag, "shin_" + tag, tuple(an), tuple(bl), UP),
            ("toe_" + tag, "foot_" + tag, tuple(bl), tuple(tp), UP),
        ]
    return t


LIE_DEG = 133.0            # Winkel Schaft/Schaufel
STICK_LEN_GRIP = 0.955     # Griff rechte Hand -> Schaftende an der Schaufel
STICK_TOP = 0.045          # Griff rechte Hand -> oberes Schaftende
BLADE_LEN = 0.27           # IFF: hoechstens 27 cm, 7,2-8 cm hoch, Haken bis 30 mm
BLADE_MID = 0.049         # Schaftende -> Plattenmitte (Hoehenrichtung)
BLADE_LOW = 0.087         # Schaftende -> Unterkante der Platte


def build_armature(name, with_stick=True):
    arm = bpy.data.armatures.new(name)
    ob = bpy.data.objects.new(name, arm)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    tbl = bone_table()
    for n, par, h, tl, z in tbl:
        b = arm.edit_bones.new(n)
        b.head, b.tail = h, tl
        b.align_roll(Vector(z))
        b.use_deform = True
    for n, par, *_ in tbl:
        if par:
            arm.edit_bones[n].parent = arm.edit_bones[par]
            arm.edit_bones[n].use_connect = False
    if with_stick:
        # Griffpunkt der rechten Hand: Schlaeger liegt in der Ruhepose in der Faust,
        # Knochen zeigt entlang des Daumens zur Schaufel.
        hr = arm.edit_bones["hand_R"]
        Yh, Zh = hr.y_axis.copy(), hr.z_axis.copy()
        Xh = hr.x_axis.copy()
        G = hr.head + Yh * GRIP_Y + (-Xh) * GRIP_PN
        st = arm.edit_bones.new("stick")
        st.head = G
        st.tail = G + Zh * STICK_LEN_GRIP
        st.align_roll(-Yh)            # lokales +Z: Richtung Schaufelspitze (abgewinkelt)
        st.parent = hr
        st.use_deform = True
        Y, Z = st.y_axis.copy(), st.z_axis.copy()
        la = math.radians(LIE_DEG)
        bdir = Y * (-math.cos(la)) + Z * math.sin(la)
        hdir = -Y * math.sin(la) + Z * (-math.cos(la))
        c = st.tail + bdir * (BLADE_LEN * 0.5) - hdir * BLADE_MID
        bb = arm.edit_bones.new("stick_blade")
        bb.head, bb.tail = c, c + bdir * 0.14
        bb.align_roll(Y)
        bb.parent = st
        bb.use_deform = True
    bpy.ops.object.mode_set(mode="OBJECT")
    for b in ob.pose.bones:
        b.rotation_mode = "QUATERNION"
    return ob


# ---------------------------------------------------------------------------
# Geometrie: Loft
# ---------------------------------------------------------------------------
def _catmull(P, sub):
    """P: (n,k) Stuetzwerte -> Catmull-Rom verdichtet."""
    P = np.asarray(P, float)
    if len(P) < 3 or sub <= 1:
        return P
    Q = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    out = []
    for i in range(1, len(Q) - 2):
        for j in range(sub):
            t = j / sub
            p0, p1, p2, p3 = Q[i - 1], Q[i], Q[i + 1], Q[i + 2]
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
    out.append(P[-1])
    return np.array(out)


def loft(secs, n=20, sub=3, cap0=True, cap1=True, fwd=(0, -1, 0), e=2.0):
    """secs: Tupel (cx,cy,cz, rx, ry_vorn, ry_hinten[, exp]).
    Ringe senkrecht zur Bahn; rx quer, ry in Richtung fwd."""
    S_ = []
    for s in secs:
        s = list(s)
        if len(s) == 5:
            s.insert(5, s[4])
        if len(s) == 6:
            s.append(e)
        S_.append(s)
    A = _catmull(np.array(S_, float), sub)
    C = A[:, :3]
    T = np.gradient(C, axis=0)
    T /= np.linalg.norm(T, axis=1, keepdims=True) + 1e-9
    f = np.array(fwd, float)
    V = []
    th = np.linspace(0, 2 * np.pi, n, endpoint=False) + np.pi / n
    for i in range(len(C)):
        F = f - T[i] * f.dot(T[i])
        F /= np.linalg.norm(F) + 1e-9
        X = np.cross(F, T[i])
        rx, ryf, ryb, ex = A[i, 3:7]
        cs, sn = np.cos(th), np.sin(th)
        px = np.sign(cs) * np.abs(cs) ** (2 / ex) * rx
        py = np.sign(sn) * np.abs(sn) ** (2 / ex) * np.where(sn > 0, ryf, ryb)
        V.append(C[i] + np.outer(px, X) + np.outer(py, F))
    V = np.vstack(V)
    m = len(C)
    Fc = []
    for i in range(m - 1):
        for j in range(n):
            a, b = i * n + j, i * n + (j + 1) % n
            c, d = (i + 1) * n + (j + 1) % n, (i + 1) * n + j
            Fc.append((a, b, c, d))
    if cap0:
        Fc.append(tuple(range(n - 1, -1, -1)))
    if cap1:
        Fc.append(tuple((m - 1) * n + j for j in range(n)))
    return V, Fc


def uv_rect_loft(ob, n, m, rect, along_u=False, flip_ring=False):
    """UV eines loft(): Ring n, Abschnitte m, auf rect=(u0,v0,u1,v1). Laenge nach Bogenmass."""
    u0, v0, u1, v1 = rect
    me = ob.data
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    C = verts(ob)[:n * m].reshape(m, n, 3).mean(1)
    S = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(C, axis=0), axis=1))])
    S = S / (S[-1] + 1e-9)
    def co(i, j):
        a = j / n
        if flip_ring:
            a = 1 - a
        b = float(S[i])
        if along_u:
            return (u0 + (u1 - u0) * b, v0 + (v1 - v0) * a)
        return (u0 + (u1 - u0) * a, v0 + (v1 - v0) * b)
    quads = (m - 1) * n
    for k, poly in enumerate(me.polygons):
        ls = list(poly.loop_indices)
        if k < quads:
            i, j = k // n, k % n
            cs = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
            for li, c in zip(ls, cs):
                uv.data[li].uv = co(*c)
        else:
            for li in ls:
                uv.data[li].uv = ((u0 + u1) * 0.5, (v0 + v1) * 0.5)


def loft_ob(name, secs, n=12, sub=2, mat="body", wmode=0, rect=None, along_u=False, flip_ring=False, ao=1.0, **kw):
    """Loft als fertiges Teil mit Ring-Topologie und UV aus Ring und Laenge."""
    V, F = loft(secs, n=n, sub=sub, **kw)
    ob = new_obj(name, V, F)
    if rect is not None:
        uv_rect_loft(ob, n, len(V) // n, rect, along_u, flip_ring)
    ob["ao"] = ao
    return finish(ob, mat, wmode)


def new_obj(name, V, F):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(map(float, v)) for v in V], [], [tuple(map(int, f)) for f in F])
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def merged(name, parts):
    Vs, Fs, off = [], [], 0
    for V, F in parts:
        Vs.append(V)
        Fs += [tuple(i + off for i in f) for f in F]
        off += len(V)
    return new_obj(name, np.vstack(Vs), Fs)


def apply_mod(ob, mod):
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier=mod.name)


def remesh(ob, voxel, smooth=0, factor=0.5):
    m = ob.modifiers.new("r", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = voxel
    m.use_smooth_shade = True
    m.adaptivity = 0
    apply_mod(ob, m)
    if smooth:
        s = ob.modifiers.new("s", "SMOOTH")
        s.iterations = smooth
        s.factor = factor
        apply_mod(ob, s)
    return ob


def tri_count(ob):
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


def decimate(ob, target):
    cur = tri_count(ob)
    if cur <= target:
        return ob
    m = ob.modifiers.new("d", "DECIMATE")
    m.decimate_type = "COLLAPSE"
    m.ratio = target / cur
    apply_mod(ob, m)
    return ob


def verts(ob):
    a = np.zeros(len(ob.data.vertices) * 3)
    ob.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def set_verts(ob, V):
    ob.data.vertices.foreach_set("co", V.reshape(-1))
    ob.data.update()


def normals(ob):
    ob.data.update()
    a = np.zeros(len(ob.data.vertices) * 3)
    ob.data.vertex_normals.foreach_get("vector", a)
    return a.reshape(-1, 3)


def cut(ob, co, no):
    """Schneidet alles auf der +no-Seite der Ebene ab."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                           plane_co=Vector(co), plane_no=Vector(no), clear_outer=True)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def cut_mask(ob, co, no, maskfn):
    """Wie cut(), wirkt aber nur auf Flaechen, deren Mitte maskfn(p)=True erfuellt."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    fs = [f for f in bm.faces if maskfn(np.array(f.calc_center_median()))]
    ed = list({e for f in fs for e in f.edges})
    vs = list({v for f in fs for v in f.verts})
    r = bmesh.ops.bisect_plane(bm, geom=fs + ed + vs, plane_co=Vector(co), plane_no=Vector(no))
    c, n = Vector(co), Vector(no)
    dele = [f for f in bm.faces if maskfn(np.array(f.calc_center_median()))
            and (f.calc_center_median() - c).dot(n) > 0]
    bmesh.ops.delete(bm, geom=dele, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def keep_largest(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    seen, best = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, comp = [v], []
        seen.add(v.index)
        while stack:
            c = stack.pop()
            comp.append(c)
            for e in c.link_edges:
                o = e.other_vert(c)
                if o.index not in seen:
                    seen.add(o.index)
                    stack.append(o)
        if len(comp) > len(best):
            best = comp
    keep = set(v.index for v in best)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in keep], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def rim(ob, depth=0.012, inset=0.004):
    """Offene Kanten nach innen umschlagen: sichtbare Stoffdicke, keine Durchsicht."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    edges = [e for e in bm.edges if e.is_boundary]
    vn = {}
    for e in edges:
        for v in e.verts:
            vn[v.index] = v.normal.copy()
    ret = bmesh.ops.extrude_edge_only(bm, edges=edges)
    new = [g for g in ret["geom"] if isinstance(g, bmesh.types.BMVert)]
    # Richtung der Fortsetzung: von der Flaeche weg ist der Kantenrand; nach innen = -Normal
    for v in new:
        src = [e.other_vert(v) for e in v.link_edges if not e.other_vert(v) in new]
        n = src[0].normal if src else Vector((0, 0, 0))
        v.co += -n * (inset + depth * 0.4)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def finish(ob, mat, wmode):
    """Part fuer spaeteres Join vorbereiten."""
    me = ob.data
    me.update()
    ob["mat"] = mat
    ob["wmode"] = wmode
    if "ao" not in ob:
        ob["ao"] = 1.0
    return ob


# ---------------------------------------------------------------------------
# Haende (Faust um Griffachse). Lokale Achsen (pn, y, z): pn = Handflaeche,
# y = Handgelenk->Knoechel, z = Daumenseite.
# ---------------------------------------------------------------------------
def hand_geo(sgn, rest, scale=1.0, n_f=6):
    """rest: 4x4 (np) Ruhe-Matrix des Hand-Knochens. sgn +1 links, -1 rechts."""
    R = np.array(rest)
    def xf(V):
        L = V.copy() * scale
        L[:, 0] *= sgn
        return (R[:3, :3] @ L.T).T + R[:3, 3]
    def section(p, rp, rz):  # Abschnitt in lokalen Koordinaten (pn,y,z)
        return (p[0], p[1], p[2], rp, rz, rz, 2.2)
    parts = []
    # Handteller: Loft entlang y; "rx" -> pn, ry -> z
    pal = [(0.000, -0.015, 0.0, 0.021, 0.028, 0.028, 2.4),
           (0.002, 0.020, 0.0, 0.021, 0.036, 0.036, 2.6),
           (0.004, 0.060, 0.001, 0.018, 0.043, 0.043, 2.8),
           (0.004, 0.092, 0.001, 0.016, 0.043, 0.043, 2.8),
           (0.006, 0.106, 0.001, 0.010, 0.036, 0.036, 2.4)]
    V, F = loft(pal, n=12, sub=2, fwd=(0, 0, 1))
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


# ---------------------------------------------------------------------------
# Skinning: eine einzige analytische Funktion fuer alle Lagen -> Kleidung und
# Haut bewegen sich gleich und durchdringen sich nicht.
# ---------------------------------------------------------------------------
BODY, HEAD, HAND, FOOT, STICK, PONY = 0, 1, 2, 3, 4, 5


def _sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def compute_weights(P, mode, names):
    """P: (n,3) Ruhepositionen, mode: (n,) -> (n, bones) Gewichte."""
    idx = {n: i for i, n in enumerate(names)}
    W = np.zeros((len(P), len(names)))
    x, y, z = P.T
    # Rumpf-Kette
    wh = 1 - _sm(1.03, 1.14, z)
    ws = _sm(1.03, 1.14, z) * (1 - _sm(1.17, 1.29, z))
    wc = _sm(1.17, 1.29, z) * (1 - _sm(1.445, 1.485, z))
    wn = _sm(1.445, 1.485, z) * (1 - _sm(1.54, 1.585, z))
    wd = _sm(1.54, 1.585, z)
    trunk = np.stack([wh, ws, wc, wn, wd], 1)
    chain = ["hips", "spine", "chest", "neck", "head"]

    limb_w = np.zeros(len(P))
    for tag, s in (("L", 1), ("R", -1)):
        side = _sm(-0.015, 0.015, x * s)
        # Arm: Oberarm, Ellbogen-Helfer, Unterarm, Drehteil, Hand
        Sh = SHOULDER_L * (s, 1, 1)
        ad = ARM_DIR_L * (s, 1, 1)
        v = P - Sh
        t = v @ ad
        rad = np.linalg.norm(v - np.outer(t, ad), axis=1)
        m = _sm(-0.045, 0.085, t) * (1 - _sm(0.095, 0.135, rad)) * (x * s > 0.05)
        wt = L_UP + L_FORE
        a1, a2 = _sm(L_UP - 0.058, L_UP - 0.006, t), _sm(L_UP + 0.006, L_UP + 0.058, t)
        a3, a4 = _sm(L_UP + 0.07, L_UP + 0.21, t), _sm(wt - 0.035, wt + 0.01, t)
        wu = 1 - a1
        cl = 1 - _sm(-0.03, 0.075, t)
        W[:, idx["upper_arm_" + tag]] += m * wu * (1 - cl)
        W[:, idx["clav_" + tag]] += m * wu * cl
        W[:, idx["elbow_" + tag]] += m * a1 * (1 - a2)
        W[:, idx["forearm_" + tag]] += m * a2 * (1 - a3)
        W[:, idx["forearm_tw_" + tag]] += m * a3 * (1 - a4)
        W[:, idx["hand_" + tag]] += m * a4
        limb_w += m
        # Trapez und Schulteransatz gehen mit dem Schluesselbein
        tr = _sm(0.055, 0.155, x * s) * _sm(1.29, 1.40, z) * (1 - _sm(1.50, 1.54, z)) * (1 - m) * 0.85
        W[:, idx["clav_" + tag]] += tr
        limb_w += tr
        # Bein
        d = _sm(1.015, 0.875, z) * side
        back = _sm(0.03, 0.12, y)             # Gesaess bleibt laenger am Becken
        d = d * (1 - 0.35 * back * _sm(0.84, 0.95, z))
        tz = KNEE_L[2] - z
        b1, b2, b3 = _sm(-0.078, -0.012, tz), _sm(0.012, 0.078, tz), _sm(0.38, 0.44, tz)
        W[:, idx["thigh_" + tag]] += d * (1 - b1)
        W[:, idx["knee_" + tag]] += d * b1 * (1 - b2)
        W[:, idx["shin_" + tag]] += d * b2 * (1 - b3)
        W[:, idx["foot_" + tag]] += d * b3
        limb_w += d
    rest = np.clip(1 - limb_w, 0, 1)
    for k, n in enumerate(chain):
        W[:, idx[n]] += rest * trunk[:, k]
    # Starre Bereiche
    m = (mode == HEAD)
    W[m] = 0
    W[m, idx["head"]] = 1
    for tag, s in (("L", 1), ("R", -1)):
        hb = idx["hand_" + tag]
        m = (mode == HAND) & (x * s > 0)
        W[m] = 0
        W[m, hb] = 1
        m = (mode == FOOT) & (x * s > 0)
        keep = _sm(0.115, 0.15, z[m])
        toe = _sm(BALL_L[1] + 0.03, BALL_L[1] - 0.02, y[m]) * (1 - keep)
        W[m] = 0
        W[m, idx["foot_" + tag]] = (1 - keep) * (1 - toe)
        W[m, idx["toe_" + tag]] = toe
        W[m, idx["shin_" + tag]] = keep
    if "stick" in idx:
        m = mode == STICK
        W[m] = 0
        W[m, idx["stick"]] = 1
    if "pony_1" in idx:
        m = mode == PONY
        t = np.clip((PONY_ROOT[2] - z[m]) / 0.30, 0, 1)
        W[m] = 0
        a, b = _sm(0.0, 0.34, t), _sm(0.40, 0.75, t)
        W[m, idx["head"]] = 1 - a
        W[m, idx["pony_1"]] = a * (1 - b)
        W[m, idx["pony_2"]] = a * b
    # max. 4 Einfluesse
    order = np.argsort(-W, axis=1)
    for i in range(len(W)):
        W[i, order[i, 4:]] = 0
    W /= W.sum(1, keepdims=True) + 1e-12
    return W


def make_materials(table):
    """table: name -> (rgb, roughness). Die Farben sind nur Platzhalter; Godot ersetzt sie."""
    mats = {}
    for mn, (col, rough) in table.items():
        m = bpy.data.materials.new(mn)
        m.use_nodes = True
        b = m.node_tree.nodes.get("Principled BSDF")
        b.inputs["Base Color"].default_value = (*col, 1)
        b.inputs["Roughness"].default_value = rough
        m.diffuse_color = (*col, 1)
        mats[mn] = m
    return mats


def assemble(name, parts, arm_ob, mats, ao=True):
    """Parts zu EINEM Mesh verbinden, Materialien, Gewichte und Verdeckung setzen."""
    names = [b.name for b in arm_ob.data.bones]
    slot_names = list(mats.keys())
    for p in parts:
        me = p.data
        if "UVMap" not in me.uv_layers:
            me.uv_layers.new(name="UVMap")
        me.materials.clear()
        for mn in slot_names:
            me.materials.append(mats[mn])
        i = slot_names.index(p["mat"])
        idx = np.full(len(me.polygons), i, dtype=np.int32)
        me.polygons.foreach_set("material_index", idx)
        at = me.attributes.new("wmode", "INT", "POINT")
        at.data.foreach_set("value", np.full(len(me.vertices), int(p["wmode"]), dtype=np.int32))
        at = me.attributes.new("seen", "FLOAT", "POINT")
        at.data.foreach_set("value", np.full(len(me.vertices), float(p.get("ao", 1.0)), dtype=np.float32))
        if not p.get("keep_normals"):
            me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), dtype=bool))
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    ob.data.name = name
    P = verts(ob)
    mode = np.zeros(len(P), dtype=np.int32)
    ob.data.attributes["wmode"].data.foreach_get("value", mode)
    W = compute_weights(P, mode, names)
    ob.data.attributes.remove(ob.data.attributes["wmode"])
    groups = [ob.vertex_groups.new(name=n) for n in names]
    for bi, g in enumerate(groups):
        nz = np.nonzero(W[:, bi] > 1e-4)[0]
        for vi in nz:
            g.add([int(vi)], float(W[vi, bi]), "REPLACE")
    if ao:
        bake_ao(ob)
    ob.data.attributes.remove(ob.data.attributes["seen"])
    ob.parent = arm_ob
    m = ob.modifiers.new("Armature", "ARMATURE")
    m.object = arm_ob
    return ob


_DIRS = None


def bake_ao(ob, reach=0.22, extra=()):
    """Verdeckung je Vertex in die Vertexfarbe (R). Stoff und Haut teilen sich so die Schatten."""
    global _DIRS
    if _DIRS is None:
        g = np.pi * (3 - 5 ** 0.5)
        k = np.arange(26)
        zz = 1 - (k + 0.5) / 26
        rr = np.sqrt(1 - zz * zz)
        _DIRS = np.stack([np.cos(g * k) * rr, np.sin(g * k) * rr, zz], 1)
    me = ob.data
    dg = bpy.context.evaluated_depsgraph_get()
    tree = BVHTree.FromObject(ob, dg)
    trees = [tree] + [BVHTree.FromObject(o, dg) for o in extra]
    P = verts(ob)
    N = normals(ob)
    seen = np.zeros(len(P), dtype=np.float32)
    me.attributes["seen"].data.foreach_get("value", seen)
    out = np.ones(len(P))
    for i in range(len(P)):
        if seen[i] <= 0.0:
            out[i] = 0.0
            continue
        n = N[i]
        t = np.array((1, 0, 0)) if abs(n[0]) < 0.8 else np.array((0, 1, 0))
        u = np.cross(n, t); u /= np.linalg.norm(u) + 1e-9
        w = np.cross(n, u)
        D = np.outer(_DIRS[:, 0], u) + np.outer(_DIRS[:, 1], w) + np.outer(_DIRS[:, 2], n)
        o = Vector(P[i] + n * 0.004)
        hit = 0.0
        for d, c in zip(D, _DIRS[:, 2]):
            for tr in trees:
                r = tr.ray_cast(o, Vector(d), reach)
                if r[0] is not None:
                    hit += c * (1 - r[3] / reach * 0.6)
                    break
        out[i] = 1 - hit / _DIRS[:, 2].sum()
    # Einmal entlang der Kanten glaetten
    bm = bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table()
    sm = out.copy()
    for v in bm.verts:
        ne = [e.other_vert(v).index for e in v.link_edges]
        if ne:
            sm[v.index] = 0.5 * out[v.index] + 0.5 * out[ne].mean()
    bm.free()
    col = np.ones((len(P), 4), dtype=np.float32)
    col[:, 0] = np.clip(sm, 0, 1) ** 1.2 * 0.92 + 0.08
    ca = me.color_attributes.new("Col", "BYTE_COLOR", "POINT")
    ca.data.foreach_set("color", col.reshape(-1))
    me.color_attributes.active_color = ca
    return ca


def transfer_normals(ob, hi):
    """Glatte Normalen des dichten Modells auf das reduzierte uebertragen: Falten bleiben
    sichtbar, die Dreiecksstruktur der Reduktion verschwindet aus der Schattierung."""
    hi.data.calc_loop_triangles()
    bvh = BVHTree.FromObject(hi, bpy.context.evaluated_depsgraph_get())
    Nh = normals(hi)
    ids = np.empty(len(hi.data.polygons) * 3, dtype=np.int32) if False else None
    polys = hi.data.polygons
    co_h = verts(hi)
    P = verts(ob)
    out = []
    for p in P:
        loc, nor, idx, dist = bvh.find_nearest(Vector(p))
        if idx is None:
            out.append((0, 0, 1))
            continue
        vs = list(polys[idx].vertices)
        d = np.linalg.norm(co_h[vs] - np.array(loc), axis=1) + 1e-5
        w = 1 / d
        n = (Nh[vs] * w[:, None]).sum(0)
        n /= np.linalg.norm(n) + 1e-9
        out.append(tuple(float(c) for c in n))
    ob.data.polygons.foreach_set("use_smooth", np.ones(len(ob.data.polygons), dtype=bool))
    ob.data.normals_split_custom_set_from_vertices(out)
    ob["keep_normals"] = 1


# ---------------------------------------------------------------------------
# Pose-Solver: Parameter -> Armature-Raum-Matrizen -> FK-Keys
# ---------------------------------------------------------------------------
def Rx(a):
    return Matrix.Rotation(math.radians(a), 3, "X")


def Ry(a):
    return Matrix.Rotation(math.radians(a), 3, "Y")


def Rz(a):
    return Matrix.Rotation(math.radians(a), 3, "Z")


def eul(e):
    """(pitch vor, roll nach links, yaw nach links) in Grad."""
    return Rz(e[2]) @ Rx(e[0]) @ Ry(e[1])


def _T(pos):
    return Matrix.Translation(Vector(pos))


def _pivot(pos, R3):
    return _T(pos) @ R3.to_4x4() @ _T(-Vector(pos))


def frame(x, y, pos):
    z = x.cross(y).normalized()
    x = y.cross(z).normalized()
    m = Matrix(((x.x, y.x, z.x, pos.x), (x.y, y.y, z.y, pos.y), (x.z, y.z, z.z, pos.z), (0, 0, 0, 1)))
    return m


def limb(a, c, pole, l1, l2):
    d = c - a
    L = d.length
    reach = (l1 + l2) * 0.9985
    over = max(L - reach, 0.0)
    L = min(L, reach)
    dn = d.normalized()
    x = (l1 * l1 - l2 * l2 + L * L) / (2 * L)
    h = math.sqrt(max(l1 * l1 - x * x, 1e-9))
    p = (pole - dn * pole.dot(dn)).normalized()
    b = a + dn * x + p * h
    c2 = a + dn * L
    n = p.cross(dn).normalized()
    return b, c2, n, (b - a).normalized(), (c2 - b).normalized(), over


def hinge(n, y1, y2, b, r):
    """Helfer-Matrix am Gelenk: halber Winkel, an der Aussenseite um den Gehrungsbetrag geschoben."""
    ym = (y1 + y2).normalized()
    M = frame(n, ym, b)
    c = max(ym.dot(y1), 0.35)
    out = y1 - y2
    if out.length > 1e-4:
        M.translation = b + out.normalized() * r * (1 / c - 1) * 0.6
    return M


def _sc(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def _twist_y(q):
    return 2 * math.atan2(q.y, q.w)


DEFAULT = {
    "hip": (0, 0, 0.96), "hipR": (0, 0, 0), "spine": (0, 0, 0), "chest": (0, 0, 0),
    "neck": (0, 0, 0), "head": (0, 0, 0),
    "fL": (0.112, -0.135, 0.022, 0, 0, 0), "fR": (-0.112, -0.135, 0.022, 0, 0, 0),
    "kL": (0.1, -1, 0), "kR": (-0.1, -1, 0),
    "eL": (0.6, 1, -0.3), "eR": (-0.6, 1, -0.3),
    # Schlaeger: Griff rechte Hand, Schaftende, Wunschrichtung Schaufelspitze
    "sR": (-0.15, -0.35, 0.8), "sH": (0.3, -0.7, 0.04), "sT": (0.3, -0.8, 0), "gL": 0.36,
    "sA": 1.0,     # 1 = Schaufelebene senkrecht auf den Boden ausrichten
    "sG": 1.0,     # 1 = Unterkante der Schaufel exakt auf Bodenniveau ziehen
    "sF": 0.0,     # 1 = Schlaeger im Brustraum, 0 = Weltraum (Armature)
    "sW": 0.0,     # Drehung des Schlaegers um den Schaft (Grad, + oeffnet die Vorhand nach oben)
    "cL": (0, 0), "cR": (0, 0),   # Schulterguertel: Zusatz Hub, Vorschub (Grad)
    # freie linke/rechte Hand: Gewicht, Handgelenkziel, Handdrehung gegen Unterarm
    "hfL": 0.0, "wL": (0.3, -0.2, 0.9), "hrL": (0, 0, 0),
    "hfR": 0.0, "wR": (-0.3, -0.2, 0.9), "hrR": (0, 0, 0),
}


POS_BONES = ("hips", "stick", "knee_L", "knee_R", "elbow_L", "elbow_R")


class Rig:
    def __init__(self, arm_ob):
        self.ob = arm_ob
        self.names = [b.name for b in arm_ob.data.bones]
        self.R = {b.name: b.matrix_local.copy() for b in arm_ob.data.bones}
        self.P = {b.name: (b.parent.name if b.parent else None) for b in arm_ob.data.bones}
        self.has_stick = "stick" in self.R
        self.Rrel = {}
        for n in self.names:
            p = self.P[n]
            self.Rrel[n] = (self.R[p].inverted() @ self.R[n]) if p else self.R[n].copy()
        self.stats = {}
        if self.has_stick:
            hr = self.R["hand_R"]
            self.stick_in_hand = hr.inverted() @ self.R["stick"]

    def head(self, n):
        return self.R[n].translation.copy()

    def solve(self, p):
        """p: dict -> (M, err) mit M[name] = Armature-Raum-Matrix."""
        q = dict(DEFAULT)
        q.update(p)
        R, M, E = self.R, {}, {"grip": 0.0, "wrist": 0.0, "leg": 0.0}
        M["root"] = R["root"].copy()
        hip0 = self.head("hips")
        T_h = _T(q["hip"]) @ eul(q["hipR"]).to_4x4() @ _T(-hip0)
        M["hips"] = T_h @ R["hips"]
        Tb = {"hips": T_h}
        for n, par in (("spine", "hips"), ("chest", "spine"), ("neck", "chest"), ("head", "neck")):
            Tb[n] = Tb[par] @ _pivot(self.head(n), eul(q[n]))
            M[n] = Tb[n] @ R[n]
        M["pony_1"] = Tb["head"] @ R["pony_1"]
        M["pony_2"] = Tb["head"] @ R["pony_2"]
        # Beine
        for tag in "LR":
            f = q["f" + tag]
            ball0 = self.head("toe_" + tag)
            D = eul((f[3], f[4], f[5]))
            Tf = _T(f[:3]) @ D.to_4x4() @ _T(-ball0)
            ankle = Tf @ self.head("foot_" + tag)
            a = Tb["hips"] @ self.head("thigh_" + tag)
            b, c, n, y1, y2, over = limb(a, ankle, Vector(q["k" + tag]), self._len("thigh_" + tag), self._len("shin_" + tag))
            M["thigh_" + tag] = frame(n, y1, a)
            M["shin_" + tag] = frame(n, y2, b)
            M["knee_" + tag] = hinge(n, y1, y2, b, 0.052)
            Mf = Tf @ R["foot_" + tag]
            Mf.translation = c
            M["foot_" + tag] = Mf
            # Zehen bleiben am Boden, solange der Ballen dort steht, und heben sich mit dem Fuss ab
            flat = 1 - _sc(0.012, 0.075, f[2] - 0.022)
            pz = min(max(f[3], -10), 62) * flat
            Dt = eul((f[3] - pz, f[4], f[5]))
            M["toe_" + tag] = _T(Mf @ Vector((0, self._len("foot_" + tag), 0))) @ Dt.to_4x4() @ _T(-ball0) @ R["toe_" + tag]
            E["leg"] = max(E["leg"], over)
        # Schlaeger
        M_stick = None
        if self.has_stick:
            sR, sH, sT = Vector(q["sR"]), Vector(q["sH"]), Vector(q["sT"])
            if q["sF"] > 0:
                Tc = Tb["chest"]
                w = q["sF"]
                sR = sR.lerp(Tc @ sR, w)
                sH = sH.lerp(Tc @ sH, w)
                sT = sT.lerp(Tc.to_3x3() @ sT, w)
            d = sH - sR
            d.normalize()
            Gr = sH - d * STICK_LEN_GRIP
            hz = Vector((d.x, d.y, 0))
            if hz.length > 1e-3:
                hz.normalize()
                a = q["sA"]
                sT = (sT.normalized() * (1 - a) + hz * a)
            t = sT - d * sT.dot(d)
            M_stick = frame(d.cross(t.normalized()), d, Gr)  # X = Y x Z
            if q["sW"]:
                tt = M_stick.translation.copy()
                M_stick = M_stick @ Matrix.Rotation(math.radians(q["sW"]), 4, "Y")
                M_stick.translation = tt
            if q["sG"] > 0:
                la = math.radians(LIE_DEG)
                Y_, Z_ = Vector((0, 1, 0)), Vector((0, 0, 1))
                b_ = Y_ * (-math.cos(la)) + Z_ * math.sin(la)
                h_ = -Y_ * math.sin(la) + Z_ * (-math.cos(la))
                low = min((M_stick @ (Y_ * STICK_LEN_GRIP + b_ * u - h_ * BLADE_LOW)).z for u in (0.0, 0.14, 0.26))
                Gr = Gr + Vector((0, 0, (0.004 - low) * q["sG"]))
                M_stick.translation = Gr
            Gl = Gr + d * q["gL"]
        # Schulterguertel folgt dem Handziel: heben, vorschieben, ueber die Brust greifen
        Tcl = {}
        for tag, sg in (("L", 1.0), ("R", -1.0)):
            if self.has_stick and q["hf" + tag] <= 0.5:
                tgt = Gr if tag == "R" else Gl
            else:
                tgt = Vector(q["w" + tag])
            sh0 = self.head("upper_arm_" + tag)
            dd = (Tb["chest"].inverted() @ tgt) - sh0
            dd.normalize()
            up, fw, ou = dd.z, -dd.y, dd.x * sg
            el = 21 * _sc(0.15, 0.95, up) - 5 * _sc(0.2, 0.9, -up) + q["c" + tag][0]
            pr = 12 * _sc(0.1, 0.9, fw) + 10 * _sc(0.0, 0.8, -ou) - 9 * _sc(0.2, 0.9, -fw) + q["c" + tag][1]
            Tcl[tag] = Tb["chest"] @ _pivot(self.head("clav_" + tag), Rz(-sg * pr) @ Ry(-sg * el))
            M["clav_" + tag] = Tcl[tag] @ R["clav_" + tag]
        # Schlaeger-Griff: Haende bleiben IMMER am Schaft. Rechts: Schlaeger gibt nach,
        # links: Griff rutscht am Schaft. Beides stetig, damit nichts springt.
        def grip_solve(tag, sg, G, sh, l1, l2, pole):
            v = G - sh
            Y = (v - d * v.dot(d)).normalized()
            for _ in range(4):
                X = Y.cross(d).normalized()
                pn = X * sg
                wrist = G - Y * GRIP_Y - pn * GRIP_PN
                b, c, n, y1, y2, over = limb(sh, wrist, pole, l1, l2)
                t = y2 - d * y2.dot(d)
                # etwas Ueberstreckung ist natuerlich; Y folgt dem Unterarm. t nicht normieren:
                # liegt der Schaft fast in Unterarmrichtung, waere t reines Rauschen und die Hand wuerde kreiseln
                Y = (Y * 0.35 + t * 0.65).normalized()
            X = Y.cross(d).normalized()
            pn = X * sg
            wrist = G - Y * GRIP_Y - pn * GRIP_PN
            return Y, X, wrist

        REACH = 0.975
        if self.has_stick:
            for tag, sg, pole_key in (("R", -1.0, "eR"),):
                sh = Tcl["R"] @ self.head("upper_arm_R")
                l1, l2 = self._len("upper_arm_R"), self._len("forearm_R")
                Y, X, wrist = grip_solve("R", -1.0, Gr, sh, l1, l2, Vector(q["eR"]))
                dist = (wrist - sh).length
                lim = (l1 + l2) * REACH
                if dist > lim:
                    Gr = Gr + (sh - wrist).normalized() * (dist - lim)
                    M_stick.translation = Gr
                    E["slip"] = max(E.get("slip", 0.0), dist - lim)
            shL = Tcl["L"] @ self.head("upper_arm_L")
            l1, l2 = self._len("upper_arm_L"), self._len("forearm_L")
            if q["hfL"] <= 0.5:
                lo, hi = 0.17, float(q["gL"])
                Gl = Gr + d * hi
                Y, X, wrist = grip_solve("L", 1.0, Gl, shL, l1, l2, Vector(q["eL"]))
                if (wrist - shL).length > (l1 + l2) * REACH:
                    for _ in range(9):
                        mid = 0.5 * (lo + hi)
                        Y, X, wrist = grip_solve("L", 1.0, Gr + d * mid, shL, l1, l2, Vector(q["eL"]))
                        if (wrist - shL).length > (l1 + l2) * REACH:
                            hi = mid
                        else:
                            lo = mid
                    Gl = Gr + d * lo
                    E["gslide"] = max(E.get("gslide", 0.0), float(q["gL"]) - lo)
                    Y, X, wrist = grip_solve("L", 1.0, Gl, shL, l1, l2, Vector(q["eL"]))
                    ex = (wrist - shL).length - (l1 + l2) * REACH
                    if ex > 0:          # letzte Sicherung: ganzer Schlaeger folgt der linken Hand
                        sft = (shL - wrist).normalized() * ex
                        Gr, Gl = Gr + sft, Gl + sft
                        M_stick.translation = Gr
                        E["slip"] = max(E.get("slip", 0.0), ex)
        # Arme
        for tag, sg in (("L", 1.0), ("R", -1.0)):
            sh = Tcl[tag] @ self.head("upper_arm_" + tag)
            l1, l2 = self._len("upper_arm_" + tag), self._len("forearm_" + tag)
            free = q["hf" + tag] > 0.5 or not self.has_stick
            pole = Vector(q["e" + tag])
            if not free:
                G = Gr if tag == "R" else Gl
                Y, X, wrist = grip_solve(tag, sg, G, sh, l1, l2, pole)
                Mh_rot = frame(X, Y, wrist)
                b, c, n, y1, y2, over = limb(sh, wrist, pole, l1, l2)
                E["grip"] = max(E["grip"], over)
                Mh_rot.translation = c
            else:
                wrist = Vector(q["w" + tag])
                b, c, n, y1, y2, over = limb(sh, wrist, pole, l1, l2)
                Mh_rot = None
            Mu, Mfo = frame(n, y1, sh), frame(n, y2, b)
            if Mh_rot is None:
                Mh_rot = Mfo @ eul(q["hr" + tag]).to_4x4()
                Mh_rot.translation = c
            rel = (Mfo.to_3x3().inverted() @ Mh_rot.to_3x3()).to_quaternion()
            tw = (_twist_y(rel) + math.pi) % (2 * math.pi) - math.pi
            # Weich begrenzt und periodisch: Bei +-180 Grad gaebe es sonst einen Sprung im Unterarm
            tw = 1.15 * math.sin(tw)
            lo = l2 * 0.5
            Mtw = Mfo @ Matrix.Rotation(tw * 0.8, 4, "Y")
            Mtw.translation = b + y2 * lo
            Mfo = Mfo @ Matrix.Rotation(tw * 0.25, 4, "Y")
            Mfo.translation = b
            if not free:
                ang = math.degrees(Vector(Mh_rot.col[1][:3]).angle(Vector(Mfo.col[1][:3])))
                E["wrist"] = max(E["wrist"], ang)
            M["upper_arm_" + tag], M["forearm_" + tag], M["hand_" + tag] = Mu, Mfo, Mh_rot
            M["forearm_tw_" + tag] = Mtw
            M["elbow_" + tag] = hinge(n, y1, y2, b, 0.036)
        if self.has_stick:
            # Griffkorrektur: Schlaeger haengt an hand_R (M_stick exakt, wenn erreichbar)
            M["stick"] = M_stick
            E["blade"] = (M_stick @ self.Rrel["stick_blade"]).translation.z
            M_stick_rel = self.Rrel["stick_blade"]
            M["stick_blade"] = M_stick @ M_stick_rel
        return M, E

    def _len(self, n):
        return self.ob.data.bones[n].length

    def basis(self, M):
        out = {}
        for n in self.names:
            p = self.P[n]
            base = M[p].inverted() @ M[n] if p else M[n]
            out[n] = self.Rrel[n].inverted() @ base
        return out

    def bake(self, name, sampler, frames, loop=False):
        """sampler(i, t01) -> Parameterdict. frames = Anzahl Intervalle."""
        tracks = {n: [] for n in self.names}
        errs = {"grip": 0.0, "wrist": 0.0, "leg": 0.0, "slip": 0.0, "gslide": 0.0}
        prev = {}
        blade = []
        for i in range(frames + 1):
            k = 0 if (loop and i == frames) else i
            M, E = self.solve(sampler(k, k / frames))
            for key in errs:
                errs[key] = max(errs[key], E.get(key, 0.0))
            if "blade" in E:
                blade.append(E["blade"])
            bs = self.basis(M)
            for n in self.names:
                q = bs[n].to_quaternion()
                if n in prev and q.dot(prev[n]) < 0:
                    q = -q
                prev[n] = q
                tracks[n].append((bs[n].to_translation(), q))
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        slot = act.slots.new("OBJECT", self.ob.name)
        strip = act.layers.new("L").strips.new(type="KEYFRAME")
        cb = strip.channelbag(slot, ensure=True)
        for n in self.names:
            tr = tracks[n]
            locs = np.array([t[0] for t in tr])
            quats = np.array([tuple(t[1]) for t in tr])
            base = 'pose.bones["%s"].' % n
            def put(path, arr, idx):
                fc = cb.fcurves.new(base + path, index=idx, group_name=n)
                fc.keyframe_points.add(len(arr))
                co = np.empty(len(arr) * 2)
                co[0::2] = np.arange(len(arr))
                co[1::2] = arr
                fc.keyframe_points.foreach_set("co", co)
                fc.keyframe_points.foreach_set("interpolation", np.ones(len(arr), dtype=np.int32))
                fc.update()
            for c in range(4):
                put("rotation_quaternion", quats[:, c], c)
            if n in POS_BONES:
                for c in range(3):
                    put("location", locs[:, c], c)
        self.ob.animation_data_create()
        self.ob.animation_data.action = act
        self.ob.animation_data.action_slot = slot
        self.stats[name] = (frames, errs)
        print("CLIP %-16s %3df grip_over=%.3f slip=%.3f gslide=%.3f wrist=%3.0f leg_over=%.3f" % (name, frames, errs["grip"], errs["slip"], errs["gslide"], errs["wrist"], errs["leg"]) + (" blade_z=%.3f..%.3f" % (min(blade), max(blade)) if blade else ""))
        return act


# Interpolation von Keyposen: Hermite mit Monotonie-Limiter (kein Ueberschwingen,
# gleiche Nachbarkeys halten exakt).
def sampler_from_keys(keys, frames, loop=False, base=None):
    """keys: [(frame, dict)]; fehlende Werte werden vom Vorgaenger uebernommen."""
    base = dict(DEFAULT if base is None else base)
    keys = sorted(keys, key=lambda k: k[0])
    full, cur = [], dict(base)
    for f, d in keys:
        cur = dict(cur)
        cur.update(d)
        full.append((f, cur))
    if loop:
        f0, d0 = full[0]
        if full[-1][0] != frames:
            full.append((frames, dict(d0)))
    ts = np.array([k[0] for k in full], float)
    channels = {}
    for name in full[0][1]:
        channels[name] = np.array([np.atleast_1d(k[1][name]) for k in full], float)

    def tangents(v):
        n = len(ts)
        m = np.zeros_like(v)
        for i in range(n):
            if loop:
                im, ip = (i - 1) % (n - 1), (i + 1) % (n - 1)
                if i == n - 1:
                    im, ip = n - 2, 1
                dt0 = ts[i] - ts[im] if ts[i] > ts[im] else ts[i] + frames - ts[im]
                dt1 = ts[ip] - ts[i] if ts[ip] > ts[i] else ts[ip] + frames - ts[i]
                d0, d1 = (v[i] - v[im]) / dt0, (v[ip] - v[i]) / dt1
            else:
                if i == 0 or i == n - 1:
                    continue
                d0 = (v[i] - v[i - 1]) / (ts[i] - ts[i - 1])
                d1 = (v[i + 1] - v[i]) / (ts[i + 1] - ts[i])
            m[i] = np.where(d0 * d1 > 0, 2 * d0 * d1 / (d0 + d1 + 1e-12), 0)
        return m

    tan = {k: tangents(v) for k, v in channels.items()}

    def sample(i, t01):
        f = min(max(float(i), ts[0]), ts[-1])
        j = int(np.searchsorted(ts, f, side="right") - 1)
        j = min(j, len(ts) - 2)
        h = ts[j + 1] - ts[j]
        u = (f - ts[j]) / h
        h00, h10, h01, h11 = 2*u**3 - 3*u**2 + 1, u**3 - 2*u**2 + u, -2*u**3 + 3*u**2, u**3 - u**2
        out = {}
        for k, v in channels.items():
            r = h00 * v[j] + h10 * h * tan[k][j] + h01 * v[j + 1] + h11 * h * tan[k][j + 1]
            out[k] = tuple(float(a) for a in r) if len(r) > 1 else float(r[0])
        return out
    return sample


def export_glb(path, objs):
    bpy.context.scene.render.fps = FPS
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    for b in objs[0].pose.bones:
        b.location = (0, 0, 0)
        b.rotation_quaternion = (1, 0, 0, 0)
    objs[0].animation_data.action = None
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True,
        export_yup=True, export_apply=False, export_texcoords=True, export_normals=True,
        export_materials="EXPORT", export_skins=True, export_animations=True,
        export_animation_mode="ACTIONS", export_force_sampling=True, export_frame_step=1,
        export_optimize_animation_size=False, export_anim_slide_to_zero=True,
        export_morph=True, export_morph_normal=True, export_morph_tangent=False,
        export_def_bones=False, export_rest_position_armature=True,
        export_extras=False, export_tangents=False, export_vertex_color="ACTIVE",
    )
    print("EXPORT", path, os.path.getsize(path) // 1024, "KB")
