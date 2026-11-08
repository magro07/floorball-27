#!/usr/bin/env python3
"""Alle Hallen-Texturen. Vorher gen_crests.py ausführen (Banner nutzen die Wappen).
Aufruf: ~/.cache/brise-test/run.sh python3 tools/arena/gen_textures.py

Schulsporthalle nach dem Vorbild der 1. FBL (docs/REFERENZ.md), alles frei erzeugt, keine Fotos.
"""
import math, os
import numpy as np
import sys
from PIL import Image, ImageColor, ImageDraw, ImageFont, ImageFilter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "textures")
F = "/usr/share/fonts/julietaula-montserrat-fonts/Montserrat-%s.otf"
rng = np.random.default_rng(27)


def font(style, size):
    return ImageFont.truetype(F % style, int(size))


def noise(h, w, beta=1.5, lo=0.0, hi=1e9, seed=None):
    """Periodisches 1/f^beta-Rauschen, Mittel 0, Std 1. lo/hi: Zyklen-Band."""
    r = np.random.default_rng(seed) if seed is not None else rng
    n = r.standard_normal((h, w), dtype=np.float32)
    S = np.fft.rfft2(n)
    fy = np.fft.fftfreq(h)[:, None] * h
    fx = np.fft.rfftfreq(w)[None, :] * w
    f = np.sqrt(fx * fx + fy * fy).astype(np.float32)
    f[0, 0] = 1
    g = f ** (-beta / 2 * 2 / 2)
    g *= (f >= lo) & (f <= hi)
    o = np.fft.irfft2(S * g, s=(h, w)).astype(np.float32)
    return (o - o.mean()) / (o.std() + 1e-6)


def save(a, name):
    Image.fromarray(np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8)).save(os.path.join(OUT, name), optimize=True)


# ------------------------------------------------------------------- Boden
# Kleine Kacheln für alle Hallen, dazu je Halle ein Linienbild (RGB Linienfarbe, Alpha Deckung).
LINE_W = 3072


def make_floor_tiles():
    S = 1024
    n = 1 + 0.018 * noise(S, S, 1.2, lo=8, hi=120, seed=2) + 0.03 * noise(S, S, 0.2, lo=160, seed=3)
    st_im = Image.new("L", (S, S), 0)
    ds = ImageDraw.Draw(st_im)
    r = np.random.default_rng(9)
    for _ in range(420):
        x, y0, a, l = r.uniform(0, S), r.uniform(0, S), r.uniform(0, 2 * math.pi), r.uniform(6, 70)
        ds.line((x, y0, x + l * math.cos(a), y0 + l * math.sin(a)), fill=int(r.uniform(20, 80)), width=1)
    st = np.asarray(st_im.filter(ImageFilter.GaussianBlur(0.8)), np.float32) / 255
    save((n * (1 - 0.12 * st)) * 0.5, "floor_detail.png")
    # Großflächiger Abrieb: bricht die Wiederholung der Kachel auf
    save(0.5 + 0.17 * noise(256, 256, 2.2, lo=1, hi=30, seed=1), "floor_wear.png")
    h_ = noise(512, 512, 0.3, lo=60, seed=21) * 0.5 + noise(512, 512, 1.8, lo=2, hi=40, seed=22) * 0.3
    dx = (np.roll(h_, -1, 1) - np.roll(h_, 1, 1)) * 0.5
    dy = (np.roll(h_, -1, 0) - np.roll(h_, 1, 0)) * 0.5
    k = 0.07
    nm = np.dstack((-dx * k, dy * k, np.ones_like(dx)))
    nm /= np.linalg.norm(nm, axis=2, keepdims=True)
    save(nm * 0.5 + 0.5, "floor_nrm.png")
    # Parkett: Stäbe 7 cm x 56 cm auf 4 m Kachel, jede Stabfarbe etwas anders. Hälftig hell für Faktor 2 im Shader.
    S = 1024
    PL = 36
    PX = 144
    a = np.ones((S, S, 3), np.float32)
    r = np.random.default_rng(12)
    grain = noise(S, S, 1.2, lo=20, seed=31)
    fine = np.sin(np.linspace(0, 300, S, dtype=np.float32))[None, :]
    for row in range(S // PL):
        off = r.integers(0, PX)
        for c in range(-1, S // PX + 1):
            x0 = c * PX + off
            v = 1 + r.normal(0, 0.075)
            t = np.array((1 + r.normal(0, 0.02), 1.0, 1 - r.normal(0, 0.03)), np.float32)
            a[row * PL:(row + 1) * PL, max(0, x0):max(0, x0 + PX)] = t * v
            if 0 <= x0 < S:
                a[row * PL:(row + 1) * PL, x0:x0 + 1] *= 0.72
        a[row * PL:row * PL + 1] *= 0.76
    a = a * (1 + 0.05 * grain[..., None] + 0.018 * (fine * grain)[..., None])
    save(a * 0.5, "mat_parquet.png")


COL = {"gruen": (62, 150, 92), "orange": (214, 96, 44), "gelb": (214, 190, 62), "rot": (190, 60, 58), "dunkel": (72, 88, 104), "hell": (112, 170, 216), "weiss": (240, 242, 244),
       "blau": (66, 112, 170), "schwarz": (28, 30, 34), "creme": (232, 222, 196)}


class Lines:
    def __init__(self, hall):
        self.hx, self.hz = hall["hx"], max(-hall["zf"], hall["zn"])
        self.W = LINE_W * 2
        self.px = self.W / (self.hx * 2)
        self.H = int(self.hz * 2 * self.px)
        self.base = ImageColor.getrgb(hall["floor"]["base"])
        self.im = Image.new("RGB", (self.W, self.H), self.base)
        self.mask = Image.new("L", (self.W, self.H), 0)
        self.d, self.m = ImageDraw.Draw(self.im), ImageDraw.Draw(self.mask)

    def X(self, x): return (x + self.hx) * self.px
    def Z(self, z): return (z + self.hz) * self.px

    def rect(self, x0, z0, x1, z1, col, a=255):
        b = (self.X(min(x0, x1)), self.Z(min(z0, z1)), self.X(max(x0, x1)), self.Z(max(z0, z1)))
        self.d.rectangle(b, fill=col)
        self.m.rectangle(b, fill=a)

    def ln(self, x0, z0, x1, z1, col, w=0.05):
        if x0 == x1:
            self.rect(x0 - w / 2, z0, x0 + w / 2, z1, col)
        else:
            self.rect(x0, z0 - w / 2, x1, z0 + w / 2, col)

    def box(self, x0, z0, x1, z1, col, w=0.05):
        self.ln(x0, z0, x1, z0, col, w)
        self.ln(x0, z1, x1, z1, col, w)
        self.ln(x0, z0, x0, z1, col, w)
        self.ln(x1, z0, x1, z1, col, w)

    def arc(self, cx, cz, r, a0, a1, col, w=0.05):
        b = (self.X(cx - r), self.Z(cz - r), self.X(cx + r), self.Z(cz + r))
        self.d.arc(b, a0, a1, fill=col, width=max(2, int(w * self.px)))
        self.m.arc(b, a0, a1, fill=255, width=max(2, int(w * self.px)))

    def dot(self, x, z, r, col):
        b = (self.X(x - r), self.Z(z - r), self.X(x + r), self.Z(z + r))
        self.d.ellipse(b, fill=col)
        self.m.ellipse(b, fill=255)

    def floorball(self, col=COL["weiss"]):
        """Markierung nach rink.gd: gestrichelte Mittellinie, Torraum, Torwartraum, Bully-Punkte."""
        z = -10.0
        while z < 10.0:
            self.ln(0, z, 0, min(z + 0.62, 10.0), col, 0.07)
            z += 1.0
        self.dot(0, 0, 0.15, col)
        for sx in (-1, 1):
            self.box(sx * 13.5, -2.5, sx * 17.5, 2.5, col)
            self.box(sx * 15.5, -1.25, sx * 17.1, 1.25, col)
            self.rect(sx * 17.125, -0.8, sx * 17.175, 0.8, col)
            self.dot(sx * 13.15, 0, 0.09, col)
            for sz in (-1, 1):
                self.dot(sx * 17.15, sz * 8.5, 0.10, col)
        for sz in (-1, 1):
            self.dot(0, sz * 8.5, 0.10, col)

    def basket(self, cx, col, w=0.05, hz=11.6):
        """Basketballfeld quer zur Halle."""
        self.box(cx - 6.8, -hz, cx + 6.8, hz, col, 0.06)
        self.ln(cx - 6.8, 0, cx + 6.8, 0, col, w)
        self.arc(cx, 0, 1.8, 0, 360, col, w)
        for sz, a0, a1 in ((-1, 0, 180), (1, 180, 360)):
            self.arc(cx, sz * (hz - 1.6), 6.25, a0, a1, col, w)
            self.box(cx - 2.45, sz * hz, cx + 2.45, sz * (hz - 5.8), col, w)
            self.arc(cx, sz * (hz - 5.8), 1.8, 0, 360, col, w)

    def handball(self, col, col2=None, x=20.0, hz=10.0):
        self.box(-x, -hz, x, hz, col)
        for sx, a0, a1 in ((-1, 270, 450), (1, 90, 270)):
            self.arc(sx * x, 0, 6.0, a0, a1, col)
            self.arc(sx * x, 0, 9.0, a0, a1, col2 or col)

    def volley(self, cx, cz, col, w=0.05):
        self.box(cx - 9, cz - 4.5, cx + 9, cz + 4.5, col, w)
        self.ln(cx, cz - 4.5, cx, cz + 4.5, col, w)
        for s in (-3, 3):
            self.ln(cx + s, cz - 4.5, cx + s, cz + 4.5, col, w)

    def badminton(self, cx, cz, col, w=0.04):
        self.box(cx - 6.7, cz - 3.05, cx + 6.7, cz + 3.05, col, w)
        self.ln(cx, cz - 3.05, cx, cz + 3.05, col, w)
        self.ln(cx - 6.7, cz, cx + 6.7, cz, col, w)

    def save(self, name):
        H = int(self.hz * 2 * LINE_W / (self.hx * 2))
        rgb = np.asarray(self.im.resize((LINE_W, H), Image.LANCZOS), np.uint8)
        a = np.asarray(self.mask.resize((LINE_W, H), Image.LANCZOS), np.uint8)
        Image.fromarray(np.dstack((rgb, a))).save(os.path.join(OUT, name), optimize=True)


def lines_schule(l):
    C = COL
    # Dunkleres Mittelfeld mit Volleyballfeld wie im Vorbild
    l.rect(-9.0, -5.0, 9.0, 4.0, (84, 124, 160))
    l.box(-9, -5.0, 9, 4.0, C["hell"], 0.06)
    l.ln(0, -5.0, 0, 4.0, C["hell"], 0.06)
    for sx in (-3, 3):
        l.ln(sx, -5.0, sx, 4.0, C["hell"], 0.05)
    for cx in (-15.0, 0.0, 15.0):
        l.basket(cx, C["gruen"])
    l.box(-20.4, -10.3, 20.4, 10.3, C["rot"], 0.05)
    for sx, a0, a1 in ((-1, 270, 450), (1, 90, 270)):
        l.arc(sx * 20.4, 0, 6.0, a0, a1, C["rot"], 0.05)
        l.arc(sx * 20.4, 0, 9.0, a0, a1, C["dunkel"], 0.05)
    for x in (-8.2, 8.2):
        l.ln(x, -13.5, x, 13.5, C["orange"], 0.09)
    for sx in (-1, 1):
        for sz in (-1, 1):
            l.badminton(sx * 15.6, sz * 7.2, C["gelb"])
    for z in (-9.0, 9.0):
        l.ln(-24, z, 24, z, C["blau"], 0.05)
    for sx, a0, a1 in ((-1, 270, 450), (1, 90, 270)):
        l.arc(sx * 21.0, 0, 4.2, a0, a1, C["gruen"], 0.05)
        l.arc(sx * 14.4, 0, 7.5, a0, a1, (192, 196, 200), 0.04)
    for cx in (-15.6, 15.6):
        l.box(cx - 4.5, -9, cx + 4.5, 9, C["gruen"], 0.05)
        l.ln(cx, -9, cx, 9, C["gruen"], 0.05)
        l.ln(cx - 1.5, -9, cx - 1.5, 9, C["hell"], 0.04)
        l.ln(cx + 1.5, -9, cx + 1.5, 9, C["hell"], 0.04)
    for x in (-5.2, 5.2, -11.6, 11.6):
        l.ln(x, -8.4, x, 8.4, C["gruen"], 0.05)
    for z in (-3.1, 3.1):
        l.ln(-14.2, z, 14.2, z, C["gruen"], 0.05)
    for i in range(3):
        l.arc(-9 + i * 9, -7.6, 3.2, 200, 340, C["gelb"], 0.04)
        l.arc(-9 + i * 9, 7.6, 3.2, 20, 160, C["rot"], 0.04)
    l.arc(0, 0, 6.75, 0, 360, C["dunkel"], 0.04)


def lines_dreifach(l):
    C = COL
    # Vorhangschienen der Teilung als Querstreifen, drei Basketballfelder, Handball längs
    for x in (-8.3, 8.3):
        l.ln(x, -15, x, 13.6, C["schwarz"], 0.1)
    for cx in (-16.6, 0.0, 16.6):
        l.basket(cx, C["weiss"], hz=12.0)
        l.volley(cx, 0, C["gelb"])
    l.handball(C["blau"], C["blau"], x=21.0, hz=11.0)


def lines_verein(l):
    C = COL
    # Eigene Vereinshalle: fast nur Floorball, abgesetztes Spielfeld
    l.rect(-20.0, -10.0, 20.0, 10.0, (72, 88, 112))
    l.basket(0, (106, 122, 140), hz=11.0)


def lines_alt(l):
    C = COL
    # Parkett mit wenigen, stark abgenutzten Linien
    l.basket(0, C["schwarz"], 0.05, hz=11.0)
    l.volley(0, 0, C["rot"])
    l.handball(C["creme"], x=20.0, hz=10.0)


def lines_parkett(l):
    C = COL
    l.basket(0, C["schwarz"], hz=12.0)
    l.volley(0, 0, C["rot"])
    for sx in (-1, 1):
        l.badminton(sx * 15.0, 7.0, C["gruen"])
        l.badminton(sx * 15.0, -7.0, C["gruen"])


def lines_rotbelag(l):
    C = COL
    l.handball(C["weiss"], C["weiss"], x=22.0, hz=10.6)
    for cx in (-14.0, 14.0):
        l.basket(cx, C["gelb"], hz=11.5)
    l.volley(0, 0, C["blau"])


def lines_gruenbelag(l):
    C = COL
    for cx in (-9.0, 9.0):
        l.volley(cx, 0, C["gelb"])
    l.handball(C["weiss"], x=20.0, hz=10.0)
    l.basket(0, (214, 170, 80), hz=11.0)


def lines_finale(l):
    # Feiner Belag, nur Floorball
    l.rect(-20.0, -10.0, 20.0, 10.0, (30, 56, 104))


def make_lines():
    import hall_specs as HS
    for id_ in HS.HALLS:
        h = HS.spec(id_)
        l = Lines(h)
        globals()["lines_" + id_](l)
        l.floorball()
        l.save("lines_%s.png" % id_)


# ------------------------------------------------------------------- Bande
PW, PH = 2048, 300      # eine Tafel = 3,4 m x 0,5 m
AW, AH = 4096, 2048     # 2 Spalten, 6 Zeilen; ab y=1800 neutrale Kunststofffläche


def icon(d, kind, cx, cy, r, col, bg):
    if kind == "bolt":
        pts = [(0.25, -1), (-0.55, 0.15), (-0.02, 0.15), (-0.3, 1), (0.6, -0.25), (0.05, -0.25)]
        d.polygon([(cx + x * r, cy + y * r) for x, y in pts], fill=col)
    elif kind == "pass":
        for i in range(3):
            x = cx - r + i * 0.72 * r
            d.polygon([(x, cy - r), (x + 0.5 * r, cy - r), (x + r, cy), (x + 0.5 * r, cy + r), (x, cy + r), (x + 0.5 * r, cy)], fill=col)
    elif kind == "peak":
        d.polygon([(cx - r * 1.2, cy + r * .8), (cx - r * .25, cy - r * .9), (cx + r * .15, cy - r * .1), (cx + r * .5, cy - r * .5), (cx + r * 1.2, cy + r * .8)], fill=col)
    elif kind == "wheat":
        d.line((cx, cy + r, cx, cy - r), fill=col, width=int(r * .14))
        for i in range(4):
            y = cy + r * 0.5 - i * r * 0.46
            for sg in (-1, 1):
                d.polygon([(cx, y), (cx + sg * r * .5, y - r * .42), (cx + sg * r * .62, y - r * .12), (cx + sg * r * .1, y + r * .3)], fill=col)
    elif kind == "wave":
        for k in range(3):
            pts = [(cx - r * 1.2 + i * 2.4 * r / 40, cy - r * .55 + k * r * .55 + math.sin(i / 40 * 6.3) * r * .2) for i in range(41)]
            d.line(pts, fill=col, width=int(r * .24), joint="curve")
    elif kind == "shoe":
        pts = [(-1.2, .55), (-1.2, -.5), (-.75, -.55), (-.3, -.1), (.1, .05), (.9, .2), (1.2, .55)]
        d.polygon([(cx + x * r, cy + y * r) for x, y in pts], fill=col)
        d.rectangle((cx - 1.2 * r, cy + .62 * r, cx + 1.2 * r, cy + .8 * r), fill=col)
    elif kind == "cup":
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=col)
        d.ellipse((cx - r * .62, cy - r * .62, cx + r * .62, cy + r * .62), fill=bg)
        d.ellipse((cx - r * .34, cy - r * .34, cx + r * .34, cy + r * .34), fill=col)
    elif kind == "truck":
        d.rectangle((cx - 1.25 * r, cy - .6 * r, cx + .3 * r, cy + .45 * r), fill=col)
        d.polygon([(cx + .4 * r, cy - .25 * r), (cx + .95 * r, cy - .25 * r), (cx + 1.25 * r, cy + .1 * r), (cx + 1.25 * r, cy + .45 * r), (cx + .4 * r, cy + .45 * r)], fill=col)
        for x in (-.8, .8):
            d.ellipse((cx + (x - .24) * r, cy + .3 * r, cx + (x + .24) * r, cy + .78 * r), fill=col)
    elif kind == "star":
        pts = []
        for i in range(10):
            a = -math.pi / 2 + i * math.pi / 5
            q = r if i % 2 == 0 else r * .42
            pts.append((cx + q * math.cos(a), cy + q * math.sin(a)))
        d.polygon(pts, fill=col)
    elif kind == "drop":
        d.ellipse((cx - r * .68, cy - r * .36, cx + r * .68, cy + r), fill=col)
        d.polygon([(cx, cy - r), (cx - r * .62, cy + r * .02), (cx + r * .62, cy + r * .02)], fill=col)


SPONSORS = [
    # Name, Zusatz, Hintergrund, Schrift, Icon, Schriftstil
    ("BLITZWERK", "STROM & ENERGIE", "#ffffff", "#e8590c", "bolt", "BlackItalic"),
    ("QUERPASS", "MOBILFUNK", "#0e3a8a", "#ffffff", "pass", "ExtraBoldItalic"),
    ("FJELLBRAND", "OUTDOOR", "#ffffff", "#0b6e4f", "peak", "Black"),
    ("KORNKÖNIG", "MÜSLI SEIT 1927", "#f5b301", "#3b2206", "wheat", "Black"),
    ("SEEBRISE", "LIMONADE", "#ffffff", "#0894c9", "wave", "ExtraBoldItalic"),
    ("HALLENHELD", "SPORTSCHUHE", "#d6112c", "#ffffff", "shoe", "BlackItalic"),
    ("ZWIRBEL", "KAFFEERÖSTEREI", "#ffffff", "#4a2a14", "cup", "Black"),
    ("OSTWIND", "LOGISTIK", "#ffffff", "#5a2ca0", "truck", "BlackItalic"),
    ("GLÜHWURM", "SOLARTECHNIK", "#10151f", "#ffd21f", "star", "ExtraBold"),
    ("TROPFSTEIN", "MINERALWASSER", "#ffffff", "#1565c0", "drop", "Bold"),
]


def plastic(h, w, seed):
    """Schwarzer Kunststoff mit hellen Schrammen unten (float RGB)."""
    base = 0.055 + 0.006 * noise(h, w, 1.8, lo=1, seed=seed)
    y = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    dirt = np.clip(noise(h, w, 1.4, lo=4, seed=seed + 1) * 0.5 + 0.5, 0, 1) * np.clip((y - 0.6) / 0.4, 0, 1) ** 1.5
    a = base + 0.05 * dirt
    return np.dstack((a, a, a * 1.04))


def panel(i):
    """Kleine weiße Sponsorenschrift auf der Bande, frei erfundene Namen."""
    S = 2
    W, H = PW * S, PH * S
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if i % 2 == 0:
        return fh_panel(W, H).resize((PW, PH), Image.LANCZOS)
    if i < len(SPONSORS):
        name, sub, _, _, ic, style = SPONSORS[i]
        fg = "#f2f3f5"
    else:
        name, sub, ic, style, fg = "FLOORBALL 27", "", "star", "BlackItalic", "#f2f3f5"
    h = H * 0.42
    f = font(style, h)
    tw = d.textlength(name, font=f)
    # Zwei Wiederholungen je Tafel, wie die schmalen Schriftzüge am echten Vorbild
    for cx in (W * 0.27, W * 0.73):
        ir = h * 0.42
        icon(d, ic, cx - tw / 2 - ir * 1.4, H * 0.5, ir, fg, "#101114")
        d.text((cx - tw / 2, H * 0.68), name, font=f, fill=fg, anchor="ls")
    return im.resize((PW, PH), Image.LANCZOS)


# ------------------------------------------------------------------- Werbung floorballheroes.net
FH_LOGO = os.path.join(ROOT, "tools", "arena", "werbung", "floorballheroes_logo.png")
FH_URL = "floorballheroes.net"
FH_NAVY, FH_RED = "#032432", "#dd1616"


def fh_logo(h, mono=None):
    """Logo in Höhe h. mono: eine Farbe für die hellen Flächen, die dunklen Linien bleiben frei (Bande)."""
    im = Image.open(FH_LOGO).convert("RGBA")
    im = im.resize((int(im.width * h / im.height), int(h)), Image.LANCZOS)
    if mono is None:
        return im
    a = np.asarray(im).astype(np.float32)
    rgb = a[..., :3]
    # Navy-Umriss und Löcher: dunkel und bläulich. Alles andere (Ball, Cape) wird Schriftfarbe.
    dark = np.clip((260 - rgb.sum(axis=2)) / 60, 0, 1) * (rgb[..., 2] >= rgb[..., 0])
    alpha = a[..., 3] * (1 - dark)
    out = Image.new("RGBA", im.size, mono)
    out.putalpha(Image.fromarray(alpha.astype(np.uint8)))
    return out


def fh_panel(W, H):
    """Bandentafel: Logo und Adresse zweimal, weiß auf Kunststoff wie die anderen Schriftzüge."""
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    lg = fh_logo(H * 0.74, "#f2f3f5")
    # Zwei Schriftzüge je Tafel: jeder bekommt knapp die halbe Breite
    size = H * 0.36
    f = font("BlackItalic", size)
    tw = d.textlength(FH_URL, font=f)
    room = W * 0.43 - lg.width * 1.08
    if tw > room:
        f = font("BlackItalic", size * room / tw)
        tw = d.textlength(FH_URL, font=f)
    for cx in (W * 0.27, W * 0.73):
        x0 = cx - (tw + lg.width * 1.08) / 2
        im.alpha_composite(lg, (int(x0), int(H * 0.13)))
        d.text((x0 + lg.width * 1.08, H * 0.66), FH_URL, font=f, fill="#f2f3f5", anchor="ls")
    return im


def make_boards():
    pl = plastic(AH, AW, 31)
    atlas = Image.fromarray((np.clip(pl, 0, 1) * 255).astype(np.uint8)).convert("RGBA")
    atlas = Image.new("RGBA", (AW, AH), (0, 0, 0, 255))
    for i in range(12):
        c, r = i % 2, i // 2
        p = plastic(PH, PW, 40 + i)
        bg = Image.fromarray((np.clip(p, 0, 1) * 255).astype(np.uint8)).convert("RGBA")
        bg.alpha_composite(panel(i))
        # Stoß zwischen Bandenelementen und Einzelspuren
        d = ImageDraw.Draw(bg)
        d.line((1, 0, 1, PH), fill=(60, 62, 66, 255), width=3)
        d.line((PW - 2, 0, PW - 2, PH), fill=(60, 62, 66, 255), width=3)
        r2 = np.random.default_rng(100 + i)
        for _ in range(9):
            x, y = r2.uniform(0, PW), r2.uniform(90, PH - 8)
            l = r2.uniform(8, 60)
            d.line((x, y, x + l, y + r2.uniform(-4, 4)), fill=(150, 152, 158, int(r2.uniform(25, 70))), width=2)
        atlas.paste(bg, (c * PW, r * PH))
    plain = plastic(AH - 1800, AW, 77)
    atlas.paste(Image.fromarray((np.clip(plain, 0, 1) * 255).astype(np.uint8)).convert("RGBA"), (0, 1800))
    # Grauwerte: Hintergrund und Schrift färbt boards.gdshader je Halle
    atlas.convert("L").resize((AW // 2, AH // 2), Image.LANCZOS).save(os.path.join(OUT, "boards_atlas.png"), optimize=True)


# ------------------------------------------------------------------- Banner, LED, Würfel
# Neutrale Liga-Motive; die Halle ersetzt jedes zweite Banner zur Laufzeit durch das Heimteam.
BANNERS = [(FH_NAVY, "#ffffff", FH_RED), ("#f4f6fa", FH_NAVY, FH_RED), (FH_RED, "#ffffff", FH_NAVY),
           ("#10151f", "#ffffff", FH_RED), (FH_NAVY, "#ffffff", "#f4f6fa"), ("#f4f6fa", FH_NAVY, FH_NAVY),
           (FH_RED, "#ffffff", "#f4f6fa"), (FH_NAVY, "#ffc22e", FH_RED)]


def make_banners():
    """Hängende Stoffbanner mit Logo und Adresse von floorballheroes.net."""
    W, H = 256, 704
    atlas = Image.new("RGB", (W * 8, H), (20, 20, 24))
    for i, (col, fg, acc) in enumerate(BANNERS):
        b = Image.new("RGBA", (W * 2, H * 2), col)
        d = ImageDraw.Draw(b)
        d.polygon([(0, H * 2), (W * 2, H * 2 - 300), (W * 2, H * 2)], fill=acc)
        d.rectangle((0, 0, W * 2, 26), fill=acc)
        # Logo auf hellem Grund direkt, auf dunklem in einer hellen Scheibe, damit der Umriss steht
        lg = fh_logo(330)
        if sum(int(col[k:k + 2], 16) for k in (1, 3, 5)) < 500:
            d.ellipse((W - 220, 150, W + 220, 590), fill="#f4f6fa")
        b.alpha_composite(lg, (W - lg.width // 2, 205))
        for t, y, size in (("FLOORBALL", 820, 104), ("HEROES", 960, 150)):
            f = font("BlackItalic", size)
            tw = d.textlength(t, font=f)
            if tw > W * 2 - 44:
                f = font("BlackItalic", size * (W * 2 - 44) / tw)
            d.text((W, y), t, font=f, fill=fg, anchor="ms")
        f = font("ExtraBoldItalic", 46)
        d.text((W, 1060), FH_URL, font=f, fill=fg, anchor="ms")
        a = np.asarray(b.convert("RGB"), np.float32) / 255
        x = np.linspace(0, 1, W * 2, dtype=np.float32)[None, :, None]
        fold = 1 + 0.05 * np.sin(x * 19 + i) + 0.03 * np.sin(x * 47 + 2 * i)
        a = np.clip(a * fold, 0, 1)
        atlas.paste(Image.fromarray((a * 255).astype(np.uint8)).resize((W, H), Image.LANCZOS), (i * W, 0))
    atlas.save(os.path.join(OUT, "banners_atlas.png"), optimize=True)


def make_signs():
    """Sponsorenschilder an den Wänden, frei erfundene Namen. Sechs Zeilen zu 1024 x 256."""
    W, H = 1024, 256
    rows = [("GLÜHWURM", "SOLARTECHNIK", "#0d0e11", "#f4f4f4"), ("TROPFSTEIN", "MINERALWASSER", "#0d0e11", "#f4f4f4"),
            ("SEEBRISE", "LIMONADE", "#1b9aa0", "#ffffff"), ("HALLENHELD", "SPORTSCHUHE", "#d8432a", "#ffffff"),
            ("OSTWIND", "LOGISTIK", "#f2f3f0", "#30343a"), ("QUERPASS", "MOBILFUNK", "#0e3a8a", "#ffffff")]
    atlas = Image.new("RGB", (W, H * len(rows)))
    for i, (name, sub, bg, fg) in enumerate(rows):
        b = Image.new("RGB", (W * 2, H * 2), bg)
        d = ImageDraw.Draw(b)
        if i % 2 == 0:
            fh_sign(b, d, W * 2, H * 2, i)
            atlas.paste(b.resize((W, H), Image.LANCZOS), (0, i * H))
            continue
        f = font("BlackItalic", 210)
        tw = d.textlength(name, font=f)
        if tw > W * 2 - 120:
            f = font("BlackItalic", 210 * (W * 2 - 120) / tw)
        d.text((W, H * 1.2), name, font=f, fill=fg, anchor="ms")
        d.text((W, H * 1.72), sub, font=font("Bold", 56), fill=fg, anchor="ms")
        atlas.paste(b.resize((W, H), Image.LANCZOS), (0, i * H))
    atlas.save(os.path.join(OUT, "hall_signs.png"), optimize=True)


def fh_sign(b, d, W, H, i):
    """Wandschild floorballheroes.net: Logo links, Name und Adresse rechts."""
    bg, fg = [("#f4f6fa", FH_NAVY), (FH_NAVY, "#ffffff"), (FH_RED, "#ffffff")][i // 2 % 3]
    d.rectangle((0, 0, W, H), fill=bg)
    lg = fh_logo(H * 0.78)
    if bg != "#f4f6fa":
        d.ellipse((60, H * 0.06, 60 + H * 0.88, H * 0.94), fill="#f4f6fa")
    b.paste(lg, (int(60 + H * 0.44 - lg.width / 2), int(H * 0.11)), lg)
    x = 60 + H * 0.88 + 60
    f = font("BlackItalic", 190)
    tw = d.textlength("FLOORBALL HEROES", font=f)
    if tw > W - x - 50:
        f = font("BlackItalic", 190 * (W - x - 50) / tw)
    d.text((x, H * 0.55), "FLOORBALL HEROES", font=f, fill=fg, anchor="ls")
    d.text((x + 4, H * 0.83), FH_URL, font=font("ExtraBoldItalic", 84), fill=fg if bg != FH_RED else "#ffffff", anchor="ls")


# ------------------------------------------------------------------- Materialien
def tint(col, a):
    c = np.array(col, np.float32)
    return c[None, None, :] * a[..., None]


def make_generic():
    S = 1024
    # Beton der Stufen
    a = 1 + 0.075 * noise(S, S, 2.0, lo=2, seed=51) + 0.035 * noise(S, S, 0.6, lo=80, seed=52)
    save(tint((0.93, 0.93, 0.93), a), "mat_concrete.png")
    # Wand oben: gestrichenes Mauerwerk, hell beige bis creme
    a = 1 + 0.008 * noise(S, S, 2.0, lo=1, hi=8, seed=55) + 0.004 * noise(S, S, 0.3, lo=100, seed=56)
    yy, xx = np.mgrid[0:S, 0:S]
    joint = ((yy % (S // 8)) < 2) | (((xx + (yy // (S // 8)) % 2 * S // 8) % (S // 4)) < 2)
    save(tint((1.0, 1.0, 1.0), a * (1 - 0.018 * joint)) * 0.98, "mat_wall.png")
    # Prallschutz unten: helle Holzplatten, vier je Kachel
    n = noise(S, S, 1.8, lo=1, seed=70)
    grain = np.sin((n * 2.5 + np.linspace(0, 60, S, dtype=np.float32)[None, :]))
    plates = ((xx % (S // 4)) < 5)
    plates = ((xx % (S // 2)) < 3)
    save(tint((1.0, 1.0, 1.0), (0.97 + 0.006 * grain + 0.01 * noise(S, S, 1.2, lo=1, hi=20, seed=71)) * (1 - 0.26 * plates)), "mat_panel.png")
    # Stahl (gebürstet, Streifen in U)
    n = noise(512, 512, 1.0, lo=1, seed=58)
    n = 0.5 * n + 0.5 * n.mean(axis=1, keepdims=True) * 3
    save(tint((0.56, 0.58, 0.61), 1 + 0.05 * n), "mat_steel.png")
    # Sitze
    a = 1 + 0.05 * noise(256, 256, 1.5, lo=2, seed=59)
    save(tint((0.05, 0.13, 0.32), a), "mat_seat_navy.png")
    save(tint((0.72, 0.09, 0.11), a), "mat_seat_red.png")
    # Holz Tischplatte
    n = noise(512, 512, 1.8, lo=1, seed=60)
    grain = np.sin((n * 3 + np.linspace(0, 40, 512, dtype=np.float32)[:, None]))
    save(tint((1.0, 1.0, 1.0), 0.86 + 0.10 * grain), "mat_wood.png")
    # Klinker: drei Meter Kachel, Lagerfugen hell. Farbe kommt aus der Tönung.
    S = 512
    yy, xx = np.mgrid[0:S, 0:S]
    lay, hd = S // 16, S // 8
    row = yy // lay
    shift = (row % 2) * hd // 2
    col = (xx + shift) // hd
    rng_b = np.random.default_rng(14).uniform(0.78, 1.12, (17, 17))
    a = rng_b[row % 17, col % 17].astype(np.float32) * (1 + 0.05 * noise(S, S, 1.0, lo=20, seed=62))
    fuge = ((yy % lay) < 3) | (((xx + shift) % hd) < 3)
    a = np.where(fuge, 1.5, a)
    save(tint((0.62, 0.62, 0.62), a), "mat_brick.png")
    # Vorhang: schwere Webbahnen
    S = 256
    a = 0.86 + 0.03 * noise(S, S, 0.8, lo=30, seed=63)
    a = a * (1 + 0.04 * np.sin(np.arange(S, dtype=np.float32) / S * 2 * math.pi * 24)[:, None])
    save(tint((1, 1, 1), a), "mat_curtain.png")
    # Frottee: Schlingen als feines, grobes Korn, Webkante mit Streifen. Dunkle Tiefen geben dem Stoff Dicke.
    S = 256
    a = 0.8 + 0.11 * noise(S, S, 0.25, lo=40, seed=64) + 0.05 * noise(S, S, 1.5, lo=3, hi=30, seed=65)
    yy = np.arange(S, dtype=np.float32) / S
    band = ((yy % 0.5) > 0.40) & ((yy % 0.5) < 0.455)
    a = a * (1 - 0.16 * band[:, None])
    save(tint((0.97, 0.965, 0.95), np.clip(a, 0.4, 1.1)), "mat_towel.png")
    # Holzlamellen: helle Stäbe, dunkle Fugen; 1,2 m breite Kachel mit vier Stäben
    W = 256
    xx = np.arange(W, dtype=np.float32) / W
    a = np.where((xx * 4 % 1) < 0.62, 0.95 + 0.05 * np.sin(xx * 90), 0.1)
    a = np.repeat(a[None, :], 32, axis=0) * (1 + 0.03 * noise(32, W, 1.0, lo=2, seed=66))
    save(tint((1, 1, 1), a), "mat_slats.png")
    # Himmel hinter den Fenstern
    H = 128
    t = np.linspace(0, 1, H, dtype=np.float32)[:, None, None]
    a = np.array((0.70, 0.84, 0.97), np.float32)[None, None, :] * (1 - t) + np.array((0.93, 0.95, 0.96), np.float32)[None, None, :] * t
    save(np.repeat(a, 8, axis=1), "mat_sky.png")


def make_net():
    """Diamantmaschen 25 mm, Kachel 0,5 m = 512 px; RGBA, Alpha-Scissor."""
    S = 512
    SS_ = 4
    N = 20
    m = Image.new("L", (S * SS_, S * SS_), 0)
    d = ImageDraw.Draw(m)
    p = S * SS_ / N
    w = int(p * 0.07)
    for i in range(-N, 2 * N + 1):
        d.line((i * p, 0, i * p + S * SS_, S * SS_), fill=255, width=w)
        d.line((i * p, S * SS_, i * p + S * SS_, 0), fill=255, width=w)
    m = m.resize((S, S), Image.LANCZOS)
    a = np.asarray(m, np.float32) / 255
    a = np.clip(a * 1.5, 0, 1)
    rgb = np.zeros((S, S, 4), np.float32)
    v = 0.93 + 0.04 * noise(S, S, 1.0, lo=2, seed=62)
    rgb[..., 0] = rgb[..., 1] = v
    rgb[..., 2] = v * 0.99
    rgb[..., 3] = a
    Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, "net_alpha.png"), optimize=True)


def make_fan():
    """U < 0,5: Trikot (neutral hell, per Instanzfarbe einfärbbar).
    U >= 0,5: vier Zeilen von oben Haut, Haare, Hose, Schuhe."""
    S = 256
    a = np.ones((S, S, 3), np.float32) * 0.82
    fold = 1 + 0.07 * noise(S, S // 2, 1.6, lo=2, seed=63)
    a[:, : S // 2] = 0.82 * fold[..., None]
    q = S // 4
    r = 1 + 0.05 * noise(S, S // 2, 1.5, lo=3, seed=64)
    for i, c in enumerate(((0.85, 0.65, 0.53), (0.20, 0.14, 0.10), (0.11, 0.14, 0.22), (0.16, 0.16, 0.18))):
        a[i * q:(i + 1) * q, S // 2:] = np.array(c, np.float32)[None, None, :] * r[i * q:(i + 1) * q, :, None]
    save(a, "fan_albedo.png")


if __name__ == "__main__":
    import sys
    os.makedirs(OUT, exist_ok=True)
    parts = {"floor": make_floor_tiles, "lines": make_lines, "boards": make_boards, "banners": make_banners,
             "generic": make_generic, "net": make_net, "fan": make_fan, "signs": make_signs}
    for k in (sys.argv[1:] or parts):
        parts[k]()
