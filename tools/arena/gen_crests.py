#!/usr/bin/env python3
"""Team-Wappen (crest_<id>.png, 512x512 transparent) und logo.png.
Alles prozedural mit Pillow-Polygonen, 4-fach Supersampling.
Aufruf: python3 tools/arena/gen_crests.py"""
import math, os
from PIL import Image, ImageDraw, ImageFont, ImageChops, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "textures")
FONT = "/usr/share/fonts/julietaula-montserrat-fonts/Montserrat-Black.otf"
FONT_I = "/usr/share/fonts/julietaula-montserrat-fonts/Montserrat-BlackItalic.otf"
SS = 2048
K = SS / 100.0


def hexc(s, a=255):
    s = s.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16), a)


def P(pts):
    return [(x * K, y * K) for x, y in pts]


def spline(pts, closed=True, n=14):
    """Catmull-Rom; doppelte Punkte ergeben harte Ecken."""
    out = []
    m = len(pts)
    rng = range(m) if closed else range(m - 1)
    for i in rng:
        if closed:
            p0, p1, p2, p3 = pts[(i - 1) % m], pts[i], pts[(i + 1) % m], pts[(i + 2) % m]
        else:
            p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, m - 1)]
        for j in range(n):
            t = j / n
            t2, t3 = t * t, t * t * t
            out.append(tuple(
                0.5 * (2 * p1[k] + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2
                       + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3) for k in (0, 1)))
    if not closed:
        out.append(pts[-1])
    return out


def sharp(*segs):
    """Mehrere offene Spline-Bögen zu einer Kontur mit harten Übergängen verbinden."""
    out = []
    for s in segs:
        out += spline(s, closed=False) if len(s) > 2 else list(s)
    return out


def offset(poly, d):
    """Kontur grob nach außen versetzen (Normalen der gemittelten Kanten)."""
    n = len(poly)
    area = sum(poly[i][0] * poly[(i + 1) % n][1] - poly[(i + 1) % n][0] * poly[i][1] for i in range(n))
    sgn = 1 if area > 0 else -1
    out = []
    for i in range(n):
        ax, ay = poly[i - 1]
        bx, by = poly[i]
        cx, cy = poly[(i + 1) % n]
        tx, ty = cx - ax, cy - ay
        l = math.hypot(tx, ty) or 1
        out.append((bx + sgn * ty / l * d, by - sgn * tx / l * d))
    return out


def layer():
    return Image.new("RGBA", (SS, SS), (0, 0, 0, 0))


def mask_of(poly):
    m = Image.new("L", (SS, SS), 0)
    ImageDraw.Draw(m).polygon(P(poly), fill=255)
    return m


def poly_on(img, poly, col, clip=None):
    l = layer()
    ImageDraw.Draw(l).polygon(P(poly), fill=col)
    if clip is not None:
        l.putalpha(ImageChops.multiply(l.getchannel("A"), clip))
    img.alpha_composite(l)


def outline_poly(img, poly, col, width, clip=None):
    """Silhouette mit Umriss: dicke Linie auf die Kontur."""
    l = layer()
    d = ImageDraw.Draw(l)
    pts = P(poly)
    d.line(pts + pts[:2], fill=col, width=int(width * K), joint="curve")
    d.polygon(pts, fill=col)
    if clip is not None:
        l.putalpha(ImageChops.multiply(l.getchannel("A"), clip))
    img.alpha_composite(l)


def circle(cx, cy, r, n=64):
    return [(cx + r * math.cos(i / n * 2 * math.pi), cy + r * math.sin(i / n * 2 * math.pi)) for i in range(n)]


def star(cx, cy, r1, r2, n=5, rot=-90):
    pts = []
    for i in range(n * 2):
        a = math.radians(rot + i * 180 / n)
        r = r1 if i % 2 == 0 else r2
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def text(img, s, cx, cy, size, col, font=FONT, spacing=0.0, clip=None, stroke=0, stroke_col=None):
    f = ImageFont.truetype(font, int(size * K))
    d = ImageDraw.Draw(img)
    if spacing == 0:
        w = d.textlength(s, font=f)
        d.text((cx * K - w / 2, cy * K), s, font=f, fill=col, anchor="ls",
               stroke_width=int(stroke * K), stroke_fill=stroke_col)
    else:
        total = sum(d.textlength(c, font=f) for c in s) + spacing * K * (len(s) - 1)
        x = cx * K - total / 2
        for c in s:
            d.text((x, cy * K), c, font=f, fill=col, anchor="ls",
                   stroke_width=int(stroke * K), stroke_fill=stroke_col)
            x += d.textlength(c, font=f) + spacing * K


def shield_classic():
    return sharp([(14, 12), (50, 12), (86, 12)],
                 [(86, 12), (87, 42), (80, 66), (66, 83), (50, 94)],
                 [(50, 94), (34, 83), (20, 66), (13, 42), (14, 12)])


def shield_notch():
    return sharp([(12, 16), (30, 16), (40, 10), (50, 7)],
                 [(50, 7), (60, 10), (70, 16), (88, 16)],
                 [(88, 16), (88, 44), (82, 68), (68, 84), (50, 95)],
                 [(50, 95), (32, 84), (18, 68), (12, 44), (12, 16)])


def shield_round():
    return spline([(50, 6), (74, 10), (90, 26), (93, 48), (84, 70), (66, 88), (50, 95),
                   (34, 88), (16, 70), (7, 48), (10, 26), (26, 10)])


def shield_hex():
    return [(50, 5), (88, 22), (88, 66), (50, 95), (12, 66), (12, 22)]


def shield_angle():
    return sharp([(16, 8), (84, 8)], [(84, 8), (92, 18)], [(92, 18), (90, 50), (78, 74), (50, 95)],
                 [(50, 95), (22, 74), (10, 50), (8, 18)], [(8, 18), (16, 8)])


def eroded(shape, d):
    m = mask_of(shape)
    pts = P(shape)
    dr = ImageDraw.Draw(m)
    w = int(2 * d * K)
    dr.line(pts + pts[:2], fill=0, width=w, joint="curve")
    r = w / 2
    for x, y in pts[::1]:
        dr.ellipse((x - r, y - r, x + r, y + r), fill=0)
    return m


def base(shape, outer, field, ring, ring2=None):
    img = layer()
    poly_on(img, shape, outer)
    for d, col in ((3.0, ring), (4.9, field)):
        l = Image.new("RGBA", (SS, SS), col)
        m = eroded(shape, d)
        l.putalpha(m)
        img.alpha_composite(l)
    return img, m


def ribbon(img, s, y, h, col, tcol, size=9.2, w=74, outline=None):
    """Namensband mit Schwalbenschwänzen über die Wappenbreite."""
    x0, x1 = 50 - w / 2, 50 + w / 2
    tail = 7
    pts = [(x0, y), (x1, y), (x1, y + h), (x0, y + h)]
    l_tail = [(x0 + 2, y + 3), (x0 - tail, y + 3), (x0 - tail + 4, y + h / 2 + 3), (x0 - tail, y + h + 3), (x0 + 2, y + h + 3)]
    r_tail = [(100 - x, yy) for x, yy in l_tail]
    if outline:
        outline_poly(img, l_tail, outline, 2.0)
        outline_poly(img, r_tail, outline, 2.0)
        outline_poly(img, pts, outline, 2.0)
    shade = tuple(int(c * 0.72) for c in col[:3]) + (255,)
    poly_on(img, l_tail, shade)
    poly_on(img, r_tail, shade)
    poly_on(img, pts, col)
    f = ImageFont.truetype(FONT, int(size * K))
    tw = ImageDraw.Draw(img).textlength(s, font=f) / K
    if tw > w - 5:
        size = size * (w - 5) / tw
    text(img, s, 50, y + h / 2 + size * 0.36, size, tcol)


def finish(img, tid):
    # leichter Glanz von oben, damit es nicht flach wirkt
    a = img.getchannel("A")
    g = Image.linear_gradient("L").resize((SS, SS)).point(lambda v: int(max(0, 42 - v * 0.33)))
    gl = Image.new("RGBA", (SS, SS), (255, 255, 255, 0))
    gl.putalpha(ImageChops.multiply(g, a))
    img.alpha_composite(gl)
    out = img.resize((512, 512), Image.LANCZOS)
    out.save(os.path.join(OUT, f"crest_{tid}.png"), optimize=True)


# ---------------------------------------------------------------- Teams
def crest_stu():
    navy, white = hexc("0b2345"), hexc("ffffff")
    mid = hexc("1f4a80")
    sh = shield_classic()
    img, clip = base(sh, navy, navy, white)
    # Sturm-Streifen
    for i, y in enumerate((20, 31, 42)):
        poly_on(img, spline([(4, y + 12), (30, y + 2), (55, y + 11), (98, y - 8), (98, y - 4), (55, y + 16), (30, y + 7), (4, y + 17)]), mid, clip)
    # Sturmvogel im Flug
    bird = sharp(
        [(84, 34), (76, 35), (72, 29), (66, 29)],
        [(66, 29), (60, 28), (44, 19), (19, 14)],
        [(19, 14), (28, 27), (39, 37), (47, 43)],
        [(47, 43), (35, 48), (21, 50)],
        [(21, 50), (27, 54), (22, 62)],
        [(22, 62), (38, 58), (52, 55)],
        [(52, 55), (47, 64), (41, 77)],
        [(41, 77), (58, 67), (67, 55), (71, 44)],
        [(71, 44), (74, 40), (84, 34)],
    )
    outline_poly(img, bird, hexc("07172f"), 2.2, clip)
    poly_on(img, bird, white, clip)
    # Flügelspitzen dunkel, Auge
    poly_on(img, circle(70.5, 33, 1.3), navy)
    ribbon(img, "STURMVÖGEL", 72, 12, white, navy, outline=navy)
    finish(img, "stu")


def crest_kom():
    vio, yel = hexc("3c1a78"), hexc("ffd21f")
    lvio = hexc("6a35c0")
    sh = shield_round()
    img, clip = base(sh, vio, vio, yel)
    # Sterne
    for (x, y, r) in ((24, 30, 2.6), (34, 18, 1.8), (76, 56, 2.2), (66, 66, 1.5), (20, 52, 1.7), (80, 30, 1.4)):
        poly_on(img, star(x, y, r, r * 0.42, 4), hexc("ffffff"), clip)
    # Kometenschweif als drei geschwungene Keile
    tail1 = sharp([(70, 26), (54, 22), (34, 30), (15, 62)], [(15, 62), (32, 44), (50, 38), (66, 42)], [(66, 42), (70, 26)])
    tail2 = sharp([(62, 42), (46, 44), (34, 56), (25, 78)], [(25, 78), (40, 60), (52, 53), (66, 50)], [(66, 50), (62, 42)])
    tail3 = sharp([(77, 22), (66, 13), (52, 11), (38, 13)], [(38, 13), (52, 16), (62, 20), (72, 28)], [(72, 28), (77, 22)])
    poly_on(img, tail1, lvio, clip)
    poly_on(img, offset(tail1, -2.2), yel, clip)
    poly_on(img, tail2, hexc("ffffff"), clip)
    poly_on(img, tail3, hexc("ffffff"), clip)
    # Kopf: Flammenstern
    poly_on(img, star(72, 36, 19, 10.5, 8, rot=-20), vio)
    poly_on(img, star(72, 36, 16.5, 9.5, 8, rot=-20), yel)
    poly_on(img, circle(72, 36, 7.2), hexc("ffffff"))
    ribbon(img, "KOMETEN", 71, 12, yel, vio, outline=vio)
    finish(img, "kom")


def crest_foe():
    sky, white = hexc("58b7ee"), hexc("ffffff")
    deep = hexc("1b6fb0")
    sh = shield_angle()
    img, clip = base(sh, deep, sky, white)
    # Berge
    back = [(5, 74), (5, 56), (22, 40), (33, 50), (46, 28), (58, 44), (70, 33), (96, 62), (96, 74)]
    poly_on(img, back, deep, clip)
    peak = [(46, 28), (58, 44), (53, 41), (49, 47), (45, 40), (40, 46), (37.5, 41.5)]
    poly_on(img, peak, white, clip)
    p2 = [(70, 33), (79, 43), (74, 41), (70, 46), (66, 41), (63, 41)]
    poly_on(img, p2, white, clip)
    p3 = [(22, 40), (29, 46.5), (25, 46), (22, 49), (19, 46), (16.5, 45.5)]
    poly_on(img, p3, white, clip)
    # Föhn-Wirbel: drei Windbänder mit Einrollung
    def swirl(y, x0, x1, curl, wd):
        pts = []
        L = 40
        for i in range(L + 1):
            t = i / L
            pts.append((x0 + (x1 - x0) * t, y + math.sin(t * 3.1) * -2.2))
        ex, ey = pts[-1]
        cx, cy = ex, ey - curl
        for i in range(1, 30):
            a = math.pi / 2 - i / 30 * 4.2
            r = curl * (1 - i / 42)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
        upper = [(x, y - wd * (0.35 + 0.65 * min(1, j / 8)) * (1 - j / len(pts)) ** 0.5) for j, (x, y) in enumerate(pts)]
        lower = [(x, y + wd * (0.35 + 0.65 * min(1, j / 8)) * (1 - j / len(pts)) ** 0.5) for j, (x, y) in enumerate(pts)]
        return upper + lower[::-1]
    for sw in (swirl(30, 11, 58, 7.5, 2.8), swirl(18.5, 25, 73, 5.5, 2.2)):
        outline_poly(img, sw, deep, 1.3, clip)
        poly_on(img, sw, white, clip)
    ribbon(img, "FÖHN", 72, 12, white, deep, size=10, w=62, outline=deep)
    finish(img, "foe")


def crest_dom():
    red, black = hexc("cf1020"), hexc("111114")
    sh = shield_notch()
    img, clip = base(sh, black, red, hexc("ffffff"))
    # Doppeltürme im Hintergrund (schwarz)
    def spire(x, w, top):
        return [(x - w, 80), (x - w, top + 30), (x - w * 0.55, top + 22), (x, top), (x + w * 0.55, top + 22), (x + w, top + 30), (x + w, 80)]
    poly_on(img, spire(21, 6.5, 14), black, clip)
    poly_on(img, spire(79, 6.5, 14), black, clip)
    # Falkenkopf im Profil nach rechts
    head = sharp(
        [(30, 74), (28, 58), (28, 42), (35, 29), (48, 22), (60, 23)],
        [(60, 23), (69, 25), (76, 32), (79, 39)],
        [(79, 39), (80, 45), (77, 52)],          # Schnabelhaken
        [(77, 52), (75, 47.5), (71, 46.5)],
        [(71, 46.5), (65, 47), (61, 50)],
        [(61, 50), (66, 56), (63, 62)],
        [(63, 62), (60, 66), (62, 74)],
        [(62, 74), (46, 76), (30, 74)],
    )
    outline_poly(img, head, black, 2.4, clip)
    poly_on(img, head, hexc("ffffff"), clip)
    # dunkle Haube und Bartstreif
    hood = sharp([(40, 25), (50, 22.5), (60, 23), (69, 25), (76, 32)], [(76, 32), (68, 32), (58, 33), (50, 39), (47, 50), (41, 62)],
                 [(41, 62), (36, 52), (35, 38), (40, 25)])
    poly_on(img, hood, black, clip)
    poly_on(img, [(79, 39), (80, 45), (77, 52), (75, 47.5), (71, 46.5), (70, 40)], hexc("f4b400"), clip)
    # Auge
    poly_on(img, [(58, 37.5), (68, 34.5), (65.5, 41), (60, 41)], hexc("f4b400"), clip)
    poly_on(img, circle(63.2, 38.2, 1.6), black)
    ribbon(img, "DOMFALKEN", 72, 12, black, hexc("ffffff"), outline=hexc("ffffff"))
    finish(img, "dom")


def crest_dra():
    black, gold = hexc("121212"), hexc("e0ad2c")
    dgold = hexc("8d6a12")
    sh = shield_hex()
    img, clip = base(sh, gold, black, black)
    # Drachenkopf Profil nach rechts, mit Hörnern, Zacken und offenem Maul
    head = sharp(
        [(30, 86), (34, 74), (32, 62)],
        [(32, 62), (22, 66), (26, 58)],
        [(26, 58), (15, 57), (23, 49)],
        [(23, 49), (12, 44), (24, 39)],
        [(24, 39), (16, 28), (30, 30)],
        [(30, 30), (26, 18), (40, 25)],                 # Horn hinten
        [(40, 25), (40, 13), (50, 23)],                 # Horn vorn
        [(50, 23), (60, 25), (68, 31)],
        [(68, 31), (78, 33), (86, 39)],                 # Oberkiefer
        [(86, 39), (87, 43), (84, 46)],
        [(84, 46), (82, 44.5), (80, 49)],               # Reißzahn
        [(80, 49), (77.5, 45.5), (74, 49)],
        [(74, 49), (71, 46), (67, 50)],
        [(67, 50), (64, 49), (60, 50)],                 # Maulwinkel
        [(60, 50), (66, 55), (76, 56)],
        [(76, 56), (79, 58), (77, 62)],                 # Unterkiefer
        [(77, 62), (66, 66), (56, 66)],
        [(56, 66), (54, 76), (56, 86)],
        [(56, 86), (43, 90), (30, 86)],
    )
    poly_on(img, head, gold, clip)
    # Schuppen-Schattierung am Hals
    for (x, y) in ((42, 70), (48, 76), (38, 79), (46, 83), (34, 72)):
        poly_on(img, [(x - 4, y), (x, y - 3.5), (x + 4, y), (x, y + 4)], dgold, clip)
    # Nasenloch, Auge, Stirnfalte
    poly_on(img, [(55, 36), (66, 33.5), (63, 40), (56, 41)], black, clip)
    poly_on(img, [(58.5, 37), (63.5, 36), (62, 39), (58.5, 39.2)], hexc("ff4b1f"), clip)
    poly_on(img, circle(79, 38, 1.5), black)
    poly_on(img, spline([(36, 43), (46, 48), (52, 58), (47, 52), (37, 47)]), dgold, clip)
    # Flamme aus dem Maul
    fl = sharp([(66, 53), (73, 52), (83, 50), (93, 52)], [(93, 52), (86, 55), (90, 60)], [(90, 60), (80, 58), (72, 58), (66, 53)])
    poly_on(img, fl, hexc("ff4b1f"), clip)
    ribbon(img, "DRACHEN", 79, 10, gold, black, size=8, w=50)
    finish(img, "dra")


def crest_kes():
    orange, black = hexc("f47a14"), hexc("151515")
    sh = shield_classic()
    img, clip = base(sh, black, orange, black)
    # Dampfstrahlen im Fächer
    for a0 in range(-62, 63, 31):
        a = math.radians(a0 - 90)
        b = math.radians(a0 - 90 + 10)
        c = math.radians(a0 - 90 - 10)
        poly_on(img, [(50, 58), (50 + 75 * math.cos(b), 58 + 75 * math.sin(b)), (50 + 75 * math.cos(c), 58 + 75 * math.sin(c))],
                hexc("fb9a3f"), clip)
    # Dampf-Wolken weiß
    for s in ([(38, 34), (33, 26), (41, 20), (37, 12)], [(52, 34), (47, 25), (56, 18), (52, 10)], [(66, 34), (61, 26), (69, 20), (65, 12)]):
        ctr = spline(s, closed=False, n=8)
        for i, (x, y) in enumerate(ctr):
            t = i / len(ctr)
            poly_on(img, circle(x, y, 3.0 - 1.5 * t, 18), hexc("ffffff"), clip)
    # Kessel: Bauch, Rand, Griffe, Niete, Feuer
    body = sharp([(22, 39), (78, 39)], [(78, 39), (82, 50), (76, 62), (65, 69)], [(65, 69), (35, 69)], [(35, 69), (24, 62), (18, 50), (22, 39)])
    # Griffe
    for sx in (1, -1):
        h = [(50 + sx * 32, 42), (50 + sx * 42, 41), (50 + sx * 44, 49), (50 + sx * 38, 56), (50 + sx * 30, 56),
             (50 + sx * 30, 52), (50 + sx * 36, 52), (50 + sx * 39, 48), (50 + sx * 37, 45), (50 + sx * 32, 46)]
        poly_on(img, h, black, clip)
    poly_on(img, body, black, clip)
    poly_on(img, [(18, 35), (82, 35), (84, 42), (16, 42)], black, clip)
    poly_on(img, [(21, 37.2), (79, 37.2), (80, 39.6), (20, 39.6)], orange, clip)
    poly_on(img, spline([(26, 47), (28, 58), (36, 65), (32, 56), (31, 47)]), hexc("4c4c4c"), clip)
    for x, y in ((44, 45.5), (56, 45.5), (68, 45.5)):
        poly_on(img, circle(x, y, 1.5, 16), orange, clip)
    # Flamme im Bauch
    fl = sharp([(50, 48), (53, 54), (59, 56), (58, 62), (55, 66)], [(55, 66), (45, 66)], [(45, 66), (41, 61), (43, 56), (47, 55), (50, 48)])
    poly_on(img, fl, orange, clip)
    fl2 = sharp([(50, 56), (53, 60), (53, 66)], [(53, 66), (47, 66)], [(47, 66), (47, 60), (50, 56)])
    poly_on(img, fl2, hexc("ffd65a"), clip)
    ribbon(img, "KESSEL", 73, 12, black, orange, size=10, w=60, outline=orange)
    finish(img, "kes")


def crest_see():
    green, white = hexc("0d7a45"), hexc("ffffff")
    dg = hexc("084f2d")
    sh = shield_round()
    img, clip = base(sh, dg, green, white)
    # Wellen unten
    for y, col in ((60, hexc("15965a")), (68, dg)):
        pts = [(x, y + 3.2 * math.sin(x * 0.28 + y)) for x in range(2, 100, 2)] + [(98, 100), (2, 100)]
        poly_on(img, pts, col, clip)
    # Seehund: aufgerichtet, Kopf rechts, Ball auf der Nase
    seal = sharp(
        [(22, 72), (25, 58), (33, 44), (41, 34), (46, 27), (54, 22.5), (63, 23), (70, 28)],
        [(70, 28), (76, 30), (78, 34)],              # Schnauze oben
        [(78, 34), (77, 38), (72, 39)],
        [(72, 39), (67, 40), (64, 44)],              # Kinn
        [(64, 44), (62, 52), (63, 60), (66, 68)],    # Brust
        [(66, 68), (72, 71), (78, 76)],              # Vorderflosse
        [(78, 76), (66, 77), (54, 74), (42, 75)],    # Bauch
        [(42, 75), (32, 80), (17, 79)],              # Schwanzflosse
        [(17, 79), (20, 75), (22, 72)],
    )
    outline_poly(img, seal, dg, 2.2, clip)
    poly_on(img, seal, white, clip)
    # Flosse seitlich, Auge, Nase, Barthaare
    poly_on(img, sharp([(49, 48), (47, 58), (37, 67)], [(37, 67), (47, 66), (55, 60), (56, 50)], [(56, 50), (49, 48)]), hexc("c9e4d6"), clip)
    poly_on(img, circle(65, 30, 1.9, 20), dg)
    poly_on(img, spline([(76, 30.5), (78.5, 32.5), (76, 34.5), (74.5, 32.5)]), dg, clip)
    for (a, b, c, d) in ((70, 35, 76, 41), (68, 36, 73, 43)):
        ImageDraw.Draw(img).line([(a * K, b * K), (c * K, d * K)], fill=dg, width=int(0.8 * K))
    # Floorball mit Löchern auf der Nase
    bx, by, br = 76, 18, 9
    poly_on(img, circle(bx, by, br + 1.5), dg)
    poly_on(img, circle(bx, by, br), white)
    for (dx, dy) in ((-4.6, -3), (0.5, -5), (5, -1.2), (-1.6, 1.2), (3, 4), (-4.8, 3.2), (-0.8, 6.4)):
        poly_on(img, circle(bx + dx, by + dy, 1.5, 14), dg)
    ribbon(img, "SEEHUNDE", 77, 11, white, dg, size=9, outline=dg)
    finish(img, "see")


def crest_fun():
    yel, blue = hexc("ffd400"), hexc("0f3d9c")
    sh = shield_notch()
    img, clip = base(sh, blue, blue, yel)
    # Strahlenkranz aus Funken
    cx, cy = 50, 44
    for i in range(16):
        a = i / 16 * 2 * math.pi + 0.2
        r0, r1 = (17, 38) if i % 2 == 0 else (19, 29)
        w = 0.085
        poly_on(img, [(cx + r0 * math.cos(a - w), cy + r0 * math.sin(a - w)), (cx + r1 * math.cos(a), cy + r1 * math.sin(a)),
                      (cx + r0 * math.cos(a + w), cy + r0 * math.sin(a + w))], yel if i % 2 == 0 else hexc("ffffff"), clip)
    poly_on(img, circle(cx, cy, 21), yel, clip)
    poly_on(img, circle(cx, cy, 18), blue, clip)
    # Blitz
    bolt = [(58, 21), (38, 47), (49, 47), (41, 68), (63, 39), (52, 39)]
    outline_poly(img, bolt, hexc("0a2868"), 2.4, clip)
    poly_on(img, bolt, yel, clip)
    poly_on(img, [(55, 27), (44, 41), (42.5, 42), (52, 26)], hexc("fff3a8"), clip)
    # kleine Funken
    for (x, y, r) in ((22, 22, 2.8), (78, 22, 2.8), (21, 62, 2.2), (79, 62, 2.2)):
        poly_on(img, star(x, y, r, r * 0.36, 4), hexc("ffffff"), clip)
    ribbon(img, "FUNKEN", 72, 12, yel, blue, size=10, w=60, outline=blue)
    finish(img, "fun")


# ---------------------------------------------------------------- Logo
def logo():
    W, H = 3072, 1650
    S = W / 1024
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    mk = lambda: Image.new("L", (W, H), 0)
    f1 = ImageFont.truetype(FONT_I, int(186 * S))
    f2 = ImageFont.truetype(FONT_I, int(300 * S))
    # Text "FLOORBALL": Breite auf 960 px einpassen
    tmp = ImageDraw.Draw(img)
    fsize = 186 * S * (960 * S) / tmp.textlength("FLOORBALL", font=f1)
    f1 = ImageFont.truetype(FONT_I, int(fsize))
    tw = tmp.textlength("FLOORBALL", font=f1)
    x0 = (W - tw) / 2
    y1 = 250 * S

    def textmask(s, font, xy):
        m = mk()
        ImageDraw.Draw(m).text(xy, s, font=font, fill=255, anchor="ls")
        return m

    def expand(m, r):
        return m.filter(ImageFilter.MaxFilter(r * 2 + 1)).filter(ImageFilter.GaussianBlur(1.2))

    m1 = textmask("FLOORBALL", f1, (x0, y1))
    tw2 = tmp.textlength("27", font=f2)
    m2 = textmask("27", f2, ((W - tw2) / 2 - 8 * S, 512 * S))
    # Schlagschatten + Kontur
    allm = ImageChops.lighter(m1, m2)
    # Schläger-Streifen als dynamische Kufe unter dem Schriftzug
    stick = mk()
    pts = spline([(58, 272), (340, 262), (690, 266), (955, 236), (968, 254), (690, 288), (340, 284), (62, 290)], n=20)
    ImageDraw.Draw(stick).polygon([(x * S, y * S) for x, y in pts], fill=255)
    outer = expand(allm, int(9 * S / 3 * 3))
    stick_o = expand(stick, int(5 * S))
    edge = ImageChops.lighter(outer, stick_o)
    shadow = Image.new("RGBA", (W, H), (4, 12, 30, 0))
    shadow.putalpha(ImageChops.offset(edge, int(4 * S), int(6 * S)).point(lambda v: int(v * 0.85)))
    img.alpha_composite(shadow)
    navy = Image.new("RGBA", (W, H), (10, 28, 64, 255))
    navy.putalpha(edge)
    img.alpha_composite(navy)
    # Farbverlauf-Füllung
    grad = Image.new("RGBA", (W, H))
    px = grad.load()
    top, bot = (255, 255, 255), (150, 200, 245)
    for y in range(H):
        t = min(1, max(0, (y - 90 * S) / (170 * S)))
        c = tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3))
        for x in range(0, W, 1):
            px[x, y] = c + (255,)
    g1 = grad.copy()
    g1.putalpha(m1)
    img.alpha_composite(g1)
    red = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    pxr = red.load()
    for y in range(H):
        t = min(1, max(0, (y - 290 * S) / (230 * S)))
        c = (int(255 - 25 * t), int(70 - 45 * t), int(50 - 10 * t), 255)
        for x in range(W):
            pxr[x, y] = c
    r1 = red.copy()
    r1.putalpha(m2)
    img.alpha_composite(r1)
    sc = red.copy()
    sc.putalpha(stick)
    img.alpha_composite(sc)
    # Floorball mit Löchern neben der 27
    bx, by, br = 800 * S, 408 * S, 72 * S
    d = ImageDraw.Draw(img)
    d.ellipse((bx - br - 12 * S, by - br - 12 * S, bx + br + 12 * S, by + br + 12 * S), fill=(10, 28, 64, 255))
    d.ellipse((bx - br, by - br, bx + br, by + br), fill=(245, 248, 252, 255))
    for ring, n, rr in ((0, 1, 0.0), (1, 6, 0.42), (2, 12, 0.80)):
        for i in range(n):
            a = i / max(1, n) * 2 * math.pi + 0.3 * ring
            hx, hy = bx + br * rr * math.cos(a), by + br * rr * math.sin(a)
            hr = br * (0.115 if ring < 2 else 0.085)
            d.ellipse((hx - hr, hy - hr * (0.82 if ring == 2 else 1), hx + hr, hy + hr * (0.82 if ring == 2 else 1)), fill=(30, 58, 110, 255))
    # gleiche Tempolinien links
    for i, (yy, ln) in enumerate(((352, 200), (392, 150), (432, 100))):
        d.polygon([(x * S, y * S) for x, y in ((292 - ln, yy), (292, yy), (286, yy + 18), (292 - ln - 7, yy + 18))], fill=(255, 255, 255, 235))
    bbox = img.getbbox()
    pad = 8 * S
    bbox = (0, max(0, bbox[1] - pad), W, min(H, bbox[3] + pad))
    img = img.crop(tuple(int(v) for v in bbox))
    img = img.resize((1024, int(img.height / S)), Image.LANCZOS)
    img.save(os.path.join(OUT, "logo.png"), optimize=True)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for fn in (crest_stu, crest_kom, crest_foe, crest_dom, crest_dra, crest_kes, crest_see, crest_fun):
        fn()
    logo()
