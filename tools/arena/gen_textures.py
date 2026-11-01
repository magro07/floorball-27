#!/usr/bin/env python3
"""Alle Hallen-Texturen. Vorher gen_crests.py ausführen (Banner nutzen die Wappen).
Aufruf: ~/.cache/brise-test/run.sh python3 tools/arena/gen_textures.py

Bodenabbildung: u = (x + 20) / 40, v = (z + 10) / 20 (glTF/Godot-V, Bildzeile 0 = z = -10).
Die Markierungen sind punktsymmetrisch; nur das Liga-Logo hat eine Leserichtung
(von +Z aus gelesen, Oberkante zeigt nach -Z).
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
FW, FH = 4096, 2048


def floor_lines():
    """Maske der Linien, 2-fach überabgetastet. Linienbreite 5 cm.
    Maße passend zu src/sim/rink.gd: Torraum x 13,5..17,5, |z|<=2,5;
    Torwartraum x 15,5..17,1, |z|<=1,25; Torlinie x=17,15, |z|<=0,8."""
    s = 2
    W, H = FW * s, FH * s
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    px = W / 40.0
    X = lambda x: (x + 20) * px
    Z = lambda z: (z + 10) * px
    lw = 0.05

    def rect(x0, z0, x1, z1):
        d.rectangle((X(min(x0, x1)), Z(min(z0, z1)), X(max(x0, x1)), Z(max(z0, z1))), fill=255)

    def dot(x, z, r):
        d.ellipse((X(x - r), Z(z - r), X(x + r), Z(z + r)), fill=255)

    def box(x0, z0, x1, z1):
        rect(x0, z0, x1, z0 + lw)
        rect(x0, z1 - lw, x1, z1)
        rect(x0, z0, x0 + lw, z1)
        rect(x1 - lw, z0, x1, z1)

    rect(-lw / 2, -10, lw / 2, 10)     # Mittellinie
    dot(0, 0, 0.15)                     # Mittelpunkt
    for sx in (-1, 1):
        # Torraum 4 x 5 m, Vorderlinie x = 13,5
        x0, x1 = sorted((sx * 13.5, sx * 17.5))
        box(x0, -2.5, x1, 2.5)
        # Torwartraum 2,5 x 1,6 m
        x0, x1 = sorted((sx * 15.5, sx * 17.1))
        box(x0, -1.25, x1, 1.25)
        # Torlinie zwischen den Pfosten
        x0, x1 = sorted((sx * 17.125, sx * 17.175))
        rect(x0, -0.8, x1, 0.8)
        # Torpunkt (Penalty) 4 m vor der Torlinie, außerhalb des Torraums
        dot(sx * 13.15, 0, 0.09)
        # Bully-Punkte auf der gedachten Verlängerung der Torlinie, 1,5 m von der Bande
        for sz in (-1, 1):
            dot(sx * 17.15, sz * 8.5, 0.10)
    for sz in (-1, 1):
        dot(0, sz * 8.5, 0.10)              # Bully-Punkte auf der Mittellinie
    return np.asarray(m.resize((FW, FH), Image.LANCZOS), dtype=np.float32) / 255.0


def floor_logo():
    """Dezentes Liga-Logo, Ton in Ton, kein Mittelkreis als Linie."""
    s = 2
    W, H = FW * s, FH * s
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    px = W / 40.0
    cx, cy = 20 * px, 10 * px
    # Schriftzug über 6,6 m Breite
    f = font("BlackItalic", 1.05 * px)
    t = "FLOORBALL"
    tw = d.textlength(t, font=f)
    f = font("BlackItalic", 1.05 * px * 6.6 * px / tw)
    tw = d.textlength(t, font=f)
    d.text((cx - tw / 2, cy - 0.12 * px), t, font=f, fill=255, anchor="ls")
    f2 = font("BlackItalic", 1.5 * px)
    tw2 = d.textlength("27", font=f2)
    d.text((cx - tw2 / 2, cy + 1.35 * px), "27", font=f2, fill=255, anchor="ls")
    # Unterstreichung als Kufe, links und rechts der 27
    for sgn in (-1, 1):
        x0, x1 = (cx + sgn * 1.25 * px, cx + sgn * 3.3 * px)
        y = cy + 0.62 * px
        d.polygon([(x0, y), (x1, y - 0.05 * px), (x1 - 0.1 * px * sgn, y + 0.12 * px), (x0, y + 0.14 * px)], fill=255)
    return np.asarray(m.resize((FW, FH), Image.LANCZOS), dtype=np.float32) / 255.0


def make_floor():
    base = np.array([0.088, 0.235, 0.455], np.float32)   # sRGB-Blau eines Sportbodens
    lf = noise(FH, FW, 2.2, lo=1, hi=30, seed=1)
    mf = noise(FH, FW, 1.2, lo=30, hi=400, seed=2)
    hf = noise(FH, FW, 0.2, lo=400, seed=3)
    # Bahnen des Bodenbelags (2 m breit entlang X) mit minimal anderem Farbton
    y = (np.arange(FH, dtype=np.float32) + 0.5) / FH * 20
    strip = np.floor(y / 2.0).astype(int)
    strip_val = np.random.default_rng(5).normal(0, 1, 12)[strip][:, None]
    seam = (np.abs((y / 2.0) % 1 - 0.0) < 0.0035)[:, None] * 0.018
    bright = 1 + 0.006 * lf + 0.004 * mf + 0.008 * hf + 0.004 * strip_val
    # Abrieb: Laufwege heller und stumpfer in der Spielfeldmitte und vor den Toren
    uu, vv = np.meshgrid((np.arange(FW, dtype=np.float32) + .5) / FW * 40 - 20,
                         (np.arange(FH, dtype=np.float32) + .5) / FH * 20 - 10)
    wear = 0.55 * np.exp(-(uu ** 2 / 180 + vv ** 2 / 26))
    for sx in (-1, 1):
        wear += np.exp(-(((uu - sx * 14) ** 2) / 22 + vv ** 2 / 12))
    wn = np.clip(noise(FH, FW, 1.6, lo=20, hi=500, seed=7) * 0.5 + 0.5, 0, 1)
    wear = wear * wn * 0.42
    rgb = base[None, None, :] * bright[..., None]
    rgb = rgb + wear[..., None] * np.array([0.022, 0.03, 0.04], np.float32)
    rgb = rgb - seam[..., None] * np.array([0.6, 0.8, 1.0], np.float32)
    # Stockspuren/Schlieren: kleine dunkle Striche
    streak = Image.new("L", (FW, FH), 0)
    d = ImageDraw.Draw(streak)
    r = np.random.default_rng(9)
    for _ in range(2600):
        x, y0 = r.uniform(0, FW), r.uniform(0, FH)
        a = r.uniform(0, 2 * math.pi)
        l = r.uniform(6, 70)
        d.line((x, y0, x + l * math.cos(a), y0 + l * math.sin(a)), fill=int(r.uniform(20, 90)), width=1)
    st = np.asarray(streak.filter(ImageFilter.GaussianBlur(0.8)), np.float32) / 255
    rgb = rgb * (1 - 0.16 * st[..., None])
    # Logo Ton in Ton
    logo = floor_logo()
    rgb = rgb * (1 - logo[..., None] * 0.17) + logo[..., None] * 0.17 * np.array([0.42, 0.62, 0.86], np.float32)
    # Linien: weiß, leicht abgenutzt
    lines = floor_lines()
    wear_l = 1 - 0.10 * np.clip(noise(FH, FW, 1.0, lo=60, seed=11) * 0.5 + 0.4, 0, 1)
    white = np.array([0.93, 0.94, 0.95], np.float32)
    rgb = rgb * (1 - lines[..., None]) + (white[None, None, :] * wear_l[..., None]) * lines[..., None]
    save(rgb, "floor_albedo.png")

    # Rauheit (halbe Auflösung): lackierter Boden, Linien etwas glatter, Abrieb stumpfer
    r_ = 0.25 + 0.016 * lf + 0.018 * mf + 0.010 * hf + 0.13 * wear - 0.05 * lines + 0.06 * st
    im = Image.fromarray(np.clip(r_ * 255, 0, 255).astype(np.uint8)).resize((2048, 1024), Image.LANCZOS)
    im.save(os.path.join(OUT, "floor_roughness.png"), optimize=True)

    # Normal: feine Noppen-Struktur + leichte Wellen des Belags
    H, W = 1024, 2048
    h_ = noise(H, W, 0.3, lo=250, seed=21) * 0.55 + noise(H, W, 1.8, lo=4, hi=120, seed=22) * 1.1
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
    """Weißer Kunststoff mit Schmutz unten und Ballabdrücken (float RGB)."""
    base = 0.93 + 0.012 * noise(h, w, 1.8, lo=1, seed=seed)
    y = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    dirt = np.clip(noise(h, w, 1.4, lo=4, seed=seed + 1) * 0.5 + 0.5, 0, 1) * np.clip((y - 0.55) / 0.45, 0, 1) ** 1.5
    a = base * (1 - 0.34 * dirt)
    rgb = np.dstack((a * 0.985, a * 0.99, a))
    return rgb


def panel(i):
    S = 2
    W, H = PW * S, PH * S
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if i < len(SPONSORS):
        name, sub, bg, fg, ic, style = SPONSORS[i]
        x0, y0, x1, y1 = 30 * S, 22 * S, (PW - 30) * S, (PH - 36) * S
        d.rectangle((x0, y0, x1, y1), fill=bg)
        h = y1 - y0
        f = font(style, h * 0.62)
        f2 = font("Bold", h * 0.17)
        tw = d.textlength(name, font=f)
        tw2 = d.textlength(sub, font=f2)
        ir = h * 0.36
        block = ir * 2.5 + h * 0.2 + max(tw, tw2)
        if block > (x1 - x0) * 0.95:
            f = font(style, h * 0.62 * ((x1 - x0) * 0.95 - ir * 2.7) / max(tw, tw2))
            tw = d.textlength(name, font=f)
            block = ir * 2.5 + h * 0.2 + max(tw, tw2)
        xs = (x0 + x1 - block) / 2
        icon(d, ic, xs + ir * 1.25, (y0 + y1) / 2, ir, fg, bg)
        tx = xs + ir * 2.5 + h * 0.2
        d.text((tx, y0 + h * 0.70), name, font=f, fill=fg, anchor="ls")
        d.text((tx + 4, y0 + h * 0.93), sub, font=f2, fill=fg, anchor="ls")
    else:
        # Liga-Tafel
        x0, y0, x1, y1 = 30 * S, 22 * S, (PW - 30) * S, (PH - 36) * S
        d.rectangle((x0, y0, x1, y1), fill="#0b2345")
        f = font("BlackItalic", (y1 - y0) * 0.60)
        t1, t2 = "FLOORBALL ", "27"
        w1, w2 = d.textlength(t1, font=f), d.textlength(t2, font=f)
        xs = (x0 + x1 - w1 - w2) / 2
        yb = y0 + (y1 - y0) * 0.72
        d.text((xs, yb), t1, font=f, fill="#ffffff", anchor="ls")
        d.text((xs + w1, yb), t2, font=f, fill="#ff4a38", anchor="ls")
        d.polygon([(x0, y1), (x0 + 200 * S, y1), (x0 + 240 * S, y0), (x0, y0)], fill="#d6112c")
        d.polygon([(x1, y1), (x1 - 240 * S, y1), (x1 - 200 * S, y0), (x1, y0)], fill="#d6112c")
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
        d.line((1, 0, 1, PH), fill=(120, 124, 130, 255), width=3)
        d.line((PW - 2, 0, PW - 2, PH), fill=(120, 124, 130, 255), width=3)
        r2 = np.random.default_rng(100 + i)
        for _ in range(9):
            x, y = r2.uniform(0, PW), r2.uniform(90, PH - 8)
            l = r2.uniform(8, 60)
            d.line((x, y, x + l, y + r2.uniform(-4, 4)), fill=(40, 40, 44, int(r2.uniform(35, 110))), width=2)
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


def make_ribbon():
    W, H = 4096, 128
    S = 2
    im = Image.new("RGB", (W * S, H * S), (6, 12, 26))
    d = ImageDraw.Draw(im)
    n = len(SPONSORS)
    seg = W * S / n
    for i, (name, _, bg, fg, ic, style) in enumerate(SPONSORS):
        x0 = i * seg
        dark = bg == "#ffffff"
        c = fg if not dark else fg
        if dark:
            c = {"#4a2a14": "#d09a62", "#5a2ca0": "#b58cff", "#0b6e4f": "#3bdca6", "#1565c0": "#5cb2ff"}.get(fg, fg)
            back = "#0a1224"
        else:
            back = bg
        d.rectangle((x0, 0, x0 + seg, H * S), fill=back)
        f = font(style, H * S * 0.62)
        tw = d.textlength(name, font=f)
        room = seg - H * S * 1.2
        if tw > room:
            f = font(style, H * S * 0.62 * room / tw)
            tw = d.textlength(name, font=f)
        cx = x0 + seg / 2 + H * S * 0.32
        d.text((cx - tw / 2, H * S * 0.72), name, font=f, fill=c, anchor="ls")
        icon(d, ic, cx - tw / 2 - H * S * 0.55, H * S * 0.5, H * S * 0.32, c, back)
    a = np.asarray(im.resize((W, H), Image.LANCZOS), np.float32) / 255
    # LED-Raster
    yy, xx = np.mgrid[0:H, 0:W]
    g = 0.78 + 0.22 * (((xx % 3) != 2) & ((yy % 3) != 2))
    save(a * g[..., None], "ribbon_led.png")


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
    save(tint((0.115, 0.125, 0.15), a), "mat_rubber.png")
    # Wand: Akustikpaneele 2 x 2 Felder pro Kachel
    a = 1 + 0.06 * noise(S, S, 2.0, lo=2, seed=55) + 0.03 * noise(S, S, 0.3, lo=100, seed=56)
    yy, xx = np.mgrid[0:S, 0:S]
    joint = ((xx % (S // 2)) < 6) | ((yy % (S // 2)) < 6)
    perf = (((xx % 16) < 5) & ((yy % 16) < 5)) * 0.10
    save(tint((0.20, 0.235, 0.30), a * (1 - 0.55 * joint) * (1 - perf)), "mat_wall.png")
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
    w = int(p * 0.13)
    for i in range(-N, 2 * N + 1):
        d.line((i * p, 0, i * p + S * SS_, S * SS_), fill=255, width=w)
        d.line((i * p, S * SS_, i * p + S * SS_, 0), fill=255, width=w)
    m = m.resize((S, S), Image.LANCZOS)
    a = np.asarray(m, np.float32) / 255
    a = np.clip((a - 0.25) * 2.2, 0, 1)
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
    parts = {"floor": make_floor, "boards": make_boards, "banners": make_banners, "ribbon": make_ribbon,
             "screen": make_screen, "generic": make_generic, "net": make_net, "fan": make_fan}
    for k in (sys.argv[1:] or parts):
        parts[k]()
