#!/usr/bin/env python3
"""Baut assets/data/teams.json, players_history.json und die Wappen aus dem Saisonmanager-Stand.

Eingabe: tools/data/saisonmanager_archiv.json.gz (pack_raw.py) und für Stadt, Halle und Logo
tools/data/saisonmanager_<datum>.txt. Aufruf: python3 -I tools/data/build_teams.py [--logos] [--bericht]
Alle Werte sind Schätzungen aus öffentlichen Daten, keine offiziellen Werte. Modell: docs/DATEN.md.
"""
import colorsys
import gzip
import hashlib
import io
import json
import math
import pathlib
import sys
import urllib.parse
import urllib.request

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import player_model as P  # noqa: E402
import strength_model as M  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = sorted((ROOT / "tools/data").glob("saisonmanager_2*.txt"))[-1]
ARCHIVE = ROOT / "tools/data/saisonmanager_archiv.json.gz"
OUT = ROOT / "tools/data/echt/teams.json"
HISTORY = ROOT / "tools/data/echt/players_history.json"
CRESTS = ROOT / "tools/data/echt/crests"
BASE_URL = "https://saisonmanager.de/api/storage/blobs/proxy/"

LEAGUES = {
    2447: {"name": "1. FBL Herren", "short": "1. FBL H"},
    2448: {"name": "1. FBL Damen", "short": "1. FBL D"},
    2449: {"name": "2. FBL Herren Nord/West", "short": "2. FBL N/W"},
    2450: {"name": "2. FBL Herren Süd/Ost", "short": "2. FBL S/O"},
}


def parse_identity():
    """Stadt, Halle, Kürzel und Logo je Team aus dem Stand mit den Wappen."""
    out = {}
    for line in SRC.read_text(encoding="utf-8").splitlines():
        f = line.split("|")
        if f[0] == "T":
            out[int(f[2])] = {"league": int(f[1]), "sm_id": int(f[2]), "name": f[3], "short": f[4], "city": f[5], "arena": f[6], "logo": f[16]}
    return out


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
    arc = json.loads(gzip.open(ARCHIVE).read().decode("utf-8"))
    ident = parse_identity()
    world = P.build_world(arc, sorted(LEAGUES))
    teams = P.build_teams(world, ident)
    from PIL import Image
    out = []
    for t in teams:
        crest = CRESTS / f'crest_{t["id"]}.png'
        if fetch and not crest.exists():
            fetch_logo(ident[int(t["id"])]).save(crest)
        t["c1"], t["c2"] = ("#20304a", "#ffffff")
        if crest.exists():
            t["c1"], t["c2"] = logo_colors(Image.open(crest))
        out.append(t)
    data = {"source": "saisonmanager.de", "stand": arc["stand"], "hinweis": "Alle Stärken sind Schätzungen aus öffentlichen Daten, keine offiziellen Werte.",
            "leagues": {str(k): {"name": v["name"], "short": v["short"]} for k, v in LEAGUES.items()}, "teams": out}
    OUT.write_text(json.dumps(data, ensure_ascii=False, indent=0), encoding="utf-8")
    hist = P.build_history(world, out)
    HISTORY.write_text(json.dumps(hist, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(len(out), "Teams nach", OUT)
    print(len(hist["players"]), "Spieler nach", HISTORY)
    if "--bericht" in sys.argv:
        P.report(world, out)
    if "--tune" in sys.argv:
        # Prüft die festen Parameter in player_model.ELO_PARAMS, nur auf Saisons vor der Rückrechnung.
        g, lot = world["games"], world["lot"]
        kw = {k: v for k, v in P.ELO_PARAMS.items() if k != "cross"}
        c = M.tune_cross(g, lot, [.5, .6, .65, .7, .75, .8, .85, .9, .95, 1.0], **kw)
        print("Stauchung:", c)
        print("k, Heim, Übertrag:", M.tune(g, lot, {"k": [30, 40, 50, 60, 70], "home": [30, 40, 50, 60, 70], "carry": [.7, .75, .8, .85, .9]}, cross=c[1]))


if __name__ == "__main__":
    main()
