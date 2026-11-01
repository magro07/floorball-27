"""Baut die Schulsporthalle nach docs/REFERENZ.md: assets/models/arena.glb, assets/data/seats.json, bench_seats.json.
Aufruf: ~/.cache/brise-test/run.sh blender -b --factory-startup -t 5 -P tools/arena/build_arena.py"""
import json, math, os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from blib import *

clear_scene()

# ------------------------------------------------------------------ Materialien
MATS = {m.name: m for m in [
    material("floor_sport", "floor_albedo.png", rough_tex="floor_roughness.png", normal_tex="floor_normal.png", normal_strength=0.4),
    material("board_plastic", "boards_atlas.png", rough=0.4),
    material("board_foot", "mat_steel.png", rough=0.55, metal=0.7),
    material("stand_concrete", "mat_concrete.png", rough=0.88),
    material("rail_steel", "mat_steel.png", rough=0.35, metal=0.9),
    material("wall_cream", "mat_wall.png", rough=0.8),
    material("wall_panel", "mat_panel.png", rough=0.55),
    material("wall_trim", "mat_wood.png", rough=0.5),
    material("wall_niche", color=(0.86, 0.84, 0.76), rough=0.6),
    material("door_frame", color=(0.42, 0.40, 0.36), rough=0.5),
    material("door_leaf", color=(0.70, 0.68, 0.62), rough=0.45),
    material("roof_sheet", color=(0.78, 0.78, 0.76), rough=0.7),
    material("truss_steel", "mat_steel.png", rough=0.5, metal=0.5),
    material("lamp_emission", color=(1, 1, 1), emis=(1.0, 0.98, 0.94), emis_strength=6.0),
    material("hoop_board", color=(0.92, 0.92, 0.92), rough=0.3),
    material("hoop_mark", color=(0.72, 0.09, 0.07), rough=0.4),
    material("hoop_ring", color=(0.85, 0.30, 0.05), rough=0.4),
    material("hall_signs", "hall_signs.png", rough=0.6, double=True),
    material("cube_housing", color=(0.02, 0.022, 0.028), rough=0.45, metal=0.3),
    material("cube_screen", "cube_screen.png", rough=0.25, emis_tex="cube_screen.png", emis_strength=1.8),
    material("bench_wood", "mat_wood.png", rough=0.5),
    material("bench_frame", "mat_steel.png", rough=0.4, metal=0.85),
    material("chair_black", color=(0.015, 0.015, 0.018), rough=0.55),
    material("table_wood", "mat_wood.png", rough=0.45),
    material("table_front", "boards_atlas.png", rough=0.4),
    material("banner_cloth", "banners_atlas.png", rough=0.8, double=True),
    material("bottle_red", color=(0.75, 0.08, 0.1), rough=0.3),
    material("bottle_blue", color=(0.08, 0.2, 0.7), rough=0.3),
    material("bottle_clear", color=(0.8, 0.85, 0.88), rough=0.2),
    material("towel", color=(0.88, 0.88, 0.86), rough=0.9, double=True),
    material("bag_dark", color=(0.05, 0.06, 0.09), rough=0.75),
    material("stick_shaft", color=(0.03, 0.03, 0.035), rough=0.4),
    material("stick_pink", color=(0.9, 0.12, 0.5), rough=0.4),
    material("stick_red", color=(0.8, 0.08, 0.1), rough=0.4),
]}

CS = 12          # Segmente je Ecke


def rr(hx, hz, r, cs=CS):
    """Geschlossene abgerundete Rechteck-Kontur: Stationen (x, z, nx, nz).
    Umlauf: -Z-Seite in +X-Richtung, +X-Seite in +Z, +Z-Seite in -X, -X-Seite in -Z."""
    ax, az = hx - r, hz - r
    out = []
    for cx, cz, a0 in ((ax, -az, -90), (ax, az, 0), (-ax, az, 90), (-ax, -az, 180)):
        for i in range(cs + 1):
            a = math.radians(a0 + 90 * i / cs)
            out.append((cx + r * math.cos(a), cz + r * math.sin(a), math.cos(a), math.sin(a)))
    return out


def loop3(l, y):
    return [(p[0], y, p[1]) for p in l]


def lengths(l):
    s = [0.0]
    for i in range(1, len(l) + 1):
        a, b = l[i - 1], l[i % len(l)]
        s.append(s[-1] + math.hypot(a[0] - b[0], a[-1] - b[-1] if len(a) == 3 else a[1] - b[1]))
    return s


def strip(mb, A, B, mat, hint, uvs=None, closed=True):
    """Band zwischen zwei gleich langen Konturen. uvs(i, side) -> (u, v)."""
    n = len(A)
    S = lengths(A)
    for i in range(n if closed else n - 1):
        j = (i + 1) % n
        uv = ((S[i], 0), (S[i + 1], 0), (S[i + 1], 1), (S[i], 1)) if uvs is None else (uvs(i, 0), uvs(j, 0) if j else uvs(n, 0), uvs(j, 1) if j else uvs(n, 1), uvs(i, 1))
        h = hint(i) if callable(hint) else hint
        mb.quad(A[i], A[j], B[j], B[i], mat, h, uv)


def world_uv(scale):
    return lambda p: (p[0] / scale, p[2] / scale)


def planar_strip(mb, A, B, mat, hint, scale):
    n = len(A)
    for i in range(n):
        j = (i + 1) % n
        ps = (A[i], A[j], B[j], B[i])
        mb.quad(*ps, mat, hint, [(p[0] / scale, p[2] / scale) for p in ps])


# ------------------------------------------------------------------ Boden
# Eine Fläche über die ganze Halle: Die Fremdlinien laufen unter der Bande hindurch.
floor = MB("floor")
floor.quad((-24, 0, -13.5), (24, 0, -13.5), (24, 0, 13.5), (-24, 0, 13.5), "floor_sport", (0, 1, 0), ((0, 0), (1, 0), (1, 1), (0, 1)))
floor.build(MATS, merge=False)

# ------------------------------------------------------------------ Bande: schmal und schwarz
AW, AH, PW, PH = 4096, 2048, 2048, 300
boards = MB("boards")
PANEL_SEQ = [0, 10, 1, 2, 3, 4, 5, 11, 6, 7, 8, 9]


def panel_uv(idx, inset=2):
    c, r = idx % 2, idx // 2
    return (c * PW + inset) / AW, (c * PW + PW - inset) / AW, (r * PH) / AH, (r * PH + PH) / AH


PLAIN = (8 / AW, 1.0 - 8 / AW, 1810 / AH, 2040 / AH)
PROF = [(0.0, 0.0), (0.0, 0.48), (0.008, 0.5), (0.024, 0.5), (0.032, 0.48), (0.032, 0.0)]   # (nach außen, y)


def seg_board(p, q, np_, nq, uvr, s0, s1, mirror=False):
    """Bandenstück von Station p zu q. p/q auf der Innenkante, n zeigt ins Feld hinein."""
    def P(s, k):
        o, n = (p, np_) if s == 0 else (q, nq)
        d, y = PROF[k]
        return (o[0] - n[0] * d, y, o[1] - n[1] * d)
    # Innenfläche mit Atlas
    u0, u1, v0, v1 = uvr
    u_a = u0 + (u1 - u0) * s0
    u_b = u0 + (u1 - u0) * s1
    hint = (np_[0] + nq[0], 0, np_[1] + nq[1])
    boards.quad(P(0, 0), P(1, 0), P(1, 1), P(0, 1), "board_plastic", hint,
                ((u_a, v1), (u_b, v1), (u_b, v0 + (v1 - v0) * 0.06), (u_a, v0 + (v1 - v0) * 0.06)))
    # Oberkante und Außenseite: neutrale Fläche
    pu0, pu1, pv0, pv1 = PLAIN
    for k, h in ((1, (hint[0], 1, hint[2])), (2, (0, 1, 0)), (3, (-hint[0], 1, -hint[2])), (4, (-hint[0], 0, -hint[2]))):
        vv0 = pv0 + (pv1 - pv0) * (PROF[k][1] / 0.5) * 0.8
        vv1 = pv0 + (pv1 - pv0) * (PROF[k + 1][1] / 0.5) * 0.8
        uu0 = pu0 + (pu1 - pu0) * s0 * 0.25
        uu1 = pu0 + (pu1 - pu0) * s1 * 0.25
        boards.quad(P(0, k), P(1, k), P(1, k + 1), P(0, k + 1), "board_plastic", h,
                    ((uu0, vv0), (uu1, vv0), (uu1, vv1), (uu0, vv1)))


def brace(o, n):
    """Standfuß auf der Außenseite."""
    t = (-n[1], n[0])
    w = 0.02
    b = (o[0] - n[0] * 0.032, o[1] - n[1] * 0.032)
    pts = [(b[0] + t[0] * sw, y, b[1] + t[1] * sw) for sw, y in ((-w, 0.0), (-w, 0.3), (w, 0.3), (w, 0.0))]
    f1, f2 = [(pts[0][0] - n[0] * 0.28, 0.0, pts[0][2] - n[1] * 0.28), (pts[3][0] - n[0] * 0.28, 0.0, pts[3][2] - n[1] * 0.28)]
    boards.quad(pts[0], pts[1], pts[2], pts[3], "board_foot", (-n[0], 0, -n[1]))
    boards.quad(pts[1], f1, f2, pts[2], "board_foot", (-n[0], 1, -n[1]))
    boards.face((pts[0], f1, pts[1]), ((0, 0), (1, 0), (1, 1)), "board_foot", (-t[0], 0, -t[1]))
    boards.face((pts[3], pts[2], f2), ((0, 0), (1, 0), (1, 1)), "board_foot", (t[0], 0, t[1]))


seq = 0
ARC = 12
sides = [((-17, -10), (17, -10), 10, (0, 1)), ((20, -7), (20, 7), 4, (-1, 0)),
         ((17, 10), (-17, 10), 10, (0, -1)), ((-20, 7), (-20, -7), 4, (1, 0))]
corners = [((17, -7), -90), ((17, 7), 0), ((-17, 7), 90), ((-17, -7), 180)]
for (a, b, cnt, n), (cc, a0) in zip(sides, corners):
    for i in range(cnt):
        p = (a[0] + (b[0] - a[0]) * i / cnt, a[1] + (b[1] - a[1]) * i / cnt)
        q = (a[0] + (b[0] - a[0]) * (i + 1) / cnt, a[1] + (b[1] - a[1]) * (i + 1) / cnt)
        seg_board(p, q, n, n, panel_uv(PANEL_SEQ[seq % len(PANEL_SEQ)]), 0, 1)
        seq += 1
        brace(p, n)
    for i in range(ARC):
        t0, t1 = math.radians(a0 + 90 * i / ARC), math.radians(a0 + 90 * (i + 1) / ARC)
        p = (cc[0] + 3 * math.cos(t0), cc[1] + 3 * math.sin(t0))
        q = (cc[0] + 3 * math.cos(t1), cc[1] + 3 * math.sin(t1))
        seg_board(p, q, (-math.cos(t0), -math.sin(t0)), (-math.cos(t1), -math.sin(t1)), PLAIN, i / ARC, (i + 1) / ARC)
        if i % 4 == 2:
            brace(p, (-math.cos(t0), -math.sin(t0)))
boards.build(MATS, smooth=30)

# ------------------------------------------------------------------ Schulsporthalle
# Hallenmaße: Boden x +-24, z +-13,5, Decke 9,5 m. Galerie an der Längsseite z+ über den Bänken.
HX, HZ, YC = 24.0, 13.5, 9.5
GAL_Y, GAL_Z = 3.3, 17.5
walls = MB("walls")


def wall(a, b, n, y0, y1, mat, tile):
    """Wandstück von a nach b (x, z) zwischen y0 und y1, n zeigt in die Halle."""
    L = math.dist(a, b)
    p = [(a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1])]
    walls.quad(*p, mat, (n[0], 0, n[1]), ((0, y1 / tile), (L / tile, y1 / tile), (L / tile, y0 / tile), (0, y0 / tile)))


LOW, BAND = 3.0, 3.25
# Far: Längswand, Stirnwände, Nah: unten Wand unter der Galerie, oben Rückwand der Galerie
sides = [((-HX, -HZ), (HX, -HZ), (0, 1)), ((-HX, HZ), (-HX, -HZ), (1, 0)), ((HX, -HZ), (HX, HZ), (-1, 0))]
for a, b, n in sides:
    wall(a, b, n, 0, LOW, "wall_panel", 5.0)
    wall(a, b, n, LOW, BAND, "wall_trim", 1.0)
    wall(a, b, n, BAND, YC, "wall_cream", 6.0)
wall((HX, HZ), (-HX, HZ), (0, -1), 0, GAL_Y, "wall_panel", 5.0)
wall((HX, GAL_Z), (-HX, GAL_Z), (0, -1), GAL_Y, YC, "wall_cream", 6.0)
for sx in (-1, 1):
    wall((sx * HX, HZ), (sx * HX, GAL_Z), (-sx, 0), GAL_Y, YC, "wall_cream", 6.0)


def door(mb, x, n_side="far", w=1.1):
    """Doppeltür in der unteren Wand."""
    z = -HZ + 0.02
    mb.quad((x - w - 0.08, 0, z), (x + w + 0.08, 0, z), (x + w + 0.08, 2.32, z), (x - w - 0.08, 2.32, z), "door_frame", (0, 0, 1))
    z += 0.02
    for a, b in ((x - w, x - 0.02), (x + 0.02, x + w)):
        mb.quad((a, 0, z), (b, 0, z), (b, 2.24, z), (a, 2.24, z), "door_leaf", (0, 0, 1))
    mb.box((x - 0.2, 1.02, z), (x - 0.06, 1.06, z + 0.05), "rail_steel", 1.0)
    mb.box((x + 0.06, 1.02, z), (x + 0.2, 1.06, z + 0.05), "rail_steel", 1.0)


for x in (-9.5, 11.0):
    door(walls, x)
for x in (-16.5, 16.0):
    z = HZ - 0.02
    walls.quad((x + 1.18, 0, z), (x - 1.18, 0, z), (x - 1.18, 2.32, z), (x + 1.18, 2.32, z), "door_frame", (0, 0, -1))
    z -= 0.02
    walls.quad((x + 1.1, 0, z), (x + 0.02, 0, z), (x + 0.02, 2.24, z), (x + 1.1, 2.24, z), "door_leaf", (0, 0, -1))
    walls.quad((x - 0.02, 0, z), (x - 1.1, 0, z), (x - 1.1, 2.24, z), (x - 0.02, 2.24, z), "door_leaf", (0, 0, -1))
# Helle Nischen über dem Prallschutz, wie die Lüftungsfelder im Vorbild
for i in range(13):
    x = -22.0 + i * 3.667
    walls.quad((x - 1.2, 3.42, -HZ + 0.01), (x + 1.2, 3.42, -HZ + 0.01), (x + 1.2, 3.78, -HZ + 0.01), (x - 1.2, 3.78, -HZ + 0.01), "wall_niche", (0, 0, 1))
walls.build(MATS, merge=False)

ceil_ = MB("roof")
ceil_.quad((-HX, YC, -HZ), (HX, YC, -HZ), (HX, YC, GAL_Z), (-HX, YC, GAL_Z), "roof_sheet", (0, -1, 0),
           ((0, 0), (48 / 6, 0), (48 / 6, 31 / 6), (0, 31 / 6)))
# LED-Bänder: gleichmäßiges Hallenlicht, keine Flutlichtfelder
for i in range(5):
    x = -18 + i * 9
    for k in range(5):
        z = -10 + k * 5
        ceil_.quad((x - 2.4, YC - 0.03, z - 0.14), (x + 2.4, YC - 0.03, z - 0.14), (x + 2.4, YC - 0.03, z + 0.14), (x - 2.4, YC - 0.03, z + 0.14), "lamp_emission", (0, -1, 0))
for i in range(7):
    x = -21 + i * 7
    ceil_.box((x - 0.12, YC - 0.45, -HZ), (x + 0.12, YC, GAL_Z), "truss_steel", 2.0, faces="xXy")
ceil_.build(MATS, merge=False)

# ------------------------------------------------------------------ Galerie
gal = MB("stands")
gal.box((-HX, GAL_Y - 0.28, HZ), (HX, GAL_Y, GAL_Z), "stand_concrete", 3.0, faces="zyY")
seats = []
ROWS = 3
ROW_D, ROW_H = 1.05, 0.34
for r in range(ROWS):
    z0 = HZ + 0.9 + r * ROW_D
    y = GAL_Y + r * ROW_H
    gal.box((-HX, y, z0), (HX, y + ROW_H, GAL_Z), "stand_concrete", 3.0, faces="zY")
    # Sitzbank aus Holz über die ganze Reihe, mit Lücke an der Kamera
    for a, b in ((-20.0, -1.4), (1.4, 20.0)):
        gal.box((a, y + 0.42, z0 + 0.2), (b, y + 0.47, z0 + 0.58), "bench_wood", 1.0)
        for x in range(int(a), int(b), 3):
            gal.box((x, y, z0 + 0.3), (x + 0.05, y + 0.42, z0 + 0.5), "rail_steel", 1.0, faces="xXzZ")
gal.build(MATS)

rail_ = MB("rails")
RZ = HZ + 0.05
rail_.beam((-HX, GAL_Y + 1.0, RZ), (HX, GAL_Y + 1.0, RZ), 0.025, "rail_steel", 6)
rail_.beam((-HX, GAL_Y + 0.5, RZ), (HX, GAL_Y + 0.5, RZ), 0.012, "rail_steel", 4)
for i in range(33):
    x = -24 + i * 1.5
    rail_.beam((x, GAL_Y, RZ), (x, GAL_Y + 1.0, RZ), 0.016, "rail_steel", 4)
rail_.build(MATS, merge=False)

# Zuschauer in kleiner Zahl, in lockeren Grüppchen auf der Galerie
rnd = random.Random(27)
for k in range(13):
    cx = rnd.uniform(-19, 19)
    if abs(cx) < 2.5:
        continue
    r = rnd.randrange(ROWS)
    for j in range(rnd.randint(3, 9)):
        x = cx + rnd.uniform(-2.4, 2.4)
        if abs(x) < 1.8 or abs(x) > 19.8:
            continue
        z0 = HZ + 0.9 + r * ROW_D + 0.39
        y = GAL_Y + r * ROW_H + 0.47
        seats.append([round(x, 3), round(y, 3), round(z0, 3), round(math.atan2(-x * 0.25, -z0), 4)])

# ------------------------------------------------------------------ Körbe, Fahnen, Schilder, Anzeigetafel
hoops = MB("hoops")


def hoop(x, z, nx, nz, y0=3.0):
    """Basketballkorb mit weißem Brett, Blick n in die Halle."""
    tx, tz = -nz, nx
    W2, H_ = 0.9, 1.05
    off = 0.5
    px, pz = x + nx * off, z + nz * off
    P = lambda s, y, d=0.0: (px + tx * s + nx * d, y, pz + tz * s + nz * d)
    hoops.quad(P(-W2, y0), P(W2, y0), P(W2, y0 + H_), P(-W2, y0 + H_), "hoop_board", (nx, 0, nz))
    hoops.quad(P(-W2, y0), P(W2, y0), P(W2, y0 + H_), P(-W2, y0 + H_), "hoop_board", (-nx, 0, -nz))
    # Rahmen und Zielfeld
    for a, b, c, d in ((-W2, W2, y0, y0 + 0.05), (-W2, W2, y0 + H_ - 0.05, y0 + H_), (-W2, -W2 + 0.05, y0, y0 + H_), (W2 - 0.05, W2, y0, y0 + H_),
                       (-0.3, 0.3, y0 + 0.15, y0 + 0.18), (-0.3, 0.3, y0 + 0.6, y0 + 0.63), (-0.3, -0.27, y0 + 0.15, y0 + 0.63), (0.27, 0.3, y0 + 0.15, y0 + 0.63)):
        hoops.quad(P(a, c, 0.01), P(b, c, 0.01), P(b, d, 0.01), P(a, d, 0.01), "hoop_mark", (nx, 0, nz))
    n = 16
    rc = 0.32
    cx, cz = px + nx * (rc + 0.08), pz + nz * (rc + 0.08)
    pts = [(cx + rc * math.cos(i / n * 6.283), y0 + 0.25, cz + rc * math.sin(i / n * 6.283)) for i in range(n)]
    for i in range(n):
        hoops.beam(pts[i], pts[(i + 1) % n], 0.012, "hoop_ring", 5)
    # Netz als helle Schnüre
    for i in range(0, n, 2):
        hoops.beam(pts[i], (cx + 0.6 * (pts[i][0] - cx), y0 - 0.15, cz + 0.6 * (pts[i][2] - cz)), 0.004, "hoop_board", 3)
    for s in (-0.5, 0.5):
        hoops.beam((x + tx * s, y0 + 0.5, z + tz * s), P(s, y0 + 0.5), 0.03, "truss_steel", 5)


for x in (-15.0, 0.0, 15.0):
    hoop(x, -HZ, 0, 1)
for sx in (-1, 1):
    hoop(sx * HX, 0.0, -sx, 0)
hoops.build(MATS, merge=False)

signs = MB("signs")


def sign(x0, x1, y0, y1, z, row, mat="hall_signs", wall_x=None):
    v0, v1 = row / 6, (row + 1) / 6
    if wall_x is None:
        signs.quad((x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z), mat, (0, 0, 1), ((0, v1), (1, v1), (1, v0), (0, v0)))
    else:
        s = 1 if wall_x < 0 else -1
        a, b = (x0, x1) if s > 0 else (x1, x0)
        signs.quad((wall_x, y0, b), (wall_x, y0, a), (wall_x, y1, a), (wall_x, y1, b), mat, (s, 0, 0), ((0, v1), (1, v1), (1, v0), (0, v0)))


Z_S = -HZ + 0.03
sign(-12.6, -8.6, 3.4, 4.5, Z_S, 0)
sign(5.6, 9.6, 3.4, 4.5, Z_S, 1)
sign(-21.8, -17.8, 3.4, 4.5, Z_S, 1)
sign(17.8, 21.8, 3.4, 4.5, Z_S, 0)
sign(-7.0, -4.2, 7.0, 8.2, Z_S, 2)
sign(3.0, 5.8, 7.0, 8.2, Z_S, 4)
sign(11.0, 14.6, 7.0, 8.2, Z_S, 3)
sign(-16.0, -12.4, 7.0, 8.2, Z_S, 5)
sign(-5.0, 5.0, 3.6, 6.1, 0, 3, wall_x=-HX + 0.03)
sign(-8.0, -3.0, 5.0, 6.2, 0, 5, wall_x=HX - 0.03)
# Tücher am Geländer und Türen unter der Galerie
for x0, x1, row in ((-14.5, -11.5, 3), (-4.5, -1.5, 0), (6.5, 9.5, 1), (15.0, 18.0, 5)):
    v0, v1 = row / 6, (row + 1) / 6
    Z_R = HZ + 0.02
    signs.quad((x1, GAL_Y + 0.12, Z_R), (x0, GAL_Y + 0.12, Z_R), (x0, GAL_Y + 0.87, Z_R), (x1, GAL_Y + 0.87, Z_R), "hall_signs", (0, 0, -1), ((0, v1), (1, v1), (1, v0), (0, v0)))
signs.build(MATS, merge=False)

# Vereinsfahnen: Motiv aus dem Banner-Atlas, die Halle setzt zur Laufzeit das Heimteam ein.
bnr = MB("banners")
for i, (x, y0, y1, w) in enumerate(((-2.8, 3.3, 5.5, 0.4), (2.8, 3.3, 5.5, 0.4), (-16.8, 3.4, 5.6, 0.4), (13.2, 3.4, 5.6, 0.4),
                                    (19.2, 6.0, 8.3, 0.42), (-20.0, 6.0, 8.3, 0.42), (7.6, 5.0, 6.9, 0.35), (-9.2, 5.0, 6.9, 0.35))):
    u0, u1 = (i + 0.004) / 8, (i + 0.996) / 8
    z = -HZ + 0.05
    bnr.quad((x - w, y0, z), (x + w, y0, z), (x + w, y1, z), (x - w, y1, z), "banner_cloth", (0, 0, 1), ((u0, 1), (u1, 1), (u1, 0), (u0, 0)))
bnr.build(MATS, merge=False)

# Anzeigetafel an der Stirnseite der Längswand
vc = MB("videocube")
vc.box((-1.75, 6.6, -HZ), (1.75, 8.05, -HZ + 0.14), "cube_housing", 1.0, faces="xXyYZ")
vc.quad((-1.65, 6.68, -HZ + 0.15), (1.65, 6.68, -HZ + 0.15), (1.65, 7.97, -HZ + 0.15), (-1.65, 7.97, -HZ + 0.15), "cube_screen", (0, 0, 1), ((0, 1), (1, 1), (1, 0), (0, 0)))
vc.build(MATS, merge=False)

# ------------------------------------------------------------------ Bänke: Schulsportbänke auf Kameraseite
bn = MB("benches")
BZ = 11.05         # Abstand zur Bande wie im Vorbild, kein Unterstand, keine Schalensitze
BENCH_L = 3.0
SIT_H = 0.33


def school_bench(cx, z, yaw):
    """Turnbank aus hellem Holz: Sitzbrett, Holzfüße, Längsstrebe."""
    c, s = math.cos(yaw), math.sin(yaw)
    def Q(lx, y, lz):
        return (cx + lx * c - lz * s, y, z + lx * s + lz * c)
    def block(x0, x1, y0, y1, z0, z1, mat):
        a, b, cc, d = Q(x0, y0, z0), Q(x1, y0, z0), Q(x1, y0, z1), Q(x0, y0, z1)
        e, f, g, h = Q(x0, y1, z0), Q(x1, y1, z0), Q(x1, y1, z1), Q(x0, y1, z1)
        bn.quad(e, f, g, h, mat, (0, 1, 0), ((x0, z0), (x1, z0), (x1, z1), (x0, z1)))
        for p, q, r_, t, nrm in ((a, b, f, e, Q(0, 0, -1)), (cc, d, h, g, Q(0, 0, 1)), (b, cc, g, f, Q(1, 0, 0)), (d, a, e, h, Q(-1, 0, 0))):
            bn.quad(p, q, r_, t, mat, v_sub(nrm, Q(0, 0, 0)), ((0, 0), (1, 0), (1, 0.2), (0, 0.2)))
    block(-BENCH_L / 2, BENCH_L / 2, SIT_H - 0.035, SIT_H, -0.14, 0.14, "bench_wood")
    block(-BENCH_L / 2 + 0.3, BENCH_L / 2 - 0.3, 0.13, 0.17, -0.02, 0.02, "bench_wood")
    for lx in (-BENCH_L / 2 + 0.28, 0.0, BENCH_L / 2 - 0.28):
        block(lx - 0.02, lx + 0.02, 0.0, SIT_H - 0.035, -0.15, 0.15, "bench_wood")


# Sitzplätze für Godot: Lage und Blickrichtung der Bankspieler
bench_seats = []
for team, sx in enumerate((-1, 1)):
    for k, (x, tilt, dz) in enumerate(((4.9, 0.03, 0.0), (8.1, -0.02, 0.06), (11.3, 0.05, -0.04))):
        bx = sx * x
        school_bench(bx, BZ + dz, tilt)
        for lx in (-1.05, -0.35, 0.35, 1.05):
            bench_seats.append([team, round(bx + lx * math.cos(tilt), 3), SIT_H, round(BZ + dz + lx * math.sin(tilt), 3), round(math.pi - tilt, 4)])
# Trinkflaschen, Handtücher, Taschen und Ersatzschläger
props = random.Random(3)
for team, sx in enumerate((-1, 1)):
    for k in range(9):
        x = sx * props.uniform(3.8, 12.6)
        z = BZ + props.choice((-0.42, -0.5, 0.42))
        c = props.choice(("bottle_red", "bottle_blue", "bottle_clear"))
        bn.beam((x, 0.0, z), (x, 0.2, z), 0.036, c, 8)
        bn.beam((x, 0.2, z), (x, 0.245, z), 0.016, "chair_black", 6)
    for k in range(6):
        x, z = sx * props.uniform(4, 12), BZ + props.uniform(0.3, 0.9)
        a = props.uniform(0, 3.14)
        c, s_ = math.cos(a) * 0.24, math.sin(a) * 0.24
        p, q = -s_ * 0.45, c * 0.45
        bn.quad((x - c - p, 0.008, z - s_ - q), (x + c - p, 0.008, z + s_ - q), (x + c + p, 0.012, z + s_ + q), (x - c + p, 0.012, z - s_ + q), "towel", (0, 1, 0))
    for k in range(3):
        x = sx * (5.0 + k * 3.2)
        bn.box((x - 0.35, 0.0, BZ + 1.15), (x + 0.35, 0.3, BZ + 1.5), "bag_dark", 0.5)
    # Ersatzschläger lehnen an der Bande, Griff oben auf der Kante, Schaufel auf dem Boden
    for k in range(4):
        x = sx * (4.4 + k * 2.6 + props.uniform(-0.3, 0.3))
        foot = (x + props.uniform(-0.15, 0.15), 0.04, 10.72)
        top = (x + props.uniform(-0.15, 0.15), 0.96, 10.0 + 0.1)
        bn.beam(foot, top, 0.012, props.choice(("stick_shaft", "bottle_clear")), 5)
        bn.box((foot[0] - 0.17, 0.0, 10.68), (foot[0] + 0.05, 0.08, 10.78), props.choice(("stick_pink", "stick_red")), 0.3)
bn.build(MATS)

# ------------------------------------------------------------------ Zeitnehmer-Tisch zwischen den Bänken
tk = MB("timekeeper")
TX, Z0, Z1, TH = 1.7, 10.5, 11.3, 0.76
tk.box((-TX, TH - 0.04, Z0), (TX, TH, Z1), "table_wood", 1.0)
u0, u1, v0, v1 = panel_uv(10)
tk.quad((TX, 0.04, Z0 - 0.01), (-TX, 0.04, Z0 - 0.01), (-TX, TH, Z0 - 0.01), (TX, TH, Z0 - 0.01), "table_front", (0, 0, -1),
        ((u0 + (u1 - u0) * 0.08, v1), (u1 - (u1 - u0) * 0.08, v1), (u1 - (u1 - u0) * 0.08, v0), (u0 + (u1 - u0) * 0.08, v0)))
for x in (-TX + 0.1, TX - 0.14):
    tk.box((x, 0, Z0 + 0.1), (x + 0.04, TH - 0.04, Z1 - 0.1), "bench_frame", 1.0, faces="xXzZ")
for x in (-0.8, 0.8):
    tk.box((x - 0.23, 0.44, 11.5), (x + 0.23, 0.5, 11.92), "chair_black", 1.0)
    tk.box((x - 0.23, 0.5, 11.9), (x + 0.23, 0.98, 11.96), "chair_black", 1.0)
    tk.box((x - 0.03, 0, 11.68), (x + 0.03, 0.44, 11.74), "bench_frame", 1.0, faces="xXzZ")
    tk.box((x - 0.2, TH, 10.9), (x + 0.2, TH + 0.02, 11.15), "chair_black", 1.0)
tk.build(MATS)

# ------------------------------------------------------------------ Export
os.makedirs(MODELS, exist_ok=True)
os.makedirs(DATA, exist_ok=True)
with open(os.path.join(DATA, "seats.json"), "w") as f:
    json.dump(seats, f, separators=(",", ":"))
with open(os.path.join(DATA, "bench_seats.json"), "w") as f:
    json.dump(bench_seats, f, separators=(",", ":"))
ALL = (floor, boards, walls, ceil_, gal, rail_, hoops, signs, bnr, vc, bn, tk)
for mb in ALL:
    print(f"NODE {mb.name}: {mb.tris()} tris")
print("TOTAL TRIS", sum(mb.tris() for mb in ALL))
print("SEATS", len(seats), "BENCH", len(bench_seats))
export(os.path.join(MODELS, "arena.glb"))
bpy.ops.wm.quit_blender()
