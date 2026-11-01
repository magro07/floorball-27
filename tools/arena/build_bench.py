"""assets/models/bench_figures.glb: statische Bankfiguren aus player.glb, gleiche UVs und Materialien wie die Spielfiguren.
Nodes: sit_m, sit_f, sit_head, sit_hair_<stil> (Sitzpose), stand_m, stand_head, stand_hair_<stil> (Betreuer), stick.
Materialnamen kit, body, head; PlayerKit färbt zur Laufzeit. Der Kopf behält seine Formschlüssel.
Der Schläger steht aufrecht: Ursprung an der Schaufel, Schaft nach +Y, Schaufel nach +X.
Nach neuen Figuren neu ausführen: ~/.cache/brise-test/build.sh blender -b --factory-startup -P tools/arena/build_bench.py"""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Matrix, Vector
from blib import *

clear_scene()
bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, "player.glb"))
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
if arm.animation_data:
    arm.animation_data_clear()
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
bpy.context.view_layer.objects.active = arm
FRESH = {n: bpy.data.materials.new(n) for n in ("kit", "body", "head")}
SEAT = 0.33
PARTS = [o for o in bpy.data.objects if o.type == "MESH" and o.name not in ("Icosphere", "schlaeger")]
result = []


def clear_pose():
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()
    bpy.context.view_layer.update()


def aim(name, d):
    """Richtet den Knochen im Armature-Raum aus. Blick der Figur ist -Y, oben +Z."""
    pb = arm.pose.bones[name]
    rest = pb.bone.matrix_local.to_3x3()
    q = (rest @ Vector((0, 1, 0))).normalized().rotation_difference(Vector(d).normalized())
    m = (q.to_matrix() @ rest).to_4x4()
    m.translation = pb.matrix.translation
    pb.matrix = m
    bpy.context.view_layer.update()


def rest_dir(name):
    return arm.pose.bones[name].bone.matrix_local.to_3x3() @ Vector((0, 1, 0))


def limb(upper, helper, lower, a, b):
    """Glied mit Hilfsknochen am Gelenk: Der Hilfsknochen nimmt die halbe Beugung."""
    a, b = Vector(a).normalized(), Vector(b).normalized()
    aim(upper, a)
    aim(lower, b)
    aim(helper, a + b)


def bake(o, name):
    me = o.data.copy()
    src = o.data.shape_keys
    n = len(me.vertices)
    co = [0.0] * n * 3
    for i in range(len(src.key_blocks) if src else 1):
        if src:
            o.show_only_shape_key = True
            o.active_shape_key_index = i
        bpy.context.view_layer.update()
        dg = bpy.context.evaluated_depsgraph_get()
        ev = o.evaluated_get(dg)
        m = ev.to_mesh()
        m.vertices.foreach_get("co", co)
        if src:
            me.shape_keys.key_blocks[i].data.foreach_set("co", co)
        if i == 0:
            me.vertices.foreach_set("co", co)
            normals = [tuple(c.vector) for c in m.corner_normals]
        ev.to_mesh_clear()
    if src:
        o.show_only_shape_key = False
    me.update()
    me.normals_split_custom_set(normals)
    for i, m in enumerate(me.materials):
        me.materials[i] = FRESH[m.name.split(".")[0]]
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    result.append(ob)
    return ob


# Sitzpose. Die Turnbank ist niedrig: Knie stehen über der Hüfte, Unterarme liegen auf den Oberschenkeln.
clear_pose()
hip = arm.pose.bones["hips"]
m = hip.matrix.copy()
m.translation = Vector((0, 0.04, SEAT + 0.09))
hip.matrix = m
bpy.context.view_layer.update()
aim("spine", (0, -0.14, 1))
aim("chest", (0, -0.34, 1))
aim("neck", (0, -0.2, 1))
aim("head", (0, -0.04, 1))
for side, sx in (("L", 1), ("R", -1)):
    limb("thigh_" + side, "knee_" + side, "shin_" + side, (sx * 0.2, -1, 0.17), (sx * 0.04, -0.06, -1))
    aim("foot_" + side, rest_dir("foot_" + side))
    aim("toe_" + side, rest_dir("toe_" + side))
    limb("upper_arm_" + side, "elbow_" + side, "forearm_" + side, (sx * 0.16, -0.3, -1), (-sx * 0.12, -1, -0.28))
    aim("hand_" + side, (-sx * 0.1, -1, -0.34))
for o in PARTS:
    if o.name == "body_m":
        bake(o, "sit_m")
    elif o.name == "body_f":
        bake(o, "sit_f")
    else:
        bake(o, "sit_" + o.name)

# Betreuer stehen mit verschränkten Armen. Frauen-Körper braucht es hier nicht.
clear_pose()
for side, sx in (("L", 1), ("R", -1)):
    limb("upper_arm_" + side, "elbow_" + side, "forearm_" + side, (sx * 0.2, 0.08, -1), (-sx * 0.72, -0.68, 0.14))
    aim("hand_" + side, (-sx * 0.86, -0.5, 0.06))
for o in PARTS:
    if o.name == "body_m":
        bake(o, "stand_m")
    elif o.name != "body_f":
        bake(o, "stand_" + o.name)

# Schläger aufrecht, aus der Griffhaltung in ein eigenes Achsenkreuz
clear_pose()
st = next(o for o in bpy.data.objects if o.name == "schlaeger")
b_st = arm.data.bones["stick"]
b_bl = arm.data.bones["stick_blade"]
o_ = b_bl.head_local.copy()
shaft = (b_st.head_local - o_).normalized()
blade = (b_bl.tail_local - b_bl.head_local)
blade = (blade - shaft * blade.dot(shaft)).normalized()
frame = Matrix((blade, shaft.cross(blade), shaft)).transposed().to_4x4()
frame.translation = o_
stick = bake(st, "stick")
stick.data.transform(frame.inverted())
stick.data.update()

for o in list(bpy.data.objects):
    if o not in result:
        bpy.data.objects.remove(o, do_unlink=True)
for o in result:
    print("NODE", o.name, sum(len(p.vertices) - 2 for p in o.data.polygons))
bpy.ops.export_scene.gltf(filepath=os.path.join(MODELS, "bench_figures.glb"), export_format="GLB", export_yup=True, export_apply=False,
                          export_materials="EXPORT", export_skins=False, export_animations=False, export_morph=True, export_morph_normal=False,
                          export_morph_tangent=False, export_tangents=False, export_vertex_color="ACTIVE", export_cameras=False, export_lights=False)
bpy.ops.wm.quit_blender()
