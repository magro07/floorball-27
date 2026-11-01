#!/usr/bin/env python3
"""Alle Hallen-Texturen. Vorher gen_crests.py ausführen (Banner nutzen die Wappen).
Aufruf: ~/.cache/brise-test/run.sh python3 tools/arena/gen_textures.py

Schulsporthalle nach dem Vorbild der 1. FBL (docs/REFERENZ.md), alles frei erzeugt, keine Fotos.
Bodenabbildung: Hallenboden 48 x 27 m, u = (x + 24) / 48, v = (z + 13,5) / 27.
"""
import math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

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
FW, FH = 4096, 2304     # 48 x 27 m


def make_floor():
    """Grau-blauer Sportbelag mit dem Liniengewirr einer Mehrfachhalle, darüber die Floorball-Markierung."""
    S = 2
    W, H = FW * S, FH * S
    px = W / 48.0
    im = Image.new("RGB", (W, H), (120, 141, 160))
    d = ImageDraw.Draw(im)
    X = lambda x: (x + 24) * px
    Z = lambda z: (z + 13.5) * px

    def rect(x0, z0, x1, z1, col):
        d.rectangle((X(min(x0, x1)), Z(min(z0, z1)), X(max(x0, x1)), Z(max(z0, z1))), fill=col)

    def ln(x0, z0, x1, z1, col, w=0.05):
        if x0 == x1:
            rect(x0 - w / 2, z0, x0 + w / 2, z1, col)
        else:
            rect(x0, z0 - w / 2, x1, z0 + w / 2, col)

    def box(x0, z0, x1, z1, col, w=0.05):
        ln(x0, z0, x1, z0, col, w)
        ln(x0, z1, x1, z1, col, w)
        ln(x0, z0, x0, z1, col, w)
        ln(x1, z0, x1, z1, col, w)

    def arc(cx, cz, r, a0, a1, col, w=0.05):
        d.arc((X(cx - r), Z(cz - r), X(cx + r), Z(cz + r)), a0, a1, fill=col, width=max(2, int(w * px)))

    def dot(x, z, r, col):
        d.ellipse((X(x - r), Z(z - r), X(x + r), Z(z + r)), fill=col)

    GREEN, ORANGE, YELLOW, RED, DARK, LIGHT = (62, 150, 92), (214, 96, 44), (214, 190, 62), (190, 60, 58), (48, 58, 70), (112, 170, 216)
    # Dunkleres Mittelfeld mit Volleyballfeld
    rect(-10.5, -6.0, 10.5, 6.0, (54, 102, 150))
    box(-9, -4.5, 9, 4.5, LIGHT, 0.06)
    ln(0, -4.5, 0, 4.5, LIGHT, 0.06)
    for sx in (-3, 3):
        ln(sx, -4.5, sx, 4.5, LIGHT, 0.05)
    # Drei Basketballfelder quer zur Halle
    for cx in (-15.0, 0.0, 15.0):
        box(cx - 6.8, -11.6, cx + 6.8, 11.6, GREEN, 0.06)
        ln(cx - 6.8, 0, cx + 6.8, 0, GREEN, 0.05)
        arc(cx, 0, 1.8, 0, 360, GREEN, 0.05)
        for sz, a0, a1 in ((-1, 0, 180), (1, 180, 360)):
            cz = sz * 10.0
            arc(cx, cz, 6.25, a0, a1, GREEN, 0.05)
            box(cx - 2.45, sz * 11.6, cx + 2.45, sz * 5.8, GREEN, 0.05)
            arc(cx, sz * 5.8, 1.8, 0, 360, GREEN, 0.05)
    # Handballfeld längs: Torkreise und Freiwurflinien
    box(-20.4, -10.3, 20.4, 10.3, RED, 0.05)
    for sx, a0, a1 in ((-1, 270, 450), (1, 90, 270)):
        arc(sx * 20.4, 0, 6.0, a0, a1, RED, 0.05)
        arc(sx * 20.4, 0, 9.0, a0, a1, DARK, 0.05)
    # Querlinien und Badmintonfelder
    for x in (-8.2, 8.2):
        ln(x, -13.5, x, 13.5, ORANGE, 0.09)
    for sx in (-1, 1):
        for sz in (-1, 1):
            cx, cz = sx * 15.6, sz * 7.2
            box(cx - 6.7, cz - 3.05, cx + 6.7, cz + 3.05, YELLOW, 0.04)
            ln(cx, cz - 3.05, cx, cz + 3.05, YELLOW, 0.04)
            ln(cx - 6.7, cz, cx + 6.7, cz, YELLOW, 0.04)
    for z in (-9.0, 9.0):
        ln(-24, z, 24, z, (66, 112, 170), 0.05)
    # Weitere Felder: Hockey-Schusskreise, Volleyball quer, Futsal, Hilfslinien vom Vereinssport
    for sx, a0, a1 in ((-1, 270, 450), (1, 90, 270)):
        arc(sx * 21.0, 0, 4.2, a0, a1, GREEN, 0.05)
        arc(sx * 14.4, 0, 7.5, a0, a1, (192, 196, 200), 0.04)
    for cx in (-15.6, 15.6):
        box(cx - 4.5, -9, cx + 4.5, 9, GREEN, 0.05)
        ln(cx, -9, cx, 9, GREEN, 0.05)
        ln(cx - 1.5, -9, cx - 1.5, 9, LIGHT, 0.04)
        ln(cx + 1.5, -9, cx + 1.5, 9, LIGHT, 0.04)
    for x in (-5.2, 5.2, -11.6, 11.6):
        ln(x, -8.4, x, 8.4, GREEN, 0.05)
    for z in (-3.1, 3.1):
        ln(-14.2, z, 14.2, z, GREEN, 0.05)
    for i in range(3):
        arc(-9 + i * 9, -7.6, 3.2, 200, 340, YELLOW, 0.04)
        arc(-9 + i * 9, 7.6, 3.2, 20, 160, RED, 0.04)
    arc(0, 0, 6.75, 0, 360, DARK, 0.05)
    # Floorball-Markierung nach rink.gd: gestrichelte Mittellinie, Torraum, Torwartraum, Bully-Punkte
    W_ = (240, 242, 244)
    z = -10.0
    while z < 10.0:
        ln(0, z, 0, min(z + 0.62, 10.0), W_, 0.07)
        z += 1.0
    dot(0, 0, 0.15, W_)
    for sx in (-1, 1):
        box(sx * 13.5, -2.5, sx * 17.5, 2.5, W_)
        box(sx * 15.5, -1.25, sx * 17.1, 1.25, W_)
        ln(sx * 17.15 - 0.025, -0.8, sx * 17.15 + 0.025, -0.8, W_, 0.0)
        rect(sx * 17.125, -0.8, sx * 17.175, 0.8, W_)
        dot(sx * 13.15, 0, 0.09, W_)
        for sz in (-1, 1):
            dot(sx * 17.15, sz * 8.5, 0.10, W_)
    for sz in (-1, 1):
        dot(0, sz * 8.5, 0.10, W_)
    rgb = np.asarray(im.resize((FW, FH), Image.LANCZOS), np.float32) / 255.0
    lf = noise(FH, FW, 2.2, lo=1, hi=30, seed=1)
    mf = noise(FH, FW, 1.2, lo=30, hi=400, seed=2)
    hf = noise(FH, FW, 0.2, lo=400, seed=3)
    # Bahnen des Belags, Abrieb in der Mitte, Schlieren vom Wischen
    y = (np.arange(FH, dtype=np.float32) + 0.5) / FH * 27
    seam = (np.abs((y / 2.0) % 1) < 0.003)[:, None] * 0.03
    bright = 1 + 0.008 * lf + 0.006 * mf + 0.008 * hf - seam
    rgb = rgb * bright[..., None]
    st_im = Image.new("L", (FW, FH), 0)
    ds = ImageDraw.Draw(st_im)
    r = np.random.default_rng(9)
    for _ in range(3200):
        x, y0 = r.uniform(0, FW), r.uniform(0, FH)
        a = r.uniform(0, 2 * math.pi)
        l = r.uniform(6, 60)
        ds.line((x, y0, x + l * math.cos(a), y0 + l * math.sin(a)), fill=int(r.uniform(20, 80)), width=1)
    st = np.asarray(st_im.filter(ImageFilter.GaussianBlur(0.8)), np.float32) / 255
    rgb = rgb * (1 - 0.12 * st[..., None])
    save(rgb, "floor_albedo.png")
    r_ = 0.36 + 0.016 * lf + 0.018 * mf + 0.010 * hf + 0.06 * st
    Image.fromarray(np.clip(r_ * 255, 0, 255).astype(np.uint8)).resize((2048, 1152), Image.LANCZOS).save(os.path.join(OUT, "floor_roughness.png"), optimize=True)
    H2, W2 = 1152, 2048
    h_ = noise(H2, W2, 0.3, lo=250, seed=21) * 0.5 + noise(H2, W2, 1.8, lo=4, hi=120, seed=22) * 0.22
    dx = (np.roll(h_, -1, 1) - np.roll(h_, 1, 1)) * 0.5
    dy = (np.roll(h_, -1, 0) - np.roll(h_, 1, 0)) * 0.5
    k = 0.07
    n = np.dstack((-dx * k, dy * k, np.ones_like(dx)))
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    save(n * 0.5 + 0.5, "floor_normal.png")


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
    atlas.convert("RGB").save(os.path.join(OUT, "boards_atlas.png"), optimize=True)


# ------------------------------------------------------------------- Banner, LED, Würfel
# Neutrale Liga-Motive; die Halle ersetzt jedes zweite Banner zur Laufzeit durch das Heimteam.
BANNERS = [("FLOORBALL", "27", "#0b2345", "#ffffff", "#d6112c"), ("FAIR", "PLAY", "#f4f6fa", "#0b2345", "#0b2345"),
           ("SPIEL", "TAG", "#d6112c", "#ffffff", "#0b2345"), ("TEAM", "GEIST", "#10151f", "#ffc22e", "#ffc22e"),
           ("FLOORBALL", "27", "#f4f6fa", "#0b2345", "#d6112c"), ("VOLLE", "HALLE", "#0b2345", "#ffc22e", "#ffc22e"),
           ("FAIR", "PLAY", "#10151f", "#ffffff", "#d6112c"), ("SPIEL", "TAG", "#1d5fa8", "#ffffff", "#f4f6fa")]


def make_banners():
    W, H = 256, 704
    atlas = Image.new("RGB", (W * 8, H), (20, 20, 24))
    for i, (top, low, col, fg, acc) in enumerate(BANNERS):
        b = Image.new("RGBA", (W * 2, H * 2), col)
        d = ImageDraw.Draw(b)
        d.polygon([(0, H * 2), (W * 2, H * 2 - 300), (W * 2, H * 2)], fill=acc)
        d.rectangle((0, 0, W * 2, 26), fill=acc)
        # Schläger und Lochball als Liga-Motiv
        cx, cy = W, 400
        d.line((cx - 170, cy - 210, cx + 90, cy + 170), fill=fg, width=26)
        d.polygon([(cx + 76, cy + 150), (cx + 196, cy + 170), (cx + 210, cy + 236), (cx + 96, cy + 214)], fill=fg)
        d.ellipse((cx - 170, cy + 80, cx - 40, cy + 210), fill=fg)
        for dx, dy in ((-122, 118), (-82, 112), (-138, 158), (-96, 160), (-58, 148), (-110, 190), (-72, 186)):
            d.ellipse((cx + dx - 9, cy + dy - 9, cx + dx + 9, cy + dy + 9), fill=col)
        for k, (t, y, size) in enumerate(((top, 860, 150), (low, 1030, 170))):
            f = font("BlackItalic", size)
            tw = d.textlength(t, font=f)
            if tw > W * 2 - 44:
                f = font("BlackItalic", size * (W * 2 - 44) / tw)
            d.text((W, y), t, font=f, fill=fg, anchor="ms")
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
        f = font("BlackItalic", 210)
        tw = d.textlength(name, font=f)
        if tw > W * 2 - 120:
            f = font("BlackItalic", 210 * (W * 2 - 120) / tw)
        d.text((W, H * 1.2), name, font=f, fill=fg, anchor="ms")
        d.text((W, H * 1.72), sub, font=font("Bold", 56), fill=fg, anchor="ms")
        atlas.paste(b.resize((W, H), Image.LANCZOS), (0, i * H))
    atlas.save(os.path.join(OUT, "hall_signs.png"), optimize=True)


def make_screen():
    W, H = 1024, 576
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    t = yy / H
    a = np.dstack((0.02 + 0.03 * t, 0.06 + 0.10 * t, 0.16 + 0.24 * t))
    stripes = ((xx + yy * 0.5) % 110 < 46) * 0.018
    a = a + stripes[..., None]
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).convert("RGBA")
    lg = Image.open(os.path.join(OUT, "logo.png"))
    w = 720
    lg = lg.resize((w, int(w * lg.height / lg.width)), Image.LANCZOS)
    im.alpha_composite(lg, ((W - w) // 2, (H - lg.height) // 2))
    im.convert("RGB").save(os.path.join(OUT, "cube_screen.png"), optimize=True)


# ------------------------------------------------------------------- Materialien
def tint(col, a):
    c = np.array(col, np.float32)
    return c[None, None, :] * a[..., None]


def make_generic():
    S = 1024
    # Beton der Stufen
    a = 1 + 0.075 * noise(S, S, 2.0, lo=2, seed=51) + 0.035 * noise(S, S, 0.6, lo=80, seed=52)
    save(tint((0.40, 0.41, 0.43), a), "mat_concrete.png")
    # Hallenboden um die Bande (dunkler Gummi)
    a = 1 + 0.10 * noise(S, S, 1.6, lo=3, seed=53) + 0.07 * noise(S, S, 0.2, lo=120, seed=54)
    save(tint((0.20, 0.235, 0.285), a), "mat_rubber.png")
    # Wand oben: gestrichenes Mauerwerk, hell beige bis creme
    a = 1 + 0.008 * noise(S, S, 2.0, lo=1, hi=8, seed=55) + 0.004 * noise(S, S, 0.3, lo=100, seed=56)
    yy, xx = np.mgrid[0:S, 0:S]
    joint = ((yy % (S // 8)) < 2) | (((xx + (yy // (S // 8)) % 2 * S // 8) % (S // 4)) < 2)
    save(tint((0.86, 0.82, 0.67), a * (1 - 0.018 * joint)), "mat_wall.png")
    # Prallschutz unten: helle Holzplatten, vier je Kachel
    n = noise(S, S, 1.8, lo=1, seed=70)
    grain = np.sin((n * 2.5 + np.linspace(0, 60, S, dtype=np.float32)[None, :]))
    plates = ((xx % (S // 4)) < 5)
    plates = ((xx % (S // 2)) < 3)
    save(tint((0.69, 0.65, 0.54), (1 + 0.006 * grain + 0.01 * noise(S, S, 1.2, lo=1, hi=20, seed=71)) * (1 - 0.26 * plates)), "mat_panel.png")
    # Dach: Trapezblech
    a = 1 + 0.05 * noise(S, S, 2.0, lo=2, seed=57) + 0.10 * np.sin(xx / S * 2 * math.pi * 12).astype(np.float32)
    save(tint((0.13, 0.145, 0.17), a), "mat_roof.png")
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
    save(tint((0.56, 0.40, 0.25), 1 + 0.10 * grain), "mat_wood.png")
    # Teppich/Nebenfläche der Bank
    a = 1 + 0.10 * noise(512, 512, 0.5, lo=30, seed=61)
    save(tint((0.075, 0.27, 0.20), a), "mat_bench_mat.png")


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
    parts = {"floor": make_floor, "boards": make_boards, "banners": make_banners, 
             "screen": make_screen, "generic": make_generic, "net": make_net, "fan": make_fan, "signs": make_signs}
    for k in (sys.argv[1:] or parts):
        parts[k]()
