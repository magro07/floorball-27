"""Gemeinsame Blender-Helfer. Alle Geometrie wird in Godot-Koordinaten (Y oben, Z zum Betrachter)
beschrieben und beim Mesh-Bau nach Blender gedreht (x, -z, y); der glTF-Export dreht zurück.
UVs werden in Bildkoordinaten (v nach unten, wie glTF) angegeben."""
import math, os
import bpy, bmesh

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEX = os.path.join(ROOT, "assets", "textures")
MODELS = os.path.join(ROOT, "assets", "models")
DATA = os.path.join(ROOT, "assets", "data")


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def v_sub(a, b): return (a[0] - b[0], a[1] - b[1], a[2] - b[2])
def v_add(a, b): return (a[0] + b[0], a[1] + b[1], a[2] + b[2])
def v_mul(a, s): return (a[0] * s, a[1] * s, a[2] * s)
def v_dot(a, b): return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
def v_cross(a, b): return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])
def v_norm(a):
    l = math.sqrt(v_dot(a, a)) or 1.0
    return (a[0] / l, a[1] / l, a[2] / l)


class MB:
    """Sammelt Dreiecke/Vierecke je Material und erzeugt daraus ein Objekt."""

    def __init__(self, name):
        self.name = name
        self.verts, self.faces, self.uvs, self.mats, self.matnames = [], [], [], [], []
        self.uv2s = []          # Zweite UV-Ebene: Gewichte für Laufzeit-Shader
        self.w = (0.0, 0.0)     # Gewicht neuer Flächen: Paar oder Funktion(Punkt)

    def _mi(self, m):
        if m not in self.matnames:
            self.matnames.append(m)
        return self.matnames.index(m)

    def face(self, pts, uvs, mat, hint=None):
        pts, uvs = list(pts), list(uvs)
        if hint is not None:
            n = v_cross(v_sub(pts[1], pts[0]), v_sub(pts[2], pts[0]))
            if len(pts) == 4 and abs(v_dot(n, n)) < 1e-12:
                n = v_cross(v_sub(pts[2], pts[0]), v_sub(pts[3], pts[0]))
            if v_dot(n, hint) < 0:
                pts.reverse()
                uvs.reverse()
        i = len(self.verts)
        self.verts += pts
        self.faces.append(tuple(range(i, i + len(pts))))
        self.uvs.append(uvs)
        self.uv2s.append([self.w(p) if callable(self.w) else self.w for p in pts])
        self.mats.append(self._mi(mat))

    def quad(self, a, b, c, d, mat, hint=None, uv=((0, 1), (1, 1), (1, 0), (0, 0))):
        self.face((a, b, c, d), uv, mat, hint)

    def box(self, mn, mx, mat, uvs=1.0, faces="xXyYzZ"):
        """Achsparallele Kiste; UV in Metern / uvs (Weltraum)."""
        x0, y0, z0 = mn
        x1, y1, z1 = mx
        def q(a, b, c, d, hint, f):
            uv = [f(p) for p in (a, b, c, d)]
            self.quad(a, b, c, d, mat, hint, uv)
        if "x" in faces: q((x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0), (-1, 0, 0), lambda p: (p[2] / uvs, -p[1] / uvs))
        if "X" in faces: q((x1, y0, z0), (x1, y0, z1), (x1, y1, z1), (x1, y1, z0), (1, 0, 0), lambda p: (p[2] / uvs, -p[1] / uvs))
        if "y" in faces: q((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), (0, -1, 0), lambda p: (p[0] / uvs, p[2] / uvs))
        if "Y" in faces: q((x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1), (0, 1, 0), lambda p: (p[0] / uvs, p[2] / uvs))
        if "z" in faces: q((x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0), (0, 0, -1), lambda p: (p[0] / uvs, -p[1] / uvs))
        if "Z" in faces: q((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1), (0, 0, 1), lambda p: (p[0] / uvs, -p[1] / uvs))

    def beam(self, p, q, r, mat, sides=3, uvs=1.0, up=(0.13, 0.91, 0.37)):
        """Runder/prismatischer Stab von p nach q, Radius r."""
        d = v_norm(v_sub(q, p))
        a = v_norm(v_cross(d, up))
        if v_dot(a, a) < 0.5 or abs(v_dot(d, v_norm(up))) > 0.99:
            a = v_norm(v_cross(d, (1, 0, 0)))
        b = v_cross(d, a)
        l = math.sqrt(v_dot(v_sub(q, p), v_sub(q, p)))
        ring = []
        for i in range(sides):
            t = i / sides * 2 * math.pi
            ring.append(v_add(v_mul(a, r * math.cos(t)), v_mul(b, r * math.sin(t))))
        for i in range(sides):
            o1, o2 = ring[i], ring[(i + 1) % sides]
            n = v_add(o1, o2)
            self.quad(v_add(p, o1), v_add(p, o2), v_add(q, o2), v_add(q, o1), mat, n,
                      ((i / sides, 0), ((i + 1) / sides, 0), ((i + 1) / sides, l / uvs), (i / sides, l / uvs)))

    def w_used(self):
        return (w != (0.0, 0.0) for f in self.uv2s for w in f)

    def mirror_z(self):
        """Spiegelt alles an z = 0, Flächenumlauf bleibt nach außen gerichtet."""
        self.verts = [(p[0], p[1], -p[2]) for p in self.verts]
        for i, f in enumerate(self.faces):
            self.faces[i] = tuple(reversed(f))
            self.uvs[i] = list(reversed(self.uvs[i]))
            self.uv2s[i] = list(reversed(self.uv2s[i]))

    def tris(self):
        return sum(len(f) - 2 for f in self.faces)

    def build(self, materials, smooth=None, merge=True):
        """smooth: Winkel in Grad für glatte Schattierung, None = flach."""
        me = bpy.data.meshes.new(self.name)
        vb = [(p[0], -p[2], p[1]) for p in self.verts]
        me.from_pydata(vb, [], self.faces)
        me.update()
        uv = me.uv_layers.new(name="UVMap")
        li = 0
        for fi, poly in enumerate(me.polygons):
            poly.material_index = self.mats[fi]
            for k in range(poly.loop_total):
                u, v = self.uvs[fi][k]
                uv.data[poly.loop_start + k].uv = (u, 1.0 - v)
        if any(self.w_used()):
            uv2 = me.uv_layers.new(name="UV2")
            li = 0
            for fi, poly in enumerate(me.polygons):
                for k in range(poly.loop_total):
                    uv2.data[poly.loop_start + k].uv = self.uv2s[fi][k]
        for m in self.matnames:
            me.materials.append(materials[m])
        if merge:
            bm = bmesh.new()
            bm.from_mesh(me)
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
            bm.to_mesh(me)
            bm.free()
        if smooth is not None:
            me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
            me.update()
            me.set_sharp_from_angle(angle=math.radians(smooth))
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def image(name, colorspace="sRGB"):
    im = bpy.data.images.load(os.path.join(TEX, name), check_existing=True)
    im.colorspace_settings.name = colorspace
    return im


def material(name, tex=None, rough=0.7, metal=0.0, color=(0.8, 0.8, 0.8), emis=None, emis_tex=None, emis_strength=1.0,
             rough_tex=None, normal_tex=None, normal_strength=1.0, alpha_clip=None, double=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    m.use_backface_culling = not double
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Base Color"].default_value = (*color, 1)
    if tex:
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = image(tex)
        nt.links.new(n.outputs["Color"], b.inputs["Base Color"])
        if alpha_clip is not None:
            g = nt.nodes.new("ShaderNodeMath")
            g.operation = "GREATER_THAN"
            g.inputs[1].default_value = alpha_clip
            nt.links.new(n.outputs["Alpha"], g.inputs[0])
            nt.links.new(g.outputs[0], b.inputs["Alpha"])
    if rough_tex:
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = image(rough_tex, "Non-Color")
        s = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(n.outputs["Color"], s.inputs[0])
        nt.links.new(s.outputs[1], b.inputs["Roughness"])
    if normal_tex:
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = image(normal_tex, "Non-Color")
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = normal_strength
        nt.links.new(n.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs[0], b.inputs["Normal"])
    if emis or emis_tex:
        if emis:
            b.inputs["Emission Color"].default_value = (*emis, 1)
        if emis_tex:
            n = nt.nodes.new("ShaderNodeTexImage")
            n.image = image(emis_tex)
            nt.links.new(n.outputs["Color"], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = emis_strength
    return m


def export(path, jpeg=True, tangents=True):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_image_format="JPEG" if jpeg else "AUTO",
                              export_jpeg_quality=90, export_yup=True, export_tangents=tangents,
                              export_cameras=False, export_lights=False, export_animations=False)
