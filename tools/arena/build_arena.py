"""Baut assets/models/arena.glb und assets/data/seats.json.
Aufruf: ~/.cache/brise-test/run.sh blender -b --factory-startup -t 5 -P tools/arena/build_arena.py"""
import json, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from blib import *

clear_scene()

# ------------------------------------------------------------------ Materialien
MATS = {m.name: m for m in [
    material("floor_sport", "floor_albedo.png", rough_tex="floor_roughness.png", normal_tex="floor_normal.png", normal_strength=0.6),
    material("board_plastic", "boards_atlas.png", rough=0.32),
    material("board_foot", "mat_steel.png", rough=0.55, metal=0.7),
    material("surround_rubber", "mat_rubber.png", rough=0.82),
    material("stand_concrete", "mat_concrete.png", rough=0.88),
    material("stand_front_paint", "mat_rubber.png", rough=0.5),
    material("aisle_step", color=(0.30, 0.31, 0.34), rough=0.8),
    material("seat_navy", "mat_seat_navy.png", rough=0.6),
    material("seat_red", "mat_seat_red.png", rough=0.6),
    material("rail_steel", "mat_steel.png", rough=0.35, metal=0.9),
    material("ribbon_led", "ribbon_led.png", rough=0.4, emis_tex="ribbon_led.png", emis_strength=1.5),
    material("wall_acoustic", "mat_wall.png", rough=0.85),
    material("hall_strip", color=(0.02, 0.05, 0.1), rough=0.5, emis=(0.25, 0.55, 1.0), emis_strength=4.0),
    material("roof_sheet", "mat_roof.png", rough=0.7, metal=0.3),
    material("truss_steel", "mat_steel.png", rough=0.5, metal=0.85),
    material("lamp_housing", color=(0.03, 0.03, 0.035), rough=0.5, metal=0.5),
    material("lamp_emission", color=(1, 1, 1), emis=(1.0, 0.97, 0.9), emis_strength=14.0),
    material("cube_housing", color=(0.02, 0.022, 0.028), rough=0.45, metal=0.6),
    material("cube_screen", "cube_screen.png", rough=0.25, emis_tex="cube_screen.png", emis_strength=1.8),
    material("cube_led", color=(0.05, 0.05, 0.05), emis=(0.95, 0.12, 0.08), emis_strength=2.0),
    material("bench_mat", "mat_bench_mat.png", rough=0.9),
    material("bench_wood", "mat_wood.png", rough=0.5),
    material("bench_frame", "mat_steel.png", rough=0.4, metal=0.85),
    material("crate_plastic", color=(0.6, 0.06, 0.05), rough=0.5),
    material("table_wood", "mat_wood.png", rough=0.45),
    material("table_front", "boards_atlas.png", rough=0.4),
    material("chair_black", color=(0.015, 0.015, 0.018), rough=0.55),
    material("monitor_screen", color=(0.02, 0.02, 0.03), rough=0.2, emis=(0.25, 0.5, 0.95), emis_strength=2.5),
    material("banner_cloth", "banners_atlas.png", rough=0.8, double=True),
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
floor = MB("floor")
outline = rr(20, 10, 3, 16)
pts = [(p[0], 0.0, p[1]) for p in outline]
cen = (0.0, 0.0, 0.0)
fuv = lambda p: ((p[0] + 20) / 40, (p[2] + 10) / 20)
for i in range(len(pts)):
    a, b = pts[i], pts[(i + 1) % len(pts)]
    floor.face((cen, a, b), (fuv(cen), fuv(a), fuv(b)), "floor_sport", (0, 1, 0))
floor.build(MATS, merge=True)

# ------------------------------------------------------------------ Bande
AW, AH, PW, PH = 4096, 2048, 2048, 300
boards = MB("boards")
PANEL_SEQ = [0, 10, 1, 2, 3, 4, 5, 11, 6, 7, 8, 9]


def panel_uv(idx, inset=2):
    c, r = idx % 2, idx // 2
    return (c * PW + inset) / AW, (c * PW + PW - inset) / AW, (r * PH) / AH, (r * PH + PH) / AH


PLAIN = (8 / AW, 1.0 - 8 / AW, 1810 / AH, 2040 / AH)
PROF = [(0.0, 0.0), (0.0, 0.47), (0.016, 0.5), (0.044, 0.5), (0.06, 0.47), (0.06, 0.0)]   # (nach außen, y)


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
    b = (o[0] - n[0] * 0.06, o[1] - n[1] * 0.06)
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

# ------------------------------------------------------------------ Hallenboden
HX0, HZ0, R0 = 23.5, 13.5, 5.0          # Vorderkante Tribüne
ROWS = 15
TREAD, RISE, Y0 = 0.85, 0.42, 1.15

surround = MB("surround")
inner = loop3(rr(20.05, 10.05, 3.05), -0.005)
outer = loop3(rr(HX0, HZ0, R0), -0.005)
planar_strip(surround, inner, outer, "surround_rubber", (0, 1, 0), 3.0)
surround.build(MATS)

# ------------------------------------------------------------------ Tribünen + Sitze
stands = MB("stands")
seats = []
loops = lambda d: rr(HX0 + d, HZ0 + d, R0 + d)

# Stirnwand
A = loop3(loops(0), 0.0)
B = loop3(loops(0), Y0)
strip(stands, A, B, "stand_front_paint", lambda i: (-(rr(1, 1, .5)[i][2]), 0, -(rr(1, 1, .5)[i][3])))

N0 = rr(1, 1, .5)
def inward(i):
    return (-N0[i][2], 0, -N0[i][3])

for i in range(ROWS):
    d0, d1 = i * TREAD, (i + 1) * TREAD
    y = Y0 + i * RISE
    planar_strip(stands, loop3(loops(d0), y), loop3(loops(d1), y), "stand_concrete", (0, 1, 0), 4.0)
    if i < ROWS - 1:
        strip(stands, loop3(loops(d1), y), loop3(loops(d1), y + RISE), "stand_concrete", inward)

# Umlauf oben
YTOP = Y0 + (ROWS - 1) * RISE + RISE
DL = ROWS * TREAD
strip(stands, loop3(loops(DL), YTOP - RISE), loop3(loops(DL), YTOP), "stand_concrete", inward)
D_WALL = DL + 2.4
planar_strip(stands, loop3(loops(DL), YTOP), loop3(loops(D_WALL), YTOP), "stand_concrete", (0, 1, 0), 4.0)

SEAT_W, SEAT_PITCH = 0.45, 0.52
AISLE = 0.56


def seat(px, pz, nx, nz, y, mat):
    """Sitz an (px,pz), n zeigt nach außen (vom Feld weg)."""
    fx, fz = -nx, -nz
    tx, tz = -fz, fx
    w = SEAT_W / 2
    def p(s, up, fw):
        return (px + tx * s + fx * fw, y + up, pz + tz * s + fz * fw)
    H, D = 0.44, 0.19
    # Sitzfläche, Vorderkante, Lehne (vorn, oben)
    stands.quad(p(-w, H, -D), p(w, H, -D), p(w, H, D), p(-w, H, D), mat, (0, 1, 0))
    stands.quad(p(-w, H - 0.05, D), p(w, H - 0.05, D), p(w, H, D), p(-w, H, D), mat, (fx, 0, fz))
    stands.quad(p(-w, H, -D), p(w, H, -D), p(w, H + 0.40, -D - 0.06), p(-w, H + 0.40, -D - 0.06), mat, (fx, 0.1, fz))
    stands.quad(p(-w, H + 0.40, -D - 0.06), p(w, H + 0.40, -D - 0.06), p(w, H + 0.40, -D - 0.1), p(-w, H + 0.40, -D - 0.1), mat, (0, 1, 0))
    stands.quad(p(-w, H, -D - 0.04), p(w, H, -D - 0.04), p(w, H + 0.40, -D - 0.1), p(-w, H + 0.40, -D - 0.1), mat, (-fx, 0, -fz))
    yaw = math.atan2(-px, -pz)     # Blick von +Z auf den Ursprung drehen
    seats.append([round(px, 3), round(y + H, 3), round(pz, 3), round(yaw, 4)])


def seat_positions(L, m0, m1):
    """Mittelpunkte in einem Block der Länge L mit Randabständen."""
    use = L - m0 - m1
    n = int((use + 1e-6) // SEAT_PITCH)
    x0 = m0 + (use - n * SEAT_PITCH) / 2 + SEAT_PITCH / 2
    return [x0 + k * SEAT_PITCH for k in range(n)]


LONG_B = [(-18.5, -9.25), (-9.25, 0.0), (0.0, 9.25), (9.25, 18.5)]
SHORT_B = [(-8.5, 0.0), (0.0, 8.5)]
AISLES = []    # (Basis x, z, n x, z)
for x in (-9.25, 0, 9.25):
    AISLES += [(x, -HZ0, 0, -1), (x, HZ0, 0, 1)]
for sx in (-1, 1):
    AISLES.append((sx * HX0, 0, sx, 0))
for sx in (-1, 1):
    for sz in (-1, 1):
        c = math.sqrt(0.5)
        AISLES.append((sx * (HX0 - R0 + R0 * c), sz * (HZ0 - R0 + R0 * c), sx * c, sz * c))

for i in range(ROWS):
    d = (i + 0.5) * TREAD + 0.06           # Sitzmitte in der Reihe, nach hinten versetzt
    y = Y0 + i * RISE
    mat = "seat_red" if i < 3 else "seat_navy"
    for sz in (-1, 1):
        for a, b in LONG_B:
            for s in seat_positions(b - a, AISLE if a in (-9.25, 0.0, 9.25) else 0.1, AISLE if b in (-9.25, 0.0, 9.25) else 0.1):
                seat(a + s, sz * (HZ0 + d), 0, sz, y, mat)
    for sx in (-1, 1):
        for a, b in SHORT_B:
            for s in seat_positions(b - a, AISLE if a == 0 else 0.1, AISLE if b == 0 else 0.1):
                seat(sx * (HX0 + d), a + s, sx, 0, y, mat)
    R = R0 + d
    L = R * math.pi / 4
    for cx, cz, a0 in ((HX0 - R0, -(HZ0 - R0), -90), (HX0 - R0, HZ0 - R0, 0), (-(HX0 - R0), HZ0 - R0, 90), (-(HX0 - R0), -(HZ0 - R0), 180)):
        for b in range(2):
            for s in seat_positions(L, 0.1 if b == 0 else AISLE, AISLE if b == 0 else 0.1):
                a = math.radians(a0 + b * 45) + s / R
                seat(cx + R * math.cos(a), cz + R * math.sin(a), math.cos(a), math.sin(a), y, mat)

# Treppen in den Gängen
for bx, bz, nx, nz in AISLES:
    tx, tz = -nz, nx
    w = 0.52
    def P(d, s, y):
        return (bx + nx * d + tx * s, y, bz + nz * d + tz * s)
    for i in range(ROWS):
        d = i * TREAD
        y = Y0 + i * RISE
        dm = d + TREAD * 0.5
        stands.quad(P(dm, -w, y), P(dm, w, y), P(dm, w, y + RISE / 2), P(dm, -w, y + RISE / 2), "aisle_step", (-nx, 0, -nz))
        stands.quad(P(dm, -w, y + RISE / 2), P(dm, w, y + RISE / 2), P(d + TREAD, w, y + RISE / 2), P(d + TREAD, -w, y + RISE / 2), "aisle_step", (0, 1, 0))
        stands.quad(P(d, -w, y + 0.004), P(d, w, y + 0.004), P(dm, w, y + 0.004), P(dm, -w, y + 0.004), "aisle_step", (0, 1, 0))

# Geländer: vorn und am Umlauf
def rail(hx, hz, r, y0, y1, step):
    l = rr(hx, hz, r)
    for k in range(len(l)):
        a, b = l[k], l[(k + 1) % len(l)]
        stands.beam((a[0], y1, a[1]), (b[0], y1, b[1]), 0.022, "rail_steel", 4)
    S = lengths(l)
    for k in range(len(l)):
        a, b = l[k], l[(k + 1) % len(l)]
        L = S[k + 1] - S[k]
        for j in range(int(L // step)):
            t = (j + 0.5) * step / L if L > step else 0.5
            x, z = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
            stands.beam((x, y0, z), (x, y1, z), 0.016, "rail_steel", 4)
        if L < step and k % 4 == 0:
            stands.beam((a[0], y0, a[1]), (a[0], y1, a[1]), 0.016, "rail_steel", 4)

rail(HX0 + 0.06, HZ0 + 0.06, R0 + 0.06, Y0, Y0 + 0.62, 2.6)
rail(HX0 + DL + 0.05, HZ0 + DL + 0.05, R0 + DL + 0.05, YTOP, YTOP + 0.95, 3.0)
stands.build(MATS)

# LED-Band an der Stirnwand
ribbon = MB("ribbon")
l = rr(HX0 - 0.03, HZ0 - 0.03, R0 - 0.03)
A, B = loop3(l, 0.28), loop3(l, 1.08)
S = lengths(l)
TILE = S[-1] / round(S[-1] / 25.6)
for k in range(len(l)):
    j = (k + 1) % len(l)
    ribbon.quad(A[k], A[j], B[j], B[k], "ribbon_led", (-l[k][2], 0, -l[k][3]),
                ((S[k] / TILE, 1), (S[k + 1] / TILE, 1), (S[k + 1] / TILE, 0), (S[k] / TILE, 0)))
ribbon.build(MATS, merge=False)

# ------------------------------------------------------------------ Wände und Dach
HW, ZW, RW = HX0 + D_WALL, HZ0 + D_WALL, R0 + D_WALL
Y_WALL = 16.5
walls = MB("walls")
lw = rr(HW, ZW, RW)
A, B = loop3(lw, YTOP), loop3(lw, Y_WALL)
Sw = lengths(lw)
scale = (Y_WALL - YTOP) / 2
for k in range(len(lw)):
    j = (k + 1) % len(lw)
    u0, u1 = Sw[k] / (Y_WALL - YTOP) * 2, Sw[k + 1] / (Y_WALL - YTOP) * 2
    walls.quad(A[k], A[j], B[j], B[k], "wall_acoustic", (-lw[k][2], 0, -lw[k][3]), ((u0, 2), (u1, 2), (u1, 0), (u0, 0)))
# Lichtband über dem Umlauf
lb = rr(HW - 0.03, ZW - 0.03, RW - 0.03)
A, B = loop3(lb, YTOP + 2.3), loop3(lb, YTOP + 2.42)
strip(walls, A, B, "hall_strip", lambda i: (-lb[i][2], 0, -lb[i][3]))
walls.build(MATS, merge=False)

roof = MB("roof")
RINGS = [(1.0, Y_WALL), (0.85, 18.0), (0.68, 19.2), (0.5, 20.0), (0.28, 20.5), (0.08, 20.7)]
for k in range(len(RINGS) - 1):
    s0, y0 = RINGS[k]
    s1, y1 = RINGS[k + 1]
    A = loop3(rr(HW * s0, ZW * s0, RW * s0), y0)
    B = loop3(rr(HW * s1, ZW * s1, RW * s1), y1)
    planar_strip(roof, A, B, "roof_sheet", (0, -1, 0), 7.0)
last = loop3(rr(HW * 0.08, ZW * 0.08, RW * 0.08), 20.7)
for k in range(len(last)):
    a, b = last[k], last[(k + 1) % len(last)]
    c = (0.0, 20.75, 0.0)
    roof.face((a, b, c), ((a[0] / 7, a[2] / 7), (b[0] / 7, b[2] / 7), (0, 0)), "roof_sheet", (0, -1, 0))
roof.build(MATS, merge=False)


# ------------------------------------------------------------------ Traversen
def truss(mb, a, b, w, h, bay, r=0.045, mat="truss_steel"):
    """Dreiecks-Fachwerk von a nach b, Obergurt oben."""
    d = v_sub(b, a)
    L = math.sqrt(v_dot(d, d))
    u = v_norm(d)
    s = v_norm(v_cross(u, (0, 1, 0)))
    n = max(1, int(round(L / bay)))
    def c1(t): return v_add(v_add(a, v_mul(d, t)), v_mul(s, -w / 2))
    def c2(t): return v_add(v_add(a, v_mul(d, t)), v_mul(s, w / 2))
    def c3(t): return v_add(v_add(a, v_mul(d, t)), (0, h, 0))
    mb.beam(c1(0), c1(1), r, mat)
    mb.beam(c2(0), c2(1), r, mat)
    mb.beam(c3(0), c3(1), r, mat)
    for i in range(n):
        t0, t1, tm = i / n, (i + 1) / n, (i + 0.5) / n
        mb.beam(c1(t0), c3(tm), r * 0.6, mat)
        mb.beam(c3(tm), c1(t1), r * 0.6, mat)
        mb.beam(c2(t0), c3(tm), r * 0.6, mat)
        mb.beam(c3(tm), c2(t1), r * 0.6, mat)
        mb.beam(c1(t0), c2(t0), r * 0.6, mat)


trusses = MB("trusses")
lamps = MB("lamps")


def lamp(p, target):
    d = v_norm(v_sub(target, p))
    a = v_norm(v_cross(d, (0.3, 0.1, 0.9)))
    b = v_cross(d, a)
    n = 8
    r = 0.28
    L = 0.42
    back = v_sub(p, v_mul(d, L))
    ring = [v_add(v_mul(a, r * math.cos(i / n * 2 * math.pi)), v_mul(b, r * math.sin(i / n * 2 * math.pi))) for i in range(n)]
    for i in range(n):
        o1, o2 = ring[i], ring[(i + 1) % n]
        lamps.quad(v_add(p, o1), v_add(p, o2), v_add(back, v_mul(o2, 0.75)), v_add(back, v_mul(o1, 0.75)), "lamp_housing", v_add(o1, o2))
        lamps.face((p, v_add(p, o1), v_add(p, o2)), ((.5, .5), (0, 0), (1, 0)), "lamp_emission", d)
        lamps.face((back, v_add(back, v_mul(o1, .75)), v_add(back, v_mul(o2, .75))), ((.5, .5), (0, 0), (1, 0)), "lamp_housing", v_mul(d, -1))


YT = 14.3
hang_y = lambda x, z: 19.0
# Hauptrahmen über dem Feld und zwei Tribünen-Traversen
frame = [((-24, YT, -7.5), (24, YT, -7.5)), ((-24, YT, 7.5), (24, YT, 7.5)),
         ((-24, YT, -7.5), (-24, YT, 7.5)), ((24, YT, -7.5), (24, YT, 7.5)),
         ((-30, YT + 0.6, -19), (30, YT + 0.6, -19)), ((-30, YT + 0.6, 19), (30, YT + 0.6, 19)),
         ((-33, YT + 0.6, -14), (-33, YT + 0.6, 14)), ((33, YT + 0.6, -14), (33, YT + 0.6, 14))]
for a, b in frame:
    truss(trusses, a, b, 0.7, 0.7, 2.0)
    L = math.dist(a, b)
    for k in range(int(L // 10) + 1):
        t = (k + 0.5) / (int(L // 10) + 1)
        p = v_add(a, v_mul(v_sub(b, a), t))
        trusses.beam((p[0], p[1] + 0.7, p[2]), (p[0], 19.0, p[2]), 0.02, "truss_steel", 3)

for i in range(11):
    x = -20 + i * 4
    for sz in (-1, 1):
        lamp((x, YT - 0.15, sz * 7.5), (x * 0.75, 0, sz * 3.2))
for i in range(4):
    z = -6 + i * 4
    for sx in (-1, 1):
        lamp((sx * 24, YT - 0.15, z), (sx * 17, 0, z * 0.7))
for i in range(7):
    x = -24 + i * 8
    for sz in (-1, 1):
        lamp((x, YT + 0.45, sz * 19), (x * 0.9, 3, sz * 19.5))
for i in range(3):
    z = -8 + i * 8
    for sx in (-1, 1):
        lamp((sx * 33, YT + 0.45, z), (sx * 31, 3, z))
# Dachbinder quer über die Halle
for i in range(9):
    x = -32 + i * 8
    span = (ZW - abs(x) * 0.0) * 0.95
    truss(trusses, (x, 17.2, -span), (x, 17.2, span), 0.5, 1.0, 3.0, r=0.05)
lamps.build(MATS, merge=False)
trusses.build(MATS, merge=False)

# ------------------------------------------------------------------ Videowürfel
vc = MB("videocube")
Y_B, Y_T = 10.0, 13.6
W_B, W_T = 2.75, 3.25     # halbe Breiten unten/oben, leicht nach unten geneigt
SC = 0.12                 # Rahmen um die Bildflächen
sq = lambda w, y: [(-w, y, -w), (w, y, -w), (w, y, w), (-w, y, w)]
ring_b, ring_t = sq(W_B, Y_B), sq(W_T, Y_T)
faces_dir = [(0, 0, -1), (1, 0, 0), (0, 0, 1), (-1, 0, 0)]
for k in range(4):
    j = (k + 1) % 4
    a, b, c, d = ring_b[k], ring_b[j], ring_t[j], ring_t[k]
    n = faces_dir[k]
    vc.quad(a, b, c, d, "cube_housing", n)
    # Bild nach innen versetzt um den Rahmen, 2 cm vor der Hülle
    def inset(p, su, sv):
        q0 = v_add(a, v_mul(v_sub(b, a), su))
        q1 = v_add(d, v_mul(v_sub(c, d), su))
        q = v_add(q0, v_mul(v_sub(q1, q0), sv))
        return v_add(q, v_mul(n, 0.02))
    m = 0.03
    pts = [inset(None, m, 0.04), inset(None, 1 - m, 0.04), inset(None, 1 - m, 0.96), inset(None, m, 0.96)]
    # von außen betrachtet: links oben = (u0, v0); Umlauf läuft außen gesehen nach rechts
    vc.quad(pts[0], pts[1], pts[2], pts[3], "cube_screen", n, ((1, 1), (0, 1), (0, 0), (1, 0)))
    # LED-Ringe
    lr0 = (a[0] + n[0] * 0.03, Y_B + 0.02, a[2] + n[2] * 0.03)
vc.quad(*ring_t, "cube_housing", (0, 1, 0))
vc.quad(*sq(W_B * 0.86, Y_B - 0.3), "cube_housing", (0, -1, 0))
for k in range(4):
    j = (k + 1) % 4
    vc.quad(ring_b[k], ring_b[j], sq(W_B * 0.86, Y_B - 0.3)[j], sq(W_B * 0.86, Y_B - 0.3)[k], "cube_led", (faces_dir[k][0], -1, faces_dir[k][2]))
    t0, t1 = sq(W_T + 0.14, Y_T + 0.22), sq(W_T, Y_T)
    vc.quad(t1[k], t1[j], t0[j], t0[k], "cube_led", (faces_dir[k][0], 1, faces_dir[k][2]))
vc.quad(*sq(W_T + 0.14, Y_T + 0.22), "cube_housing", (0, 1, 0))
for x, z in ((-2.6, -2.6), (2.6, -2.6), (2.6, 2.6), (-2.6, 2.6)):
    vc.beam((x, Y_T + 0.2, z), (x * 0.4, 19.2, z * 0.4), 0.025, "truss_steel", 4)
vc.build(MATS, merge=False)

# ------------------------------------------------------------------ Bänke und Nebenflächen
# Gebaut auf z+, danach gespiegelt: Sie liegen wie im Fernsehen gegenüber der Hauptkamera.
bn = MB("benches")
for sx in (-1, 1):
    x0, x1 = sorted((sx * 3.7, sx * 14.3))
    bn.box((x0, 0.0, 10.2), (x1, 0.012, 13.3), "bench_mat", 3.0, faces="Y")
    # Sitzbank in zwei Teilen
    for a, b in ((x0 + 0.4, x0 + 5.1), (x0 + 5.5, x1 - 0.4)):
        z0, z1 = 12.15, 12.55
        bn.box((a, 0.43, z0), (b, 0.47, z1), "bench_wood", 1.0)
        bn.box((a, 0.62, z1), (b, 0.95, z1 + 0.04), "bench_wood", 1.0, faces="zZY")
        for x in (a + 0.2, (a + b) / 2, b - 0.2):
            bn.box((x - 0.025, 0.012, z0 + 0.05), (x + 0.025, 0.43, z0 + 0.1), "bench_frame", 1.0, faces="xXzZ")
            bn.box((x - 0.025, 0.012, z1 - 0.05), (x + 0.025, 0.95, z1), "bench_frame", 1.0, faces="xXzZ")
    # Getränkekisten und Schlägerständer
    for k, x in enumerate((x0 + 0.6, x1 - 1.0)):
        bn.box((x, 0.012, 11.1), (x + 0.42, 0.3, 11.42), "crate_plastic", 0.5)
        bn.box((x, 0.3, 11.1), (x + 0.42, 0.33, 11.42), "bench_frame", 0.5, faces="Y")
    rx = x0 + 2.0
    bn.box((rx, 0.012, 13.0), (rx + 1.6, 0.05, 13.25), "bench_frame", 1.0, faces="YzZ")
    for k in range(9):
        x = rx + 0.1 + k * 0.18
        bn.beam((x, 0.05, 13.12), (x + 0.02, 1.0, 13.26), 0.012, "chair_black", 3)
bn.mirror_z()
bn.build(MATS)

# ------------------------------------------------------------------ Zeitnehmer-Tisch (Mitte)
tk = MB("timekeeper")
TX, Z0, Z1, TH = 2.6, 10.55, 11.35, 0.78
tk.box((-TX, TH - 0.04, Z0), (TX, TH, Z1), "table_wood", 1.0)
for x in (-TX + 0.1, TX - 0.14):
    tk.box((x, 0, Z0 + 0.1), (x + 0.04, TH - 0.04, Z1 - 0.1), "bench_frame", 1.0, faces="xXzZ")
for x in (-1.5, 0.0, 1.5):
    # Stuhl hinter dem Tisch
    tk.box((x - 0.23, 0.44, 11.5), (x + 0.23, 0.5, 11.92), "chair_black", 1.0)
    tk.box((x - 0.23, 0.5, 11.9), (x + 0.23, 0.98, 11.96), "chair_black", 1.0)
    tk.box((x - 0.03, 0, 11.68), (x + 0.03, 0.44, 11.74), "bench_frame", 1.0, faces="xXzZ")
    # Monitor auf dem Tisch
    tk.box((x - 0.26, TH + 0.08, 11.0), (x + 0.26, TH + 0.4, 11.03), "chair_black", 1.0)
    tk.box((x - 0.24, TH + 0.1, 11.031), (x + 0.24, TH + 0.38, 11.033), "monitor_screen", 1.0, faces="Z")
    tk.box((x - 0.03, TH, 11.0), (x + 0.03, TH + 0.08, 11.04), "bench_frame", 1.0, faces="xXzZ")
# Strafbänke links und rechts des Tisches
for sx in (-1, 1):
    x0, x1 = sorted((sx * 2.75, sx * 3.55))
    tk.box((x0, 0.0, 10.55), (x1, 0.45, 11.0), "chair_black", 1.0, faces="xXYzZ")
tk.mirror_z()
# Front zum Feld: Liga-Tafel aus dem Bandenatlas, nach dem Spiegeln gesetzt, damit die Schrift lesbar bleibt.
u0, u1, v0, v1 = panel_uv(10)
tk.quad((-TX, 0.04, -Z0 + 0.01), (TX, 0.04, -Z0 + 0.01), (TX, TH, -Z0 + 0.01), (-TX, TH, -Z0 + 0.01), "table_front", (0, 0, 1),
        ((u0 + (u1 - u0) * 0.08, v1), (u1 - (u1 - u0) * 0.08, v1), (u1 - (u1 - u0) * 0.08, v0), (u0 + (u1 - u0) * 0.08, v0)))
tk.build(MATS)

# ------------------------------------------------------------------ Banner an beiden Längswänden
bnr = MB("banners")
ORDER = [0, 1, 2, 3, 4, 5, 6, 7]
for sz in (-1, 1):
    for i in range(8):
        x = -15.75 + i * 4.5
        idx = ORDER[i] if sz > 0 else ORDER[(i + 4) % 8]
        z = sz * (ZW - 0.12)
        w, y0, y1 = 1.25, 8.9, 15.8
        u0, u1 = (idx + 0.004) / 8, (idx + 0.996) / 8
        xa, xb = (x - w, x + w) if sz < 0 else (x + w, x - w)
        bnr.quad((xa, y0, z), (xb, y0, z), (xb, y1, z), (xa, y1, z), "banner_cloth", (0, 0, -sz), ((u0, 1), (u1, 1), (u1, 0), (u0, 0)))
bnr.build(MATS, merge=False)

# ------------------------------------------------------------------ Export
os.makedirs(MODELS, exist_ok=True)
os.makedirs(DATA, exist_ok=True)
with open(os.path.join(DATA, "seats.json"), "w") as f:
    json.dump(seats, f, separators=(",", ":"))
for mb in (floor, boards, surround, stands, ribbon, walls, roof, trusses, lamps, vc, bn, tk, bnr):
    print(f"NODE {mb.name}: {mb.tris()} tris")
print("TOTAL TRIS", sum(mb.tris() for mb in (floor, boards, surround, stands, ribbon, walls, roof, trusses, lamps, vc, bn, tk, bnr)))
print("SEATS", len(seats), "YTOP", YTOP, "WALL", HW, ZW)
export(os.path.join(MODELS, "arena.glb"))
bpy.ops.wm.quit_blender()
