"""Torwart-Clips. L/R aus Sicht des Torwarts (links = +X)."""
import math
from chars_lib import *
from anims_player import merge, clip_keys, gait

BALL_Y, BALL_P = 0.36, 74      # Fussballen hinter dem Knie, Zehen aufgestellt


def tuck(x, y=BALL_Y, z=0.022, yaw=0):
    return (x, y, z, BALL_P, 0, yaw)


G = {
    "hip": (0, 0.03, 0.495), "hipR": (6, 0, 0), "spine": (7, 0, 0), "chest": (7, 0, 0),
    "neck": (-8, 0, 0), "head": (-10, 0, 0),
    "fL": tuck(0.34), "fR": tuck(-0.34), "kL": (0.45, -1, -0.9), "kR": (-0.45, -1, -0.9),
    "hfL": 1.0, "hfR": 1.0, "wL": (0.40, -0.42, 0.72), "wR": (-0.40, -0.42, 0.72),
    "hrL": (0, 0, 0), "hrR": (0, 0, 0), "eL": (0.9, 0.3, -0.6), "eR": (-0.9, 0.3, -0.6),
}


def add_clips(rig):
    def idle(i, t):
        a, b = math.sin(2 * math.pi * t), math.sin(4 * math.pi * t)
        d = dict(G)
        d["hip"] = (0.01 * a, 0.03, 0.495 + 0.005 * b)
        d["chest"] = (7 + b, 0, 2 * a)
        d["head"] = (-10, 0, 8 * math.sin(2 * math.pi * t + 1))
        d["wL"] = (0.40, -0.42, 0.72 + 0.012 * b)
        d["wR"] = (-0.40, -0.42, 0.72 + 0.012 * b)
        return d
    rig.bake("g_idle-loop", idle, 60, loop=True)

    # Seitwaerts auf Knien: im Stand, Knie gleiten versetzt, Becken pendelt mit
    def shuffle(i, t):
        w = 2 * math.pi * t
        s1, s2 = math.sin(w), math.sin(w - 1.0)
        lift = lambda p: 0.018 * max(math.sin(p), 0)
        d = dict(G)
        d["hip"] = (0.09 * s1, 0.03, 0.495 + 0.016 * abs(math.sin(w)))
        d["hipR"] = (6, 6 * s1, 0)
        d["chest"] = (9, -4 * s1, 0)
        d["fL"] = tuck(0.34 + 0.10 * s2, z=0.022 + lift(w))
        d["fR"] = tuck(-0.34 + 0.10 * s2, z=0.022 + lift(w + math.pi))
        d["wL"] = (0.40 + 0.05 * s1, -0.42, 0.72)
        d["wR"] = (-0.40 + 0.05 * s1, -0.42, 0.72)
        d["kL"] = (0.45 + 0.3 * s1, -1, -0.9)
        d["kR"] = (-0.45 + 0.3 * s1, -1, -0.9)
        return d
    rig.bake("g_shuffle-loop", shuffle, 24, loop=True)

    def mirror(p):
        q = dict(p)
        for k, v in p.items():
            if k in ("hip", "wL", "wR", "kL", "kR", "eL", "eR"):
                q[k] = (-v[0], v[1], v[2])
            elif k in ("hipR", "spine", "chest", "neck", "head"):
                q[k] = (v[0], -v[1], -v[2])
            elif k in ("fL", "fR"):
                q[k] = (-v[0], v[1], v[2], v[3], -v[4], -v[5])
        q["wL"], q["wR"] = (q.get("wR"), q.get("wL"))
        q["fL"], q["fR"] = (q.get("fR"), q.get("fL"))
        q["kL"], q["kR"] = (q.get("kR"), q.get("kL"))
        q["eL"], q["eR"] = (q.get("eR"), q.get("eL"))
        return q

    # Tief links: linkes Bein schiesst flach zur Seite, Handschuh am Boden
    lo = merge(G, hip=(0.30, 0.0, 0.33), hipR=(4, 24, 8), spine=(4, 12, 4), chest=(6, 12, 6), neck=(-4, -10, 8), head=(-8, -14, 14),
               fL=(0.98, -0.10, 0.075, 84, 40, 80), kL=(1, 0, 1),
               fR=tuck(-0.14, y=0.38), kR=(-0.4, -1, -0.9),
               wL=(0.86, -0.26, 0.12), wR=(0.02, -0.42, 0.62), eL=(0.6, 0.8, 0.9), eR=(-0.9, 0.3, -0.5))
    lo_m = merge(G, hip=(0.16, 0.01, 0.42), hipR=(5, 14, 4), chest=(7, 8, 4), wL=(0.62, -0.36, 0.34), wR=(-0.12, -0.42, 0.66), fL=(0.62, 0.10, 0.07, 80, 20, 40))
    clip_keys(rig, "g_save_low_L", [(0, G), (4, lo_m), (8, lo), (18, lo), (24, lo_m), (34, G)], 34)
    clip_keys(rig, "g_save_low_R", [(0, G), (4, mirror(lo_m)), (8, mirror(lo)), (18, mirror(lo)), (24, mirror(lo_m)), (34, G)], 34)

    # Hoch links: aufrichten auf die Knie, Arm streckt sich nach oben-aussen
    hi = merge(G, hip=(0.16, -0.02, 0.60), hipR=(-4, 20, 4), spine=(-2, 12, 4), chest=(-2, 14, 8), neck=(0, -8, 10), head=(-6, -10, 16),
               fL=tuck(0.46), fR=tuck(-0.20), kL=(0.6, -1, -0.6), kR=(-0.2, -1, -0.8),
               wL=(0.80, -0.26, 1.34), wR=(0.30, -0.50, 1.02), eL=(1, 0.6, -0.8), eR=(-1, 0.5, -0.4))
    hi_m = merge(G, hip=(0.08, 0.0, 0.56), hipR=(1, 10, 2), chest=(2, 8, 4), wL=(0.62, -0.36, 1.02), wR=(0.04, -0.46, 0.86))
    clip_keys(rig, "g_save_high_L", [(0, G), (4, hi_m), (8, hi), (17, hi), (24, hi_m), (34, G)], 34)
    clip_keys(rig, "g_save_high_R", [(0, G), (4, mirror(hi_m)), (8, mirror(hi)), (17, mirror(hi)), (24, mirror(hi_m)), (34, G)], 34)

    # Fangen: beide Haende nach vorn, dann an die Brust ziehen
    c1 = merge(G, hip=(0, -0.02, 0.52), hipR=(10, 0, 0), chest=(10, 0, 0), wL=(0.13, -0.52, 0.82), wR=(-0.13, -0.52, 0.82), hrL=(0, 0, 20), hrR=(0, 0, -20))
    c2 = merge(G, hip=(0, 0.04, 0.48), hipR=(14, 0, 0), spine=(14, 0, 0), chest=(16, 0, 0), neck=(-14, 0, 0), head=(-14, 0, 0),
               wL=(0.14, -0.33, 0.80), wR=(-0.14, -0.33, 0.80), eL=(1, 0.3, -0.9), eR=(-1, 0.3, -0.9))
    c2 = merge(c2, wL=(0.075, -0.33, 0.80), wR=(-0.075, -0.33, 0.80))
    clip_keys(rig, "g_catch", [(0, G), (6, c1), (10, c1), (16, c2), (24, c2)], 24)

    # Ball halten: an der Brust, der Blick sucht die Anspielstation
    def hold(i, t):
        a, b = math.sin(2 * math.pi * t), math.sin(4 * math.pi * t)
        d = dict(c2)
        d["hip"] = (0, 0.04, 0.50 + 0.004 * b)
        d["hipR"] = (10, 0, 4 * a)
        d["spine"] = (8, 0, 3 * a)
        d["chest"] = (8, 6 * a, 5 * a)
        d["neck"] = (-8, 0, 12 * a)
        d["head"] = (-6, 0, 22 * a)
        return d
    rig.bake("g_hold-loop", hold, 70, loop=True)

    # Ball tief aufnehmen: Oberkoerper nach vorn, beide Haende am Boden, dann an die Brust
    s1 = merge(G, hip=(0, -0.08, 0.42), hipR=(34, 0, 0), spine=(24, 0, 0), chest=(20, 0, 0), neck=(-26, 0, 0), head=(-22, 0, 0),
               wL=(0.09, -0.62, 0.11), wR=(-0.09, -0.62, 0.11), eL=(1, 0.2, -0.3), eR=(-1, 0.2, -0.3))
    clip_keys(rig, "g_catch_low", [(0, G), (5, s1), (10, s1), (18, c2), (24, c2)], 24)

    # Abwurf: rechter Arm ueberkopf, linker zeigt nach vorn
    t1 = merge(G, hip=(-0.08, 0.04, 0.56), hipR=(-2, -6, -18), spine=(-4, -4, -14), chest=(-6, -4, -20), head=(-8, 0, 30),
               wR=(-0.44, 0.22, 1.20), wL=(0.28, -0.50, 1.02), eR=(-1, 0.4, 0.0), eL=(1, 0.2, -0.6), hrR=(-30, 0, 0))
    t2 = merge(G, hip=(0.04, -0.06, 0.58), hipR=(14, 4, 14), spine=(10, 3, 10), chest=(14, 3, 16), head=(-18, 0, -18),
               wR=(0.12, -0.62, 1.12), wL=(0.30, -0.16, 0.88), eR=(-1, 0.3, -0.4), eL=(1, 0.5, -0.8), hrR=(26, 0, 0))
    t3 = merge(t2, hip=(0.04, -0.08, 0.53), chest=(20, 3, 12), wR=(0.22, -0.56, 0.78))
    clip_keys(rig, "g_throw", [(0, G), (9, t1), (13, t1), (18, t2), (22, t3), (28, t3), (42, G)], 42)

    # Jubel: aufspringen, beide Arme hoch
    def cele(i, t):
        w = math.sin(2 * math.pi * t * 2)
        a = 0.5 + 0.5 * w
        return {"hip": (0, 0, 0.895 + 0.05 * a), "hipR": (1, 0, 3 * math.sin(2 * math.pi * t)), "spine": (-3, 0, 0), "chest": (-6, 0, 0),
                "neck": (-4, 0, 0), "head": (-10, 0, 0), "fL": (0.19, -0.05, 0.022, 0, 0, 10), "fR": (-0.19, 0.05, 0.022, 0, 0, -10),
                "kL": (0.2, -1, 0), "kR": (-0.2, -1, 0), "hfL": 1.0, "hfR": 1.0,
                "wL": (0.36, -0.12, 1.74 + 0.13 * a), "wR": (-0.36, -0.12, 1.84 + 0.10 * (1 - a) * 0 + 0.07 * a),
                "hrL": (0, 0, 0), "hrR": (0, 0, 0), "eL": (1, 0.3, -0.5), "eR": (-1, 0.3, -0.5)}
    rig.bake("g_celebrate-loop", cele, 40, loop=True)

    # Laufen zum Tor beim Einlauf
    def arms(i, t):
        w = math.cos(2 * math.pi * (t - 0.02))
        return {"hfL": 1.0, "hfR": 1.0, "hrL": (0, 0, 0), "hrR": (0, 0, 0),
                "wL": (0.25, -0.18 - 0.22 * w, 1.00 + 0.07 * w), "wR": (-0.25, -0.18 + 0.22 * w, 1.00 - 0.07 * w),
                "eL": (0.5, 1, -0.3), "eR": (-0.5, 1, -0.3)}
    rig.bake("g_run-loop", gait(4.5, 20, 0.30, 0.22, 0.89, 0.022, 18, 10, 3, 0.08, 0.06, arms), 20, loop=True)

    # Ball rollt die Seite entlang: Bein raus, Knie folgt, im Schub der hinteren Fussspitze
    def shuffle_side(i, t):
        w = 2 * math.pi * t
        open_ = 0.5 - 0.5 * math.cos(w)
        push = max(math.sin(w), 0)
        d = dict(G)
        d["hip"] = (0.05 * open_ - 0.02, 0.03, 0.485 + 0.018 * push)
        d["hipR"] = (7, 3 + 5 * open_, -3 * open_)
        d["spine"] = (7, -2 * open_, 0)
        d["chest"] = (8, -3 - 4 * open_, 0)
        d["neck"] = (-8, 3 * open_, 0)
        d["head"] = (-10, 5 * open_, 0)
        d["fL"] = tuck(0.30 + 0.20 * open_, z=0.022 + 0.022 * push)
        d["fR"] = tuck(-0.34 + 0.05 * open_, y=BALL_Y + 0.04 * push, yaw=-14 * push)
        d["kL"] = (0.75, -1, -0.9)
        d["kR"] = (-0.45, -1, -0.9)
        d["wL"] = (0.46 + 0.05 * open_, -0.42, 0.72)
        d["wR"] = (-0.34 + 0.05 * open_, -0.44, 0.70)
        return d
    rig.bake("g_shuffle_L-loop", shuffle_side, 22, loop=True)
    rig.bake("g_shuffle_R-loop", lambda i, t: mirror(shuffle_side(i, t)), 22, loop=True)

    # Ball weit weg: auf den Fersen, Haende auf den Oberschenkeln, durchatmen
    relax = merge(G, hip=(0, 0.09, 0.43), hipR=(-2, 0, 0), spine=(3, 0, 0), chest=(3, 0, 0), neck=(-2, 0, 0), head=(-4, 0, 0),
                  wL=(0.25, -0.33, 0.40), wR=(-0.25, -0.33, 0.40), eL=(1, 0.5, -0.5), eR=(-1, 0.5, -0.5))
    def relaxed(i, t):
        a, b = math.sin(2 * math.pi * t), math.sin(2 * math.pi * t * 2)
        d = dict(relax)
        d["hip"] = (0.006 * a, 0.09, 0.43 + 0.006 * b)
        d["chest"] = (3 + 1.5 * b, 0, 1.5 * a)
        d["head"] = (-4, 0, 7 * math.sin(2 * math.pi * t + 0.7))
        return d
    rig.bake("g_relax-loop", relaxed, 120, loop=True)

    # Ball auf den Koerper: Knie zu, Arme zusammen, Oberkoerper rund um den Ball
    bo_m = merge(G, hip=(0, 0.01, 0.48), hipR=(10, 0, 0), chest=(11, 0, 0), wL=(0.20, -0.40, 0.70), wR=(-0.20, -0.40, 0.70), fL=tuck(0.25), fR=tuck(-0.25))
    bo = merge(G, hip=(0, 0.04, 0.46), hipR=(18, 0, 0), spine=(15, 0, 0), chest=(18, 0, 0), neck=(-16, 0, 0), head=(-18, 0, 0),
               fL=tuck(0.18), fR=tuck(-0.18), kL=(0.25, -1, -0.9), kR=(-0.25, -1, -0.9),
               wL=(0.13, -0.33, 0.66), wR=(-0.13, -0.33, 0.66), eL=(1, 0.3, -0.8), eR=(-1, 0.3, -0.8))
    clip_keys(rig, "g_save_body", [(0, G), (3, bo_m), (6, bo), (13, bo), (24, G)], 24)

    # Hueffthoch zur Seite: Hand aussen, Knie folgt, das Bein deckt darunter
    mi = merge(G, hip=(0.22, 0.0, 0.42), hipR=(2, 18, 6), spine=(2, 12, 5), chest=(4, 14, 8), neck=(-4, -10, 8), head=(-8, -14, 12),
               fL=(0.74, 0.02, 0.06, 82, 30, 60), kL=(1, 0, 0.8), fR=tuck(-0.16), kR=(-0.4, -1, -0.9),
               wL=(0.92, -0.22, 0.64), wR=(0.10, -0.44, 0.74), eL=(0.8, 0.6, 0.2), eR=(-0.9, 0.3, -0.5))
    mi_m = merge(G, hip=(0.11, 0.01, 0.46), hipR=(4, 9, 3), chest=(6, 7, 4), wL=(0.62, -0.34, 0.68), wR=(-0.12, -0.44, 0.72), fL=(0.52, 0.12, 0.05, 80, 16, 30))
    clip_keys(rig, "g_save_mid_L", [(0, G), (4, mi_m), (8, mi), (18, mi), (24, mi_m), (34, G)], 34)
    clip_keys(rig, "g_save_mid_R", [(0, G), (4, mirror(mi_m)), (8, mirror(mi)), (18, mirror(mi)), (24, mirror(mi_m)), (34, G)], 34)

    # Rueckpass darf nicht in die Hand: Mit dem Bein wegschieben
    ki = merge(G, hip=(0.06, -0.04, 0.44), hipR=(10, 6, 2), chest=(10, 4, 0), fL=(0.36, -0.42, 0.06, 74, 0, 10), kL=(0.5, -1, 0.3),
               wL=(0.46, -0.30, 0.58), wR=(-0.44, -0.34, 0.60))
    clip_keys(rig, "g_kick", [(0, G), (5, ki), (10, ki), (20, G)], 20)

    # Pfosten abdichten: seitlich am Boden, Bein und Koerper am Pfosten, die Hand schuetzt die Luecke
    po = merge(G, hip=(0.34, 0.06, 0.26), hipR=(10, 58, 6), spine=(6, 14, 4), chest=(8, 14, 6), neck=(-6, -28, 12), head=(-8, -30, 18),
               fL=(0.92, 0.10, 0.075, 82, 60, 86), kL=(1, 0, 1), fR=tuck(0.20, y=0.46), kR=(-0.2, -1, -0.8),
               wL=(0.78, -0.22, 0.42), wR=(0.34, -0.40, 0.30), eL=(0.8, 0.6, 0.4), eR=(-0.8, 0.3, -0.6))
    po_m = merge(lo_m, hip=(0.18, 0.04, 0.40))
    clip_keys(rig, "g_post_L", [(0, G), (5, po_m), (10, po), (40, po), (50, po_m), (60, G)], 60)
    clip_keys(rig, "g_post_R", [(0, G), (5, mirror(po_m)), (10, mirror(po)), (40, mirror(po)), (50, mirror(po_m)), (60, G)], 60)
    clip_keys(rig, "g_post", [(0, G), (5, po_m), (10, po), (40, po), (50, po_m), (60, G)], 60)

    # Abrollen: Ball flach mit der rechten Hand am Boden nach vorn
    r1 = merge(G, hip=(-0.06, 0.06, 0.52), hipR=(14, -4, -14), chest=(12, -2, -16), wR=(-0.40, 0.04, 0.46), wL=(0.30, -0.46, 0.70), head=(-12, 0, 16))
    r2 = merge(G, hip=(0.02, -0.08, 0.44), hipR=(26, 2, 8), spine=(14, 2, 6), chest=(16, 2, 10), neck=(-16, 0, 0), head=(-20, 0, -8),
               wR=(0.02, -0.80, 0.09), wL=(0.34, -0.30, 0.56), hrR=(10, 0, 0))
    clip_keys(rig, "g_roll", [(0, G), (9, r1), (13, r1), (18, r2), (24, r2), (40, G)], 40)

    # Aufstehen aus der tiefen Parade zurueck in die Grundstellung
    up = merge(G, hip=(0.04, 0.02, 0.54))
    clip_keys(rig, "g_getup_L", [(0, lo), (6, lo_m), (13, up), (20, G)], 20)
    clip_keys(rig, "g_getup_R", [(0, mirror(lo)), (6, mirror(lo_m)), (13, mirror(up)), (20, G)], 20)
