"""assets/models/bench_figures.glb: statische Bankfiguren aus player.glb, Nodes "bench_sit" und "bench_stand".
Setzt das Skelett in eine Sitz- und eine Stehpose und backt die Haut; Materialien bleiben jersey, shorts, socks,
skin, hair, shoes. Nach neuen Figuren neu ausführen.
Aufruf: ~/.cache/brise-test/build.sh blender -b --factory-startup -P tools/arena/build_bench.py"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Vector
from blib import *

clear_scene()
bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, "player.glb"))
mesh = next(o for o in bpy.data.objects if o.type == "MESH" and o.name == "player")
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
SEAT = 0.34
bpy.context.view_layer.objects.active = arm
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
if arm.animation_data:
    arm.animation_data_clear()


def clear_pose():
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()
    bpy.context.view_layer.update()


def aim(name, d):
    """Richtet den Knochen im Armature-Raum aus, die Eigendrehung bleibt erhalten."""
    pb = arm.pose.bones[name]
    rest = pb.bone.matrix_local
    cur = (rest.to_3x3() @ Vector((0, 1, 0))).normalized()
    q = cur.rotation_difference(Vector(d).normalized())
    m = (q.to_matrix() @ rest.to_3x3()).to_4x4()
    m.translation = pb.matrix.translation
    pb.matrix = m
    bpy.context.view_layer.update()


def rest_dir(name):
    return (arm.pose.bones[name].bone.matrix_local.to_3x3() @ Vector((0, 1, 0))).normalized()


def bake(name):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = mesh.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev, depsgraph=dg)
    ob = bpy.data.objects.new(name, me)
    ob.matrix_world = mesh.matrix_world
    bpy.context.scene.collection.objects.link(ob)
    keep = [i for i, m in enumerate(me.materials) if m and m.name.split(".")[0] not in ("stick_shaft", "stick_blade")]
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(me)
    dead = [f for f in bm.faces if f.material_index not in keep]
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(me)
    bm.free()
    return ob


# Blender: x seitlich, -y Blickrichtung der Figur, z oben.
clear_pose()
hip = arm.pose.bones["hips"]
hip_h = hip.bone.head_local.z
hip.location = hip.location  # Basis bleibt
root = arm.pose.bones["root"]
root.matrix_basis.translation = root.bone.matrix_local.to_3x3().inverted() @ Vector((0, 0.04, SEAT + 0.1 - hip_h))
bpy.context.view_layer.update()
aim("spine", (0, -0.12, 1))
aim("chest", (0, -0.3, 1))
aim("neck", (0, -0.25, 1))
aim("head", (0, -0.05, 1))
for s, side in ((1, "L"), (-1, "R")):
    # L/R nach Lage im Modell bestimmen
    sx = 1 if arm.pose.bones["thigh_" + side].bone.head_local.x > 0 else -1
    aim("thigh_" + side, (sx * 0.2, -1, -0.02))
    aim("shin_" + side, (sx * 0.05, -0.12, -1))
    aim("foot_" + side, rest_dir("foot_" + side))
    aim("upper_arm_" + side, (sx * 0.1, -0.45, -1))
    aim("forearm_" + side, (-sx * 0.1, -1, -0.55))
    aim("hand_" + side, (-sx * 0.1, -1, -0.5))
sit = bake("bench_sit")

clear_pose()
aim("chest", (0, 0.02, 1))
for side in ("L", "R"):
    sx = 1 if arm.pose.bones["thigh_" + side].bone.head_local.x > 0 else -1
    aim("thigh_" + side, (sx * 0.07, 0, -1))
    aim("shin_" + side, (sx * 0.07, 0.02, -1))
    aim("foot_" + side, rest_dir("foot_" + side))
    aim("upper_arm_" + side, (sx * 0.18, 0.1, -1))
    aim("forearm_" + side, (-sx * 0.65, -0.75, 0.05))
    aim("hand_" + side, (-sx * 0.8, -0.6, 0.05))
stand = bake("bench_stand")

for o in list(bpy.data.objects):
    if o not in (sit, stand):
        bpy.data.objects.remove(o, do_unlink=True)
stand.location.x = 0
print("TRIS sit", sum(len(p.vertices) - 2 for p in sit.data.polygons), "stand", sum(len(p.vertices) - 2 for p in stand.data.polygons))
export(os.path.join(MODELS, "bench_figures.glb"), jpeg=False, tangents=False)
bpy.ops.wm.quit_blender()
