"""Kleine Vorschau-Renderings aus der exportierten GLB (Godot-Koordinaten in den Kamera-Angaben).
blender -b --factory-startup -t 5 -P preview.py -- <glb> <ausgabe-prefix> <name:px,py,pz:tx,ty,tz:lens> ... [--sun]"""
import bpy, sys, math, mathutils, os
a = sys.argv[sys.argv.index("--") + 1:]
glb, prefix = a[0], a[1]
sun = "--sun" in a
views = [v for v in a[2:] if ":" in v]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
s = bpy.context.scene
s.render.engine = "CYCLES"
s.cycles.samples = 28
s.cycles.use_denoising = True
s.cycles.device = "CPU"
s.render.resolution_x, s.render.resolution_y = 960, 540
s.render.image_settings.file_format = "PNG"
w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.55, 0.62, 1) if sun else (0.02, 0.022, 0.03, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 1.0 if sun else 0.3
s.view_settings.view_transform = "Standard"
if sun:
    d = bpy.data.lights.new("s", "SUN"); d.energy = 3; o = bpy.data.objects.new("s", d); s.collection.objects.link(o); o.rotation_euler = (0.8, 0.2, 0.9)
else:
    for x in (-14, 0, 14):
        for z in (-5, 5):
            d = bpy.data.lights.new("l", "POINT"); d.energy = 7000; d.shadow_soft_size = 1.5
            o = bpy.data.objects.new("l", d); s.collection.objects.link(o); o.location = (x, -z, 13)
    d = bpy.data.lights.new("a", "POINT"); d.energy = 16000; o = bpy.data.objects.new("a", d); s.collection.objects.link(o); o.location = (0, 0, 17.5)
cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); s.collection.objects.link(co); s.camera = co
for v in views:
    n, p, t, l = v.split(":")
    px, py, pz = map(float, p.split(",")); tx, ty, tz = map(float, t.split(","))
    P = mathutils.Vector((px, -pz, py)); T = mathutils.Vector((tx, -tz, ty))
    co.location = P
    co.rotation_euler = (T - P).to_track_quat("-Z", "Y").to_euler()
    cam.lens = float(l); cam.clip_end = 300
    s.render.filepath = f"{prefix}{n}.png"
    bpy.ops.render.render(write_still=True)
bpy.ops.wm.quit_blender()
