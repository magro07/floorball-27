#!/usr/bin/env python3
"""Baut assets/data/teams.json und die Wappen aus dem Saisonmanager-Stand.

Eingabe: tools/data/saisonmanager_<datum>.txt (öffentliche Daten, ohne Jugendspieler).
Aufruf: python3 -I tools/data/build_teams.py [--logos]
Spielerwerte sind aus Toren, Vorlagen, Strafen und Tabellenstand geschätzt, keine offiziellen Werte.
"""
import colorsys
import hashlib
import io
import json
import pathlib
import sys
import urllib.parse
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = sorted((ROOT / "tools/data").glob("saisonmanager_*.txt"))[-1]
OUT = ROOT / "assets/data/teams.json"
CRESTS = ROOT / "assets/textures"
BASE_URL = "https://saisonmanager.de/api/storage/blobs/proxy/"

LEAGUES = {
    2447: {"name": "1. FBL Herren", "short": "1. FBL H", "tier": 0.76},
    2448: {"name": "1. FBL Damen", "short": "1. FBL D", "tier": 0.72},
    2449: {"name": "2. FBL Herren Nord/West", "short": "2. FBL N/W", "tier": 0.63},
    2450: {"name": "2. FBL Herren Süd/Ost", "short": "2. FBL S/O", "tier": 0.63},
}


def clamp(v, a=0.40, b=0.99):
    return max(a, min(b, v))


def jitter(key, span):
    h = hashlib.sha256(key.encode()).digest()
    return (h[0] / 255.0 * 2.0 - 1.0) * span


def parse():
    teams = []
    for line in SRC.read_text(encoding="utf-8").splitlines():
        f = line.split("|")
        if f[0] == "T":
            teams.append({"league": int(f[1]), "sm_id": int(f[2]), "name": f[3], "short": f[4], "city": f[5], "arena": f[6],
                          "rank": int(f[7]), "g": int(f[8]), "w": int(f[9]), "otw": int(f[10]), "otl": int(f[11]), "l": int(f[12]),
                          "gf": int(f[13]), "ga": int(f[14]), "pts": int(f[15]), "logo": f[16], "gk": [], "fld": []})
        elif f[0] == "G":
            teams[-1]["gk"].append({"first": f[1], "last": f[2], "num": int(f[3]), "apps": int(f[4])})
        elif f[0] == "F":
            teams[-1]["fld"].append({"first": f[1], "last": f[2], "num": int(f[3]), "gp": int(f[4]), "goals": int(f[5]),
                                     "assists": int(f[6]), "p2": int(f[7]), "p5": int(f[8])})
    return teams


def team_strength(t):
    g = max(t["g"], 1)
    ppg = t["pts"] / g / 3.0
    gd = clamp(((t["gf"] - t["ga"]) / g + 8.0) / 16.0, 0.0, 1.0)
    form = 0.5 * ppg + 0.5 * gd
    return LEAGUES[t["league"]]["tier"] + (form - 0.5) * 0.16


def field_player(p, ts):
    gp = max(p["gp"], 1)
    gpg = p["goals"] / gp
    apg = p["assists"] / gp
    key = p["first"] + p["last"]
    sho = ts - 0.07 + min(gpg / 1.5, 1.0) * 0.20 + jitter(key + "s", 0.02)
    pas = ts - 0.07 + min(apg / 1.2, 1.0) * 0.20 + jitter(key + "p", 0.02)
    dri = ts - 0.06 + min((gpg + apg) / 2.4, 1.0) * 0.18 + jitter(key + "d", 0.02)
    spd = ts + jitter(key + "v", 0.06)
    tkl = ts - 0.03 + min(p["p2"] / gp, 0.5) * 0.08 + jitter(key + "t", 0.05)
    return {"num": p["num"], "name": f'{p["first"]} {p["last"]}', "last": p["last"], "gp": p["gp"], "goals": p["goals"], "assists": p["assists"],
            "spd": round(clamp(spd), 3), "sho": round(clamp(sho), 3), "pas": round(clamp(pas), 3), "tkl": round(clamp(tkl), 3),
            "dri": round(clamp(dri), 3), "kpr": 0.5}


def keeper(g, t, ts):
    gaa = t["ga"] / max(t["g"], 1)
    kpr = ts - 0.04 + (1.0 - min(gaa / 8.0, 1.0)) * 0.20 + jitter(g["first"] + g["last"], 0.02)
    v = round(clamp(ts - 0.1), 3)
    return {"num": g["num"], "name": f'{g["first"]} {g["last"]}', "last": g["last"], "gp": g["apps"], "goals": 0, "assists": 0,
            "spd": v, "sho": v, "pas": v, "tkl": v, "dri": v, "kpr": round(clamp(kpr), 3)}


def fallback_keeper(t, ts):
    """Ohne erwachsenen Torhüter im Datenstand (Jugendspieler bleiben außen vor)."""
    g = {"first": "Torhüterin" if t["league"] == 2448 else "Torhüter", "last": t["short"], "num": 1, "apps": 0}
    return keeper(g, t, ts)


def lineup(t, ts):
    """Reihenfolge wie SimPlayer.Role: G, LD, RD, C, LW, RW; dahinter die Bank."""
    pl = sorted((field_player(p, ts) for p in t["fld"]), key=lambda p: -(p["goals"] + p["assists"]))
    forwards = pl[:3]
    rest = pl[3:]
    rest.sort(key=lambda p: -(p["tkl"] + p["pas"] * 0.5))
    defs = rest[:2]
    bench = rest[2:]
    forwards.sort(key=lambda p: -p["pas"])
    c = forwards[0]
    lw, rw = forwards[1], forwards[2]
    for p in defs:
        p["tkl"] = round(clamp(p["tkl"] + 0.05), 3)
    gks = [keeper(g, t, ts) for g in sorted(t["gk"], key=lambda g: -g["apps"])] or [fallback_keeper(t, ts)]
    return [gks[0], defs[0], defs[1], c, lw, rw], bench, gks[1:]


def logo_colors(img):
    """Hauptfarbe (satt, nicht Weiß) und Zweitfarbe aus dem Logo."""
    small = img.convert("RGBA").resize((64, 64))
    buckets = {}
    for r, g, b, a in small.get_flattened_data():
        if a < 128:
            continue
        key = (r // 24, g // 24, b // 24)
        e = buckets.setdefault(key, [0, 0, 0, 0])
        e[0] += r
        e[1] += g
        e[2] += b
        e[3] += 1
    cols = []
    for e in buckets.values():
        n = e[3]
        cols.append(((e[0] / n, e[1] / n, e[2] / n), n))
    def score(c):
        (r, g, b), n = c
        h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
        return n * (0.25 + s * (0.3 + v))
    cols.sort(key=score, reverse=True)
    if not cols:
        return "#20304a", "#ffffff"
    c1 = cols[0][0]
    second = next((c for c, _ in cols[1:] if sum(abs(a - b) for a, b in zip(c, c1)) > 150), (255, 255, 255))
    hexc = lambda c: "#%02x%02x%02x" % tuple(int(x) for x in c)
    return hexc(c1), hexc(second)


def fetch_logo(t):
    from PIL import Image
    url = BASE_URL + urllib.parse.quote(t["logo"], safe="/-_.")
    req = urllib.request.Request(url, headers={"User-Agent": "Floorball27-Teamdaten/1.0"})
    with urllib.request.urlopen(req, timeout=20) as r:
        data = r.read()
    img = Image.open(io.BytesIO(data)).convert("RGBA")
    img.thumbnail((512, 512), Image.LANCZOS)
    canvas = Image.new("RGBA", (512, 512), (0, 0, 0, 0))
    canvas.paste(img, ((512 - img.width) // 2, (512 - img.height) // 2), img)
    return canvas


def main():
    fetch = "--logos" in sys.argv
    teams = parse()
    out = []
    from PIL import Image
    for t in teams:
        ts = team_strength(t)
        crest = CRESTS / f'crest_{t["sm_id"]}.png'
        if fetch and not crest.exists():
            fetch_logo(t).save(crest)
        c1, c2 = ("#20304a", "#ffffff")
        if crest.exists():
            c1, c2 = logo_colors(Image.open(crest))
        players, bench, spare = lineup(t, ts)
        out.append({"id": str(t["sm_id"]), "league": t["league"], "name": t["name"], "city": t["city"], "abbr": t["short"][:4].upper(),
                    "arena": t["arena"], "c1": c1, "c2": c2, "rating": round(clamp(ts), 3),
                    "table": {k: t[k] for k in ("rank", "g", "w", "otw", "otl", "l", "gf", "ga", "pts")},
                    "players": players, "bench": bench, "spare_keepers": spare})
    data = {"source": "saisonmanager.de", "stand": SRC.stem.split("_")[-1], "leagues": {str(k): {"name": v["name"], "short": v["short"]} for k, v in LEAGUES.items()}, "teams": out}
    OUT.write_text(json.dumps(data, ensure_ascii=False, indent=0), encoding="utf-8")
    print(len(out), "Teams nach", OUT)
    for t in out[:12]:
        print(f'{t["name"]:30s} {t["abbr"]:5s} {round(t["rating"]*100)} {t["c1"]} {t["c2"]} Sturm: {t["players"][4]["name"]} sho {t["players"][4]["sho"]}, TW {t["players"][0]["name"]} {t["players"][0]["kpr"]}')


if __name__ == "__main__":
    main()
