"""Baut die Hallen aus hall_specs.py: assets/models/halls/<id>.glb und assets/data/halls/<id>_seats.json.
Die GLB enthalten nur Geometrie und Materialnamen; Texturen und Tönung setzt src/game/hall_mats.gd zur Laufzeit.
Aufruf: ~/.cache/brise-test/build.sh blender -b --factory-startup -t 5 -P tools/arena/build_hall.py -- [id ...]"""
import json, math, os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from blib import *
import hall_specs as HS

CS = 12          # Segmente je Ecke
HOOP_Y = 3.0
GAL_Y, GAL_D = 3.3, 4.0
BZ, SIT_H = HS.BENCH_Z, HS.SIT_H


class AutoMats(dict):
    """Materialien entstehen beim ersten Gebrauch; Aussehen kommt aus halls.json."""
    def __missing__(self, k):
        m = material(k)
        self[k] = m
        return m


def swap_xz(mb):
    """Tauscht x und z: Macht aus einem Block an der Längsseite einen Block an der Stirnseite."""
    mb.verts = [(p[2], p[1], p[0]) for p in mb.verts]
    for i, f in enumerate(mb.faces):
        mb.faces[i] = tuple(reversed(f))
        mb.uvs[i] = list(reversed(mb.uvs[i]))
        mb.uv2s[i] = list(reversed(mb.uv2s[i]))


def rr(hx, hz, r, cs=CS):
    """Geschlossene abgerundete Rechteck-Kontur: Stationen (x, z, nx, nz)."""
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


def strip(mb, A, B, mat, hint):
    n = len(A)
    S = lengths(A)
    for i in range(n):
        j = (i + 1) % n
        mb.quad(A[i], A[j], B[j], B[i], mat, hint(i) if callable(hint) else hint, ((S[i], 0), (S[i + 1], 0), (S[i + 1], 1), (S[i], 1)))


def planar_strip(mb, A, B, mat, hint, scale):
    n = len(A)
    for i in range(n):
        j = (i + 1) % n
        ps = (A[i], A[j], B[j], B[i])
        mb.quad(*ps, mat, hint, [(p[0] / scale, p[2] / scale) for p in ps])


# ------------------------------------------------------------------ Bande, in jeder Halle gleich
AW, AH, PW, PH = 4096, 2048, 2048, 300
PANEL_SEQ = [0, 10, 1, 2, 3, 4, 5, 11, 6, 7, 8, 9]
PLAIN = (8 / AW, 1.0 - 8 / AW, 1810 / AH, 2040 / AH)
PROF = [(0.0, 0.0), (0.0, 0.48), (0.008, 0.5), (0.024, 0.5), (0.032, 0.48), (0.032, 0.0)]   # (nach außen, y)


def panel_uv(idx, inset=2):
    c, r = idx % 2, idx // 2
    return (c * PW + inset) / AW, (c * PW + PW - inset) / AW, (r * PH) / AH, (r * PH + PH) / AH


def seg_board(boards, p, q, np_, nq, uvr, s0, s1):
    def P(s, k):
        o, n = (p, np_) if s == 0 else (q, nq)
        d, y = PROF[k]
        return (o[0] - n[0] * d, y, o[1] - n[1] * d)
    u0, u1, v0, v1 = uvr
    u_a = u0 + (u1 - u0) * s0
    u_b = u0 + (u1 - u0) * s1
    hint = (np_[0] + nq[0], 0, np_[1] + nq[1])
    boards.quad(P(0, 0), P(1, 0), P(1, 1), P(0, 1), "board_plastic", hint,
                ((u_a, v1), (u_b, v1), (u_b, v0 + (v1 - v0) * 0.06), (u_a, v0 + (v1 - v0) * 0.06)))
    pu0, pu1, pv0, pv1 = PLAIN
    for k, h in ((1, (hint[0], 1, hint[2])), (2, (0, 1, 0)), (3, (-hint[0], 1, -hint[2])), (4, (-hint[0], 0, -hint[2]))):
        vv0 = pv0 + (pv1 - pv0) * (PROF[k][1] / 0.5) * 0.8
        vv1 = pv0 + (pv1 - pv0) * (PROF[k + 1][1] / 0.5) * 0.8
        uu0 = pu0 + (pu1 - pu0) * s0 * 0.25
        uu1 = pu0 + (pu1 - pu0) * s1 * 0.25
        boards.quad(P(0, k), P(1, k), P(1, k + 1), P(0, k + 1), "board_plastic", h, ((uu0, vv0), (uu1, vv0), (uu1, vv1), (uu0, vv1)))


def brace(boards, o, n):
    t = (-n[1], n[0])
    w = 0.02
    b = (o[0] - n[0] * 0.032, o[1] - n[1] * 0.032)
    pts = [(b[0] + t[0] * sw, y, b[1] + t[1] * sw) for sw, y in ((-w, 0.0), (-w, 0.3), (w, 0.3), (w, 0.0))]
    f1, f2 = [(pts[0][0] - n[0] * 0.28, 0.0, pts[0][2] - n[1] * 0.28), (pts[3][0] - n[0] * 0.28, 0.0, pts[3][2] - n[1] * 0.28)]
    boards.quad(pts[0], pts[1], pts[2], pts[3], "board_foot", (-n[0], 0, -n[1]))
    boards.quad(pts[1], f1, f2, pts[2], "board_foot", (-n[0], 1, -n[1]))
    boards.face((pts[0], f1, pts[1]), ((0, 0), (1, 0), (1, 1)), "board_foot", (-t[0], 0, -t[1]))
    boards.face((pts[3], pts[2], f2), ((0, 0), (1, 0), (1, 1)), "board_foot", (t[0], 0, t[1]))


def build_boards():
    boards = MB("boards")
    seq = 0
    ARC = 12
    sides = [((-17, -10), (17, -10), 10, (0, 1)), ((20, -7), (20, 7), 4, (-1, 0)),
             ((17, 10), (-17, 10), 10, (0, -1)), ((-20, 7), (-20, -7), 4, (1, 0))]
    corners = [((17, -7), -90), ((17, 7), 0), ((-17, 7), 90), ((-17, -7), 180)]
    for (a, b, cnt, n), (cc, a0) in zip(sides, corners):
        for i in range(cnt):
            p = (a[0] + (b[0] - a[0]) * i / cnt, a[1] + (b[1] - a[1]) * i / cnt)
            q = (a[0] + (b[0] - a[0]) * (i + 1) / cnt, a[1] + (b[1] - a[1]) * (i + 1) / cnt)
            seg_board(boards, p, q, n, n, panel_uv(PANEL_SEQ[seq % len(PANEL_SEQ)]), 0, 1)
            seq += 1
            brace(boards, p, n)
        for i in range(ARC):
            t0, t1 = math.radians(a0 + 90 * i / ARC), math.radians(a0 + 90 * (i + 1) / ARC)
            p = (cc[0] + 3 * math.cos(t0), cc[1] + 3 * math.sin(t0))
            q = (cc[0] + 3 * math.cos(t1), cc[1] + 3 * math.sin(t1))
            seg_board(boards, p, q, (-math.cos(t0), -math.sin(t0)), (-math.cos(t1), -math.sin(t1)), PLAIN, i / ARC, (i + 1) / ARC)
            if i % 4 == 2:
                brace(boards, p, (-math.cos(t0), -math.sin(t0)))
    return boards


# ------------------------------------------------------------------ Handtücher: dicker, weicher Stoff statt flacher Flächen
def _grid(mb, pts, mat, cols, wrap=False):
    """Viereckgitter aus Punktreihen (u läuft in Reihe, v über Reihen)."""
    rows = len(pts) // cols
    for r in range(rows - 1):
        for c in range(cols - (0 if wrap else 1)):
            d = (c + 1) % cols
            a, b, e, f = pts[r * cols + c], pts[r * cols + d], pts[(r + 1) * cols + d], pts[(r + 1) * cols + c]
            uv = ((c / cols * 1.4, r / rows * 1.4), ((c + 1) / cols * 1.4, r / rows * 1.4), ((c + 1) / cols * 1.4, (r + 1) / rows * 1.4), (c / cols * 1.4, (r + 1) / rows * 1.4))
            mb.quad(a, b, e, f, mat, None, uv)


def towel_folded(mb, cx, y0, cz, yaw, mat, rnd, layers=3, w=0.2, d=0.15, t=0.042):
    """Gefalteter Stapel: Jede Lage ist ein Wulst mit runder Faltkante, leicht gegeneinander versetzt."""
    c, s = math.cos(yaw), math.sin(yaw)
    for k in range(layers):
        ox, oz, a = rnd.uniform(-0.012, 0.012), rnd.uniform(-0.012, 0.012), rnd.uniform(-0.05, 0.05)
        ca, sa = math.cos(a), math.sin(a)
        rings = []
        N = 12
        for ix in range(9):
            lx = -w + 2 * w * ix / 8
            # Enden fallen weich ab, die Lage hängt in der Mitte etwas durch
            e = 1 - (abs(lx) / w) ** 6
            sag = 0.006 * math.cos(lx * 8 + k) + 0.004 * math.sin(lx * 19 + k * 2)
            for j in range(N):
                u = j / N * 2 * math.pi
                lz = d * math.copysign(abs(math.cos(u)) ** 0.42, math.cos(u))
                ly = t * 0.5 * (0.35 + 0.65 * e) * math.copysign(abs(math.sin(u)) ** 0.6, math.sin(u)) + t * 0.5 + sag * (lz / d + 1) * 0.5
                wob = 0.006 * math.sin(lz * 30 + lx * 11 + k)
                px, pz = lx * ca - lz * sa + ox, lx * sa + lz * ca + oz + wob
                rings.append((cx + px * c - pz * s, y0 + k * t * 0.92 + ly, cz + px * s + pz * c))
        _grid(mb, rings, mat, N, wrap=True)
        # Stirnseiten schließen
        for r0 in (0, 8):
            mid = (sum(p[0] for p in rings[r0 * N:(r0 + 1) * N]) / N, sum(p[1] for p in rings[r0 * N:(r0 + 1) * N]) / N, sum(p[2] for p in rings[r0 * N:(r0 + 1) * N]) / N)
            for j in range(N):
                mb.face((mid, rings[r0 * N + j], rings[r0 * N + (j + 1) % N]), ((0.5, 0.5), (0, 0), (1, 0)), mat, None)


def towel_draped(mb, cx, cz, yaw, mat, rnd, w=0.21, lf=0.34, lb=0.26, seat=SIT_H):
    """Über die Bank gelegt: hängt vorn und hinten, schlägt Wellen, die Unterkante läuft schief."""
    c, s = math.cos(yaw), math.sin(yaw)
    path = []          # (lz, y) entlang des Tuchs, von vorn nach hinten
    H = 0.145
    n_front, n_top, n_back = 7, 4, 6
    for i in range(n_front):
        t = i / (n_front - 1)
        path.append((-H - 0.012 - 0.03 * (1 - t) ** 2, seat - lf * (1 - t) + 0.008))
    for i in range(1, n_top + 1):
        t = i / (n_top + 1)
        path.append((-H + 2 * H * t, seat + 0.012 + 0.004 * math.sin(t * 3.14)))
    for i in range(n_back):
        t = i / (n_back - 1)
        path.append((H + 0.012 + 0.03 * t ** 2, seat - lb * t + 0.008))
    cols = 9
    pts = []
    ph = rnd.uniform(0, 6.28)
    skew = rnd.uniform(-0.05, 0.05)
    for i, (lz, y) in enumerate(path):
        hang = abs(i - len(path) * 0.5) / (len(path) * 0.5)
        for j in range(cols):
            u = j / (cols - 1) * 2 - 1
            lx = u * w * (1 + 0.04 * hang * math.sin(ph + i))
            fold = 0.014 * hang * math.sin(u * 7 + ph + i * 0.5) + 0.006 * hang * math.sin(u * 13 + ph)
            yy = y + (skew * u * 0.5 if i < 2 or i >= len(path) - 2 else 0.0)
            nz = lz + (fold if abs(lz) > H else 0.0) * math.copysign(1, lz)
            pts.append((cx + lx * c - nz * s, yy, cz + lx * s + nz * c))
    _grid(mb, pts, mat, cols)


def towel_pile(mb, cx, cz, mat, rnd, r=0.27):
    """Hingeworfen: ein weicher Haufen mit welligem Rand."""
    a0 = rnd.uniform(0, 6.28)
    N, M = 18, 7
    pts = []
    for i in range(M):
        t = i / (M - 1)
        for j in range(N):
            a = j / N * 6.283
            edge = 1 + 0.22 * math.sin(a * 3 + a0) + 0.1 * math.sin(a * 5 + a0 * 2)
            rad = r * edge * t * (0.72 if math.sin(a + a0) > 0 else 1.0)
            h = 0.075 * (1 - t ** 2) * (1 + 0.5 * math.sin(a * 4 + t * 9 + a0)) + 0.012 * math.sin(a * 7 + t * 11) * (1 - t)
            pts.append((cx + rad * math.cos(a), max(0.006, h + 0.006), cz + rad * math.sin(a)))
    _grid(mb, pts, mat, N, wrap=True)


# ------------------------------------------------------------------ Eine Halle
class Hall:
    def __init__(self, id_):
        self.id = id_
        self.H = HS.spec(id_)
        h = self.H
        self.hx, self.zf, self.zn, self.yc = h["hx"], h["zf"], h["zn"], h["ceil"]
        self.eave = h.get("eave", self.yc)
        self.MATS = AutoMats()
        self.seats = []
        self.all = []
        # Galerie vergrößert den Raum nach hinten
        self.gal = next((c for c in h["crowd"] if c["kind"] == "galerie"), None)
        self.z0, self.z1 = self.zf, self.zn
        if self.gal:
            if self.gal["side"] > 0:
                self.z1 = self.zn + GAL_D
            else:
                self.z0 = self.zf - GAL_D

    def done(self, mb, **kw):
        mb.build(self.MATS, **kw)
        self.all.append(mb)

    # ---- Wände
    def P(self, side, t, y, d=0.0):
        return {"f": (t, y, self.zf + d), "n": (t, y, self.zn - d), "l": (-self.hx + d, y, t), "r": (self.hx - d, y, t)}[side]

    @staticmethod
    def N(side):
        return {"f": (0, 0, 1), "n": (0, 0, -1), "l": (1, 0, 0), "r": (-1, 0, 0)}[side]

    @staticmethod
    def right(side):
        return {"f": 1, "n": -1, "l": -1, "r": 1}[side]

    def panel(self, mb, side, t0, t1, y0, y1, d, mat, uv=((0, 1), (1, 1), (1, 0), (0, 0))):
        """Rechteck an der Wand, von innen gesehen läuft u nach rechts."""
        a, b = (t0, t1) if self.right(side) > 0 else (t1, t0)
        mb.quad(self.P(side, a, y0, d), self.P(side, b, y0, d), self.P(side, b, y1, d), self.P(side, a, y1, d), mat, self.N(side), uv)

    def band(self, mb, side, t0, t1, y0, y1, mat, tile, d=0.0):
        L = abs(t1 - t0)
        self.panel(mb, side, t0, t1, y0, y1, d, mat, ((0, y1 / tile), (L / tile, y1 / tile), (L / tile, y0 / tile), (0, y0 / tile)))

    def roof_y(self, z):
        h = self.H
        zc, hz = (self.z0 + self.z1) / 2, (self.z1 - self.z0) / 2
        if h["roof"] == "sattel":
            return self.eave + (self.yc - self.eave) * (1 - abs(z - zc) / hz)
        if h["roof"] == "tonne":
            s = self.yc - self.eave
            R = (hz * hz + s * s) / (2 * s)
            return self.yc - R + math.sqrt(max(R * R - (z - zc) ** 2, 0.0))
        return self.yc

    def walls(self):
        h = self.H
        walls = MB("walls")
        bands = h["walls"]
        lastm, lastt = bands[-1][2], bands[-1][3]
        hx, zf, zn = self.hx, self.zf, self.zn
        top = self.eave
        gs = self.gal["side"] if self.gal else 0
        for side, a, b in (("f", -hx, hx), ("n", -hx, hx), ("l", zf, zn), ("r", zf, zn)):
            under = (side == "n" and gs > 0) or (side == "f" and gs < 0)
            if under:
                self.band(walls, side, a, b, 0, GAL_Y, bands[0][2], bands[0][3])
                continue
            for y0, y1, m, t in bands:
                if y0 < top:
                    self.band(walls, side, a, b, y0, min(y1, top), m, t)
        # Rückwand und Seiten der Galerie
        if gs:
            zb = self.z1 if gs > 0 else self.z0
            n = (0, 0, -gs)
            p = [(-hx, GAL_Y, zb), (hx, GAL_Y, zb), (hx, top, zb), (-hx, top, zb)]
            L, tt = 2 * hx, lastt
            walls.quad(*p, lastm, n, ((0, top / tt), (L / tt, top / tt), (L / tt, GAL_Y / tt), (0, GAL_Y / tt)))
            za, zb2 = sorted((zn if gs > 0 else zf, zb))
            for side in "lr":
                self.band(walls, side, za, zb2, GAL_Y, top, lastm, lastt)
        # Giebel über der Traufe
        if h["roof"] in ("sattel", "tonne"):
            n = 20
            for side in "lr":
                x = -hx if side == "l" else hx
                nx = 1 if side == "l" else -1
                for i in range(n):
                    a, b = self.z0 + (self.z1 - self.z0) * i / n, self.z0 + (self.z1 - self.z0) * (i + 1) / n
                    ya, yb = self.roof_y(a), self.roof_y(b)
                    walls.quad((x, top, a), (x, top, b), (x, yb, b), (x, ya, a), lastm, (nx, 0, 0),
                               ((a / lastt, top / lastt), (b / lastt, top / lastt), (b / lastt, yb / lastt), (a / lastt, ya / lastt)))
        for t, side in h.get("doors", []):
            self.door(walls, side, t)
        if h.get("niches"):
            for i in range(13):
                x = -22.0 + i * 3.667
                self.panel(walls, "f", x - 1.2, x + 1.2, 3.42, 3.78, 0.01, "wall_niche")
        for w in h.get("windows", []):
            self.window(walls, w)
        for side in h.get("slats", []):
            self.slats(walls, side)
        for side, a, b in h.get("wall_bars", []):
            self.wall_bars(walls, side, a, b)
        self.done(walls, merge=False)

    def door(self, mb, side, t, w=1.1):
        self.panel(mb, side, t - w - 0.08, t + w + 0.08, 0, 2.32, 0.02, "door_frame")
        self.panel(mb, side, t - w, t - 0.02, 0, 2.24, 0.04, "door_leaf")
        self.panel(mb, side, t + 0.02, t + w, 0, 2.24, 0.04, "door_leaf")
        for a, b in ((t - 0.2, t - 0.06), (t + 0.06, t + 0.2)):
            self.panel(mb, side, a, b, 1.02, 1.06, 0.07, "rail_steel")

    def window(self, mb, w):
        side, n, x0, x1, y0, y1, gap = w["side"], w["n"], w["x0"], w["x1"], w["y0"], w["y1"], w["gap"]
        bars = w.get("bars", 0)
        wd = (x1 - x0 - gap * (n - 1)) / n
        sun = self.H.get("sun")
        patch = MB("sun")
        for i in range(n):
            a = x0 + i * (wd + gap)
            b = a + wd
            self.panel(mb, side, a, b, y0, y1, 0.02, "window_glass")
            F = 0.07
            for p, q, r, s in ((a - F, b + F, y0 - F, y0), (a - F, b + F, y1, y1 + F), (a - F, a, y0, y1), (b, b + F, y0, y1)):
                self.panel(mb, side, p, q, r, s, 0.07, "window_frame")
            # Laibung: Der Rahmen steht vor, das Glas liegt dahinter
            for k in range(1, bars + 1):
                t = a + (b - a) * k / (bars + 1)
                self.panel(mb, side, t - 0.025, t + 0.025, y0, y1, 0.05, "window_frame")
            ym = (y0 + y1) / 2
            self.panel(mb, side, a, b, ym - 0.025, ym + 0.025, 0.05, "window_frame")
            if sun and not w.get("no_sun"):
                panes = [(a + (b - a) * k / (bars + 1) + 0.05, a + (b - a) * (k + 1) / (bars + 1) - 0.05) for k in range(bars + 1)]
                for p, q in panes:
                    self.sun_patch(patch, side, p, q, y0, ym - 0.05, sun)
                    self.sun_patch(patch, side, p, q, ym + 0.05, y1, sun)
        if patch.faces:
            self.done(patch, merge=False)

    def sun_patch(self, mb, side, a, b, y0, y1, sun):
        sx, sz = sun[0] / -sun[1], sun[2] / -sun[1]
        pts = []
        for t, y in ((a, y0), (b, y0), (b, y1), (a, y1)):
            p = self.P(side, t, y)
            x = max(-self.hx, min(self.hx, p[0] + sx * y))
            z = max(self.zf, min(self.zn, p[2] + sz * y))
            pts.append((x, 0.014, z))
        mb.quad(*pts, "sun_patch", (0, 1, 0))

    def slats(self, mb, side):
        """Senkrechte Holzlamellen als Wandverkleidung."""
        a, b = (-self.hx, self.hx) if side in "fn" else (self.zf, self.zn)
        t = a + 0.15
        while t < b - 0.1:
            self.panel(mb, side, t, t + 0.09, 2.4, self.yc, 0.1, "wall_trim", ((0, 3), (0.2, 3), (0.2, 0), (0, 0)))
            self.panel(mb, side, t, t + 0.09, 0, 2.4, 0.03, "wall_trim", ((0, 1), (0.2, 1), (0.2, 0), (0, 0)))
            t += 0.3

    def wall_bars(self, mb, side, a, b):
        """Sprossenwand: je Feld zwei Holme und zwölf runde Sprossen."""
        t = a
        while t < b - 0.5:
            for x in (t + 0.03, t + 0.87):
                self.panel(mb, side, x - 0.03, x + 0.03, 0, 2.45, 0.16, "wall_bars")
            for k in range(12):
                y = 0.2 + k * 0.19
                mb.beam(self.P(side, t + 0.03, y, 0.14), self.P(side, t + 0.87, y, 0.14), 0.016, "wall_bars", 5)
            t += 0.95

    # ---- Decke und Licht
    def lamps(self, roof):
        h = self.H
        y = h.get("lamp_y")
        for x, z, lx, lz in h["lamps"]:
            if h["roof"] == "arena":
                continue
            if y is not None:
                # Hängende Leuchte mit Pendel
                roof.quad((x - lx, y, z - lz), (x + lx, y, z - lz), (x + lx, y, z + lz), (x - lx, y, z + lz), "lamp_emission", (0, -1, 0))
                roof.box((x - lx - 0.03, y + 0.002, z - lz - 0.03), (x + lx + 0.03, y + 0.09, z + lz + 0.03), "lamp_housing", 1.0, faces="xXzZY")
                roof.beam((x, y + 0.09, z), (x, self.roof_y(z), z), 0.012, "truss_steel", 4)
            else:
                ya, yb = self.roof_y(z - lz) - 0.03, self.roof_y(z + lz) - 0.03
                roof.quad((x - lx, ya, z - lz), (x + lx, ya, z - lz), (x + lx, yb, z + lz), (x - lx, yb, z + lz), "lamp_emission", (0, -1, 0))

    def roof(self):
        h = self.H
        roof = MB("roof")
        hx, z0, z1, yc, eave = self.hx, self.z0, self.z1, self.yc, self.eave
        kind = h["roof"]
        if kind in ("flach", "lamellen", "binder"):
            roof.quad((-hx, yc, z0), (hx, yc, z0), (hx, yc, z1), (-hx, yc, z1), "roof_sheet", (0, -1, 0),
                      ((0, 0), (2 * hx / 6, 0), (2 * hx / 6, (z1 - z0) / 6), (0, (z1 - z0) / 6)))
        if kind == "flach":
            n = int(hx // 7)
            for i in range(-n, n + 1):
                roof.box((i * 7 - 0.12, yc - 0.45, z0), (i * 7 + 0.12, yc, z1), "truss_steel", 2.0, faces="xXy")
        elif kind == "lamellen":
            # Holzlamellen quer unter der dunklen Decke, das Licht hängt dazwischen
            x = -hx + 0.6
            while x < hx:
                roof.box((x - 0.03, yc - 0.75, z0), (x + 0.03, yc, z1), "wall_trim", 2.0, faces="xXy")
                x += 1.2
        elif kind == "binder":
            x = -hx + 5.0
            while x < hx - 1:
                self.truss(roof, (x, yc - 1.3, z0), (x, yc - 1.3, z1), 0.35, 1.15, 2.2, r=0.05)
                x += 7.6
        elif kind in ("sattel", "tonne"):
            n = 2 if kind == "sattel" else 22
            zs = [z0 + (z1 - z0) * i / n for i in range(n + 1)]
            mat, tile = ("wood_ceiling", 1.6) if kind == "sattel" else ("roof_sheet", 6.0)
            L = 2 * hx / tile
            s = 0.0
            for a, b in zip(zs, zs[1:]):
                ya, yb = self.roof_y(a), self.roof_y(b)
                ds = math.hypot(b - a, yb - ya) / tile
                roof.quad((-hx, ya, a), (hx, ya, a), (hx, yb, b), (-hx, yb, b), mat, (0, -1, 0), ((s, 0), (s, L), (s + ds, L), (s + ds, 0)))
                s += ds
        if kind == "sattel":
            xs = [-hx + 2.25 + i * 4.5 for i in range(int(2 * hx // 4.5))]
            zc = (z0 + z1) / 2
            for x in xs:
                roof.box((x - 0.14, eave - 0.32, z0), (x + 0.14, eave, z1), "wall_trim", 2.0, faces="xXyz")
                roof.box((x - 0.07, eave, zc - 0.07), (x + 0.07, self.yc - 0.1, zc + 0.07), "wall_trim", 2.0, faces="xXzZ")
                for s in (-1, 1):
                    n = 7
                    for i in range(n):
                        a = zc + s * (z1 - zc) * i / n
                        b = zc + s * (z1 - zc) * (i + 1) / n
                        roof.beam((x, self.roof_y(a) - 0.11, a), (x, self.roof_y(b) - 0.11, b), 0.1, "wall_trim", 4)
            for t in (-0.75, -0.5, -0.25, 0.25, 0.5, 0.75):
                z = zc + t * (z1 - zc)
                y = self.roof_y(z) - 0.09
                roof.box((-hx, y - 0.1, z - 0.07), (hx, y + 0.08, z + 0.07), "wall_trim", 3.0, faces="yzZ")
            roof.box((-hx, self.yc - 0.22, zc - 0.1), (hx, self.yc, zc + 0.1), "wall_trim", 3.0, faces="yzZ")
        if kind == "tonne":
            # Rippen und ein Lichtband im Scheitel
            x = -hx + 3.0
            while x < hx:
                n = 16
                for i in range(n):
                    a, b = z0 + (z1 - z0) * i / n, z0 + (z1 - z0) * (i + 1) / n
                    roof.beam((x, self.roof_y(a) - 0.12, a), (x, self.roof_y(b) - 0.12, b), 0.09, "truss_steel", 4)
                x += 6.2
            zc = (z0 + z1) / 2
            for k in range(4):
                a = -18 + k * 9.4
                roof.quad((a, self.roof_y(zc - 1.3) - 0.02, zc - 1.3), (a + 7.6, self.roof_y(zc - 1.3) - 0.02, zc - 1.3),
                          (a + 7.6, self.roof_y(zc + 1.3) - 0.02, zc + 1.3), (a, self.roof_y(zc + 1.3) - 0.02, zc + 1.3), "window_glass", (0, -1, 0))
        self.lamps(roof)
        self.done(roof, merge=False)

    def truss(self, mb, a, b, w, h, bay, r=0.045, mat="truss_steel"):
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

    # ---- Trennvorhänge
    def curtains(self):
        c = self.H.get("curtains")
        if not c:
            return
        mb = MB("curtains")
        x0 = c["x"]
        y1 = self.yc - 0.02
        for sx in (-1, 1):
            n = 96
            z = [self.zf + (self.zn - self.zf) * i / n for i in range(n + 1)]
            for i in range(n):
                a, b = z[i], z[i + 1]
                xa = sx * (x0 + 0.05 * math.sin(i * 1.57))
                xb = sx * (x0 + 0.05 * math.sin((i + 1) * 1.57))
                # Unten feste Prallplane, oben luftiger Stoff
                mb.quad((xa, 0, a), (xb, 0, b), (xb, 2.2, b), (xa, 2.2, a), "wall_b", (-sx, 0, 0), ((i / 8, 1), ((i + 1) / 8, 1), ((i + 1) / 8, 0), (i / 8, 0)))
                mb.quad((xa, 2.2, a), (xb, 2.2, b), (xb, y1, b), (xa, y1, a), "curtain", (-sx, 0, 0), ((i / 8, 2), ((i + 1) / 8, 2), ((i + 1) / 8, 0), (i / 8, 0)))
            mb.box((sx * x0 - 0.1, y1 - 0.2, self.zf), (sx * x0 + 0.1, y1, self.zn), "truss_steel", 2.0, faces="xXy")
        # Hochgezogene Vorhänge als Rollen unter der Decke
        for x in c.get("rolled", []):
            mb.beam((x, self.yc - 0.75, self.zf), (x, self.yc - 0.75, self.zn), 0.24, "curtain", 10, uvs=2.0)
            mb.box((x - 0.06, self.yc - 0.5, self.zf), (x + 0.06, self.yc, self.zn), "truss_steel", 2.0, faces="xXy")
        self.done(mb, merge=False)

    # ---- Körbe, Schilder, Fahnen, Anzeige
    def hoop(self, hoops, x, z, nx, nz, y0=HOOP_Y):
        tx, tz = -nz, nx
        W2, H_ = 0.9, 1.05
        off = 0.5
        px, pz = x + nx * off, z + nz * off
        P = lambda s, y, d=0.0: (px + tx * s + nx * d, y, pz + tz * s + nz * d)
        hoops.quad(P(-W2, y0), P(W2, y0), P(W2, y0 + H_), P(-W2, y0 + H_), "hoop_board", (nx, 0, nz))
        hoops.quad(P(-W2, y0), P(W2, y0), P(W2, y0 + H_), P(-W2, y0 + H_), "hoop_board", (-nx, 0, -nz))
        for a, b, c, d in ((-W2, W2, y0, y0 + 0.05), (-W2, W2, y0 + H_ - 0.05, y0 + H_), (-W2, -W2 + 0.05, y0, y0 + H_), (W2 - 0.05, W2, y0, y0 + H_),
                           (-0.3, 0.3, y0 + 0.15, y0 + 0.18), (-0.3, 0.3, y0 + 0.6, y0 + 0.63), (-0.3, -0.27, y0 + 0.15, y0 + 0.63), (0.27, 0.3, y0 + 0.15, y0 + 0.63)):
            hoops.quad(P(a, c, 0.01), P(b, c, 0.01), P(b, d, 0.01), P(a, d, 0.01), "hoop_mark", (nx, 0, nz))
        n = 16
        rc = 0.32
        cx, cz = px + nx * (rc + 0.08), pz + nz * (rc + 0.08)
        pts = [(cx + rc * math.cos(i / n * 6.283), y0 + 0.25, cz + rc * math.sin(i / n * 6.283)) for i in range(n)]
        for i in range(n):
            hoops.beam(pts[i], pts[(i + 1) % n], 0.012, "hoop_ring", 5)
        for i in range(0, n, 2):
            hoops.beam(pts[i], (cx + 0.6 * (pts[i][0] - cx), y0 - 0.15, cz + 0.6 * (pts[i][2] - cz)), 0.004, "hoop_board", 3)
        for s in (-0.5, 0.5):
            hoops.beam((x + tx * s, y0 + 0.5, z + tz * s), P(s, y0 + 0.5), 0.03, "truss_steel", 5)

    def fittings(self):
        h = self.H
        if h.get("hoops"):
            hoops = MB("hoops")
            for t, side in h["hoops"]:
                p = self.P(side, t, 0)
                n = self.N(side)
                self.hoop(hoops, p[0], p[2], n[0], n[2])
            self.done(hoops, merge=False)
        signs = MB("signs")
        for side, a, b, y0, y1, row in h.get("signs", []):
            v0, v1 = row / 6, (row + 1) / 6
            self.panel(signs, side, a, b, y0, y1, 0.03, "hall_signs", ((0, v1), (1, v1), (1, v0), (0, v0)))
        if signs.faces:
            self.done(signs, merge=False)
        if h.get("banners"):
            bnr = MB("banners")
            for i, (side, t, y0, y1) in enumerate(h["banners"]):
                w = 0.4
                u0, u1 = (i + 0.004) / 8, (i + 0.996) / 8
                self.panel(bnr, side, t - w, t + w, y0, y1, 0.05, "banner_cloth", ((u0, 1), (u1, 1), (u1, 0), (u0, 0)))
            self.done(bnr, merge=False)

    def score(self):
        """Anzeige im Bildformat des Tafelbilds, 16:9."""
        s = self.H["score"]
        if s["kind"] == "wuerfel":
            return
        vc = MB("videocube")
        w, cy, t, side = s["w"] / 2, s["y"], s["x"], s["side"]
        h = w * 9 / 16
        m = {"tafel": 0.08, "video": 0.1, "holz": 0.24}[s["kind"]]
        mat = "wall_trim" if s["kind"] == "holz" else "cube_housing"
        self.panel(vc, side, t - w - m, t + w + m, cy - h - m, cy + h + m, 0.14, mat)
        for (a, b, c, d) in ((t - w - m, t + w + m, cy - h - m, cy - h - m), (t - w - m, t + w + m, cy + h + m, cy + h + m)):
            p, q = self.P(side, a, c, 0.0), self.P(side, b, c, 0.0)
            r, u = self.P(side, b, c, 0.14), self.P(side, a, c, 0.14)
            vc.quad(p, q, r, u, mat, (0, 1 if c > cy else -1, 0))
        for tt in (t - w - m, t + w + m):
            p, q = self.P(side, tt, cy - h - m, 0.0), self.P(side, tt, cy + h + m, 0.0)
            r, u = self.P(side, tt, cy + h + m, 0.14), self.P(side, tt, cy - h - m, 0.14)
            sgn = 1 if tt > t else -1
            hn = (sgn, 0, 0) if side in "fn" else (0, 0, sgn)
            vc.quad(p, q, r, u, mat, hn)
        self.panel(vc, side, t - w, t + w, cy - h, cy + h, 0.15, "cube_screen")
        if s["kind"] == "holz":
            # Holzkasten mit kleinem Schild oben drüber, wie eine nachgerüstete alte Tafel
            self.panel(vc, side, t - w * 0.6, t + w * 0.6, cy + h + m + 0.05, cy + h + m + 0.32, 0.1, "hall_signs", ((0, 2 / 6), (1, 2 / 6), (1, 1 / 6), (0, 1 / 6)))
        self.done(vc, merge=False)

    # ---- Zuschauer
    def add_seat(self, x, y, z, tx=None, tz=None):
        tx = x * 0.75 if tx is None else tx
        tz = 0.0 if tz is None else tz
        self.seats.append([round(x, 3), round(y, 3), round(z, 3), round(math.atan2(tx - x, tz - z), 4)])

    def galerie(self, c):
        s = c["side"]
        hx = self.hx
        HZ = self.zn if s > 0 else -self.zf
        GZ = HZ + GAL_D
        rows = c["rows"]
        ROW_D = 1.05 if rows <= 3 else 0.8
        ROW_H = 0.34
        gal, rail_ = MB("stands"), MB("rails")
        gal.box((-hx, GAL_Y - 0.28, HZ), (hx, GAL_Y, GZ), "stand_concrete", 3.0, faces="zyY")
        xm = hx - 4.0
        gaps = ((-xm, -1.4), (1.4, xm)) if s > 0 else ((-xm, xm),)
        for r in range(rows):
            z0 = HZ + 0.9 + r * ROW_D
            y = GAL_Y + r * ROW_H
            gal.box((-hx, y, z0), (hx, y + ROW_H, GZ), "stand_concrete", 3.0, faces="zY")
            for a, b in gaps:
                gal.box((a, y + 0.42, z0 + 0.2), (b, y + 0.47, z0 + 0.58), "bench_wood", 1.0)
                for x in range(int(a), int(b), 3):
                    gal.box((x, y, z0 + 0.3), (x + 0.05, y + 0.42, z0 + 0.5), "rail_steel", 1.0, faces="xXzZ")
        RZ = HZ + 0.05
        rail_.beam((-hx, GAL_Y + 1.0, RZ), (hx, GAL_Y + 1.0, RZ), 0.025, "rail_steel", 6)
        rail_.beam((-hx, GAL_Y + 0.5, RZ), (hx, GAL_Y + 0.5, RZ), 0.012, "rail_steel", 4)
        for i in range(int(2 * hx / 1.5) + 1):
            x = -hx + i * 1.5
            rail_.beam((x, GAL_Y, RZ), (x, GAL_Y + 1.0, RZ), 0.016, "rail_steel", 4)
        # Tücher am Geländer
        for x0, x1, row in ((-14.5, -11.5, 3), (-4.5, -1.5, 0), (6.5, 9.5, 1), (15.0, 18.0, 5)):
            v0, v1 = row / 6, (row + 1) / 6
            Z_R = HZ + 0.02
            if s > 0:
                rail_.quad((x1, GAL_Y + 0.12, Z_R), (x0, GAL_Y + 0.12, Z_R), (x0, GAL_Y + 0.87, Z_R), (x1, GAL_Y + 0.87, Z_R), "hall_signs", (0, 0, -1), ((0, v1), (1, v1), (1, v0), (0, v0)))
            else:
                rail_.quad((x0, GAL_Y + 0.12, Z_R), (x1, GAL_Y + 0.12, Z_R), (x1, GAL_Y + 0.87, Z_R), (x0, GAL_Y + 0.87, Z_R), "hall_signs", (0, 0, -1), ((0, v1), (1, v1), (1, v0), (0, v0)))
        if s < 0:
            gal.mirror_z()
            rail_.mirror_z()
        self.done(gal)
        self.done(rail_, merge=False)
        rnd = random.Random(27)
        n = c["n"]
        start = len(self.seats)
        while len(self.seats) - start < n:
            cx = rnd.uniform(-xm + 1, xm - 1)
            if abs(cx) < 2.5:
                continue
            r = rnd.randrange(rows)
            for j in range(rnd.randint(3, 9)):
                x = cx + rnd.uniform(-2.4, 2.4)
                if (s > 0 and abs(x) < 1.8) or abs(x) > xm - 0.2:
                    continue
                self.add_seat(x, GAL_Y + r * ROW_H + 0.47, s * (HZ + 0.9 + r * ROW_D + 0.39))

    def plastic_seat(self, mb, px, pz, y, mat):
        """Klappsitz mit Blick nach -z, im Bauraum vor der Spiegelung."""
        w, H, D = 0.21, 0.44, 0.19
        mb.quad((px - w, y + H, pz - D), (px + w, y + H, pz - D), (px + w, y + H, pz + D), (px - w, y + H, pz + D), mat, (0, 1, 0))
        mb.quad((px - w, y + H - 0.05, pz - D), (px + w, y + H - 0.05, pz - D), (px + w, y + H, pz - D), (px - w, y + H, pz - D), mat, (0, 0, -1))
        mb.quad((px - w, y + H, pz + D), (px + w, y + H, pz + D), (px + w, y + H + 0.4, pz + D + 0.05), (px - w, y + H + 0.4, pz + D + 0.05), mat, (0, 0.1, -1))
        mb.quad((px - w, y + H + 0.4, pz + D + 0.05), (px + w, y + H + 0.4, pz + D + 0.05), (px + w, y + H + 0.4, pz + D + 0.09), (px - w, y + H + 0.4, pz + D + 0.09), mat, (0, 1, 0))
        mb.quad((px - w, y + H, pz + D + 0.03), (px + w, y + H, pz + D + 0.03), (px + w, y + H + 0.4, pz + D + 0.09), (px - w, y + H + 0.4, pz + D + 0.09), mat, (0, 0, 1))

    def tribune(self, c):
        """Reihenblock. Gebaut mit der ersten Reihe bei z = front nach +z; Spiegelung bringt ihn an seinen Platz."""
        kind, s, rows, n = c["kind"], c["side"], c["rows"], c["n"]
        par = {"teleskop": (11.2, 0.72, 0.3, 0.28, "aisle_step", 0.5), "tribuene": (12.0, 0.85, 0.44, 1.1, "stand_concrete", 0.52),
               "stirn": (21.5, 0.9, 0.42, 0.9, "stand_concrete", 0.52), "wandbank": (11.7, 0.8, 0.34, 0.0, "bench_wood", 0.0)}[kind]
        front, tread, rise, y0, step, pitch = par
        stirn = kind == "stirn"
        back = front + rows * tread
        x0, x1 = c.get("x0", -11.0), c.get("x1", 11.0)
        mb, rail_ = MB("stands"), MB("rails")
        if y0 > 0:
            mb.box((x0, 0, front - 0.05), (x1, y0, back), "stand_concrete", 3.0, faces="zxX")
        aisles = []
        ax = x0 + 4.5
        while ax < x1 - 4.0 and pitch:
            aisles.append(ax)
            ax += 9.0
        cand = []
        seat_mat = c.get("seat", "seat_a")
        for r in range(rows):
            z = front + r * tread
            y = y0 + r * rise
            if r > 0 or y0 == 0:
                mb.box((x0, y, z), (x1, y + rise, back), step, 3.0, faces="zYxX")
            top = y + rise if (r > 0 or y0 == 0) else y
            if not pitch:
                mb.box((x0, top + 0.1, z + 0.12), (x1, top + 0.15, z + 0.5), "bench_wood", 1.0)
                for xx in range(int(x0), int(x1) + 1, 3):
                    mb.box((xx, top, z + 0.2), (xx + 0.06, top + 0.1, z + 0.45), "rail_steel", 1.0, faces="xXzZ")
                k = x0 + 0.3
                while k < x1 - 0.2:
                    cand.append((k, top + 0.15, z + 0.31))
                    k += 0.55
                continue
            x = x0 + 0.3
            while x < x1 - 0.2:
                if any(abs(x - a) < 0.6 for a in aisles):
                    x += pitch
                    continue
                self.plastic_seat(mb, x, z + 0.42, top, seat_mat)
                cand.append((x, top + 0.44, z + 0.42))
                x += pitch
            for a in aisles:
                mb.box((a - 0.52, top, z + tread * 0.5), (a + 0.52, top + rise * 0.5, z + tread), "rail_steel" if False else "aisle_step", 1.0, faces="zYxX")
        # Geländer vorn und seitlich
        ry = y0 + (0.95 if y0 > 0.5 else 0.0)
        if y0 > 0.5:
            rail_.beam((x0, ry, front - 0.02), (x1, ry, front - 0.02), 0.024, "rail_steel", 6)
            xx = x0
            while xx <= x1 + 0.01:
                rail_.beam((xx, y0, front - 0.02), (xx, ry, front - 0.02), 0.016, "rail_steel", 4)
                xx += 2.4
        rnd = random.Random(31)
        # Volle Mitte, lichte Ränder
        rnd.shuffle(cand)
        cand.sort(key=lambda p: rnd.random() + abs(p[0]) / (x1 - x0) * 1.2)
        take = cand[:n]
        for p in take:
            if stirn:
                self.add_seat(p[2], p[1], p[0], 0.0, p[0] * 0.4)
            else:
                self.add_seat(p[0], p[1], s * p[2])
        for m in (mb, rail_):
            if stirn:
                swap_xz(m)
                if s < 0:
                    m.verts = [(-p[0], p[1], p[2]) for p in m.verts]
                    for i, f in enumerate(m.faces):
                        m.faces[i] = tuple(reversed(f))
                        m.uvs[i] = list(reversed(m.uvs[i]))
            elif s < 0:
                m.mirror_z()
        self.done(mb)
        self.done(rail_, merge=False)

    def bowl(self):
        """Schüssel der Finalarena: 15 Reihen rund um das Feld, Dach, Traversen, Flutlicht, Videowürfel."""
        HX0, HZ0, R0 = 23.5, 13.5, 5.0
        ROWS, TREAD, RISE, Y0 = 15, 0.85, 0.42, 1.15
        stands = MB("stands")
        loops = lambda d: rr(HX0 + d, HZ0 + d, R0 + d)
        N0 = rr(1, 1, .5)
        inward = lambda i: (-N0[i][2], 0, -N0[i][3])
        strip(stands, loop3(loops(0), 0.0), loop3(loops(0), Y0), "wall_b", inward)
        for i in range(ROWS):
            d0, d1 = i * TREAD, (i + 1) * TREAD
            y = Y0 + i * RISE
            planar_strip(stands, loop3(loops(d0), y), loop3(loops(d1), y), "stand_concrete", (0, 1, 0), 4.0)
            if i < ROWS - 1:
                strip(stands, loop3(loops(d1), y), loop3(loops(d1), y + RISE), "stand_concrete", inward)
        YTOP = Y0 + ROWS * RISE
        DL = ROWS * TREAD
        strip(stands, loop3(loops(DL), YTOP - RISE), loop3(loops(DL), YTOP), "stand_concrete", inward)
        D_WALL = DL + 2.4
        planar_strip(stands, loop3(loops(DL), YTOP), loop3(loops(D_WALL), YTOP), "stand_concrete", (0, 1, 0), 4.0)
        SEAT_W, SEAT_PITCH, AISLE = 0.45, 0.52, 0.56

        def seat(px, pz, nx, nz, y, mat):
            fx, fz = -nx, -nz
            tx, tz = -fz, fx
            w = SEAT_W / 2
            def p(s, up, fw):
                return (px + tx * s + fx * fw, y + up, pz + tz * s + fz * fw)
            H, D = 0.44, 0.19
            stands.quad(p(-w, H, -D), p(w, H, -D), p(w, H, D), p(-w, H, D), mat, (0, 1, 0))
            stands.quad(p(-w, H - 0.05, D), p(w, H - 0.05, D), p(w, H, D), p(-w, H, D), mat, (fx, 0, fz))
            stands.quad(p(-w, H, -D), p(w, H, -D), p(w, H + 0.40, -D - 0.06), p(-w, H + 0.40, -D - 0.06), mat, (fx, 0.1, fz))
            stands.quad(p(-w, H + 0.40, -D - 0.06), p(w, H + 0.40, -D - 0.06), p(w, H + 0.40, -D - 0.1), p(-w, H + 0.40, -D - 0.1), mat, (0, 1, 0))
            stands.quad(p(-w, H, -D - 0.04), p(w, H, -D - 0.04), p(w, H + 0.40, -D - 0.1), p(-w, H + 0.40, -D - 0.1), mat, (-fx, 0, -fz))
            self.seats.append([round(px, 3), round(y + H, 3), round(pz, 3), round(math.atan2(-px, -pz), 4)])

        def seat_positions(L, m0, m1):
            use = L - m0 - m1
            n = int((use + 1e-6) // SEAT_PITCH)
            x0 = m0 + (use - n * SEAT_PITCH) / 2 + SEAT_PITCH / 2
            return [x0 + k * SEAT_PITCH for k in range(n)]

        LONG_B = [(-18.5, -9.25), (-9.25, 0.0), (0.0, 9.25), (9.25, 18.5)]
        SHORT_B = [(-8.5, 0.0), (0.0, 8.5)]
        AISLES = []
        for x in (-9.25, 0, 9.25):
            AISLES += [(x, -HZ0, 0, -1), (x, HZ0, 0, 1)]
        for sx in (-1, 1):
            AISLES.append((sx * HX0, 0, sx, 0))
            for sz in (-1, 1):
                c = math.sqrt(0.5)
                AISLES.append((sx * (HX0 - R0 + R0 * c), sz * (HZ0 - R0 + R0 * c), sx * c, sz * c))
        inner = (-9.25, 0.0, 9.25)
        for i in range(ROWS):
            d = (i + 0.5) * TREAD + 0.06
            y = Y0 + i * RISE
            mat = "seat_b" if i < 3 else "seat_a"
            for sz in (-1, 1):
                for a, b in LONG_B:
                    for s in seat_positions(b - a, AISLE if a in inner else 0.1, AISLE if b in inner else 0.1):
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
        self.done(stands)
        # Wände, Lichtband, Dach
        HW, ZW, RW = HX0 + D_WALL, HZ0 + D_WALL, R0 + D_WALL
        Y_WALL = 16.5
        walls = MB("walls")
        lw = rr(HW, ZW, RW)
        A, B = loop3(lw, YTOP), loop3(lw, Y_WALL)
        Sw = lengths(lw)
        for k in range(len(lw)):
            j = (k + 1) % len(lw)
            u0, u1 = Sw[k] / 6, Sw[k + 1] / 6
            walls.quad(A[k], A[j], B[j], B[k], "wall_a", (-lw[k][2], 0, -lw[k][3]), ((u0, 2), (u1, 2), (u1, 0), (u0, 0)))
        lb = rr(HW - 0.03, ZW - 0.03, RW - 0.03)
        strip(walls, loop3(lb, YTOP + 2.3), loop3(lb, YTOP + 2.42), "hall_strip", lambda i: (-lb[i][2], 0, -lb[i][3]))
        # Banner rundum oben
        for sz in (-1, 1):
            for i in range(8):
                x = -15.75 + i * 4.5
                idx = i if sz > 0 else (i + 4) % 8
                z = sz * (ZW - 0.12)
                w, y0, y1 = 1.25, 8.9, 15.8
                u0, u1 = (idx + 0.004) / 8, (idx + 0.996) / 8
                xa, xb = (x - w, x + w) if sz < 0 else (x + w, x - w)
                walls.quad((xa, y0, z), (xb, y0, z), (xb, y1, z), (xa, y1, z), "banner_cloth", (0, 0, -sz), ((u0, 1), (u1, 1), (u1, 0), (u0, 0)))
        self.done(walls, merge=False)
        roof = MB("roof")
        RINGS = [(1.0, Y_WALL), (0.85, 18.0), (0.68, 19.2), (0.5, 20.0), (0.28, 20.5), (0.08, 20.7)]
        for k in range(len(RINGS) - 1):
            s0, y0 = RINGS[k]
            s1, y1 = RINGS[k + 1]
            planar_strip(roof, loop3(rr(HW * s0, ZW * s0, RW * s0), y0), loop3(rr(HW * s1, ZW * s1, RW * s1), y1), "roof_sheet", (0, -1, 0), 7.0)
        last = loop3(rr(HW * 0.08, ZW * 0.08, RW * 0.08), 20.7)
        for k in range(len(last)):
            a, b = last[k], last[(k + 1) % len(last)]
            roof.face((a, b, (0.0, 20.75, 0.0)), ((a[0] / 7, a[2] / 7), (b[0] / 7, b[2] / 7), (0, 0)), "roof_sheet", (0, -1, 0))
        self.done(roof, merge=False)
        # Traversen und Flutlicht
        trusses, lamps = MB("trusses"), MB("lamps")

        def lamp(p, target):
            d = v_norm(v_sub(target, p))
            a = v_norm(v_cross(d, (0.3, 0.1, 0.9)))
            b = v_cross(d, a)
            n, r, L = 8, 0.28, 0.42
            back = v_sub(p, v_mul(d, L))
            ring = [v_add(v_mul(a, r * math.cos(i / n * 2 * math.pi)), v_mul(b, r * math.sin(i / n * 2 * math.pi))) for i in range(n)]
            for i in range(n):
                o1, o2 = ring[i], ring[(i + 1) % n]
                lamps.quad(v_add(p, o1), v_add(p, o2), v_add(back, v_mul(o2, 0.75)), v_add(back, v_mul(o1, 0.75)), "lamp_housing", v_add(o1, o2))
                lamps.face((p, v_add(p, o1), v_add(p, o2)), ((.5, .5), (0, 0), (1, 0)), "lamp_emission", d)
                lamps.face((back, v_add(back, v_mul(o1, .75)), v_add(back, v_mul(o2, .75))), ((.5, .5), (0, 0), (1, 0)), "lamp_housing", v_mul(d, -1))

        YT = 14.3
        frame = [((-24, YT, -7.5), (24, YT, -7.5)), ((-24, YT, 7.5), (24, YT, 7.5)),
                 ((-24, YT, -7.5), (-24, YT, 7.5)), ((24, YT, -7.5), (24, YT, 7.5)),
                 ((-30, YT + 0.6, -19), (30, YT + 0.6, -19)), ((-30, YT + 0.6, 19), (30, YT + 0.6, 19)),
                 ((-33, YT + 0.6, -14), (-33, YT + 0.6, 14)), ((33, YT + 0.6, -14), (33, YT + 0.6, 14))]
        for a, b in frame:
            self.truss(trusses, a, b, 0.7, 0.7, 2.0)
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
        for i in range(9):
            x = -32 + i * 8
            span = ZW * 0.95
            self.truss(trusses, (x, 17.2, -span), (x, 17.2, span), 0.5, 1.0, 3.0, r=0.05)
        self.done(lamps, merge=False)
        self.done(trusses, merge=False)
        # Videowürfel über dem Bully-Punkt
        vc = MB("videocube")
        Y_B, Y_T, W_B, W_T = 10.0, 13.6, 2.75, 3.25
        sq = lambda w, y: [(-w, y, -w), (w, y, -w), (w, y, w), (-w, y, w)]
        ring_b, ring_t = sq(W_B, Y_B), sq(W_T, Y_T)
        faces_dir = [(0, 0, -1), (1, 0, 0), (0, 0, 1), (-1, 0, 0)]
        for k in range(4):
            j = (k + 1) % 4
            a, b, c, d = ring_b[k], ring_b[j], ring_t[j], ring_t[k]
            n = faces_dir[k]
            vc.quad(a, b, c, d, "cube_housing", n)
            def inset(su, sv):
                q0 = v_add(a, v_mul(v_sub(b, a), su))
                q1 = v_add(d, v_mul(v_sub(c, d), su))
                return v_add(v_add(q0, v_mul(v_sub(q1, q0), sv)), v_mul(n, 0.02))
            m = 0.03
            pts = [inset(m, 0.04), inset(1 - m, 0.04), inset(1 - m, 0.96), inset(m, 0.96)]
            vc.quad(*pts, "cube_screen", n, ((1, 1), (0, 1), (0, 0), (1, 0)))
        vc.quad(*ring_t, "cube_housing", (0, 1, 0))
        vc.quad(*sq(W_B * 0.86, Y_B - 0.3), "cube_housing", (0, -1, 0))
        for k in range(4):
            j = (k + 1) % 4
            lo = sq(W_B * 0.86, Y_B - 0.3)
            vc.quad(ring_b[k], ring_b[j], lo[j], lo[k], "cube_led", (faces_dir[k][0], -1, faces_dir[k][2]))
            t0, t1 = sq(W_T + 0.14, Y_T + 0.22), sq(W_T, Y_T)
            vc.quad(t1[k], t1[j], t0[j], t0[k], "cube_led", (faces_dir[k][0], 1, faces_dir[k][2]))
        vc.quad(*sq(W_T + 0.14, Y_T + 0.22), "cube_housing", (0, 1, 0))
        for x, z in ((-2.6, -2.6), (2.6, -2.6), (2.6, 2.6), (-2.6, 2.6)):
            vc.beam((x, Y_T + 0.2, z), (x * 0.4, 19.2, z * 0.4), 0.025, "truss_steel", 4)
        self.done(vc, merge=False)

    # ---- Bank, Strafbank, Zeitnehmer. Gebaut auf z+, bei Bankseite fern gespiegelt.
    def school_bench(self, bn, cx, z, yaw, L=3.0):
        c, s = math.cos(yaw), math.sin(yaw)
        def Q(lx, y, lz):
            return (cx + lx * c - lz * s, y, z + lx * s + lz * c)
        def block(x0, x1, y0, y1, z0, z1, mat):
            a, b, cc, d = Q(x0, y0, z0), Q(x1, y0, z0), Q(x1, y0, z1), Q(x0, y0, z1)
            e, f, g, h = Q(x0, y1, z0), Q(x1, y1, z0), Q(x1, y1, z1), Q(x0, y1, z1)
            bn.quad(e, f, g, h, mat, (0, 1, 0), ((x0, z0), (x1, z0), (x1, z1), (x0, z1)))
            for p, q, r_, t, nrm in ((a, b, f, e, Q(0, 0, -1)), (cc, d, h, g, Q(0, 0, 1)), (b, cc, g, f, Q(1, 0, 0)), (d, a, e, h, Q(-1, 0, 0))):
                bn.quad(p, q, r_, t, mat, v_sub(nrm, Q(0, 0, 0)), ((0, 0), (1, 0), (1, 0.2), (0, 0.2)))
        block(-L / 2, L / 2, SIT_H - 0.035, SIT_H, -0.14, 0.14, "bench_wood")
        block(-L / 2 + 0.3, L / 2 - 0.3, 0.13, 0.17, -0.02, 0.02, "bench_wood")
        for lx in (-L / 2 + 0.28, 0.0, L / 2 - 0.28):
            block(lx - 0.02, lx + 0.02, 0.0, SIT_H - 0.035, -0.15, 0.15, "bench_wood")

    def benches(self):
        bn, cloth = MB("benches"), MB("towels")
        for team, sx in enumerate((-1, 1)):
            for x, (tilt, dz) in zip(HS.BENCH_X, HS.BENCH_TILT):
                self.school_bench(bn, sx * x, BZ + dz, tilt)
            self.school_bench(bn, sx * HS.PEN_X, BZ, 0.0, 1.3)
        props = random.Random(3)
        towels = ("towel", "towel_b", "towel_c")
        for team, sx in enumerate((-1, 1)):
            for k in range(9):
                x = sx * props.uniform(3.8, 12.6)
                z = BZ + props.choice((-0.42, -0.5, 0.42))
                c = props.choice(("bottle_red", "bottle_blue", "bottle_clear"))
                bn.beam((x, 0.0, z), (x, 0.2, z), 0.036, c, 8)
                bn.beam((x, 0.2, z), (x, 0.245, z), 0.016, "chair_black", 6)
            for k in range(3):
                x = sx * (5.0 + k * 3.2)
                bn.box((x - 0.35, 0.0, BZ + 1.15), (x + 0.35, 0.3, BZ + 1.5), "bag_dark", 0.5)
                # Gefalteter Stapel auf der Tasche, einer daneben auf dem Boden
                towel_folded(cloth, x + props.uniform(-0.12, 0.12), 0.3, BZ + 1.32, props.uniform(-0.3, 0.3), props.choice(towels), props, layers=props.randint(2, 3))
            for bx, lx in ((4.9, 0.7), (8.1, -0.7), (11.3, 1.2)):
                towel_draped(cloth, sx * bx + lx, BZ + 0.0, props.uniform(-0.05, 0.05), props.choice(towels), props)
            for k in range(2):
                towel_pile(cloth, sx * props.uniform(4.5, 12.0), BZ + props.uniform(0.32, 0.95), props.choice(towels), props)
            towel_folded(cloth, sx * 6.5, 0.0, BZ - 0.48, 0.2, props.choice(towels), props, layers=4)
        tk = MB("timekeeper")
        TX, Z0, Z1, TH = 1.7, 10.5, 11.3, 0.76
        tk.box((-TX, TH - 0.04, Z0), (TX, TH, Z1), "table_wood", 1.0)
        u0, u1, v0, v1 = panel_uv(10)
        tk.quad((TX, 0.04, Z0 - 0.01), (-TX, 0.04, Z0 - 0.01), (-TX, TH, Z0 - 0.01), (TX, TH, Z0 - 0.01), "board_plastic", (0, 0, -1),
                ((u0 + (u1 - u0) * 0.08, v1), (u1 - (u1 - u0) * 0.08, v1), (u1 - (u1 - u0) * 0.08, v0), (u0 + (u1 - u0) * 0.08, v0)))
        for x in (-TX + 0.1, TX - 0.14):
            tk.box((x, 0, Z0 + 0.1), (x + 0.04, TH - 0.04, Z1 - 0.1), "bench_frame", 1.0, faces="xXzZ")
        for x in (-0.8, 0.8):
            tk.box((x - 0.23, 0.44, 11.5), (x + 0.23, 0.5, 11.92), "chair_black", 1.0)
            tk.box((x - 0.23, 0.5, 11.9), (x + 0.23, 0.98, 11.96), "chair_black", 1.0)
            tk.box((x - 0.03, 0, 11.68), (x + 0.03, 0.44, 11.74), "bench_frame", 1.0, faces="xXzZ")
            tk.box((x - 0.2, TH, 10.9), (x + 0.2, TH + 0.02, 11.15), "chair_black", 1.0)
        if self.H["bench"] < 0:
            for m in (bn, cloth, tk):
                m.mirror_z()
        self.done(bn)
        self.done(cloth, smooth=70)
        self.done(tk)

    def floor(self):
        floor = MB("floor")
        hx, zf, zn = self.hx, self.zf, self.zn
        floor.quad((-hx, 0, zf), (hx, 0, zf), (hx, 0, zn), (-hx, 0, zn), "floor_sport", (0, 1, 0), ((0, 0), (1, 0), (1, 1), (0, 1)))
        self.done(floor, merge=False)

    def build(self):
        h = self.H
        clear_scene()
        self.floor()
        self.done(build_boards(), smooth=30)
        if h.get("bowl"):
            self.bowl()
        else:
            self.walls()
            self.roof()
            self.curtains()
            self.fittings()
            self.score()
            for c in h["crowd"]:
                if c["kind"] == "galerie":
                    self.galerie(c)
                else:
                    self.tribune(c)
        self.benches()
        with open(os.path.join(DATA, "halls", self.id + "_seats.json"), "w") as f:
            json.dump(self.seats, f, separators=(",", ":"))
        tris = sum(mb.tris() for mb in self.all)
        print(f"HALL {self.id}: {tris} tris, {len(self.seats)} Plätze")
        export(os.path.join(MODELS, "halls", self.id + ".glb"), jpeg=False, tangents=False)


args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
os.makedirs(os.path.join(DATA, "halls"), exist_ok=True)
for id_ in args or list(HS.HALLS):
    Hall(id_).build()
bpy.ops.wm.quit_blender()
