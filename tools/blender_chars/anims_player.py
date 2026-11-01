"""Alle Feldspieler-Clips. Griff: rechte Hand oben, linke Hand unten, Schaufel links (Linksschuetze).
Blick nach -Y, links = +X. Alle Schuesse gehen nach -Y: Die Figur steht quer dazu, rechte Schulter zum
Ziel, Gewicht wandert vom linken (hinteren) auf den rechten (vorderen) Fuss. Treffzeitpunkte stehen
in HITS und werden in player_visual.gd gespiegelt."""
import math
import numpy as np
from chars_lib import *

Z0 = 0.022     # Ballenhoehe auf dem Boden
HEEL_Z = 0.075 # Schaftende, wenn die Schaufel am Boden steht

# Treffzeitpunkt je Clip in Frames (30 fps)
HITS = {"slap": 22, "wrist": 14, "sweep": 20, "one_timer": 11, "backhand": 13, "zorro_shot": 12,
        "pass": 7, "pass_bh": 7, "tackle": 11, "bauer": 22}


def foot(x, y, pitch=0, yaw=0, z=Z0, roll=0):
    return (x, y, z, pitch, roll, yaw)


def T(yaw=0.0, pitch=40.0, roll=0.0, look=None):
    """Rumpf: Gesamtdrehung auf Becken, Wirbelsaeule und Brust verteilt, Kopf schaut nach -Y."""
    if look is None:
        look = -yaw * 0.9
    return dict(hipR=(pitch * 0.5, roll * 0.5, yaw * 0.5), spine=(pitch * 0.25, roll * 0.25, yaw * 0.25),
                chest=(pitch * 0.25, roll * 0.25, yaw * 0.25),
                neck=(-pitch * 0.38, -roll * 0.3, look * 0.4), head=(-pitch * 0.48, -roll * 0.4, look * 0.6))


def S(ball, hand, s=0.13, gL=0.27, sW=0.0):
    """Schaufel am Boden, Ballpunkt ball (x, y) liegt s hinter dem Schaftende auf der Schaufel."""
    b = np.array(ball[:2], float)
    d = b - np.array(hand[:2], float)
    d /= np.linalg.norm(d)
    h = b - d * s
    return dict(sH=(float(h[0]), float(h[1]), HEEL_Z), sR=tuple(hand), sT=(float(d[0]), float(d[1]), 0.0),
                sA=1.0, sG=1.0, sF=0.0, sW=sW, gL=gL)


def A(heel, hand, tip=(0.5, -0.5, 0.2), sa=0.0, gL=0.27, sW=0.0):
    """Schaufel in der Luft: heel = Schaftende, tip = Wunschrichtung der Spitze.
    Der Abstand Griff-Schaftende ist fest: Das Schaftende rutscht waagerecht auf diese Laenge."""
    hx, hy, hz = hand
    dz = hz - heel[2]
    r = math.sqrt(max(STICK_LEN_GRIP ** 2 - dz * dz, 0.01))
    ax, ay = heel[0] - hx, heel[1] - hy
    n = math.hypot(ax, ay) or 1.0
    heel = (hx + ax / n * r, hy + ay / n * r, heel[2])
    return dict(sH=tuple(heel), sR=tuple(hand), sT=tuple(tip), sA=sa, sG=0.0, sF=0.0, sW=sW, gL=gL)


def merge(base, *dicts, **kw):
    d = dict(base)
    for x in dicts:
        d.update(x)
    d.update(kw)
    return d


READY = merge(
    {"hip": (0.0, 0.05, 0.855), "fL": foot(0.20, -0.16, 0, 14), "fR": foot(-0.19, 0.11, 0, -12),
     "kL": (0.35, -1, 0), "kR": (-0.35, -1, 0), "eL": (0.5, 0.8, -0.4), "eR": (-1.0, 0.9, 0.1),
     "hfL": 0.0, "hfR": 0.0, "cL": (0, 0), "cR": (0, 0)},
    T(-4, 44, 2), **S((0.34, -0.86), (-0.13, -0.42, 0.75), gL=0.27))


def clip_keys(rig, name, keys, frames, loop=False):
    s = sampler_from_keys(keys, frames, loop=loop, base=DEFAULT)
    rig.bake(name, lambda i, t: s(i, t), frames, loop=loop)


# --- Gang ---------------------------------------------------------------------
def foot_cycle(phi, v, T_, duty, lift, yc, x, yaw, pk=1.0):
    """Ballenposition. phi=0: Aufsetzen. Standphase: Fuss laeuft exakt mit v nach hinten."""
    phi %= 1.0
    S_ = v * T_ * duty
    y_td, y_lo = yc - S_ / 2, yc + S_ / 2
    Ts = T_ * (1 - duty)
    sw = 1 - duty
    pts = [0, duty * 0.42, duty, duty + sw * 0.13, duty + sw * 0.5, duty + sw * 0.87, 1.0]
    pit = [0, 0, 44 * pk, 74 * pk, 40 * pk, -9 * pk, 0]
    pitch = float(np.interp(phi, pts, pit))
    if phi < duty:
        y = y_td + v * T_ * phi
        z = Z0 + 0.075 * math.sin(math.radians(max(pitch, 0)))
    else:
        u = (phi - duty) / (1 - duty)
        h00, h10, h01, h11 = 2*u**3-3*u**2+1, u**3-2*u**2+u, -2*u**3+3*u**2, u**3-u**2
        y = h00 * y_lo + h10 * v * Ts * 0.8 + h01 * y_td + h11 * v * Ts * 1.0
        z0 = Z0 + 0.075 * math.sin(math.radians(max(pitch, 0)))
        z = z0 + lift * math.sin(math.pi * u ** 0.75) ** 1.2
    return (x, y, z, pitch, 0, yaw)


def gait(v, T_frames, duty, lift, hip_z, bob, lean, yaw, roll, foot_x, yc, stick_fn, hip_y=0.05, chest_k=0.85, pk=1.0, wide=0.0):
    """Lauf. t=0: linker Fuss setzt auf. Alle Laufclips teilen diese Phase, damit sie mischbar sind."""
    T_ = T_frames / FPS

    def sample(i, t):
        fL = foot_cycle(t, v, T_, duty, lift, yc, foot_x + wide, 6, pk)
        fR = foot_cycle(t + 0.5, v, T_, duty, lift, yc, -foot_x - wide, -6, pk)
        c1 = math.cos(2 * math.pi * (t - 0.03))
        s1 = math.cos(2 * math.pi * (t - duty / 2))
        z = hip_z - bob * math.cos(4 * math.pi * (t - duty / 2))
        d = {
            "hip": (0.016 * s1, hip_y, z),
            "hipR": (lean * 0.5, -roll * s1, -yaw * c1),
            "spine": (lean * 0.25, roll * 0.5 * s1, yaw * 0.6 * c1),
            "chest": (lean * 0.25, 0, yaw * chest_k * c1),
            "neck": (-lean * 0.38, 0, 0), "head": (-lean * 0.48, 0, 0),
            "fL": fL, "fR": fR, "kL": (0.12, -1, 0.05), "kR": (-0.12, -1, 0.05),
            "eL": (0.7, 0.9, 0), "eR": (-1.0, 0.8, 0),
        }
        d.update(stick_fn(i, t))
        return d
    return sample


def reverse(fn, hip_y=None):
    """Rueckwaerts: derselbe Lauf, Phase gespiegelt."""
    def sample(i, t):
        d = fn(i, (1 - t) % 1.0)
        return d
    return sample


def strafe(sign, v, T_frames, stick_fn, hip_z=0.85, lean=30):
    """Seitwaerts: Fuehrungsfuss greift, der andere folgt, die Beine kreuzen nicht. sign +1 nach links."""
    T_ = T_frames / FPS
    duty, lag = 0.46, 0.36

    def track(phi, x0):
        phi %= 1.0
        S_ = v * T_ * duty
        a, b = x0 + S_ / 2, x0 - S_ / 2
        if phi < duty:
            return a - v * T_ * phi, Z0
        u = (phi - duty) / (1 - duty)
        k = u * u * (3 - 2 * u)
        return b + (a - b) * k, Z0 + 0.075 * math.sin(math.pi * u)

    def sample(i, t):
        lead, trail = (("fL", "fR") if sign > 0 else ("fR", "fL"))
        xl, zl = track(t, 0.27)
        xt, zt = track(t - lag, -0.05)
        fd = {lead: (sign * xl, -0.06 * sign, zl, 0, 0, sign * 20), trail: (sign * xt, 0.06 * sign, zt, 0, 0, sign * -8)}
        d = {"hip": (sign * 0.10 + sign * 0.012 * math.cos(2 * math.pi * t), 0.05, hip_z - 0.014 * math.cos(4 * math.pi * t)),
             "kL": (0.45, -1, 0), "kR": (-0.45, -1, 0), "eL": (0.6, 0.9, -0.2), "eR": (-1.0, 0.8, 0)}
        d.update(T(-sign * 6, lean, sign * 3))
        d.update(fd)
        d.update(stick_fn(i, t))
        return d
    return sample


# --- Stockhaltungen im Lauf ---------------------------------------------------------------
def carry(k):
    """Ohne Ball: Stock locker vor dem Koerper, beidhaendig, Schaufel knapp ueber dem Boden."""
    def fn(i, t):
        w = math.sin(2 * math.pi * t)
        return {"sF": 1.0, "sA": 0.4, "sG": 0.0, "sW": 0.0, "sR": (-0.16, -0.24, 1.06 + 0.01 * w),
                "sH": (0.46 + k * w, -0.62, 0.60 + 0.02 * w), "sT": (0.6, -1, -0.1), "gL": 0.27, "hfL": 0.0, "hfR": 0.0}
    return fn


def pump(i, t):
    """Sprint ohne Ball: Stock in der oberen Hand, der freie Arm pumpt."""
    w = math.cos(2 * math.pi * (t - 0.02))
    return {"sF": 1.0, "sA": 0.5, "sG": 0.0, "sW": 0.0, "gL": 0.27, "hfL": 1.0, "hfR": 0.0,
            "wL": (0.235, -0.10 - 0.24 * w, 1.14 + 0.09 * w), "eL": (0.5, 1.0, -0.2), "hrL": (0, 0, 0),
            "sR": (-0.27, -0.16 + 0.17 * w, 1.03 + 0.05 * w), "sH": (0.14, -0.66 + 0.16 * w, 0.66), "sT": (0.7, -1, 0.2)}


def dribble(amp, reach=-0.84, hand_z=0.75):
    """Mit Ball: Schaufel am Boden, Ball pendelt zwischen Vorhand und Rueckhand."""
    def fn(i, t):
        w = math.sin(2 * math.pi * t)
        x = 0.16 + amp * w
        d = S((x + 0.08, reach - 0.02 * abs(w)), (-0.10 + 0.34 * amp * w, -0.42, hand_z + 0.012 * abs(w)), gL=0.27)
        d.update({"hfL": 0.0, "hfR": 0.0})
        return d
    return fn


def add_locomotion(rig):
    # idle: Atmen und Gewichtsverlagern, Schaufel am Boden
    def idle(amp_body, base):
        def fn(i, t):
            a, b = math.sin(2 * math.pi * t), math.sin(4 * math.pi * t)
            d = dict(base)
            h = base["hip"]
            d["hip"] = (h[0] + amp_body * a, h[1], h[2] + 0.005 * b)
            c = base["chest"]
            d["chest"] = (c[0] + 1.0 * b, c[1], c[2] + 1.2 * a)
            hd = base["head"]
            d["head"] = (hd[0], hd[1], hd[2] + 5 * math.sin(2 * math.pi * t + 1))
            sR = base["sR"]
            d["sR"] = (sR[0] + 0.008 * a, sR[1], sR[2] + 0.004 * b)
            return d
        return fn
    rig.bake("idle-loop", idle(0.012, READY), 60, loop=True)
    D = 0.24
    # Ohne Ball. walk/jog/run/sprint teilen die Phase, Schrittlaengen stehen in player_visual.gd
    rig.bake("walk-loop", gait(1.5, 26, 0.60, 0.075, 0.895, 0.012, 22, 7, 2.5, 0.09, 0.07, carry(0.015), pk=0.6), 26, loop=True)
    rig.bake("jog-loop", gait(3.0, 22, 0.36, 0.17, 0.875, 0.020, 26, 9, 3.5, 0.08, 0.08, carry(0.025)), 22, loop=True)
    rig.bake("run-loop", gait(5.0, 20, 0.27, 0.27, 0.885, 0.024, 30, 11, 4, 0.075, 0.09, carry(0.03)), 20, loop=True)
    rig.bake("sprint-loop", gait(7.0, 17, 0.225, 0.34, 0.885, 0.028, 36, 13, 4, 0.07, 0.12, pump, hip_y=0.08, chest_k=1.0), 17, loop=True)
    rig.bake("strafe_L-loop", strafe(1, 2.6, 20, carry(0.01)), 20, loop=True)
    rig.bake("strafe_R-loop", strafe(-1, 2.6, 20, carry(0.01)), 20, loop=True)
    rig.bake("back-loop", reverse(gait(3.0, 22, 0.40, 0.11, 0.87, 0.016, 24, 6, 3, 0.10, 0.02, carry(0.02), pk=0.6)), 22, loop=True)
    # Mit Ball: niedriger, beide Haende am Stock, Bewegung aus den Handgelenken
    rig.bake("d_idle-loop", idle(0.010, READY), 60, loop=True)
    rig.bake("d_walk-loop", gait(1.5, 26, 0.60, 0.07, 0.865, 0.010, 40, 5, 2, 0.095, 0.05, dribble(0.10), pk=0.6), 26, loop=True)
    rig.bake("dribble-loop", gait(3.0, 22, 0.36, 0.15, 0.855, 0.016, 42, 7, 3, 0.09, 0.05, dribble(D), chest_k=0.5), 22, loop=True)
    rig.bake("d_run-loop", gait(5.0, 20, 0.28, 0.21, 0.86, 0.020, 44, 8, 3.5, 0.085, 0.07, dribble(0.18, -0.92), chest_k=0.5), 20, loop=True)
    rig.bake("d_sprint-loop", gait(7.0, 17, 0.235, 0.27, 0.865, 0.024, 46, 9, 3.5, 0.08, 0.09, dribble(0.12, -0.98), chest_k=0.5), 17, loop=True)
    rig.bake("d_strafe_L-loop", strafe(1, 2.6, 20, dribble(0.10), lean=40), 20, loop=True)
    rig.bake("d_strafe_R-loop", strafe(-1, 2.6, 20, dribble(0.10), lean=40), 20, loop=True)
    rig.bake("d_back-loop", reverse(gait(3.0, 22, 0.40, 0.10, 0.855, 0.014, 36, 5, 3, 0.10, 0.0, dribble(0.12), pk=0.6)), 22, loop=True)


# --- Antritt und Abbremsen mit wechselnder Geschwindigkeit ------------------------------
def planted(s_at, steps, x, yaw, lift=0.13):
    """Fuss aus Standphasen: steps = [(von, bis, y lokal beim Aufsetzen)]. s_at(f) = gelaufene Strecke."""
    def f(i):
        for k, (a, b, y0) in enumerate(steps):
            if a <= i <= b:
                y = y0 + s_at(i) - s_at(a)
                u = (i - a) / max(b - a, 1)
                p = 34 * max(u - 0.55, 0) / 0.45
                return (x, y, Z0 + 0.075 * math.sin(math.radians(p)), p, 0, yaw)
            if k + 1 < len(steps) and b < i < steps[k + 1][0]:
                a2, b2, y2 = steps[k + 1]
                y1 = y0 + s_at(b) - s_at(a)
                u = (i - b) / (a2 - b)
                k_ = u * u * (3 - 2 * u)
                y = y1 + (y2 - y1) * k_
                return (x, y, Z0 + lift * math.sin(math.pi * u), 50 * (1 - u) - 6 * u, 0, yaw)
        y0 = steps[0][2]
        return (x, y0, Z0, 0, 0, yaw)
    return f


def add_transitions(rig):
    # Antritt: tief, kurze harte Schritte, 0 auf 5,5 m/s in 16 Frames
    a = 5.5 / (16 / FPS)

    def s1(f):
        t = f / FPS
        return 0.5 * a * t * t if f <= 16 else 0.5 * a * (16 / FPS) ** 2 + 5.5 * (t - 16 / FPS)
    fL = planted(s1, [(0, 8, -0.16), (14, 18, -0.34)], 0.13, 6)
    fR = planted(s1, [(0, 4, 0.12), (9, 15, -0.26)], -0.13, -6)

    def burst(i, t):
        k = min(i / 8, 1)
        d = {"hip": (0.0, 0.05 - 0.04 * k, 0.82 + 0.03 * max(i - 8, 0) / 10), "fL": fL(i), "fR": fR(i),
             "kL": (0.2, -1, 0), "kR": (-0.2, -1, 0), "eL": (0.5, 0.8, -0.4), "eR": (-1.0, 0.9, 0.1),
             "hfL": 0.0, "hfR": 0.0}
        d.update(T(-5 * math.sin(i * 0.5), 44 + 12 * k, 0))
        d.update(S((0.30, -0.92), (-0.10, -0.46, 0.76)))
        return d
    rig.bake("burst", burst, 18)
    # Abbremsen: Koerper richtet sich auf, Beine nach vorn, Fuesse greifen
    v0, b_ = 6.0, 6.0 / (14 / FPS)

    def s2(f):
        t = min(f, 14) / FPS
        return v0 * t - 0.5 * b_ * t * t
    gL = planted(s2, [(0, 8, -0.62), (15, 20, 0.12)], 0.18, 12, lift=0.07)
    gR = planted(s2, [(0, 1, 0.45), (7, 20, -0.42)], -0.18, -12, lift=0.09)

    def brake(i, t):
        k = min(i / 7, 1)
        r = max(i - 14, 0) / 6
        d = {"hip": (0.0, 0.10 - 0.10 * k + 0.05 * r, 0.83 + 0.025 * r), "fL": gL(i), "fR": gR(i),
             "kL": (0.3, -1, 0), "kR": (-0.3, -1, 0), "eL": (0.5, 0.8, -0.4), "eR": (-1.0, 0.9, 0.1),
             "hfL": 0.0, "hfR": 0.0}
        d.update(T(0, 14 + 20 * min(i / 12, 1) + 10 * r, 0))
        d.update(S((0.34, -0.78 - 0.08 * r), (-0.13, -0.32 - 0.10 * r, 0.80 - 0.05 * r)))
        return d
    rig.bake("brake", brake, 20)
    # Richtungswechsel: Aussenfuss greift weit, Becken faellt in die neue Richtung
    def cut(sign):
        o, i_ = ("fR", "fL") if sign > 0 else ("fL", "fR")
        base = merge(READY, T(0, 42))
        p1 = merge(base, T(sign * 10, 44, sign * 10), **{o: foot(-sign * 0.44, -0.02, 0, -sign * 24)}, hip=(-sign * 0.14, 0.04, 0.80),
                   kL=(sign * 0.5, -1, 0), kR=(sign * 0.5, -1, 0))
        p2 = merge(p1, T(sign * 18, 46, sign * 14), hip=(sign * 0.02, 0.0, 0.81),
                   **{i_: foot(sign * 0.30, -0.26, 8, sign * 30, z=0.05)})
        p3 = merge(p2, T(sign * 8, 44, sign * 4), hip=(sign * 0.12, 0.02, 0.84),
                   **{o: foot(-sign * 0.10, 0.20, 40, -sign * 6, z=0.09)})
        return [(0, base), (4, p1), (8, p2), (12, p3), (18, READY)]
    clip_keys(rig, "cut_L", cut(1), 18)
    clip_keys(rig, "cut_R", cut(-1), 18)


# --- Schuesse --------------------------------------------------------------------------
STANCE = dict(fL=foot(0.32, 0.14, 0, 44), fR=foot(-0.11, -0.30, 0, 26), kL=(0.5, -1, 0.1), kR=(0.1, -1, 0.1))
STANCE_BH = dict(fL=foot(0.14, -0.30, 0, -22), fR=foot(-0.32, 0.12, 0, -40), kL=(-0.1, -1, 0.1), kR=(-0.5, -1, 0.1))


def add_shots(rig):
    set_ = merge(READY, STANCE, T(30, 42), **S((0.50, -0.40), (-0.08, -0.34, 0.78)), hip=(0.08, 0.02, 0.84))
    # --- slap: Ausholen und Durchschwung unter Hueftkante, Schaufel trifft kurz vor dem Ball den Boden
    top = merge(set_, T(62, 32), hip=(0.17, 0.07, 0.83), fR=foot(-0.11, -0.30, 22, 26, z=0.04),
                **A((0.84, 0.28, 0.56), (0.03, -0.10, 1.00), (0.6, 0.5, 0.45), gL=0.25), eL=(0.2, 0.3, -1), eR=(-0.8, 0.9, 0.3))
    top2 = merge(top, T(66, 31), hip=(0.18, 0.08, 0.825), sH=(0.86, 0.33, 0.60))
    down = merge(top, T(36, 40), hip=(0.09, -0.02, 0.80), fR=foot(-0.11, -0.30, 0, 26),
                 **A((0.72, -0.20, 0.20), (-0.01, -0.28, 0.86), (0.6, -0.4, -0.1), sa=0.4, gL=0.26), eL=(0.8, 0.5, -0.4), eR=(-1.0, 0.9, 0.1))
    ground = merge(down, T(20, 44), hip=(0.05, -0.08, 0.785), **S((0.58, -0.40), (-0.05, -0.34, 0.76), gL=0.27))
    hit = merge(ground, T(-2, 46), hip=(-0.01, -0.13, 0.78), **S((0.42, -0.68), (-0.08, -0.42, 0.74), gL=0.27),
                fL=foot(0.32, 0.14, 26, 44, z=0.05))
    fol = merge(hit, T(-30, 34), hip=(-0.08, -0.20, 0.82), fL=foot(0.28, 0.06, 52, 40, z=0.10),
                **A((-0.16, -1.02, 0.46), (-0.18, -0.46, 0.92), (-0.7, -0.6, 0.35), gL=0.25), eL=(0.8, 0.7, -0.2))
    fol2 = merge(fol, hip=(-0.09, -0.22, 0.83), sH=(-0.20, -1.00, 0.50))
    clip_keys(rig, "slap", [(0, READY), (7, set_), (14, top), (17, top2), (20, down), (21, ground), (22, hit), (26, fol), (33, fol2), (46, READY)], 46)

    # --- wrist: ansatzlos, Ball bleibt am Boden, Handgelenke klappen am Ende
    w1 = merge(set_, T(22, 44), **S((0.56, -0.26), (-0.06, -0.36, 0.77)))
    w2 = merge(w1, T(34, 44), hip=(0.13, 0.05, 0.825), **S((0.68, 0.02), (0.00, -0.30, 0.76)))
    w3 = merge(w2, T(16, 44), hip=(0.05, -0.05, 0.815), **S((0.54, -0.40), (-0.05, -0.36, 0.76)))
    w4 = merge(w3, T(-8, 44), hip=(-0.02, -0.13, 0.81), **S((0.36, -0.74), (-0.08, -0.46, 0.76)), fL=foot(0.32, 0.14, 24, 44, z=0.05))
    w5 = merge(w4, T(-22, 36), hip=(-0.05, -0.18, 0.83), fL=foot(0.29, 0.08, 44, 42, z=0.08),
               **A((0.02, -1.04, 0.32), (-0.13, -0.52, 0.92), (-0.5, -0.8, 0.3), gL=0.26))
    w6 = merge(w5, sH=(-0.03, -1.03, 0.34))
    clip_keys(rig, "wrist", [(0, READY), (4, w1), (9, w2), (12, w3), (14, w4), (18, w5), (24, w6), (34, READY)], 34)

    # --- sweep: Ball liegt lange an der Schaufel, weiter Bogen von hinten nach vorn
    sw1 = merge(set_, T(44, 40), hip=(0.15, 0.08, 0.83), **S((0.76, 0.30), (0.05, -0.20, 0.78)))
    sw2 = merge(sw1, T(30, 42), hip=(0.11, 0.0, 0.82), **S((0.68, -0.08), (0.00, -0.30, 0.76)))
    sw3 = merge(sw2, T(10, 44), hip=(0.03, -0.09, 0.81), **S((0.50, -0.50), (-0.05, -0.40, 0.75)))
    sw4 = merge(sw3, T(-8, 44), hip=(-0.03, -0.15, 0.80), **S((0.32, -0.84), (-0.08, -0.48, 0.75)), fL=foot(0.32, 0.14, 28, 44, z=0.055))
    sw5 = merge(sw4, T(-24, 36), hip=(-0.07, -0.20, 0.83), fL=foot(0.28, 0.06, 48, 40, z=0.09),
                **A((-0.06, -1.08, 0.36), (-0.15, -0.52, 0.92), (-0.6, -0.7, 0.3), gL=0.26))
    clip_keys(rig, "sweep", [(0, READY), (6, set_), (11, sw1), (15, sw2), (18, sw3), (20, sw4), (25, sw5), (31, merge(sw5, sH=(-0.10, -1.06, 0.38))), (42, READY)], 42)

    # --- one_timer: Stock schon hinten, der Schwung trifft den ankommenden Ball
    o0 = merge(set_, T(38, 40), hip=(0.13, 0.05, 0.83), **A((0.78, 0.04, 0.26), (0.01, -0.26, 0.86), (0.7, -0.1, 0.25), sa=0.2, gL=0.26))
    o1 = merge(o0, T(46, 38), hip=(0.15, 0.07, 0.83), sH=(0.82, 0.14, 0.34), sR=(0.02, -0.20, 0.90))
    o2 = merge(o1, T(14, 44), hip=(0.05, -0.05, 0.80), **S((0.56, -0.40), (-0.05, -0.36, 0.76)))
    o3 = merge(o2, T(-6, 46), hip=(-0.01, -0.13, 0.785), **S((0.40, -0.70), (-0.08, -0.43, 0.75)), fL=foot(0.32, 0.14, 26, 44, z=0.05))
    o4 = merge(o3, T(-28, 35), hip=(-0.07, -0.20, 0.82), fL=foot(0.28, 0.07, 50, 40, z=0.10),
               **A((-0.10, -1.04, 0.44), (-0.16, -0.48, 0.92), (-0.7, -0.6, 0.3), gL=0.25))
    # Bereitstellung fuer den Direktschuss: Stock hinten, Blick zum Pass
    rig.bake("ot_ready-loop", lambda i, t: merge(o0, sR=(0.01, -0.26, 0.86 + 0.012 * math.sin(2 * math.pi * t))), 30, loop=True)
    clip_keys(rig, "one_timer", [(0, o0), (5, o1), (9, o2), (11, o3), (15, o4), (21, merge(o4, sH=(-0.14, -1.02, 0.47))), (32, READY)], 32)

    # --- backhand: Ball rechts, linke Schulter zum Ziel, Schaufelruecken schiebt
    b0 = merge(READY, STANCE_BH, T(-28, 42), hip=(-0.07, 0.03, 0.84), **S((-0.46, -0.30), (0.06, -0.34, 0.77)))
    b1 = merge(b0, T(-46, 42), hip=(-0.13, 0.06, 0.825), **S((-0.62, 0.08), (0.12, -0.26, 0.76)), eL=(0.9, 0.3, -0.6))
    b2 = merge(b1, T(-24, 44), hip=(-0.05, -0.05, 0.815), **S((-0.50, -0.38), (0.06, -0.34, 0.76)))
    b3 = merge(b2, T(4, 44), hip=(0.02, -0.13, 0.81), **S((-0.32, -0.74), (0.02, -0.44, 0.76)), fR=foot(-0.32, 0.12, 24, -40, z=0.05))
    b4 = merge(b3, T(20, 36), hip=(0.05, -0.17, 0.83), fR=foot(-0.29, 0.06, 44, -36, z=0.08),
               **A((-0.08, -1.02, 0.30), (0.04, -0.50, 0.92), (0.3, -0.9, 0.2), gL=0.26))
    clip_keys(rig, "backhand", [(0, READY), (5, b0), (9, b1), (11, b2), (13, b3), (17, b4), (22, merge(b4, sH=(-0.06, -1.02, 0.32))), (34, READY)], 34)

    # --- shot_fake: wie der Schlagschuss angelegt, Schwung bricht ab, Ball wird seitlich mitgenommen
    f1 = merge(set_, T(48, 36), hip=(0.14, 0.05, 0.835), **A((0.78, 0.12, 0.38), (0.02, -0.18, 0.92), (0.6, 0.2, 0.3), gL=0.26), eL=(0.4, 0.4, -0.8))
    f2 = merge(f1, T(26, 42), hip=(0.09, 0.0, 0.81), **S((0.60, -0.24), (-0.03, -0.34, 0.76)), eL=(0.5, 0.8, -0.4))
    f3 = merge(f2, T(-6, 44), hip=(-0.06, -0.04, 0.82), **S((0.10, -0.74), (-0.12, -0.42, 0.75)))
    clip_keys(rig, "shot_fake", [(0, READY), (5, set_), (11, f1), (14, f1), (17, f2), (22, f3), (32, READY)], 32)


# --- Paesse und Ballannahme -----------------------------------------------------------------
def add_passes(rig):
    p1 = merge(READY, T(16, 44), hip=(0.05, 0.05, 0.84), **S((0.62, -0.32), (-0.04, -0.38, 0.76)))
    p2 = merge(p1, T(0, 44), hip=(0.01, 0.0, 0.84), **S((0.40, -0.78), (-0.11, -0.44, 0.75)))
    p3 = merge(p2, T(-14, 42), hip=(-0.04, -0.03, 0.845), **S((0.04, -1.00), (-0.22, -0.46, 0.75)))
    clip_keys(rig, "pass", [(0, READY), (4, p1), (7, p2), (11, p3), (15, p3), (24, READY)], 24)
    q1 = merge(READY, T(-22, 44), hip=(-0.05, 0.05, 0.84), **S((-0.54, -0.36), (0.06, -0.38, 0.76)))
    q2 = merge(q1, T(-8, 44), hip=(-0.02, 0.0, 0.84), **S((-0.34, -0.78), (0.02, -0.44, 0.75)))
    q3 = merge(q2, T(8, 42), hip=(0.03, -0.03, 0.845), **S((-0.02, -1.00), (-0.06, -0.48, 0.75)))
    clip_keys(rig, "pass_bh", [(0, READY), (4, q1), (7, q2), (11, q3), (15, q3), (24, READY)], 24)
    r1 = merge(READY, T(8, 40), hip=(0.02, 0.0, 0.85), **S((0.44, -0.98), (-0.08, -0.48, 0.77)))
    r2 = merge(r1, T(14, 46), hip=(0.04, 0.05, 0.82), **S((0.44, -0.58), (-0.06, -0.36, 0.76)))
    clip_keys(rig, "receive", [(0, READY), (4, r1), (9, r2), (13, r2), (22, READY)], 22)
    s1 = merge(READY, T(-14, 40), hip=(-0.03, 0.0, 0.85), **S((-0.32, -0.98), (0.04, -0.46, 0.77)))
    s2 = merge(s1, T(-22, 46), hip=(-0.05, 0.05, 0.82), **S((-0.40, -0.56), (0.06, -0.36, 0.76)))
    clip_keys(rig, "receive_bh", [(0, READY), (4, s1), (9, s2), (13, s2), (22, READY)], 22)


# --- Moves -----------------------------------------------------------------------------------
def zorro_pose(t):
    """Tragen: Ball liegt in der Spitze, Vorhand nach oben, Schlaeger zieht ein S vor dem Koerper."""
    w, w2 = math.sin(2 * math.pi * t), math.sin(4 * math.pi * t)
    d = merge(READY, T(-14 * w, 34, 0), hip=(0.05 * w, 0.03, 0.86))
    d.update(A((0.10 + 0.34 * w, -0.70 + 0.08 * w2, 0.47 + 0.025 * math.cos(2 * math.pi * t)),
               (-0.10 + 0.14 * w, -0.34, 1.02), (0.75 + 0.5 * math.cos(2 * math.pi * t), -0.45, 0.28), sa=0.0, gL=0.25,
               sW=62 + 12 * math.cos(2 * math.pi * t)))
    return d


def add_moves(rig):
    # --- zorro_lift: Spitze ueber den Ball, abrollen, Ball rutscht in die Tasche, anheben
    z0 = merge(READY, T(6, 52), hip=(0.03, 0.04, 0.80), **S((0.34, -0.72), (-0.10, -0.40, 0.66)))
    z1 = merge(z0, T(8, 54), hip=(0.03, 0.03, 0.785), **S((0.40, -0.70), (-0.08, -0.38, 0.65), sW=32))
    z2 = merge(z1, **A((0.24, -0.62, 0.125), (-0.08, -0.36, 0.74), (0.9, -0.5, 0.05), gL=0.26, sW=58))
    z3 = merge(z2, T(4, 44), hip=(0.02, 0.03, 0.83), **A((0.17, -0.68, 0.32), (-0.09, -0.34, 0.92), (0.85, -0.5, 0.2), gL=0.25, sW=64))
    c0 = zorro_pose(0)
    clip_keys(rig, "zorro_lift", [(0, READY), (6, z0), (10, z1), (14, z2), (20, z3), (27, c0)], 27)
    # --- zorro_carry: Lauf kommt zur Laufzeit aus der Fortbewegung, hier nur Rumpf, Arme, Schlaeger
    rig.bake("zorro_carry-loop", lambda i, t: zorro_pose(t), 36, loop=True)
    # --- zorro_shot: Schlaeger zieht nach hinten, peitscht vorbei, Ball fliegt aus der Spitze
    s1 = merge(c0, STANCE, T(50, 34), hip=(0.13, 0.05, 0.84), **A((0.66, 0.08, 0.44), (0.00, -0.18, 1.04), (0.7, 0.3, 0.22), gL=0.25, sW=70))
    s2 = merge(s1, T(22, 40), hip=(0.07, -0.05, 0.82), **A((0.56, -0.42, 0.42), (-0.04, -0.34, 1.0), (0.7, -0.5, 0.15), gL=0.25, sW=56))
    s3 = merge(s2, T(-6, 42), hip=(0.0, -0.13, 0.81), fL=foot(0.32, 0.14, 26, 44, z=0.05),
               **A((0.26, -0.82, 0.42), (-0.10, -0.42, 0.98), (0.6, -0.8, 0.15), gL=0.25, sW=34))
    s4 = merge(s3, T(-26, 34), hip=(-0.07, -0.20, 0.83), fL=foot(0.28, 0.06, 48, 40, z=0.09),
               **A((-0.14, -1.0, 0.50), (-0.17, -0.48, 0.98), (-0.7, -0.6, 0.3), gL=0.25, sW=0))
    clip_keys(rig, "zorro_shot", [(0, c0), (6, s1), (10, s2), (12, s3), (16, s4), (22, s4), (34, READY)], 34)

    # --- tunnel: Beine weit, Ball wandert unter dem Koerper durch nach hinten
    t0 = merge(READY, T(0, 54), hip=(0.0, 0.08, 0.80), fL=foot(0.36, -0.10, 0, 22), fR=foot(-0.36, -0.06, 0, -22),
               kL=(0.7, -1, 0), kR=(-0.7, -1, 0), **S((0.14, -0.70), (-0.06, -0.34, 0.66)))
    t1 = merge(t0, T(0, 62), hip=(0.0, 0.14, 0.76), **S((0.06, -0.34), (-0.05, -0.20, 0.60), gL=0.24))
    t2 = merge(t1, T(0, 68), hip=(0.0, 0.20, 0.74), **S((0.0, 0.06), (-0.03, -0.12, 0.47), gL=0.22))
    t3 = merge(t1, T(0, 52), hip=(0.0, 0.08, 0.80), **S((0.28, -0.50), (-0.08, -0.32, 0.68)))
    clip_keys(rig, "tunnel", [(0, READY), (6, t0), (11, t1), (15, t2), (19, t2), (24, t3), (32, READY)], 32)

    # --- drag: Ball seitlich vorbeiziehen, Vorhand auf Rueckhand, Koerper verlagert sich mit
    d0 = merge(READY, T(14, 44), hip=(0.10, 0.04, 0.83), fL=foot(0.28, -0.14, 0, 18), **S((0.62, -0.58), (-0.03, -0.38, 0.75)))
    d1 = merge(d0, T(-6, 46), hip=(-0.02, 0.0, 0.82), **S((0.10, -0.86), (-0.11, -0.46, 0.74)))
    d2 = merge(d1, T(-24, 46), hip=(-0.14, -0.02, 0.82), fR=foot(-0.34, 0.02, 0, -20), **S((-0.48, -0.64), (0.03, -0.40, 0.75)))
    d3 = merge(d2, fL=foot(0.12, -0.20, 10, 8, z=0.05), hip=(-0.16, -0.08, 0.84))
    clip_keys(rig, "drag", [(0, READY), (5, d0), (9, d1), (14, d2), (20, d3), (30, READY)], 30)
    clip_keys(rig, "pen_fake_R", [(0, READY), (4, d0), (8, d1), (13, d2), (18, d3), (26, READY)], 26)
    e0 = merge(READY, T(-18, 44), hip=(-0.09, 0.04, 0.83), fR=foot(-0.28, 0.0, 0, -18), **S((-0.40, -0.66), (0.03, -0.40, 0.75)))
    e1 = merge(e0, T(0, 46), hip=(0.0, 0.0, 0.82), **S((0.10, -0.86), (-0.11, -0.46, 0.74)))
    e2 = merge(e1, T(20, 46), hip=(0.13, -0.02, 0.82), fL=foot(0.36, -0.08, 0, 22), **S((0.66, -0.50), (-0.03, -0.38, 0.75)))
    e3 = merge(e2, fR=foot(-0.10, -0.08, 10, -6, z=0.05), hip=(0.15, -0.06, 0.84))
    clip_keys(rig, "pen_fake_L", [(0, READY), (4, e0), (8, e1), (13, e2), (18, e3), (26, READY)], 26)

    # --- bauer: enge Kurve um den Pfosten, Koerpervorlage, Schaufel fuehrt, kurzes Reinschieben
    u0 = merge(READY, T(18, 50, 12), hip=(0.06, 0.02, 0.82), **S((0.72, -0.20), (0.0, -0.34, 0.70), gL=0.25))
    u1 = merge(u0, T(26, 54, 16), hip=(0.09, 0.0, 0.80), **S((0.76, -0.40), (0.02, -0.38, 0.68), gL=0.25))
    u2 = merge(u1, T(12, 56, 12), hip=(0.05, -0.06, 0.79), **S((0.60, -0.64), (-0.02, -0.46, 0.67), gL=0.25))
    u3 = merge(u2, T(-8, 54, 4), hip=(-0.01, -0.12, 0.79), **S((0.36, -0.92), (-0.08, -0.52, 0.68), gL=0.25))
    u4 = merge(u3, T(-14, 50, 0), hip=(-0.02, -0.14, 0.80), **S((0.26, -1.04), (-0.10, -0.56, 0.70), gL=0.25))
    clip_keys(rig, "bauer", [(0, READY), (6, u0), (13, u1), (18, u2), (22, u3), (27, u4), (34, u4), (44, READY)], 44)

    # --- spin: volle Drehung um den rechten Fuss, Ball klebt an der Schaufel
    def rot(v, a):
        c, s = math.cos(a), math.sin(a)
        return (c * v[0] - s * v[1], s * v[0] + c * v[1]) + tuple(v[2:])

    def spin(i, t):
        ease = t * t * (3 - 2 * t)
        ang = 360.0 * ease
        a = math.radians(ang)
        d = merge(READY, T(0, 46, 8 * math.sin(math.pi * t)), hip=(0.0, 0.02, 0.81 + 0.02 * math.sin(math.pi * t)))
        d.update(S((0.42, -0.72), (-0.04, -0.36, 0.72)))
        for k in ("hip", "sR", "sH", "sT", "kL", "kR", "eL", "eR"):
            d[k] = rot(d[k], a)
        hr = d["hipR"]
        d["hipR"] = (hr[0], hr[1], hr[2] + ang)
        # Rechter Fuss dreht auf dem Ballen, linker greift in drei Schritten um ihn herum
        fr = foot(-0.10, 0.02, 0, -6)
        d["fR"] = rot((fr[0], fr[1]), a) + (Z0, 8, 0, -6 + ang)
        n = 3.0
        st = ease * n
        k = int(min(st, n - 1e-6))
        u = st - k
        u2 = max((u - 0.25) / 0.75, 0)
        step = (k + u2 * u2 * (3 - 2 * u2)) / n
        al = math.radians(360 * step)
        p = rot((0.30, -0.10), al)
        d["fL"] = (p[0], p[1], Z0 + 0.09 * math.sin(math.pi * u2), 10 * math.sin(math.pi * u2), 0, 14 + 360 * step)
        return d
    rig.bake("spin", spin, 28)


# --- Zweikampf, Standards, Jubel ----------------------------------------------------------------
def add_contact(rig):
    t_lung = merge(READY, T(6, 52), hip=(0.03, -0.14, 0.78), fL=foot(0.20, -0.48, 0, 8), fR=foot(-0.20, 0.32, 0, -18),
                   **S((0.14, -1.16), (-0.08, -0.56, 0.70)))
    t_back = merge(t_lung, T(18, 54), **S((0.54, -1.02), (-0.02, -0.52, 0.70)))
    t_fwd = merge(t_lung, T(-8, 54), **S((-0.30, -1.10), (-0.12, -0.56, 0.70)))
    clip_keys(rig, "tackle", [(0, READY), (6, t_back), (11, t_fwd), (15, t_lung), (20, t_lung), (30, READY)], 30)

    # block: rechtes Knie am Boden, Stock flach davor. Beide Knie verbietet die Regel.
    b_kneel = merge(READY, T(-2, 44), fL=foot(0.26, -0.34, 0, 12), fR=(-0.20, 0.60, 0.075, 62, 0, -6),
                    hip=(0.02, 0.0, 0.525), kL=(0.5, -1, 0.1), kR=(-0.2, -1, -0.2),
                    **S((0.62, -0.66), (-0.22, -0.40, 0.46), gL=0.30), eL=(0.9, 0.8, 0), eR=(-1, 0.8, 0))
    b_mid = merge(b_kneel, hip=(0.02, 0.0, 0.70), fR=foot(-0.20, 0.34, 40, -8, z=0.10), sR=(-0.2, -0.40, 0.60))
    clip_keys(rig, "block", [(0, READY), (6, b_mid), (11, b_kneel), (30, b_kneel), (37, b_mid), (46, READY)], 46)

    # hit_stumble: Treffer von rechts vorn, zwei Ausgleichsschritte
    h1 = merge(READY, T(30, 8, 12, look=30), hip=(0.10, 0.14, 0.88), hfL=0.0,
               **A((0.60, -0.40, 0.42), (0.04, -0.24, 1.02), (0.5, -0.6, 0.2), sa=0.3, gL=0.25), eR=(-1, 0.5, 0.4))
    h2 = merge(h1, T(24, 20, 8, look=10), fL=foot(0.42, 0.22, 0, 30), hip=(0.22, 0.18, 0.82), sR=(0.10, -0.16, 0.94), sH=(0.68, -0.42, 0.26))
    h3 = merge(h2, T(8, 36, 2, look=0), fR=foot(0.04, 0.34, 0, -6), hip=(0.20, 0.26, 0.80), **S((0.74, -0.34), (0.14, -0.08, 0.80)))
    clip_keys(rig, "hit_stumble", [(0, READY), (3, h1), (8, merge(h1, fL=foot(0.32, 0.10, 8, 24, z=0.10))), (12, h2),
                                   (16, merge(h2, fR=foot(-0.08, 0.26, 10, -8, z=0.09))), (20, h3), (26, h3),
                                   (32, merge(h3, fR=foot(-0.14, 0.20, 8, -10, z=0.06))),
                                   (38, merge(h3, fL=foot(0.28, -0.02, 6, 18, z=0.05), fR=foot(-0.20, 0.12, 0, -14))), (46, READY)], 46)

    # fall: nach hinten auf den Boden, abstuetzen, aufstehen
    n1 = merge(READY, T(10, 6, 10, look=12), hip=(0.06, 0.26, 0.74), **A((0.60, -0.26, 0.56), (0.06, -0.08, 1.0), (0.5, -0.4, 0.2), gL=0.25))
    n2 = merge(n1, T(10, -14, 8, look=20), hip=(0.06, 0.46, 0.26), fL=foot(0.30, -0.40, -30, 22, z=0.12), fR=foot(-0.26, -0.28, -20, -18, z=0.09),
               kL=(0.4, -1, 0.8), kR=(-0.4, -1, 0.8), hfR=0.0,
               **A((0.76, -0.34, 0.09), (0.12, 0.10, 0.58), (0.7, -0.5, 0.0), gL=0.24))
    n3 = merge(n2, T(0, 34, 4, look=0), hip=(0.04, 0.26, 0.34), fL=foot(0.26, -0.28, 0, 16), fR=(-0.22, 0.34, 0.075, 62, 0, -8))
    n4 = merge(READY, T(0, 56), hip=(0.02, 0.06, 0.66), fR=foot(-0.20, 0.34, 30, -10, z=0.07), fL=foot(0.24, -0.20, 0, 14))
    clip_keys(rig, "fall", [(0, READY), (4, n1), (10, n2), (28, n2), (38, n3), (48, n4), (58, READY)], 58)

    # faceoff: tief, beide Augen auf dem Ball
    F = merge(READY, T(0, 56), hip=(0, 0.10, 0.74), fL=foot(0.27, -0.10, 0, 14), fR=foot(-0.27, 0.08, 0, -14), kL=(0.6, -1, 0), kR=(-0.6, -1, 0),
              **S((0.26, -0.90), (-0.10, -0.46, 0.65)), eL=(0.9, 0.7, -0.2), eR=(-1, 0.7, 0))

    def fo(i, t):
        w = math.sin(2 * math.pi * t)
        d = dict(F)
        d["hip"] = (0, 0.10, 0.74 + 0.005 * w)
        d["sR"] = (-0.10, -0.46, 0.65 + 0.005 * w)
        return d
    rig.bake("faceoff-loop", fo, 40, loop=True)

    # Jubel: Schlaeger in der rechten Hand. Vier Varianten, die Figur waehlt stabil aus dem Namen.
    L0 = {"spine": (-3, 0, 0), "neck": (-4, 0, 0), "head": (-12, 0, 0), "hfL": 1.0, "hrL": (0, 0, 0),
          "kL": (0.2, -1, 0), "kR": (-0.2, -1, 0), "sA": 0.0, "sG": 0.0, "sF": 0.0, "sW": 0.0, "gL": 0.27}

    def cele_a(i, t):
        w = math.sin(2 * math.pi * t * 2)
        a = 0.5 + 0.5 * w
        lift = 0.10 * max(w, 0) ** 2
        return merge(L0, {"hip": (0, 0.0, 0.905 + 0.05 * a), "hipR": (2, 0, 4 * math.sin(2 * math.pi * t)), "chest": (-6, 0, 6 * math.sin(2 * math.pi * t)),
                          "fL": foot(0.17, -0.04, 12 * a, 10, z=Z0 + lift), "fR": foot(-0.17, 0.06, 12 * a, -10, z=Z0 + lift),
                          "wL": (0.30, -0.14, 1.72 + 0.14 * a), "eL": (1, 0.3, -0.4), "eR": (-1, 0.5, -0.2),
                          "sR": (-0.38, -0.12, 1.56 + 0.08 * a), "sH": (-0.72, -0.20, 2.44 + 0.08 * a), "sT": (-0.6, 0.4, 0.4)})
    rig.bake("celebrate-loop", cele_a, 40, loop=True)

    def cele_b(i, t):
        # Faust: dreimal kurz und hart, Oberkoerper geht mit, Stock haengt rechts
        w = abs(math.sin(math.pi * t * 3)) ** 1.5
        return merge(L0, {"hip": (0.03, 0.04, 0.86 - 0.05 * w), "hipR": (10 + 12 * w, 0, -8), "chest": (6 + 14 * w, 0, -6),
                          "spine": (3 + 6 * w, 0, 0), "neck": (-10, 0, 0), "head": (-16 - 6 * w, 0, 4),
                          "fL": foot(0.26, -0.20, 0, 14), "fR": foot(-0.24, 0.16, 0, -12),
                          "wL": (0.34, -0.30 - 0.04 * w, 1.34 - 0.30 * w), "eL": (0.9, 0.2, -0.8), "eR": (-1, 0.5, -0.2),
                          "sR": (-0.36, -0.08, 0.92), "sH": (-0.56, -0.62, 0.12), "sT": (-0.5, -0.8, 0)})
    rig.bake("celebrate2-loop", cele_b, 48, loop=True)

    def cele_c(i, t):
        # Zu den Fans: Arme weit, Stock quer, langsames Drehen im Gehen auf der Stelle
        w = math.sin(2 * math.pi * t)
        lf, rf = max(w, 0), max(-w, 0)
        return merge(L0, {"hip": (0.02 * w, 0.0, 0.915 + 0.012 * abs(w)), "hipR": (-2, 2 * w, 0), "chest": (-8, 0, 8 * w), "head": (-14, 0, 12 * w),
                          "fL": foot(0.15, -0.04, 10 * lf, 8, z=Z0 + 0.05 * lf), "fR": foot(-0.15, 0.04, 10 * rf, -8, z=Z0 + 0.05 * rf),
                          "wL": (0.72, -0.14, 1.52 + 0.03 * w), "eL": (0.4, 0.3, -1), "eR": (-0.4, 0.3, -1),
                          "sR": (-0.60, -0.16, 1.50 - 0.03 * w), "sH": (-1.10, -0.60, 0.92), "sT": (-0.6, -0.6, 0.2)})
    rig.bake("celebrate3-loop", cele_c, 36, loop=True)

    def cele_d(i, t):
        # Beide Haende am Stock, Stock quer hoch ueber dem Kopf, kleine Spruenge
        w = math.sin(2 * math.pi * t * 2)
        a = 0.5 + 0.5 * w
        lift = 0.13 * max(w, 0) ** 2
        return merge(L0, {"hip": (0, 0.01, 0.90 + 0.06 * a), "hipR": (-2, 0, 0), "chest": (-8, 0, 0), "head": (-16, 0, 0), "hfL": 0.0,
                          "fL": foot(0.16, -0.03, 14 * a, 10, z=Z0 + lift), "fR": foot(-0.16, 0.05, 14 * a, -10, z=Z0 + lift),
                          "eL": (1, 0.4, -0.4), "eR": (-1, 0.4, -0.4),
                          "sR": (-0.30, -0.10, 1.76 + 0.08 * a), "sH": (0.66, -0.10, 1.96 + 0.08 * a), "sT": (0.7, -0.1, 0.3), "gL": 0.34})
    rig.bake("celebrate4-loop", cele_d, 40, loop=True)


def add_referee(rig):
    """Schiedsrichter: kein Schlaeger, beide Haende frei, Mundpfeife an der rechten Hand."""
    B = {"hip": (0, 0.02, 0.925), "hipR": (6, 0, 0), "spine": (3, 0, 0), "chest": (2, 0, 0), "neck": (-4, 0, 0), "head": (-6, 0, 0),
         "fL": foot(0.17, -0.10, 0, 10), "fR": foot(-0.17, 0.08, 0, -10), "kL": (0.2, -1, 0), "kR": (-0.2, -1, 0),
         "hfL": 1.0, "hfR": 1.0, "wL": (0.27, -0.10, 0.92), "wR": (-0.27, -0.10, 0.92), "hrL": (0, 0, 0), "hrR": (0, 0, 0),
         "eL": (1, 0.6, -0.5), "eR": (-1, 0.6, -0.5), "sA": 0.0, "sG": 0.0, "sF": 0.0, "sR": (-0.27, -0.10, 0.90), "sH": (-0.60, -0.30, 0.10)}

    def idle(i, t):
        a, b = math.sin(2 * math.pi * t), math.sin(4 * math.pi * t)
        d = dict(B)
        d["hip"] = (0.01 * a, 0.02, 0.925 + 0.004 * b)
        d["head"] = (-6, 0, 10 * math.sin(2 * math.pi * t + 1))
        return d
    rig.bake("r_idle-loop", idle, 60, loop=True)

    def arms(i, t):
        w = math.cos(2 * math.pi * (t - 0.02))
        return {"hfL": 1.0, "hfR": 1.0, "hrL": (0, 0, 0), "hrR": (0, 0, 0), "sA": 0.0, "sG": 0.0, "sF": 0.0,
                "wL": (0.25, -0.16 - 0.20 * w, 0.96 + 0.06 * w), "wR": (-0.25, -0.16 + 0.20 * w, 0.96 - 0.06 * w),
                "eL": (0.5, 1, -0.3), "eR": (-0.5, 1, -0.3), "sR": (-0.27, -0.10, 0.90), "sH": (-0.60, -0.30, 0.10)}
    rig.bake("r_walk-loop", gait(1.6, 26, 0.60, 0.075, 0.905, 0.012, 10, 5, 2.5, 0.09, 0.04, arms, pk=0.6), 26, loop=True)
    rig.bake("r_run-loop", gait(4.2, 21, 0.32, 0.20, 0.885, 0.022, 16, 9, 3, 0.08, 0.06, arms), 21, loop=True)
    wh = merge(B, wR=(-0.05, -0.20, 1.50), eR=(-1, 0.3, -0.7), hrR=(30, 0, 0), head=(-2, 0, 0))
    clip_keys(rig, "r_whistle", [(0, B), (6, wh), (22, wh), (32, B)], 32)
    # Tor: rechter Arm zeigt zum Mittelpunkt, Pfeife kurz davor
    go = merge(wh, wL=(0.74, -0.34, 1.44), eL=(0.4, 0.3, -1))
    clip_keys(rig, "r_goal", [(0, B), (6, wh), (14, go), (40, go), (52, B)], 52)
    # Freischlag: gestreckter Arm zeigt die Richtung, Handflaeche offen
    fr = merge(B, T(0, 4), wL=(0.72, -0.30, 1.36), eL=(0.4, 0.3, -1))
    clip_keys(rig, "r_freehit", [(0, B), (8, fr), (34, fr), (44, B)], 44)
    # Strafe: Arm senkrecht hoch, zwei Finger stehen fuer zwei Minuten
    pn = merge(B, wL=(0.22, -0.06, 1.98), eL=(1, 0.3, 0), head=(-4, 0, 8))
    pm = merge(B, wL=(0.66, -0.14, 1.28), eL=(0.8, 0.3, -0.6))
    clip_keys(rig, "r_penalty", [(0, B), (5, pm), (10, pn), (46, pn), (52, pm), (60, B)], 60)
    # Bully: gebueckt, Ball legen
    fo = merge(B, T(0, 44), hip=(0, 0.10, 0.80), wR=(-0.10, -0.62, 0.42), wL=(0.28, -0.20, 0.90), kL=(0.5, -1, 0), kR=(-0.5, -1, 0))
    clip_keys(rig, "r_faceoff", [(0, B), (10, fo), (24, fo), (34, B)], 34)


def add_clips(rig, quick=False):
    add_locomotion(rig)
    add_transitions(rig)
    add_shots(rig)
    add_passes(rig)
    add_moves(rig)
    add_contact(rig)
    add_referee(rig)
