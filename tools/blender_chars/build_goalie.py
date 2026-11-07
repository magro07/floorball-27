"""Baut assets/models/goalie.glb. Aufruf: blender -b --factory-startup -P build_goalie.py [-- schnell]
Floorball-Torwart: Trikot, lange Hose, Helm mit Gitter, duenne Handschuhe, kein Schlaeger."""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
import numpy as np
from chars_lib import *
from chars_lib import _sm
from parts import *
from kit import *

MATERIALS = {"kit": ((0.05, 0.05, 0.06), 0.75), "body": ((0.1, 0.1, 0.1), 0.6), "head": ((0.78, 0.55, 0.42), 0.6)}
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
QUICK = "schnell" in ARGS


def make_mask(head):
    """Helmschale aus dem Kopf aufgeblasen, Gesichtsfeld offen, davor das Gitter."""
    na, ne = 40, 17
    V, F, keep = [], [], {}
    for i in range(na):
        a = -180 + 360 * i / na
        for j in range(ne + 1):
            e = -46 + 132 * j / ne
            p, _ = scalp_point(a, e, 0.017)
            V.append(p)
    def idx(i, j):
        return (i % na) * (ne + 1) + j
    for i in range(na):
        for j in range(ne):
            c = V[idx(i, j)] * 0.25 + V[idx(i + 1, j)] * 0.25 + V[idx(i, j + 1)] * 0.25 + V[idx(i + 1, j + 1)] * 0.25
            # Gesichtsfeld als Ellipse: Mit dem Rechteck zackte der Rand in Stufen
            face = c[1] < -0.030 and (c[0] / 0.080) ** 2 + ((c[2] - 1.655) / 0.074) ** 2 < 1.0
            neck = c[2] < 1.585 and c[1] > -0.045
            if not face and not neck and c[2] > 1.55:
                F.append((idx(i, j), idx(i + 1, j), idx(i + 1, j + 1), idx(i, j + 1)))
    pole = len(V)
    V.append(scalp_point(0, 90, 0.017)[0])
    for i in range(na):
        F.append((idx(i, ne), idx(i + 1, ne), pole))
    ob = new_obj("shell", np.array(V), F)
    me = ob.data
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    # Rand des Gesichtsfelds entlang der Kante glaetten, Treppenstufen verschwinden
    edge = [v for v in bm.verts if v.is_boundary and v.co.y < -0.02 and v.co.z > 1.57]
    for _ in range(6):
        new = {}
        for v in edge:
            nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
            if len(nb) == 2:
                new[v] = v.co * 0.4 + (nb[0].co + nb[1].co) * 0.3
        for v, c in new.items():
            v.co = c
    bm.to_mesh(me); bm.free()
    me.update()
    V, N = verts(ob), normals(ob)
    if ((V - V.mean(0)) * N).sum() < 0:
        bm = bmesh.new(); bm.from_mesh(me)
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(me); bm.free()
        me.update()
    rim(ob, depth=0.012, inset=0.006)
    # Gitter
    bars = []
    # Gitter umschliesst das Gesicht und laeuft seitlich bis an die Helmschale, statt flach davor zu stehen
    def face_y(x, z):
        return -0.104 + 8.2 * x * x - 0.012 * (1 - ((z - 1.655) / 0.095) ** 2)
    for x in (-0.078, -0.052, -0.026, 0.0, 0.026, 0.052, 0.078):
        r = 0.0036 if abs(x) > 0.07 else 0.0026
        sec = [(x, face_y(x, z), z, r, r, r) for z in (1.578, 1.61, 1.655, 1.70, 1.732)]
        bars.append(loft(sec, n=4, sub=1, fwd=(1, 0, 0)))
    xs = np.linspace(-0.082, 0.082, 9)
    for z in (1.585, 1.622, 1.66, 1.697, 1.728):
        r = 0.0034 if z in (1.585, 1.728) else 0.0026
        sec = [(x, face_y(x, z), z, r, r, r) for x in xs]
        bars.append(loft(sec, n=4, sub=1, fwd=(0, 0, 1)))
    cage = merged("cage", bars)
    uv_flat(ob, UV_MASK, (0, 2))
    uv_flat(cage, UV_MASK, (0, 2))
    return [finish(ob, "body", HEAD), finish(cage, "body", HEAD)]


def make_pants(target=1100):
    pel = [(0, 0.008, 1.02, 0.170, 0.122, 0.130, 2.4), (0, 0.010, 0.92, 0.186, 0.132, 0.150, 2.4),
           (0, 0.010, 0.84, 0.182, 0.122, 0.136, 2.4)]
    p = [loft(pel, n=28, sub=3)]
    for s in (1, -1):
        leg = [(s * 0.094, 0.006, 0.92, 0.092, 0.112, 0.122), (s * 0.104, 0.002, 0.74, 0.098, 0.106, 0.112),
               (s * 0.107, 0.000, 0.56, 0.088, 0.092, 0.094), (s * 0.106, 0.000, 0.50, 0.086, 0.092, 0.090),
               (s * 0.107, 0.004, 0.36, 0.080, 0.082, 0.088), (s * 0.108, 0.004, 0.22, 0.070, 0.074, 0.076),
               (s * 0.108, 0.004, 0.10, 0.066, 0.072, 0.074), (s * 0.108, 0.004, 0.04, 0.066, 0.072, 0.074)]
        p.append(loft(leg, n=20, sub=3))
    ob = merged("pants", p)
    remesh(ob, 0.0085, smooth=8, factor=0.5)
    keep_largest(ob)
    V, N = verts(ob), normals(ob)
    a = np.arctan2(V[:, 0], -V[:, 1])
    set_verts(ob, V + N * (0.0028 * np.sin(a * 6 + V[:, 2] * 11) * _sm(0.86, 0.72, V[:, 2]))[:, None])
    cut(ob, (0, 0, 1.0), (0, 0, 1))
    cut(ob, (0, 0, 0.115), (0, 0, -1))
    decimate(ob, target)
    rim(ob, depth=0.012)
    shorts_uv(ob)
    return finish(ob, "kit", BODY)


def make_pads(target=240):
    """Knieschoner: Der Torwart kniet das ganze Spiel."""
    out = []
    for s in (1, -1):
        x = s * 0.106
        cap = [(x, -0.052, 0.635, 0.044, 0.034, 0.022), (x, -0.062, 0.57, 0.078, 0.048, 0.030),
               (x, -0.066, 0.50, 0.084, 0.056, 0.034), (x, -0.062, 0.43, 0.076, 0.050, 0.030),
               (x, -0.050, 0.37, 0.044, 0.034, 0.022)]
        ob = new_obj("kneepad", *loft(cap, n=12, sub=2))
        decimate(ob, target)
        uv_flat(ob, UV_PAD, (0, 2))
        out.append(finish(ob, "body", BODY))
    return out


def make_sleeves(arm, g):
    """Lange Aermel, Haende in duennen Handschuhen."""
    out = []
    k = 1.0 if g == "m" else 0.92
    sl = [(t, a * k, b * k, c * k) for t, a, b, c in [(0.22, 0.056, 0.056, 0.054), (0.30, 0.054, 0.052, 0.052), (0.36, 0.052, 0.050, 0.050),
                                                     (0.44, 0.046, 0.042, 0.042), (0.53, 0.038, 0.032, 0.032), (0.565, 0.036, 0.031, 0.031)]]
    for s, tag in ((1, "L"), (-1, "R")):
        out.append(arm_ob(s, sl, "sleeve", "kit", rect=UV_SOCK, n=10, sub=1, cap0=False, cap1=False))
        Rm = arm.data.bones["hand_" + tag].matrix_local
        ob = merged("glove", hand_geo(s, Rm, scale=1.08 if g == "m" else 1.0, n_f=4))
        decimate(ob, 300)
        uv_flat(ob, UV_GLOVE, (1, 2))
        out.append(finish(ob, "body", HAND))
    return out


def body(arm, g, mats, ao):
    parts = make_jersey(g, target=1700) + [make_pants()] + make_pads()
    parts += make_sleeves(arm, g)
    parts += shoe(1) + shoe(-1)
    ob = assemble("body_" + g, parts, arm, mats, ao=ao)
    print("TOTAL TRIS body_%s" % g, tri_count(ob))
    return ob


def build_mesh():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = make_materials(MATERIALS)
    arm = build_armature("goalie_rig", with_stick=False)
    obs = [body(arm, "m", mats, not QUICK)]
    if not QUICK:
        obs.append(body(arm, "f", mats, True))
    ob, ears_ob, neck, n0 = make_head()
    mask = make_mask(ob)
    head = assemble("head", [ob, ears_ob, neck], arm, mats, ao=False)
    m = assemble("mask", mask, arm, mats, ao=False)
    print("TOTAL TRIS head", tri_count(head), "mask", tri_count(m))
    return arm, obs + [head, m]


if __name__ == "__main__":
    arm, obs = build_mesh()
    from anims_goalie import add_clips
    rig = Rig(arm)
    add_clips(rig)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BUILD, "goalie.blend"))
    export_glb(os.path.join(PROJECT, "assets/models/goalie.glb"), [arm] + obs)
