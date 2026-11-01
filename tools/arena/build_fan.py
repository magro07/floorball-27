"""assets/models/fan.glb: sitzende Fanfigur (eine Mesh, Node "fan").
Ursprung = Sitzfläche, Blickrichtung +Z, Y oben. Rotation um Y mit yaw aus seats.json:
Blick = (sin yaw, 0, cos yaw). UV: U < 0,5 = Trikot (per Instanzfarbe einfärbbar).
UV2.x = Armgewicht (0 Rumpf bis 1 Hand), UV2.y = 1 an Beinen; crowd.gdshader hebt damit die Arme."""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from blib import *

clear_scene()
MATS = {"fan_crowd": material("fan_crowd", "fan_albedo.png", rough=0.8)}
M = "fan_crowd"
SHIRT = lambda t: (0.12 + 0.26 * t, 0.2 + 0.6 * t)
SKIN = lambda t: (0.6 + 0.3 * t, 0.06 + 0.12 * t)
HAIR = lambda t: (0.6 + 0.3 * t, 0.31 + 0.12 * t)
PANTS = lambda t: (0.6 + 0.3 * t, 0.56 + 0.12 * t)
SHOE = lambda t: (0.6 + 0.3 * t, 0.81 + 0.12 * t)
mb = MB("fan")


def rings_mesh(rings, cols, closed_top=True):
    """rings: Liste von Punktlisten gleicher Länge; cols: Farbe je Band."""
    n = len(rings[0])
    c = [tuple(sum(p[k] for p in r) / n for k in range(3)) for r in rings]
    for i in range(len(rings) - 1):
        for k in range(n):
            j = (k + 1) % n
            h = v_sub(v_add(rings[i][k], rings[i][j]), v_mul(c[i], 2))
            f = cols[i](k, n) if getattr(cols[i], "perk", False) else cols[i]
            mb.quad(rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k], M, h,
                    (f(k / n), f((k + 1) / n), f((k + 1) / n), f(k / n)))


def ell(cy, rx, rz, cz, n, cx=0.0):
    return [(cx + rx * math.cos(i / n * 2 * math.pi), cy, cz + rz * math.sin(i / n * 2 * math.pi)) for i in range(n)]


# Rumpf
tr = [ell(0.02, 0.165, 0.125, -0.05, 10), ell(0.18, 0.155, 0.105, -0.06, 10), ell(0.36, 0.175, 0.105, -0.05, 10), ell(0.50, 0.19, 0.098, -0.03, 10),
      ell(0.555, 0.125, 0.08, -0.02, 10), ell(0.60, 0.052, 0.05, 0.0, 10)]
rings_mesh(tr, [SHIRT, SHIRT, SHIRT, SHIRT, SKIN])
# Kopf: Breiten-/Längenringe; oben Haare, unten Gesicht
HC, HR = (0.0, 0.705, 0.01), 0.098
lat = [-78, -52, -22, 8, 38, 62, 80]
head = []
for a in lat:
    y = HC[1] + HR * 1.08 * math.sin(math.radians(a))
    r = HR * math.cos(math.radians(a))
    head.append(ell(y, r * 0.9, r, HC[2], 10))
def face_band(k, n):
    # Gesichtshälfte (+Z) bis über die Augen in Hautfarbe, Rest Haare
    return SKIN if math.sin((k + 0.5) / n * 2 * math.pi) > -0.1 else HAIR
face_band.perk = True
rings_mesh(head, [SKIN, SKIN, SKIN, face_band, face_band, HAIR])
top = (HC[0], HC[1] + HR * 1.08, HC[2])
for k in range(10):
    j = (k + 1) % 10
    mb.face((head[-1][k], head[-1][j], top), (HAIR(.2), HAIR(.5), HAIR(.8)), M, (0, 1, 0))
bot = (0, HC[1] - HR * 1.05, HC[2])


def arm_w(side):
    # Gewicht wächst von der Schulter zur Hand, Vorzeichen in x bleibt über VERTEX.x im Shader erhalten.
    return lambda p: (min(1.0, math.dist(p, (side * .2, .50, -.04)) / .46), 0.0)


def limb(pts, rs, cols, sides=6, cap=None):
    n = len(pts)
    rings = []
    for i in range(n):
        d = v_norm(v_sub(pts[min(i + 1, n - 1)], pts[max(i - 1, 0)]))
        a = v_norm(v_cross(d, (0.4, 0.2, 0.9)))
        b = v_cross(d, a)
        rings.append([v_add(pts[i], v_add(v_mul(a, rs[i] * math.cos((k + .5) / sides * 2 * math.pi)), v_mul(b, rs[i] * math.sin((k + .5) / sides * 2 * math.pi)))) for k in range(sides)])
    rings_mesh(rings, cols)
    f = cap or cols[-1]
    d = v_norm(v_sub(pts[-1], pts[-2]))
    mb.face(rings[-1], [f(.5)] * sides, M, d)


for s in (-1, 1):
    # Arm: Ärmel, Unterarm, Hand auf dem Oberschenkel
    mb.w = arm_w(s)
    limb([(s * .2, .50, -.04), (s * .25, .30, -.03), (s * .225, .17, .09), (s * .15, .16, .27)], [.058, .05, .042, .036],
         [SHIRT, SKIN, SKIN], 6)
    mb.w = (0.0, 1.0)
    # Bein
    limb([(s * .09, .045, -.02), (s * .11, .075, .22), (s * .115, .07, .42), (s * .115, -.14, .42), (s * .115, -.34, .37)], [.095, .08, .062, .055, .042],
         [PANTS, PANTS, PANTS, PANTS], 4)
    limb([(s * .115, -.36, .34), (s * .115, -.385, .50)], [.05, .042], [SHOE], 4)
    mb.w = (0.0, 0.0)

mb.build(MATS, smooth=55, merge=True)
print("TRIS fan", mb.tris())
export(os.path.join(MODELS, "fan.glb"), tangents=False)
bpy.ops.wm.quit_blender()
