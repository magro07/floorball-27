"""Baut assets/models/player.glb. Aufruf: blender -b --factory-startup -P build_player.py [-- schnell]"""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
import numpy as np
from chars_lib import *
from chars_lib import _sm
from parts import *
from kit import *

MATERIALS = {
    "kit": ((0.70, 0.05, 0.08), 0.75), "body": ((0.78, 0.55, 0.42), 0.6), "head": ((0.78, 0.55, 0.42), 0.6),
}
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
QUICK = "schnell" in ARGS


def body(arm, g, mats, ao=True):
    """Ganzer Koerper ohne Kopf: g = m oder f."""
    parts = make_jersey(g) + [make_shorts(g)] + make_legs(g) + make_arms(arm, g)
    for p in parts:
        print("PART %-14s %-6s %5d tris" % (p.name, p["mat"], tri_count(p)))
    ob = assemble("body_" + g, parts, arm, mats, ao=ao)
    print("TOTAL TRIS body_%s" % g, tri_count(ob))
    return ob


def build_mesh():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = make_materials(MATERIALS)
    arm = build_armature("player_rig", with_stick=True)
    obs = [body(arm, "m", mats, ao=not QUICK)]
    # Schlaeger als eigenes Objekt: Schiedsrichter und Bankfiguren lassen ihn weg
    ob_s, ob_b = stick_mesh(arm.data.bones["stick"].matrix_local)
    stick = assemble("schlaeger", [ob_s, ob_b], arm, mats, ao=False)
    print("TOTAL TRIS stick", tri_count(stick))
    obs.append(stick)
    if not QUICK:
        obs.append(body(arm, "f", mats))
    ob, ears_ob, neck, n0 = make_head()
    head_morphs(ob, n0)
    # Ohren und Hals kommen als eigene Teile in dasselbe Objekt; die Shape Keys betreffen nur den Schaedel
    head = attach_head(ob, ears_ob, neck, arm, mats)
    obs.append(head)
    print("TOTAL TRIS head", tri_count(head))
    styles = HAIRS_M + HAIRS_F if not QUICK else ("crop", "ponytail")
    for st in styles:
        ps = make_hair(st)
        if ps:
            h = assemble("hair_" + st, ps, arm, mats, ao=False)
            print("TOTAL TRIS hair_%s" % st, tri_count(h))
            obs.append(h)
    return arm, obs


def attach_head(ob, ears_ob, neck, arm, mats):
    """Kopf mit Shape Keys: Ohren und Hals per bmesh anhaengen, Shape-Key-Daten bleiben erhalten."""
    me = ob.data
    n0 = len(me.vertices)
    keys = [(k.name, np.zeros(n0 * 3)) for k in me.shape_keys.key_blocks]
    for (nm, a), k in zip(keys, me.shape_keys.key_blocks):
        k.data.foreach_get("co", a)
    ob.shape_key_clear()
    finish(ob, "head", HEAD)
    finish(ears_ob, "head", HEAD)
    res = assemble("head", [ob, ears_ob, neck], arm, mats, ao=False)
    n1 = len(res.data.vertices)
    base = verts(res)
    res.shape_key_add(name="Basis", from_mix=False)
    for nm, a in keys[1:]:
        k = res.shape_key_add(name=nm, from_mix=False)
        Q = base.copy()
        Q[:n0] = a.reshape(-1, 3)
        k.data.foreach_set("co", Q.reshape(-1))
    return res


if __name__ == "__main__":
    arm, obs = build_mesh()
    from anims_player import add_clips
    rig = Rig(arm)
    add_clips(rig, QUICK)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BUILD, "player.blend"))
    export_glb(os.path.join(PROJECT, "assets/models/player.glb"), [arm] + obs)
