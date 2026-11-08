#!/usr/bin/env python3
"""Baut aus dem echten Datenstand eine anonyme Fassung für das Spiel.

Eingabe: tools/data/echt/teams.json (build_teams.py). Ausgabe: assets/data/teams.json und
assets/textures/crest_<id>.png. Vereine, Städte, Hallen, Ligen und Spieler bekommen erfundene
Namen und Wappen, die Spielstärken bleiben. Gleicher Verein in mehreren Ligen bleibt ein Verein,
gleicher Spieler bleibt ein Name. Alles ist über die Eingabe reproduzierbar.
Aufruf: python3 -I tools/data/anonymize.py
"""
import hashlib
import math
import json
import pathlib
import random
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "tools/data/echt/teams.json"
OUT = ROOT / "assets/data/teams.json"
sys.path.insert(0, str(ROOT / "tools/arena"))
import gen_crests as G  # noqa: E402

LEAGUES = {
    "2447": {"name": "1. Liga Herren", "short": "1. Liga H"},
    "2448": {"name": "1. Liga Damen", "short": "1. Liga D"},
    "2449": {"name": "2. Liga Herren Nord/West", "short": "2. Liga N/W"},
    "2450": {"name": "2. Liga Herren Süd/Ost", "short": "2. Liga S/O"},
}

TOWN_A = ["Lerchen", "Falken", "Kranich", "Ahorn", "Erlen", "Hasel", "Ulmen", "Bären", "Tannen", "Silber",
          "Kupfer", "Moos", "Kiefern", "Quell", "Nebel", "Sonnen", "Hirsch", "Raben", "Schwalben", "Otter",
          "Biber", "Wacholder", "Holunder", "Lärchen", "Distel", "Mohn", "Kressen", "Fichten", "Eschen", "Heide"]
TOWN_B = ["au", "hain", "bruck", "stedt", "born", "ried", "rode", "kirchen", "hausen", "furt", "wiek", "markt",
          "ow", "brügge", "lohe", "winkel", "hagen", "grund", "tal", "beck"]
NICK = ["Falcons", "Ravens", "Lynx", "Hornets", "Comets", "Otters", "Badgers", "Vipers", "Stingrays", "Bisons",
        "Owls", "Sharks", "Thunder", "Wildcats", "Pirates", "Knights", "Titans", "Huskies", "Cobras", "Orcas",
        "Bulldogs", "Jaguars", "Hawks", "Rhinos", "Moose", "Kestrels"]
DE_NICK = ["Sturmvögel", "Wellenbrecher", "Nordlichter", "Waldkäuze", "Steinadler", "Graupner", "Hammerhaie", "Luchse"]
PREFIX = ["UHC", "SV", "TSG", "FC", "TV", "SG", "Floorball", "UHV", "SC", "BSV"]
HALL = ["Sporthalle {c}", "Schulsporthalle {c}", "Halle am Markt {c}", "Kreissporthalle {c}", "Sporthalle {c}-Nord",
        "Dreifeldhalle {c}", "Sporthalle am Wall {c}", "Mehrzweckhalle {c}"]

FIRST_M = ["Jonas", "Lukas", "Finn", "Noah", "Mats", "Till", "Erik", "Paul", "Felix", "Jakob", "Moritz", "Henrik",
           "Leon", "Malte", "Ole", "Bastian", "Carl", "Simon", "Fabian", "Johann", "Torben", "Lasse", "Vincent",
           "Anton", "Emil", "Hannes", "Jannik", "Kilian", "Linus", "Marlon", "Nils", "Oskar", "Philipp", "Quirin",
           "Rasmus", "Sebastian", "Tobias", "Valentin", "Wim", "Yannick", "Benno", "Dominik", "Florian", "Gregor",
           "Hendrik", "Ivo", "Jasper", "Konstantin", "Lennart", "Matthis", "Niclas", "Robin", "Steffen", "Theo",
           "Ulrich", "Volker", "Arne", "Bjarne", "Clemens", "David", "Elias", "Frederik", "Gustav", "Henning"]
FIRST_F = ["Lena", "Mia", "Jule", "Frieda", "Svea", "Ida", "Hanna", "Merle", "Clara", "Paula", "Greta", "Lotta",
           "Emma", "Nele", "Thea", "Marie", "Johanna", "Leonie", "Antonia", "Carla", "Elisa", "Fenja", "Helene",
           "Inga", "Jana", "Katharina", "Luisa", "Maren", "Nora", "Pia", "Rieke", "Sophie", "Tilda", "Ronja",
           "Wiebke", "Anouk", "Berit", "Smilla", "Femke", "Mareike", "Vivien", "Linnea", "Tjorven", "Hedda"]
FIRST_NORD_M = ["Aki", "Eero", "Ilmari", "Joel", "Kalle", "Lauri", "Miro", "Oskari", "Pekka", "Rasmus", "Sami",
                "Teemu", "Ville", "Arvid", "Hampus", "Linus", "Viggo", "Albin", "Elmer", "Sixten", "Otto", "Veeti"]
FIRST_NORD_F = ["Aino", "Elina", "Iida", "Kaisa", "Linnea", "Minja", "Oona", "Saara", "Tuuli", "Ebba", "Saga",
                "Alva", "Tindra", "Moa"]
FIRST_EAST_M = ["Ondřej", "Matěj", "Vojtěch", "Jakub", "Tomáš", "Filip", "Dāvis", "Rihards", "Kacper", "Szymon"]
FIRST_EAST_F = ["Tereza", "Barbora", "Kristýna", "Anete", "Zuzana", "Agata"]
LAST = ["Harmsen", "Brandt", "Köhnlein", "Thiessen", "Wiedemann", "Ostermeier", "Albrecht", "Bertram", "Claasen",
        "Dorfner", "Eggers", "Fahrenholz", "Gerdes", "Hallmann", "Iwers", "Jessen", "Kammler", "Lindemeyer", "Möllring",
        "Nordhoff", "Oltmanns", "Petersen", "Quast", "Rademacher", "Seebeck", "Timmermann", "Ullrich", "Vosgerau",
        "Wendland", "Zöllner", "Ahlers", "Bödeker", "Carstens", "Dierks", "Engelke", "Feddersen", "Grotefend",
        "Hinrichs", "Jacobsen", "Kühnel", "Lüttge", "Mertesacker", "Niemeyer", "Overbeck", "Pagels", "Riecken",
        "Schlüter", "Tönnies", "Ungerer", "Voß", "Warnecke", "Bachmeier", "Eichhorn", "Frenzel", "Gaßner", "Hörl",
        "Kreitmair", "Lechner", "Moosbrugger", "Pfister", "Rauscher", "Seidl", "Traxler", "Wimmer", "Zirngibl",
        "Brückner", "Dietze", "Fischbach", "Gruber", "Hecht", "Kessler", "Lorenzen", "Marquardt", "Neuber",
        "Oppermann", "Prieß", "Reinholz", "Schoppe", "Tetzlaff", "Uhlig", "Vierling", "Weidner", "Zander", "Asmus",
        "Bendig", "Dannenberg", "Ehlert", "Fehrmann", "Göbel", "Haberland", "Isensee", "Jürgensen", "Kretschmar",
        "Lambrecht", "Mahnke", "Nitschke", "Ohlsen", "Pohlmann", "Ruschke", "Steinhoff", "Thormählen", "Vollbrecht",
        "Wichmann", "Zeidler", "Buschmann", "Degenhardt", "Ferber", "Gnauck", "Hammerschmidt", "Kaltenbach",
        "Langhoff", "Meinecke", "Nagelschmidt", "Osterkamp", "Prahl", "Rodewald", "Sievers", "Treptow", "Wolters"]
LAST_NORD = ["Lindqvist", "Sandvik", "Mäkelä", "Rantanen", "Koskela", "Heinonen", "Laaksonen", "Virtala", "Salmela",
             "Tuominen", "Hakala", "Nyberg", "Åkerlund", "Bergkvist", "Engström", "Hedlund", "Sjöberg", "Wallin",
             "Ylönen", "Peltola", "Kivelä", "Saarela", "Aaltonen", "Nurmela", "Rautio", "Halonen"]
LAST_EAST = ["Novotný", "Dvořák", "Procházka", "Kučera", "Veselý", "Horák", "Bērziņš", "Kalniņš", "Zieliński",
             "Wójcik", "Šimek", "Marek"]


def rng_for(*key) -> random.Random:
    h = hashlib.sha256("|".join(str(k) for k in key).encode()).hexdigest()
    return random.Random(int(h[:16], 16))


def origin(name: str) -> str:
    """Grobe Herkunft aus dem echten Namen, damit die Mischung im Kader erhalten bleibt."""
    low = name.lower()
    last = low.split()[-1] if low.split() else low
    if re.search(r"(aa|ää|uu|yy|ii|öö)", low) or last.endswith(("nen", "la", "lä", "sson", "qvist", "ström", "vaara")):
        return "nord"
    if re.search(r"[řčšžěůąłńśź]", low) or last.endswith(("ová", "ski", "ska", "czak", "ík", "ák", "ý", "š", "ņš", "ins")):
        return "east"
    return "de"


def club_key(name: str) -> str:
    return re.sub(r"\s+II$", "", name.replace("Lady ", "")).strip()


def town(r: random.Random, used: set) -> str:
    for _ in range(500):
        a = r.choice(TOWN_A)
        t = a + r.choice(TOWN_B)
        # Jede Vorsilbe nur einmal, sonst klingen die Städte alle gleich
        if t not in used and a not in used:
            used.update((t, a))
            return t
    raise RuntimeError("keine freie Stadt")


def club_name(r: random.Random, city: str, used: set, real_words: set) -> tuple:
    for _ in range(500):
        form = r.randrange(5)
        nick = r.choice(DE_NICK if r.random() < 0.25 else NICK)
        if nick in real_words or nick in used:
            continue
        name = [f"{r.choice(PREFIX)} {city}", f"{city} {nick}", f"{r.choice(PREFIX)} {city} {nick}",
                f"{r.choice(PREFIX)} {city}", f"{nick} {city}"][form]
        if name not in used:
            used.update((name, nick))
            return name, nick
    raise RuntimeError("kein freier Vereinsname")


def abbr_of(name: str, city: str, used: set) -> str:
    words = [w for w in re.findall(r"[A-ZÄÖÜ][\wÄÖÜäöüß]*", name)]
    tries = ["".join(w[0] for w in words)[:4], city[:3].upper(), (city[:2] + words[-1][0]).upper(), city[:4].upper()]
    for a in tries:
        a = a.replace("Ä", "A").replace("Ö", "O").replace("Ü", "U")
        if len(a) >= 3 and a not in used:
            used.add(a)
            return a
    n = 2
    while f"{city[:2].upper()}{n}" in used:
        n += 1
    used.add(f"{city[:2].upper()}{n}")
    return f"{city[:2].upper()}{n}"


def person(real: str, woman: bool, used: set, real_names: set) -> tuple:
    o = origin(real)
    r = rng_for("person", real, woman)
    for _ in range(2000):
        if woman:
            first = r.choice(FIRST_NORD_F if o == "nord" else FIRST_EAST_F if o == "east" else FIRST_F)
        else:
            first = r.choice(FIRST_NORD_M if o == "nord" else FIRST_EAST_M if o == "east" else FIRST_M)
        last = r.choice(LAST_NORD if o == "nord" else LAST_EAST if o == "east" else LAST)
        full = f"{first} {last}"
        # Kein echter Name, auch nicht als Teil eines erfundenen (Anton Unger in Anton Ungerer)
        if full not in used and not any(full.startswith(n) for n in real_names):
            used.add(full)
            return full, last
    raise RuntimeError("kein freier Name")


def crest(tid: str, name: str, nick: str, abbr: str, c1: str, c2: str, style: int) -> None:
    def rgb(s):
        s = s.lstrip("#")
        return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))

    a, b = rgb(c1), rgb(c2)
    if sum(abs(x - y) for x, y in zip(a, b)) < 90:  # zu ähnlich: Zweitfarbe aufhellen oder abdunkeln
        b = (245, 246, 248) if sum(a) < 380 else (16, 20, 30)
    light = sum(a) > 560
    field = G.hexc("%02x%02x%02x" % a)
    ring = G.hexc("%02x%02x%02x" % b)
    dark = G.hexc("10141c") if not light else G.hexc("2a2f3a")
    ink = G.hexc("10141c") if light else G.hexc("ffffff")
    shapes = [G.shield_classic, G.shield_notch, G.shield_round, G.shield_hex, G.shield_angle]
    sh = shapes[style % len(shapes)]()
    img, clip = G.base(sh, dark, field, ring)
    r = rng_for("crest", name)
    # Diagonale oder Querbalken in der Zweitfarbe
    deco = style // len(shapes) % 3
    if deco == 0:
        G.poly_on(img, [(0, 64), (100, 30), (100, 44), (0, 78)], ring, clip)
    elif deco == 1:
        G.poly_on(img, [(0, 18), (100, 18), (100, 27), (0, 27)], ring, clip)
    else:
        G.poly_on(img, G.star(50, 30, 9, 4), ring, clip)
    # Lochball als Liga-Motiv
    G.outline_poly(img, G.circle(50, 46, 15), dark, 2.4, clip)
    G.poly_on(img, G.circle(50, 46, 15), G.hexc("f4f5f7"), clip)
    for k in range(7):
        ang = k / 7 * 6.283 + r.random() * 0.4
        cx, cy = 50 + 8.5 * math.cos(ang), 46 + 8.5 * math.sin(ang)
        G.poly_on(img, G.circle(cx, cy, 2.1, 16), dark, clip)
    G.poly_on(img, G.circle(50, 46, 2.3, 16), dark, clip)
    G.text(img, abbr, 50, 77, 13 if len(abbr) <= 3 else 11, ink, font=G.FONT_I, stroke=1.2,
           stroke_col=dark if not light else G.hexc("ffffff"))
    G.ribbon(img, nick.upper(), 84, 10, ring, G.hexc("10141c") if sum(b) > 500 else G.hexc("ffffff"),
             size=7.4, w=70, outline=dark)
    G.finish(img, tid)


def main() -> None:
    src = json.loads(SRC.read_text(encoding="utf-8"))
    teams = src["teams"]
    real_names = {p["name"] for t in teams for p in t["players"] + t["bench"] + t.get("spare_keepers", [])}
    real_words = set()
    for t in teams:
        real_words.update(re.findall(r"[A-ZÄÖÜ][\wäöüß]+", t["name"] + " " + t["city"]))
    towns_used = set(t["city"] for t in teams)
    city_map, club_map, names_used, abbr_used, person_map = {}, {}, set(), set(), {}
    out_teams = []
    for t in teams:
        key = club_key(t["name"])
        if t["city"] not in city_map:
            city_map[t["city"]] = town(rng_for("stadt", t["city"]), towns_used)
        city = city_map[t["city"]]
        if key not in club_map:
            name, nick = club_name(rng_for("verein", key), city, names_used, real_words)
            club_map[key] = {"name": name, "nick": nick, "abbr": abbr_of(name, city, abbr_used),
                             "arena": rng_for("halle", key).choice(HALL).format(c=city),
                             "style": len(club_map) * 7 % 15}
        c = club_map[key]
        woman = str(t["league"]) == "2448"
        n = dict(t)
        n["name"] = c["name"] + (" II" if t["name"].endswith(" II") else "")
        n["city"] = city
        n["abbr"] = c["abbr"]
        n["arena"] = c["arena"]
        n["history"] = [dict(h, l=league_name(h.get("l", ""))) for h in t.get("history", [])]
        for part in ("players", "bench", "spare_keepers"):
            rows = []
            for p in t.get(part, []):
                q = dict(p)
                q.pop("pid", None)
                k = (p["name"], woman)
                if k not in person_map:
                    person_map[k] = person(p["name"], woman, set(v[0] for v in person_map.values()), real_names)
                q["name"], q["last"] = person_map[k]
                rows.append(q)
            n[part] = rows
        out_teams.append(n)
        # Auf dem Band steht der Beiname, wenn der Verein einen trägt, sonst die Stadt
        band = c["nick"] if c["nick"] in c["name"] else city
        crest(str(t["id"]), c["name"], band, c["abbr"], t["c1"], t["c2"], c["style"])
    data = {"source": "frei erfunden", "stand": src.get("stand", ""),
            "hinweis": "Vereine, Städte, Hallen und Spieler sind erfunden. Ähnlichkeiten mit echten Vereinen oder Personen sind nicht beabsichtigt.",
            "leagues": LEAGUES, "teams": out_teams}
    OUT.write_text(json.dumps(data, ensure_ascii=False, indent=0), encoding="utf-8")
    print(len(out_teams), "Teams,", len(club_map), "Vereine,", len(person_map), "Spieler nach", OUT)


def league_name(s: str) -> str:
    return s.replace("FBL", "Liga").replace("FD-Pokal", "Pokal")


if __name__ == "__main__":
    main()
