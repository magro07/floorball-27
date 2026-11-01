#!/usr/bin/env python3
"""Passt die Bandgewichte des Ballmodells an die gemessenen Terzspektren echter Schläge an."""
import ball
from ball import *

Z = json.load(open(os.path.join(HERE, "referenz", "ziel_hart.json")))
ZM = np.array(Z["mittel_db"])
K = 24


def mittel(gm, gr, gs, v=V_REF):
    T = []
    for s in range(K):
        x = schlag(v, 1000 + s, .14, gm=gm, gr=gr, gs=gs, tilt=0.0)
        T.append(terz(x))
    T = np.array(T)
    T = T / T[:, 0].sum(1, keepdims=True)[:, None]
    return 10 * np.log10(T.mean(0) + 1e-14)


gm = np.full(21, -10.0)
gr = np.full(21, -6.0)
gs = np.full(21, -20.0)
OFFS = np.where(MITTE < 5000, -1.0, -7.0)   # Moden tragen die Tonhöhe bis 5 kHz, darüber überwiegt Rauschen
for it in range(30):
    m = mittel(gm, gr, gs)
    d1 = ZM[1] - m[1]
    d0 = ZM[0] - m[0]
    gs += .7 * d1
    gm = gs + OFFS
    gr += .7 * d0
    e0, e1 = [np.sqrt(np.mean((ZM[i] - m[i]) ** 2)) for i in range(2)]
    if it % 5 == 0 or it == 29:
        print(f"{it:2d}  Fehler 0-5 ms {e0:5.2f}  5-20 ms {e1:5.2f} dB", flush=True)
json.dump({"mod": np.round(gm, 2).tolist(), "res": np.round(gr, 2).tolist(), "spaet": np.round(gs, 2).tolist(), "v_ref": V_REF}, open(KAL, "w"), indent=0)
m = mittel(gm, gr, gs)
print("Band  Ziel0 Modell0 | Ziel1 Modell1 | Ziel2 Modell2")
for j, f in enumerate(MITTE):
    print(f"{f:6.0f} {ZM[0, j]:6.1f} {m[0, j]:6.1f} | {ZM[1, j]:6.1f} {m[1, j]:6.1f} | {ZM[2, j]:6.1f} {m[2, j]:6.1f}")
