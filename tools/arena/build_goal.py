"""assets/models/goal.glb: Ursprung Mitte Torlinie auf dem Boden, Öffnung +X, Tiefe nach -X.
Innenmaß 1,60 x 1,15 m, Bodentiefe 0,65 m, obere Tiefe 0,42 m. Nodes: "frame", "net".
UV2.x des Netzes = Bewegungsfreiheit (0 am Rahmen, 1 in der Feldmitte) für net.gdshader."""
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from blib import *

clear_scene()
MATS = {m.name: m for m in [
    material("goal_frame_red", color=(0.72, 0.025, 0.03), rough=0.22),
    material("goal_net", "net_alpha.png", rough=0.8, alpha_clip=0.5, double=True),
]}
R = 0.025
W = 0.8 + R         # Rohrachse
H = 1.15 + R
D = 0.65 - R
DT = 0.42
SIDES = 10


def fillet(pts, rad=0.07, n=4):
    out = [pts[0]]
    for i in range(1, len(pts) - 1):
        a, b, c = pts[i - 1], pts[i], pts[i + 1]
        u, v = v_norm(v_sub(a, b)), v_norm(v_sub(c, b))
        p0, p1 = v_add(b, v_mul(u, rad)), v_add(b, v_mul(v, rad))
        for k in range(n + 1):
            t = k / n
            q = v_add(v_add(v_mul(p0, (1 - t) ** 2), v_mul(b, 2 * t * (1 - t))), v_mul(p1, t * t))
            out.append(q)
    out.append(pts[-1])
    return out


def tube(mb, pts, r, mat, sides=SIDES, caps=True):
    n = len(pts)
    t0 = v_norm(v_sub(pts[1], pts[0]))
    a = v_norm(v_cross(t0, (0.31, 0.77, 0.55)))
    rings = []
    for i in range(n):
        d = v_norm(v_sub(pts[min(i + 1, n - 1)], pts[max(i - 1, 0)]))
        a = v_norm(v_sub(a, v_mul(d, v_dot(a, d))))
        b = v_cross(d, a)
        rings.append([v_add(pts[i], v_add(v_mul(a, r * math.cos(k / sides * 2 * math.pi)), v_mul(b, r * math.sin(k / sides * 2 * math.pi)))) for k in range(sides)])
    for i in range(n - 1):
        for k in range(sides):
            j = (k + 1) % sides
            hint = v_sub(v_add(rings[i][k], rings[i][j]), v_mul(pts[i], 2))
            mb.quad(rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k], mat, hint)
    if caps:
        for e, i, s in ((pts[0], 0, -1), (pts[-1], n - 1, 1)):
            nrm = v_mul(v_norm(v_sub(pts[min(i + 1, n - 1)], pts[max(i - 1, 0)])), s)
            mb.face(rings[i], [(0, 0)] * sides, mat, nrm)


fr = MB("frame")
Y = R  # Bodenrohr-Achse
# Vorderrahmen (Pfosten + Latte), geht in die Bodenseiten über
tube(fr, fillet([(-D, Y, -W), (0, Y, -W), (0, H, -W), (0, H, W), (0, Y, W), (-D, Y, W)]), R, "goal_frame_red", caps=False)
# Hinterer Bodenbügel
tube(fr, fillet([(-D, Y, -W), (-D, Y, W)][:2] if False else [(-D + 0.2, Y, -W), (-D, Y, -W), (-D, Y, W), (-D + 0.2, Y, W)]), R, "goal_frame_red", caps=False)
# Oberer Bügel: von der Latte nach hinten, schräg zum Boden
for s in (-1, 1):
    tube(fr, fillet([(-0.0, H, s * W), (-DT, H, s * W), (-D, Y, s * W)], 0.08), R * 0.85, "goal_frame_red", caps=False)
tube(fr, [(-DT, H, -W), (-DT, H, W)], R * 0.85, "goal_frame_red", caps=False)
fr.build(MATS, smooth=50, merge=True)

net = MB("net")
T = 0.5     # Maschenkachel in Metern


def panel(c00, c10, c11, c01, bulge, nx=7, ny=7):
    """Bilineare Fläche mit nach außen hängendem Bauch; UV in Metern."""
    def P(u, v):
        a = v_add(v_mul(c00, (1 - u) * (1 - v)), v_mul(c10, u * (1 - v)))
        b = v_add(v_mul(c01, (1 - u) * v), v_mul(c11, u * v))
        p = v_add(a, b)
        s = math.sin(u * math.pi) * math.sin(v * math.pi)
        return v_add(p, v_mul(bulge, s))
    lu = math.dist(c00, c10)
    lv = math.dist(c00, c01)
    for i in range(nx):
        for j in range(ny):
            u0, u1, v0, v1 = i / nx, (i + 1) / nx, j / ny, (j + 1) / ny
            pts = {P(u, v): math.sin(u * math.pi) * math.sin(v * math.pi) for u, v in ((u0, v0), (u1, v0), (u1, v1), (u0, v1))}
            net.w = lambda p: (pts[p], 0.0)
            net.quad(P(u0, v0), P(u1, v0), P(u1, v1), P(u0, v1), "goal_net", None,
                     ((u0 * lu / T, v0 * lv / T), (u1 * lu / T, v0 * lv / T), (u1 * lu / T, v1 * lv / T), (u0 * lu / T, v1 * lv / T)))


Wn = W - 0.004
# Rückwand (schräg), Dach, Seiten
panel((-D, Y, -Wn), (-D, Y, Wn), (-DT, H, Wn), (-DT, H, -Wn), (-0.05, -0.012, 0), 18, 14)
panel((0, H, -Wn), (0, H, Wn), (-DT, H, Wn), (-DT, H, -Wn), (0, -0.035, 0), 18, 6)
for s in (-1, 1):
    panel((0, Y, s * Wn), (-D, Y, s * Wn), (-D, Y, s * Wn), (0, Y, s * Wn), (0, 0, 0), 1, 1) if False else None
    # Seite als Viereck: vorn unten, hinten unten, oben hinten, oben vorn
    panel((0, Y, s * Wn), (-D, Y, s * Wn), (-DT, H, s * Wn), (0, H, s * Wn), (0, -0.01, s * 0.03), 8, 14)
# Bodennetz nicht vorhanden: Ball rollt frei bis zur Rückwand
net.build(MATS, smooth=60, merge=True)
print("TRIS frame", fr.tris(), "net", net.tris())
export(os.path.join(MODELS, "goal.glb"), jpeg=False)
bpy.ops.wm.quit_blender()
