"""assets/models/ball.glb: Lochball nach IFF-Vorgabe, 72 mm Durchmesser, 26 Löcher (Node "ball").
Die Löcher sind echte Geometrie: Außenhaut aus der konvexen Hülle der Lochränder und Füllpunkte,
dazu kurze Lochwände und eine dunkle Innenkugel. Materialien: ball_shell, ball_inner.
Aufruf: ~/.cache/brise-test/build.sh blender -b --factory-startup -P tools/arena/build_ball.py"""
import math, os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
from mathutils import Vector
from blib import *

clear_scene()
R = 0.036
HOLES = 26
HOLE_R = 0.0058     # Lochradius
RIM = 14            # Punkte je Lochrand
WALL = 0.0024       # Wandstärke

shell = bpy.data.materials.new("ball_shell")
shell.use_nodes = True
b = next(n for n in shell.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
b.inputs["Base Color"].default_value = (0.92, 0.92, 0.9, 1)
b.inputs["Roughness"].default_value = 0.42
inner = bpy.data.materials.new("ball_inner")
inner.use_nodes = True
b = next(n for n in inner.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
b.inputs["Base Color"].default_value = (0.06, 0.06, 0.065, 1)
b.inputs["Roughness"].default_value = 0.9


def thomson(n, seed=27, steps=900):
    """Gleichmäßig verteilte Punkte: gegenseitige Abstoßung auf der Einheitskugel."""
    rnd = random.Random(seed)
    pts = [Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized() for _ in range(n)]
    for k in range(steps):
        step = 0.08 * (1.0 - k / steps) + 0.002
        force = [Vector() for _ in pts]
        for i in range(n):
            for j in range(i + 1, n):
                d = pts[i] - pts[j]
                f = d / (d.length ** 3 + 1e-9)
                force[i] += f
                force[j] -= f
        for i in range(n):
            t = force[i] - pts[i] * force[i].dot(pts[i])
            pts[i] = (pts[i] + t * step).normalized()
    return pts


def ring(c, r_ang, rad, n, phase=0.0):
    """Kreis um die Achse c auf einer Kugel mit Radius rad, Öffnungswinkel r_ang."""
    a = c.orthogonal().normalized()
    b_ = c.cross(a)
    out = []
    for i in range(n):
        t = (i + phase) / n * 2 * math.pi
        v = (c * math.cos(r_ang) + (a * math.cos(t) + b_ * math.sin(t)) * math.sin(r_ang)).normalized()
        out.append(v * rad)
    return out


cen = thomson(HOLES)
ang = math.asin(HOLE_R / R)
bm = bmesh.new()
rim_ids = []
pts = []
for c in cen:
    rim_ids.append(list(range(len(pts), len(pts) + RIM)))
    pts += ring(c, ang, R, RIM)
    pts += ring(c, ang * 1.75, R, RIM, 0.5)       # zweiter Ring hält die Rundung am Lochrand

# Füllpunkte zwischen den Löchern
rnd = random.Random(5)
fill = []
tries = 0
while len(fill) < 150 and tries < 20000:
    tries += 1
    v = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized()
    if any(v.angle(c) < ang * 2.6 for c in cen):
        continue
    if any((v - q).length < 0.2 for q in fill):
        continue
    fill.append(v)
pts += [v * R for v in fill]

verts = [bm.verts.new(p) for p in pts]
bmesh.ops.convex_hull(bm, input=verts, use_existing_faces=False)

# Deckel der Löcher entfernen: Flächen, deren Ecken alle auf demselben Lochrand liegen.
owner = {}
for h, ids in enumerate(rim_ids):
    for i in ids:
        owner[verts[i]] = h
kill = [f for f in bm.faces if all(v in owner for v in f.verts) and len({owner[v] for v in f.verts}) == 1]
bmesh.ops.delete(bm, geom=kill, context="FACES_ONLY")
for f in bm.faces:
    f.material_index = 0
    f.smooth = True

# Lochwände nach innen
for h, ids in enumerate(rim_ids):
    c = cen[h]
    top = [verts[i] for i in ids]
    low = [bm.verts.new(v.co * ((R - WALL * 2.6) / R)) for v in top]
    for i in range(RIM):
        j = (i + 1) % RIM
        f = bm.faces.new((top[j], top[i], low[i], low[j]))
        f.material_index = 1
        f.smooth = True

    for i in range(RIM):
        e = bm.edges.get((top[i], top[(i + 1) % RIM]))
        if e is not None:
            e.smooth = False

bm.normal_update()
# Außenhaut einheitlich nach außen ausrichten
for f in bm.faces:
    if f.material_index == 0 and f.normal.dot(f.calc_center_median()) < 0:
        f.normal_flip()
me = bpy.data.meshes.new("ball")
bm.to_mesh(me)
bm.free()
me.materials.append(shell)
me.materials.append(inner)

# Innenkugel, damit man nicht durch den Ball hindurchsieht
bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=R - WALL * 2.2)
core = bpy.context.active_object
core.data.materials.append(inner)
for p in core.data.polygons:
    p.material_index = 0
ob = bpy.data.objects.new("ball", me)
bpy.context.scene.collection.objects.link(ob)
bpy.ops.object.select_all(action="DESELECT")
core.select_set(True)
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
bpy.ops.object.join()
me = ob.data
me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
me.update()
print("TRIS ball", sum(len(p.vertices) - 2 for p in me.polygons), "Materialien", len(me.materials))
export(os.path.join(MODELS, "ball.glb"), jpeg=False, tangents=False)
bpy.ops.wm.quit_blender()
