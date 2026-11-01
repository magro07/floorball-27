"""Baut assets/models/player.glb. Aufruf: blender -b --factory-startup -P build_player.py"""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
import numpy as np
from chars_lib import *
from chars_lib import _sm
from parts import *

MATERIALS = {
    "jersey": ((0.70, 0.05, 0.08), 0.75), "shorts": ((0.06, 0.07, 0.12), 0.75),
    "socks": ((0.72, 0.70, 0.68), 0.85), "skin": ((0.78, 0.55, 0.42), 0.6),
    "hair": ((0.13, 0.08, 0.05), 0.8), "shoes": ((0.85, 0.86, 0.9), 0.5),
    "stick_shaft": ((0.09, 0.09, 0.10), 0.4), "stick_blade": ((0.85, 0.85, 0.82), 0.45),
}


def jersey_uv(ob):
    """Layout: Brust u 0-0.5, Ruecken u 0.5-1 (v 0-0.8), Aermel v 0.82-0.98, Besatz v>0.985."""
    me = ob.data
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    V = verts(ob)
    for poly in me.polygons:
        vs = V[list(poly.vertices)]
        c = vs.mean(0)
        s = 1 if c[0] > 0 else -1
        v_ = c - arm_point(s, 0)
        ad = ARM_DIR_L * (s, 1, 1)
        t = v_ @ ad
        rad = np.linalg.norm(v_ - ad * t)
        sleeve = abs(c[0]) > 0.17 and t > 0.03 and rad < 0.1
        for li in poly.loop_indices:
            p = V[me.loops[li].vertex_index]
            if sleeve:
                w = p - arm_point(s, 0)
                tt = w @ ad
                uu = np.clip(tt / 0.24, 0, 1) * 0.48 + (0 if s > 0 else 0.5)
                vv = 0.90 + np.clip(w[1] / 0.08, -1, 1) * 0.08
            elif c[1] < 0.0:
                uu = 0.25 + np.clip(p[0], -0.245, 0.245)
                vv = np.clip((p[2] - 0.90) / 0.70, 0, 1) * 0.8
            else:
                uu = 0.75 - np.clip(p[0], -0.245, 0.245)
                vv = np.clip((p[2] - 0.90) / 0.70, 0, 1) * 0.8
            uv.data[li].uv = (float(uu), float(vv))


def shorts_uv(ob):
    """Vorderseite u 0-0.5, Rueckseite u 0.5-1, v ueber die Hoehe."""
    me = ob.data
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    V = verts(ob)
    for poly in me.polygons:
        c = V[list(poly.vertices)].mean(0)
        for li in poly.loop_indices:
            p = V[me.loops[li].vertex_index]
            vv = np.clip((p[2] - 0.6) / 0.46, 0, 1)
            uu = 0.25 + np.clip(p[0], -0.24, 0.24) if c[1] < 0 else 0.75 - np.clip(p[0], -0.24, 0.24)
            uv.data[li].uv = (float(uu), float(vv))


NECK_N = (0, -0.30, 0.95)


def make_jersey(target=1800):
    tor = [(0, 0.008, 0.88, 0.190, 0.128, 0.146, 2.3), (0, 0.006, 0.98, 0.186, 0.126, 0.142, 2.3),
           (0, 0.004, 1.08, 0.172, 0.118, 0.126, 2.3), (0, 0.002, 1.18, 0.170, 0.118, 0.118, 2.3),
           (0, 0.000, 1.30, 0.182, 0.126, 0.120, 2.3), (0, 0.004, 1.385, 0.182, 0.114, 0.118, 2.3),
           (0, 0.010, 1.455, 0.150, 0.092, 0.104, 2.2), (0, 0.014, 1.495, 0.094, 0.074, 0.086, 2.1),
           (0, 0.016, 1.530, 0.072, 0.066, 0.072, 2.0)]
    p = [loft(tor, n=32, sub=3)]
    for s in (1, -1):
        sl = [(-0.05, 0.050, 0.054, 0.056), (0.0, 0.063, 0.061, 0.063), (0.05, 0.062, 0.062, 0.060),
              (0.12, 0.0575, 0.059, 0.056), (0.25, 0.054, 0.0545, 0.052)]
        p.append(arm_loft(s, sl, n=20, sub=3))
    # Schulterpasse: verbindet Trapez, Schulter und Oberarm zu einer Flaeche
    yoke = [(-0.245, 0.002, 1.418, 0.030, 0.040, 0.040), (-0.20, 0.002, 1.425, 0.068, 0.064, 0.066),
            (-0.12, 0.004, 1.428, 0.056, 0.086, 0.094), (0.0, 0.010, 1.436, 0.050, 0.094, 0.104),
            (0.12, 0.004, 1.428, 0.056, 0.086, 0.094), (0.20, 0.002, 1.425, 0.068, 0.064, 0.066),
            (0.245, 0.002, 1.418, 0.030, 0.040, 0.040)]
    p.append(loft(yoke, n=16, sub=2, fwd=(0, -1, 0)))
    ob = merged("jersey", p)
    remesh(ob, 0.0075, smooth=24, factor=0.55)
    keep_largest(ob)
    # Lockerer Fall: weiche Falten an Taille und Brust
    V, N = verts(ob), normals(ob)
    a = np.arctan2(V[:, 0], -V[:, 1])
    folds = (0.0035 * np.sin(a * 5 + V[:, 2] * 9) + 0.0025 * np.sin(a * 9 - V[:, 2] * 14)) * _sm(1.25, 1.02, V[:, 2])
    set_verts(ob, V + N * folds[:, None])
    cut(ob, (0, 0, 0.935), (0, 0, -1))
    cut_mask(ob, (0, 0.014, 1.507), NECK_N, lambda c: abs(c[0]) < 0.135 and c[2] > 1.40)
    for s in (1, -1):
        Sh, ad = arm_point(s, 0), ARM_DIR_L * (s, 1, 1)
        def mask(c, Sh=Sh, ad=ad, s=s):
            v = c - Sh
            t = v @ ad
            return c[0] * s > 0.13 and np.linalg.norm(v - ad * t) < 0.105 and t > 0.05
        cut_mask(ob, Sh + ad * 0.205, ad, mask)
    decimate(ob, target)
    rim(ob, depth=0.016)
    jersey_uv(ob)
    # Kragen und Aermelsaum als eigene Baender (UV: Besatzzeile)
    nc = np.array((0, 0.014, 1.507)); nn = np.array(NECK_N) / np.linalg.norm(NECK_N)
    def cs(k, rx, rf, rb):
        return (*(nc + nn * k), rx, rf, rb, 2.1)
    trims = [loft([cs(-0.016, 0.100, 0.086, 0.094), cs(0.002, 0.082, 0.075, 0.081), cs(0.018, 0.0695, 0.067, 0.073)],
                  n=18, sub=2, cap0=False, cap1=False, fwd=(0, -1, -0.3))]
    for s in (1, -1):
        trims.append(arm_loft(s, [(0.176, 0.0555, 0.0565, 0.0535), (0.192, 0.0575, 0.0585, 0.0555),
                                  (0.209, 0.0555, 0.0565, 0.0535)], n=14, sub=1, cap0=False, cap1=False))
    tr = merged("trim", trims)
    rim(tr, depth=0.01, inset=0.002)
    uvt = tr.data.uv_layers.new(name="UVMap")
    for d in uvt.data:
        d.uv = (0.5, 0.992)
    return [finish(ob, "jersey", BODY), finish(tr, "jersey", BODY)]


def make_shorts(target=620):
    pel = [(0, 0.006, 1.07, 0.158, 0.104, 0.112, 2.4), (0, 0.008, 1.00, 0.170, 0.108, 0.124, 2.4),
           (0, 0.010, 0.92, 0.176, 0.112, 0.130, 2.4), (0, 0.010, 0.86, 0.170, 0.108, 0.120, 2.4)]
    p = [loft(pel, n=28, sub=3)]
    for s in (1, -1):
        leg = [(s * 0.090, 0.006, 0.93, 0.086, 0.100, 0.112), (s * 0.098, 0.002, 0.80, 0.092, 0.100, 0.104),
               (s * 0.102, -0.001, 0.68, 0.090, 0.096, 0.096), (s * 0.103, -0.002, 0.58, 0.091, 0.097, 0.097)]
        p.append(loft(leg, n=24, sub=3))
    ob = merged("shorts", p)
    remesh(ob, 0.0075, smooth=8, factor=0.5)
    keep_largest(ob)
    V, N = verts(ob), normals(ob)
    a = np.arctan2(V[:, 0], -V[:, 1])
    set_verts(ob, V + N * (0.003 * np.sin(a * 7 + V[:, 2] * 7) * _sm(0.85, 0.70, V[:, 2]))[:, None])
    cut(ob, (0, 0, 1.05), (0, 0, 1))
    cut(ob, (0, 0, 0.635), (0, 0, -1))
    decimate(ob, target)
    rim(ob, depth=0.014)
    shorts_uv(ob)
    return finish(ob, "shorts", BODY)


def make_legs():
    out = []
    for s in (1, -1):
        V, F = leg_loft(s, LEG_SKIN)
        ob = new_obj("leg", V, F); decimate(ob, 240)
        out.append(finish(ob, "skin", BODY))
        sock = [(0.408, 0.0515, 0.050, 0.066), (0.402, 0.0545, 0.052, 0.0695), (0.378, 0.0545, 0.0525, 0.070),
                (0.372, 0.0520, 0.0545, 0.067), (0.33, 0.0505, 0.0545, 0.065), (0.27, 0.0445, 0.0525, 0.056),
                (0.19, 0.0355, 0.0465, 0.042), (0.16, 0.0335, 0.038, 0.039),
                (0.115, 0.0315, 0.036, 0.040), (0.075, 0.033, 0.041, 0.042)]
        V, F = leg_loft(s, sock, n=16, sub=2)
        ob = new_obj("sock", V, F); decimate(ob, 330)
        out.append(finish(ob, "socks", BODY))
        out.append(shoe(s))
    return out


def make_arms(arm):
    out = []
    for s, tag in ((1, "L"), (-1, "R")):
        V, F = arm_loft(s, ARM_SKIN, n=12, sub=2)
        ob = new_obj("arm", V, F); decimate(ob, 280)
        out.append(finish(ob, "skin", BODY))
        Rm = arm.data.bones["hand_" + tag].matrix_local
        ob = merged("hand", hand_geo(s, Rm)); decimate(ob, 420)
        out.append(finish(ob, "skin", HAND))
        # Armband an beiden Handgelenken
        V, F = arm_loft(s, [(0.522, 0.0300, 0.0262, 0.0262), (0.532, 0.0318, 0.0280, 0.0280),
                                (0.566, 0.0305, 0.0262, 0.0262), (0.576, 0.0282, 0.0240, 0.0240)], n=12, sub=1)
        out.append(finish(new_obj("wristband", V, F), "socks", BODY))
    return out


def build_mesh():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    arm = build_armature("player_rig", with_stick=True)
    head = head_dense()
    V = verts(head)
    hair = hair_cap(head)
    fea = merged("features", eyes_brows(V))
    decimate(head, 1350)
    parts = [finish(head, "skin", BODY), finish(hair, "hair", BODY), finish(fea, "hair", BODY)]
    parts += make_jersey()
    parts.append(make_shorts())
    parts += make_legs()
    parts += make_arms(arm)
    ob_s, ob_b = stick_mesh(arm.data.bones["stick"].matrix_local)
    parts += [ob_s, ob_b]
    for p in parts:
        print("PART %-14s %-12s %5d tris" % (p.name, p["mat"], tri_count(p)))
    ob = assemble("player", parts, arm, MATERIALS)
    print("TOTAL TRIS", tri_count(ob))
    return arm, ob


if __name__ == "__main__":
    arm, ob = build_mesh()
    from anims_player import add_clips
    rig = Rig(arm)
    add_clips(rig)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BUILD, "player.blend"))
    export_glb(os.path.join(PROJECT, "assets/models/player.glb"), [arm, ob])
