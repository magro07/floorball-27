"""Alle Feldspieler-Clips. Griff: rechte Hand oben, linke Hand unten, Schaufel links (Linksschuetze)."""
import math
import numpy as np
from chars_lib import *

Z0 = 0.022     # Ballenhoehe auf dem Boden


def foot(x, y, pitch=0, yaw=0, z=Z0, roll=0):
    return (x, y, z, pitch, roll, yaw)


READY = {
    "hip": (0.0, 0.07, 0.745), "hipR": (27, 0, -6), "spine": (13, 4, 3), "chest": (13, 9, 3),
    "neck": (-16, -6, 0), "head": (-20, -6, 0),
    "fL": foot(0.21, -0.20, 0, 16), "fR": foot(-0.20, 0.12, 0, -14),
    "kL": (0.35, -1, 0), "kR": (-0.35, -1, 0),
    "eL": (0.5, 0.8, -0.4), "eR": (-1.0, 0.9, 0.1),
    "sR": (-0.13, -0.36, 0.75), "sH": (0.24, -0.84, 0.075), "sT": (0.45, -1.0, 0), "gL": 0.31,
    "sA": 1.0, "sG": 1.0, "sF": 0.0,      # vollstaendig: Clips muessen exakt hierher zurueckkehren
}


def merge(base, **kw):
    d = dict(base)
    d.update(kw)
    return d


def clip_keys(rig, name, keys, frames, loop=False):
    s = sampler_from_keys(keys, frames, loop=loop, base=DEFAULT)
    rig.bake(name, lambda i, t: s(i, t), frames, loop=loop)


# --- Gang ---------------------------------------------------------------------
def foot_cycle(phi, v, T, duty, lift, yc, x, yaw):
    """Ballenposition. phi=0: Aufsetzen. Standphase: Fuss laeuft exakt mit v nach hinten."""
    phi %= 1.0
    S = v * T * duty
    y_td, y_lo = yc - S / 2, yc + S / 2
    Ts = T * (1 - duty)
    pts = [0, duty * 0.42, duty, duty + 0.10, 0.62, 0.90, 1.0]
    pit = [0, 0, 44, 74, 40, -9, 0]
    pitch = float(np.interp(phi, pts, pit))
    if phi < duty:
        y = y_td + v * T * phi
        z = Z0 + 0.075 * math.sin(math.radians(max(pitch, 0)))
    else:
        u = (phi - duty) / (1 - duty)
        h00, h10, h01, h11 = 2*u**3-3*u**2+1, u**3-2*u**2+u, -2*u**3+3*u**2, u**3-u**2
        y = h00 * y_lo + h10 * v * Ts * 0.45 + h01 * y_td + h11 * v * Ts * 0.40
        z0 = Z0 + 0.075 * math.sin(math.radians(max(pitch, 0)))
        z = z0 + lift * math.sin(math.pi * u ** 0.75) ** 1.2 * (1 - 0.0)
    return (x, y, z, pitch, 0, yaw)


def gait(v, T_frames, duty, lift, hip_z, bob, lean, yaw, roll, foot_x, yc, stick_fn, hip_y=0.06, chest_k=0.85):
    T = T_frames / FPS

    def sample(i, t):
        fL = foot_cycle(t, v, T, duty, lift, yc, foot_x, 6)
        fR = foot_cycle(t + 0.5, v, T, duty, lift, yc, -foot_x, -6)
        c1 = math.cos(2 * math.pi * (t - 0.03))
        z = hip_z - bob * math.cos(4 * math.pi * (t - duty / 2))
        d = {
            "hip": (0.012 * math.cos(2 * math.pi * (t - duty / 2)), hip_y, z),
            "hipR": (lean * 0.55, -roll * math.cos(2 * math.pi * (t - duty / 2)), -yaw * c1),
            "spine": (lean * 0.25, roll * 0.5 * math.cos(2 * math.pi * (t - duty / 2)), yaw * 0.6 * c1),
            "chest": (lean * 0.30, 0, yaw * chest_k * c1),
            "neck": (-lean * 0.5, 0, 0), "head": (-lean * 0.6, 0, 0),
            "fL": fL, "fR": fR, "kL": (0.12, -1, 0.05), "kR": (-0.12, -1, 0.05),
            "eL": (0.7, 0.9, 0), "eR": (-1.0, 0.8, 0),
        }
        d.update(stick_fn(i, t))
        return d
    return sample


def add_clips(rig, quick=False):
    # --- idle: leichtes Atmen und Gewichtsverlagern, Schlaeger am Boden --------------
    def idle(i, t):
        a, b = math.sin(2 * math.pi * t), math.sin(4 * math.pi * t)
        d = dict(READY)
        h = READY["hip"]
        d["hip"] = (h[0] + 0.012 * a, h[1], h[2] + 0.006 * b)
        d["chest"] = (13 + 1.0 * b, 9, 3 + 1.2 * a)
        d["hipR"] = (27, 0.8 * a, -6)
        d["head"] = (-20, -6, 4 * math.sin(2 * math.pi * t + 1))
        sR, sH = READY["sR"], READY["sH"]
        d["sR"] = (sR[0] + 0.01 * a, sR[1], sR[2] + 0.006 * b)
        d["sH"] = (sH[0] + 0.012 * a, sH[1], sH[2])
        return d
    rig.bake("idle-loop", idle, 60, loop=True)

    # --- run / sprint: Schlaeger quer vor dem Koerper ------------------------------
    def carry(sw, lean_y=0.0):
        def fn(i, t):
            w = math.sin(2 * math.pi * t)
            return {"sF": 1.0, "sA": 0.4, "sG": 0.0, "sR": (-0.17, -0.20 + lean_y, 1.12 + 0.012 * w),
                    "sH": (0.56 + sw * w, -0.66 + lean_y, 0.70 + 0.015 * w), "sT": (0.5, -1, -0.2), "gL": 0.29}
        return fn
    rig.bake("run-loop", gait(5.0, 20, 0.25, 0.27, 0.87, 0.022, 26, 11, 4, 0.075, 0.08, carry(0.03)), 20, loop=True)
    rig.bake("sprint-loop", gait(7.0, 16, 0.225, 0.34, 0.85, 0.026, 36, 13, 4, 0.07, 0.11, carry(0.04, -0.02), hip_y=0.09), 16, loop=True)

    def dribble_stick(i, t):
        w = math.sin(2 * math.pi * t)
        hx = 0.10 + 0.25 * w
        return {"sF": 0.0, "sR": (-0.08 + 0.07 * w, -0.34, 0.80 + 0.012 * abs(w)),
                "sH": (hx, -0.84 + 0.09 * abs(w), 0.08), "sT": (hx + 0.2, -1.0, 0), "gL": 0.30}
    rig.bake("dribble-loop", gait(4.0, 22, 0.27, 0.15, 0.825, 0.018, 36, 8, 3, 0.085, 0.05, dribble_stick, chest_k=0.5), 22, loop=True)

    # --- pass: flacher Schlenzer, Schaufel bleibt am Boden ---------------------------
    p0 = dict(READY)
    p_load = merge(READY, hip=(0.05, 0.05, 0.765), hipR=(24, 2, 12), spine=(10, 0, 8), chest=(10, 0, 10), head=(-16, 0, -14),
                   sR=(-0.03, -0.28, 0.75), sH=(0.52, -0.38, 0.075), sT=(0.5, 0.1, 0))
    p_hit = merge(READY, hip=(0.01, 0.0, 0.76), hipR=(26, -2, -4), chest=(12, 0, -6), head=(-18, 0, 4),
                  sR=(-0.13, -0.40, 0.74), sH=(0.26, -0.88, 0.075), sT=(0.2, -1, 0))
    p_fol = merge(READY, hip=(-0.04, -0.03, 0.775), hipR=(24, -3, -14), chest=(10, 0, -16), head=(-16, 0, 14),
                  sR=(-0.24, -0.42, 0.80), sH=(-0.26, -1.0, 0.24), sT=(-0.6, -0.6, 0.2), sA=0.0, sG=0.0)
    clip_keys(rig, "pass", [(0, p0), (7, p_load), (11, p_hit), (15, p_fol), (20, p_fol), (28, p0)], 28)

    # --- shot: kraeftiger Handgelenkschuss ---------------------------------------------
    st = dict(fL=foot(0.26, 0.02, 0, 30), fR=foot(-0.20, -0.24, 0, -6))
    s_set = merge(READY, **st, hip=(0.03, -0.02, 0.77))
    s_load = merge(s_set, hip=(0.12, 0.02, 0.74), hipR=(26, 6, 22), spine=(10, 3, 12), chest=(12, 3, 16), head=(-18, 0, -28),
                   sR=(0.04, -0.20, 0.70), sH=(0.60, -0.08, 0.075), sT=(0.3, 0.8, 0), gL=0.33, eL=(0.8, 0.5, -0.4))
    s_mid = merge(s_load, hip=(0.03, -0.04, 0.75), hipR=(26, 0, 4), chest=(13, 0, 2), head=(-18, 0, -8),
                  sR=(-0.06, -0.34, 0.72), sH=(0.42, -0.74, 0.075), sT=(0.25, -1, 0))
    s_rel = merge(s_load, hip=(-0.08, -0.12, 0.78), hipR=(20, -5, -18), spine=(8, -2, -10), chest=(8, -2, -18), head=(-14, 0, 22),
                  sR=(-0.16, -0.44, 0.80), sH=(-0.10, -1.05, 0.34), sT=(-0.8, -0.7, 0.3), sA=0.0, sG=0.0)
    s_end = merge(s_rel, hip=(-0.10, -0.14, 0.80), sR=(-0.20, -0.42, 0.90), sH=(-0.32, -0.98, 0.56), sT=(-0.8, -0.3, 0.6))
    clip_keys(rig, "shot", [(0, READY), (5, s_set), (12, s_load), (16, s_mid), (19, s_rel), (24, s_end), (30, s_end), (40, READY)], 40)

    # --- slap: Schlagschuss mit hohem Ausholen --------------------------------------------
    sl_load = merge(s_set, hip=(0.13, 0.04, 0.80), hipR=(18, 5, 26), spine=(8, 4, 16), chest=(4, 4, 22), head=(-10, 0, -40),
                    sR=(0.10, -0.12, 1.02), sH=(0.74, 0.28, 0.80), sT=(0.5, 0.5, 0.7), gL=0.28, sA=0.0, sG=0.0,
                    eL=(0.2, 0.4, -1), eR=(-0.8, 0.9, 0.3))
    sl_down = merge(sl_load, hip=(0.05, -0.04, 0.76), hipR=(24, 2, 10), chest=(10, 2, 8), head=(-16, 0, -14),
                    sR=(0.02, -0.30, 0.82), sH=(0.66, -0.48, 0.20), sT=(0.3, -0.6, 0.0), eL=(0.8, 0.5, -0.4), sA=0.5, sG=0.0)
    sl_hit = merge(s_mid, hip=(-0.02, -0.08, 0.74), hipR=(27, -2, -6), chest=(13, 0, -8), head=(-18, 0, 0),
                   fR=foot(-0.20, -0.30, 0, -6), sR=(-0.08, -0.40, 0.72), sH=(0.33, -0.86, 0.075), sT=(0.2, -1, 0), gL=0.30, sA=1.0, sG=1.0)
    sl_fol = merge(sl_hit, hip=(-0.10, -0.15, 0.80), hipR=(18, -6, -24), spine=(6, -3, -12), chest=(6, -3, -24), head=(-14, 0, 30),
                   sR=(-0.20, -0.42, 0.94), sH=(-0.52, -0.92, 0.72), sT=(-0.8, 0, 0.7), sA=0.0, sG=0.0)
    clip_keys(rig, "slap", [(0, READY), (6, s_set), (16, sl_load), (20, sl_load), (24, sl_down), (26, sl_hit), (31, sl_fol), (38, sl_fol), (50, READY)], 50)

    # --- tackle: Ausfallschritt, Stocheinsatz nach vorn ------------------------------------
    t_lung = merge(READY, fL=foot(0.20, -0.46, 0, 8), fR=foot(-0.20, 0.30, 0, -18),
                   hip=(0.03, -0.14, 0.70), hipR=(34, 0, 10), spine=(13, 0, 4), chest=(13, 6, 0), neck=(-16, 0, 0), head=(-24, 0, 0),
                   sR=(-0.08, -0.52, 0.72), sH=(-0.02, -1.24, 0.08), sT=(-0.2, -1, 0), gL=0.27)
    t_back = merge(t_lung, sH=(0.40, -1.10, 0.08), sR=(-0.02, -0.50, 0.72), hipR=(32, 0, 20), chest=(8, 0, 12), sT=(0.6, -1, 0))
    t_fwd = merge(t_lung, sH=(-0.28, -1.12, 0.08), sR=(-0.12, -0.52, 0.72), hipR=(32, 0, 0), chest=(8, 0, -12), sT=(-0.8, -1, 0))
    clip_keys(rig, "tackle", [(0, READY), (6, t_back), (11, t_fwd), (15, t_lung), (20, t_lung), (32, READY)], 32)

    # --- block: Rechtes Knie am Boden, Schlaeger flach vor dem Koerper ----------------------
    b_kneel = merge(READY, fL=foot(0.26, -0.30, 0, 12),
                    fR=(-0.20, 0.58, 0.075, 62, 0, -6),
                    hip=(0.02, 0.0, 0.525), hipR=(26, 0, -2), spine=(12, 0, 0), chest=(14, 0, 0), neck=(-12, 0, 0), head=(-22, 0, 0),
                    kL=(0.5, -1, 0.1), kR=(-0.2, -1, -0.2),
                    sR=(-0.22, -0.38, 0.62), sH=(0.50, -0.64, 0.13), sT=(0.3, -1, 0.1), gL=0.32,
                    eL=(0.9, 0.8, 0), eR=(-1, 0.8, 0))
    b_mid = merge(b_kneel, sR=(-0.2, -0.40, 0.68), hip=(0.02, 0.0, 0.66), fR=foot(-0.20, 0.34, 40, -8, z=0.10), hipR=(22, 0, -4))
    clip_keys(rig, "block", [(0, READY), (6, b_mid), (11, b_kneel), (30, b_kneel), (37, b_mid), (46, READY)], 46)

    # --- celebrate: Faust hoch, Schlaeger in der Rechten nach oben -----------------------
    def cele(i, t):
        w = math.sin(2 * math.pi * t * 2)
        a = 0.5 + 0.5 * w
        return {"hip": (0, 0.0, 0.895 + 0.045 * a), "hipR": (2, 0, 4 * math.sin(2 * math.pi * t)), "spine": (-3, 0, 0),
                "chest": (-6, 0, 6 * math.sin(2 * math.pi * t)), "neck": (-4, 0, 0), "head": (-12, 0, 0),
                "fL": foot(0.17, -0.04, 0, 10), "fR": foot(-0.17, 0.06, 0, -10),
                "kL": (0.2, -1, 0), "kR": (-0.2, -1, 0),
                "hfL": 1.0, "wL": (0.30, -0.14, 1.80 + 0.11 * a), "hrL": (0, 0, 0), "eL": (1, 0.3, -0.4), "eR": (-1, 0.5, -0.2),
                "sA": 0.0, "sG": 0.0, "sR": (-0.40, -0.12, 1.62 + 0.06 * a), "sH": (-0.72, -0.20, 2.52 + 0.06 * a), "sT": (-0.6, 0.4, 0.4)}
    rig.bake("celebrate-loop", cele, 40, loop=True)

    # --- faceoff: tief gebueckt, Schaufel am Boden ------------------------------------------
    F = merge(READY, hip=(0, 0.14, 0.625), hipR=(38, 0, -2), spine=(13, 0, 2), chest=(13, 0, 2), neck=(-22, 0, 0), head=(-26, 0, 0),
              fL=foot(0.25, -0.10, 0, 14), fR=foot(-0.25, 0.08, 0, -14), kL=(0.6, -1, 0), kR=(-0.6, -1, 0),
              sR=(-0.10, -0.42, 0.70), sH=(0.20, -0.93, 0.07), sT=(0.5, -0.8, 0), gL=0.30,
              eL=(0.9, 0.7, -0.2), eR=(-1, 0.7, 0))
    def fo(i, t):
        w = math.sin(2 * math.pi * t)
        d = dict(F)
        d["hip"] = (0, 0.14, 0.625 + 0.006 * w)
        d["sR"] = (-0.10, -0.42, 0.70 + 0.006 * w)
        d["chest"] = (13 + 0.8 * w, 0, 2)
        return d
    rig.bake("faceoff-loop", fo, 40, loop=True)

    # --- hit_stumble: Treffer von rechts vorn, zwei Ausgleichsschritte ----------------------
    h1 = merge(READY, hip=(0.10, 0.14, 0.82), hipR=(4, 10, 24), spine=(0, 8, 14), chest=(-6, 8, 18), neck=(4, 8, 0), head=(4, 8, 22),
               sR=(0.04, -0.26, 1.02), sH=(0.62, -0.42, 0.40), sT=(0.5, -0.6, 0.2), eR=(-1, 0.5, 0.4), gL=0.26, sA=0.3, sG=0.0)
    h2 = merge(h1, fL=foot(0.40, 0.22, 0, 30), hip=(0.22, 0.18, 0.76), hipR=(14, 8, 18), chest=(4, 6, 8), head=(-6, 6, 8),
               sR=(0.10, -0.16, 0.92), sH=(0.70, -0.42, 0.24))
    h3 = merge(h2, fR=foot(0.04, 0.34, 0, -6), hip=(0.20, 0.28, 0.74), hipR=(22, 2, 6), chest=(10, 2, 2), head=(-14, 0, 0),
               sR=(0.14, -0.04, 0.86), sH=(0.60, -0.44, 0.10), sA=1.0, sG=1.0)
    h4 = merge(READY, hip=(0.0, 0.05, 0.775))
    clip_keys(rig, "hit_stumble", [(0, READY), (3, h1), (8, merge(h1, fL=foot(0.32, 0.10, 8, 24, z=0.10))), (12, h2),
                                   (16, merge(h2, fR=foot(-0.08, 0.26, 10, -8, z=0.09))), (20, h3), (26, h3),
                                   (32, merge(h3, fR=foot(-0.14, 0.20, 8, -10, z=0.06))), (38, merge(h3, fL=foot(0.28, -0.02, 6, 18, z=0.05), fR=foot(-0.20, 0.12, 0, -14))), (46, READY)], 46)
