"""Kontaktbogen: blender -b <file.blend> -P preview.py -- out.png clip:f,f,f clip:f ... [views=front,side]"""
import bpy, sys, os, math
import numpy as np
from mathutils import Vector
argv = sys.argv[sys.argv.index("--") + 1:]
out = argv[0]
specs = [a for a in argv[1:] if "=" not in a]
opts = dict(a.split("=") for a in argv[1:] if "=" in a)
size = int(opts.get("size", 300))
views = opts.get("views", "fq").split(",")
target = tuple(float(c) for c in opts.get("target", "0,-0.1,0.85").split(","))
dist = float(opts.get("dist", 3.2))
s = bpy.context.scene
s.render.engine = "BLENDER_WORKBENCH"
s.display.shading.light = "STUDIO"; s.display.shading.color_type = "MATERIAL"
s.display.shading.show_cavity = True; s.display.shading.cavity_type = "BOTH"
s.display.shading.show_shadows = True; s.display.shading.show_object_outline = False
s.display.shading.show_backface_culling = True
s.render.resolution_x = s.render.resolution_y = size
s.render.film_transparent = False
s.render.image_settings.file_format = "PNG"
s.display.render_aa = "8"
w = s.world or bpy.data.worlds.new("w"); s.world = w
w.color = (0.62, 0.65, 0.68)
arm = next(o for o in s.objects if o.type == "ARMATURE")
hide = opts.get("hide", "").split(",")
for o in s.objects:
    if o.type == "MESH" and any(h and h in o.name for h in hide):
        o.hide_render = True
cam = bpy.data.cameras.new("cam"); cam.lens = 60
co = bpy.data.objects.new("cam", cam); s.collection.objects.link(co); s.camera = co
pm = bpy.data.meshes.new("fl"); r = 6
pm.from_pydata([(-r,-r,0),(r,-r,0),(r,r,0),(-r,r,0)],[],[(0,1,2,3)])
fl = bpy.data.objects.new("fl", pm); s.collection.objects.link(fl)
fm = bpy.data.materials.new("floor"); fm.diffuse_color = (0.32, 0.42, 0.55, 1); pm.materials.append(fm)
VIEWS = {"f": (0, -1, 0.12), "q": (0.72, -0.72, 0.25), "s": (1, 0, 0.1), "b": (0, 1, 0.15), "r": (-1, 0, 0.1),
         "t": (-0.15, -0.5, 1.0), "h": (0.5, -1, 0.05)}
tiles = []
tmp = out + ".tmp.png"
for sp in specs:
    name, _, fr = sp.partition(":")
    fr = [int(x) for x in fr.split(",")] if fr else [0]
    if name == "REST":
        arm.animation_data.action = None
        for b in arm.pose.bones:
            b.rotation_quaternion = (1, 0, 0, 0); b.location = (0, 0, 0)
    else:
        act = bpy.data.actions[name]
        arm.animation_data_create()
        arm.animation_data.action = act
        arm.animation_data.action_slot = act.slots[0]
    for f in fr:
        s.frame_set(f)
        for v in views:
            d = Vector(VIEWS[v]).normalized()
            co.location = Vector(target) + d * dist
            co.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
            s.render.filepath = tmp
            bpy.ops.render.render(write_still=True)
            im = bpy.data.images.load(tmp, check_existing=False)
            a = np.array(im.pixels[:]).reshape(size, size, im.channels)[:, :, :3]
            tiles.append(a.copy()); bpy.data.images.remove(im)
cols = min(int(opts.get("cols", 6)), len(tiles))
rows = math.ceil(len(tiles) / cols)
sheet = np.ones((rows * size, cols * size, 4))
for i, t in enumerate(tiles):
    y = rows - 1 - i // cols
    sheet[y * size:(y + 1) * size, (i % cols) * size:(i % cols + 1) * size, :3] = t
im = bpy.data.images.new("sheet", cols * size, rows * size)
im.pixels.foreach_set(sheet.reshape(-1).astype(np.float32))
im.filepath_raw = out; im.file_format = "PNG"; im.save()
os.path.exists(tmp) and os.remove(tmp)
print("SHEET", out, cols, rows)
