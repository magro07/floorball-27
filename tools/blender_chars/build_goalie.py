"""Baut assets/models/goalie.glb. Aufruf: blender -b --factory-startup -P build_goalie.py"""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
import numpy as np
from chars_lib import *
from chars_lib import _sm
from parts import *

MATERIALS = {
    "jersey": ((0.95, 0.72, 0.05), 0.7), "pants": ((0.05, 0.06, 0.09), 0.75),
    "pads": ((0.82, 0.83, 0.85), 0.55), "mask": ((0.90, 0.90, 0.92), 0.35),
    "gloves": ((0.10, 0.12, 0.16), 0.6), "shoes": ((0.2, 0.2, 0.22), 0.5),
    "skin": ((0.78, 0.55, 0.42), 0.6),
}


def uv_front_back(ob, z0, z1):
    me = ob.data
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    V = verts(ob)
    for poly in me.polygons:
        c = V[list(poly.vertices)].mean(0)
        for li in poly.loop_indices:
            p = V[me.loops[li].vertex_index]
            vv = np.clip((p[2] - z0) / (z1 - z0), 0, 1)
            uu = 0.25 + np.clip(p[0], -0.245, 0.245) if c[1] < 0 else 0.75 - np.clip(p[0], -0.245, 0.245)
            uv.data[li].uv = (float(uu), float(vv))


def make_mask(head):
    me = head.data.copy()
    ob = bpy.data.objects.new("shell", me)
    bpy.context.scene.collection.objects.link(ob)
    V, N = verts(ob), normals(ob)
    # Schale: Kopf aufgeblasen und geglaettet, Gesichtsfeld offen
    V = V + N * 0.017
    set_verts(ob, V)
    s = ob.modifiers.new("s", "SMOOTH"); s.iterations = 30; s.factor = 0.6
    apply_mod(ob, s)
    V = verts(ob)
    op = (V[:, 1] < -0.035) & (V[:, 2] > 1.585) & (V[:, 2] < 1.725) & (np.abs(V[:, 0]) < 0.066)
    low = V[:, 2] < 1.555
    neck = (V[:, 2] < 1.60) & (V[:, 1] > -0.03)
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if op[v.index] or low[v.index] or neck[v.index]], context="VERTS")
    bm.to_mesh(me)
    bm.free()
    me.update()
    bm = bmesh.new()
    bm.from_mesh(me)
    bnd = [v for v in bm.verts if v.is_boundary]
    for _ in range(25):
        bmesh.ops.smooth_vert(bm, verts=bnd, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(me)
    bm.free()
    me.update()
    decimate(ob, 560)
    rim(ob, depth=0.012, inset=0.006)
    # Gitter
    bars = []
    def face_y(x, z):
        return -0.097 - 0.018 * (1 - (x / 0.08) ** 2) * (1 - ((z - 1.655) / 0.095) ** 2)
    for x in (-0.056, -0.034, -0.012, 0.012, 0.034, 0.056):
        sec = [(x, face_y(x, z), z, 0.0028, 0.0028, 0.0028) for z in (1.575, 1.61, 1.655, 1.70, 1.735)]
        bars.append(loft(sec, n=4, sub=1, fwd=(1, 0, 0)))
    for z in (1.59, 1.625, 1.66, 1.695, 1.73):
        sec = [(x, face_y(x, z), z, 0.0028, 0.0028, 0.0028) for x in (-0.075, -0.04, 0.0, 0.04, 0.075)]
        bars.append(loft(sec, n=4, sub=1, fwd=(0, 0, 1)))
    cage = merged("cage", bars)
    return [finish(ob, "mask", HEAD), finish(cage, "mask", HEAD)]


def make_torso(target=1700):
    tor = [(0, 0.008, 0.86, 0.200, 0.150, 0.158, 2.4), (0, 0.006, 0.98, 0.192, 0.148, 0.150, 2.4),
           (0, 0.004, 1.10, 0.190, 0.150, 0.140, 2.4), (0, 0.002, 1.25, 0.204, 0.160, 0.142, 2.4),
           (0, 0.004, 1.38, 0.206, 0.145, 0.136, 2.3), (0, 0.010, 1.450, 0.150, 0.104, 0.110, 2.2),
           (0, 0.014, 1.495, 0.098, 0.080, 0.088, 2.1), (0, 0.016, 1.530, 0.074, 0.070, 0.076, 2.0)]
    p = [loft(tor, n=32, sub=3)]
    yoke = [(-0.27, 0.002, 1.418, 0.030, 0.040, 0.040), (-0.22, 0.002, 1.428, 0.080, 0.078, 0.080),
            (-0.12, 0.004, 1.426, 0.050, 0.100, 0.102), (0.0, 0.010, 1.432, 0.046, 0.100, 0.108),
            (0.12, 0.004, 1.426, 0.050, 0.100, 0.102), (0.22, 0.002, 1.428, 0.080, 0.078, 0.080),
            (0.27, 0.002, 1.418, 0.030, 0.040, 0.040)]
    p.append(loft(yoke, n=16, sub=2))
    for s in (1, -1):
        sl = [(-0.05, 0.060, 0.062, 0.062), (0.0, 0.078, 0.076, 0.078), (0.10, 0.072, 0.074, 0.070),
              (0.22, 0.062, 0.064, 0.060), (0.34, 0.062, 0.060, 0.060), (0.45, 0.050, 0.046, 0.046),
              (0.545, 0.044, 0.038, 0.038), (0.60, 0.044, 0.038, 0.038)]
        p.append(arm_loft(s, sl, n=18, sub=3))
    ob = merged("gjersey", p)
    remesh(ob, 0.0085, smooth=22, factor=0.55)
    keep_largest(ob)
    V, N = verts(ob), normals(ob)
    # Polsterrippen auf Brust/Bauch und Oberarm
    trunk = (np.abs(V[:, 0]) < 0.16)
    rib = 0.0045 * np.sin(V[:, 2] * 2 * np.pi / 0.105) * _sm(1.34, 1.28, V[:, 2]) * _sm(0.95, 1.0, V[:, 2]) * trunk
    gridx = 0.0035 * np.sin(V[:, 0] * 2 * np.pi / 0.16) * _sm(1.34, 1.28, V[:, 2]) * _sm(0.95, 1.0, V[:, 2]) * trunk
    set_verts(ob, V + N * (rib + gridx)[:, None])
    cut(ob, (0, 0, 0.90), (0, 0, -1))
    cut_mask(ob, (0, 0.014, 1.507), (0, -0.30, 0.95), lambda c: abs(c[0]) < 0.135 and c[2] > 1.40)
    for s in (1, -1):
        Sh, ad = arm_point(s, 0), ARM_DIR_L * (s, 1, 1)
        def mask(c, Sh=Sh, ad=ad, s=s):
            v = c - Sh
            t = v @ ad
            return c[0] * s > 0.2 and np.linalg.norm(v - ad * t) < 0.10 and t > 0.3
        cut_mask(ob, Sh + ad * 0.575, ad, mask)
    decimate(ob, target)
    rim(ob, depth=0.014)
    uv_front_back(ob, 0.86, 1.56)
    nc = np.array((0, 0.014, 1.507)); nn = np.array((0, -0.30, 0.95)); nn = nn / np.linalg.norm(nn)
    def cs(k, rx, rf, rb):
        return (*(nc + nn * k), rx, rf, rb, 2.1)
    col = merged("gcol", [loft([cs(-0.016, 0.104, 0.092, 0.098), cs(0.002, 0.086, 0.078, 0.084), cs(0.018, 0.0705, 0.068, 0.074)],
                               n=16, sub=2, cap0=False, cap1=False, fwd=(0, -1, -0.3))])
    rim(col, depth=0.01, inset=0.002)
    u = col.data.uv_layers.new(name="UVMap")
    for d in u.data:
        d.uv = (0.5, 0.992)
    return [finish(ob, "jersey", BODY), finish(col, "jersey", BODY)]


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
    uv_front_back(ob, 0.1, 1.0)
    return finish(ob, "pants", BODY)


def make_pads(target=240):
    out = []
    for s in (1, -1):
        x = s * 0.106
        # Knieschale: Kuppel vorn am Knie, mit Waden-/Oberschenkelverlaengerung
        cap = [(x, -0.052, 0.635, 0.044, 0.034, 0.022), (x, -0.062, 0.57, 0.078, 0.048, 0.030),
               (x, -0.066, 0.50, 0.084, 0.056, 0.034), (x, -0.062, 0.43, 0.076, 0.050, 0.030),
               (x, -0.050, 0.37, 0.044, 0.034, 0.022)]
        ob = new_obj("kneepad", *loft(cap, n=12, sub=2))
        decimate(ob, target)
        out.append(finish(ob, "pads", BODY))
        # Ellbogen
        Sh, ad = arm_point(s, 0), ARM_DIR_L * (s, 1, 1)
        el = [(0.215, 0.040, 0.036, 0.028), (0.26, 0.060, 0.042, 0.060), (0.30, 0.062, 0.042, 0.064),
              (0.345, 0.056, 0.042, 0.060), (0.385, 0.036, 0.032, 0.030)]
        ob = new_obj("elbowpad", *arm_loft(s, el, n=10, sub=1))
        decimate(ob, 110)
        out.append(finish(ob, "pads", BODY))
        # Schulterkappe
        sc = [(-0.012, 0.030, 0.036, 0.036), (0.03, 0.090, 0.086, 0.088), (0.075, 0.096, 0.094, 0.092), (0.14, 0.086, 0.086, 0.084), (0.165, 0.040, 0.05, 0.05)]
        ob = new_obj("shoulderpad", *arm_loft(s, sc, n=12, sub=2))
        decimate(ob, 130)
        out.append(finish(ob, "pads", BODY))
    return out


def make_gloves(arm):
    out = []
    for s, tag in ((1, "L"), (-1, "R")):
        Rm = arm.data.bones["hand_" + tag].matrix_local
        ob = merged("glove", hand_geo(s, Rm, scale=1.26, n_f=5))
        decimate(ob, 320)
        out.append(finish(ob, "gloves", HAND))
        V, F = arm_loft(s, [(0.530, 0.050, 0.044, 0.044), (0.555, 0.052, 0.046, 0.046), (0.59, 0.048, 0.042, 0.042)], n=10, sub=1)
        out.append(finish(new_obj("cuff", V, F), "gloves", BODY))
    return out


def build_mesh():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    arm = build_armature("goalie_rig", with_stick=False)
    head = head_dense()
    Vh = verts(head)
    mask = make_mask(head)
    fea = merged("eyes", eyes_brows(Vh)[::2])
    decimate(head, 1000)
    parts = [finish(head, "skin", BODY), finish(fea, "pants", BODY)] + mask
    parts += make_torso()
    parts.append(make_pants())
    parts += make_pads()
    parts += make_gloves(arm)
    parts += [shoe(1, 320), shoe(-1, 320)]
    for p in parts:
        print("PART %-14s %-8s %5d tris" % (p.name, p["mat"], tri_count(p)))
    ob = assemble("goalie", parts, arm, MATERIALS)
    print("TOTAL TRIS", tri_count(ob))
    return arm, ob


if __name__ == "__main__":
    arm, ob = build_mesh()
    from anims_goalie import add_clips
    rig = Rig(arm)
    add_clips(rig)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BUILD, "goalie.blend"))
    export_glb(os.path.join(PROJECT, "assets/models/goalie.glb"), [arm, ob])
