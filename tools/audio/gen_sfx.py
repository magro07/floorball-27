#!/usr/bin/env python3
"""Spielgeräusche: Ball, Bande, Pfosten, Pfiffe, Hupe, Schritte, UI."""
from synth import *


def click(n_ms, seed, f0=3500, w=1.4):
    n = secs(n_ms / 1000)
    return spec(noise(n, seed) * env_exp(n, n_ms / 4000), band(f0, w))


def pad(x, dur):
    return np.concatenate((x, np.zeros(max(0, secs(dur) - x.size))))


def ball_hit(seed):
    r = rnd(seed)
    k = r.uniform(0.93, 1.08)
    # Perforierte Hohlkugel: helle Schalenmoden kurz, Luftvolumen hohl
    shell = modal(0.12, [(1180 * k, .4, .010), (2360 * k, 1.0, .009), (3650 * k, 1.0, .007), (5200 * k, .6, .005), (7100 * k, .3, .003)], r, 0.03)
    cavity = modal(0.12, [(760 * k, .38, .014), (980 * k, .22, .010)], r, 0.02)
    shaft = modal(0.12, [(310, .12, .022), (525, .09, .016)], r, 0.05)
    c = pad(click(5, seed + 1, 4200, 1.3) * 3.0, 0.12)
    x = shell + cavity + shaft + c
    x = spec(x, hp(170))
    return fade(room(x, 0.10, 0.9, seed, 0.28), 0, .05)


def shot(seed):
    r = rnd(seed)
    # Luftzug vor dem Treffer
    pre = 0.045
    n = secs(0.34)
    t = tv(n)
    swish = spec(noise(n, r=r), bandpass(900, 5200)) * np.exp(-((t - pre * 0.75) / 0.022) ** 2) * 0.18
    # Stock schlägt Boden + Ball
    hit = np.zeros(n)
    i0 = secs(pre)
    k = r.uniform(.95, 1.06)
    slap = spec(noise(secs(.06), r=r) * env_exp(secs(.06), .0065), bandpass(600, 6500))
    body = modal(.2, [(1050 * k, 1.0, .014), (2150 * k, 1.1, .010), (3400 * k, .8, .008), (4900 * k, .45, .005), (720 * k, .9, .022)], r, .03)
    flex = modal(.2, [(210, .5, .03), (145, .55, .045), (420, .25, .02)], r, .06)
    hit[i0:i0 + slap.size] += slap * 1.7
    hit[i0:i0 + body.size] += (body + flex)[: n - i0]
    x = swish + softclip(hit * .9, 1.6)
    return fade(room(spec(x, hp(90)), 0.16, 1.2, seed, .55), .001, .08)


def board(seed, hard):
    r = rnd(seed)
    k = r.uniform(.92, 1.1)
    # Kunststoffplatte: tiefe, gedämpfte Plattenmoden + Ballklick
    panel = modal(.3, [(128 * k, .9, .05), (205 * k, 1.0, .05), (296 * k, .85, .04), (431 * k, .65, .032), (612 * k, .5, .022), (905 * k, .34, .014), (1420 * k, .2, .008)], r, .03)
    n = panel.size
    rattle = spec(noise(n, r=r), bandpass(280, 2100)) * np.exp(-tv(n) / .045)
    tick = pad(ball_hit(seed + 5)[:secs(.05)] * .55 * hard, .3)
    x = softclip(panel * (.5 + .5 * hard) + rattle * .4 + tick, 1.3)
    return fade(room(spec(x, hp(70)), .18, 1.3, seed, .55), .0005, .08)


def post(seed):
    r = rnd(seed)
    k = r.uniform(.96, 1.05)
    # Rohr: unharmonische Biegemoden, hell, lange klingend
    tone = modal(1.0, [(1270 * k, 1.0, .22), (2340 * k, .55, .3), (3610 * k, .8, .24), (5180 * k, .4, .17), (7090 * k, .3, .11), (9300 * k, .16, .07), (548 * k, .2, .06)], r, .004)
    c = pad(click(4, seed + 2, 5200, 1.2) * 1.6, 1.0)
    tk = pad(ball_hit(seed + 6)[:secs(.04)] * .6, 1.0)
    return fade(room(tone * .55 + c + tk, .15, 1.4, seed, .35), .0002, .2)


def bounce(seed):
    r = rnd(seed)
    k = r.uniform(.9, 1.1)
    x = modal(.1, [(520 * k, .9, .009), (880 * k, 1.0, .008), (1560 * k, .75, .006), (2600 * k, .4, .004), (3900 * k, .18, .003)], r, .04)
    x += pad(click(3, seed + 1, 2300, 1.4), .1)
    return fade(room(spec(x, hp(150)), .10, .9, seed, .22), .0002, .05)


def whistle(dur, seed, f0=3320):
    r = rnd(seed)
    n = secs(dur)
    t = tv(n)
    # Pfeife mit Kugel: schnelles Trillern (Kugel moduliert Luftstrom) + zweite Kammer
    rate = 46 + 5 * np.sin(2 * np.pi * .9 * t)
    pea = np.sin(2 * np.pi * np.cumsum(rate) / SR)
    fm = f0 * (1 + .012 * pea + .0035 * spec(noise(n, r=r), lp(30)) * 25)
    if dur > .8:
        fm *= 1 + .012 * np.exp(-t / .1)
    ph = 2 * np.pi * np.cumsum(fm) / SR
    am = .68 + .32 * (0.5 + .5 * pea) ** 1.5
    tone = np.sin(ph) + .34 * np.sin(2 * ph + .7) + .12 * np.sin(3 * ph + 1.3) + .55 * np.sin(ph * 1.052 + .3) * (.5 + .5 * np.cos(2 * np.pi * rate.mean() * t))
    breath = spec(noise(n, r=r), band(3300, .9)) * .55 + spec(noise(n, r=r), bandpass(5000, 11000)) * .10
    e = np.minimum(1, t / .012) * np.minimum(1, (dur - t) / .035)
    if dur > .8:
        e *= .84 + .16 * np.exp(-t / .2)
    x = (tone * am + breath * (.7 + .3 * am)) * e
    x = fade(x, .001, .01)
    return fade(room(x, .24, 1.8, seed, 1.0), 0, .3)


def horn(seed=3):
    dur = 2.9
    n = secs(dur)
    t = tv(n)
    r = rnd(seed)
    x = np.zeros(n)
    # Dreiklang aus Druckluft-Trichtern, 3 Zungen je Ton
    for f0, a in ((138.6, 1.0), (174.6, .85), (207.7, .75), (277.2, .25)):
        for det in (-.0025, .0, .0031):
            f = f0 * (1 + det)
            ph = (f * t + 0.6 * np.sin(2 * np.pi * 5.1 * t) * .03 + r.random()) % 1
            x += a * (2 * ph - 1)
    x = spec(x, lambda f: (gauss_band(f, 620, .8) + .55 * gauss_band(f, 1500, .55) + .22 * gauss_band(f, 260, .6)) * lp(3800, 3)(f))
    x += spec(noise(n, r=r), band(900, 1.0)) * .05
    x = softclip(x / np.abs(x).max() * 1.7, 1.4)
    e = np.minimum(1, t / .05) * np.minimum(1, (dur - .03 - t).clip(0) / .09)
    x *= e
    h = np.vstack((impulse_response(2.3, seed=11), impulse_response(2.3, seed=12)))
    wetl = convolve(x, h[0])[: n + secs(2.0)]
    wetr = convolve(x, h[1])[: n + secs(2.0)]
    d = np.concatenate((x, np.zeros(secs(2.0))))
    return fade(np.vstack((d * .72 + wetl * 2.6, d * .72 + wetr * 2.6)), .002, .6)


def step(seed):
    r = rnd(seed)
    dur = r.uniform(.07, .12)
    n = secs(dur)
    t = tv(n)
    f0 = r.uniform(1700, 2300)
    up = r.choice((1, -1))
    fc = f0 * (1 + up * .28 * (t / dur)) * (1 + .03 * np.sin(2 * np.pi * r.uniform(120, 190) * t))
    ph = 2 * np.pi * np.cumsum(fc) / SR
    e = np.sin(np.pi * t / dur) ** 1.4
    stick = (.6 + .4 * (np.sin(2 * np.pi * 240 * t) > 0))   # Gummi haftet und löst sich
    squeak = (np.sin(ph) + .45 * np.sin(2 * ph) + .2 * np.sin(3 * ph)) * e * stick * .2
    thump = pad(modal(.09, [(92, 1.0, .018), (170, .6, .012), (310, .3, .007)], r, .08), dur + .03)
    sq = pad(squeak, dur + .03)
    nz = spec(noise(sq.size, r=r), bandpass(600, 5000)) * np.exp(-tv(sq.size) / .02) * .05
    return fade(room(sq + thump[: sq.size] * .9 + nz, .10, 1.0, seed, .2), .0003, .04)


def mallet(f, dur, seed, bright=1.0):
    t = tv(secs(dur))
    idx = 1.6 * bright * np.exp(-t / .03)
    x = np.sin(2 * np.pi * f * t + idx * np.sin(2 * np.pi * f * 3.0 * t)) * np.exp(-t / (dur * .28))
    x += .25 * np.sin(2 * np.pi * f * 2 * t) * np.exp(-t / (dur * .12))
    return x


def ui_move():
    x = mallet(1320, .05, 1) * .5 + pad(click(4, 9, 3000, 1) * 1.2, .05)
    return fade(room(x, .06, .35, 3, .08), .0003, .03)


def seq(notes, gap):
    n = secs(gap * len(notes) + .4)
    y = np.zeros(n)
    for i, (f, g) in enumerate(notes):
        m = mallet(f, .32, i) * g
        s = secs(i * gap)
        y[s:s + m.size] += m[: n - s]
    return y


def ui_ok():
    return fade(room(seq([(659.3, .8), (987.8, 1.0)], .07), .10, .5, 4, .2), .0005, .08)


def ui_back():
    return fade(room(seq([(493.9, .9), (329.6, .9)], .06) * .9, .10, .5, 5, .2), .0005, .08)


if __name__ == "__main__":
    for i in range(3):
        save(f"ball_hit_{i + 1}", ball_hit(10 + i * 7))
    for i in range(2):
        save(f"shot_{i + 1}", shot(30 + i * 3))
    for i, h in enumerate((1.0, .6, .85)):
        save(f"board_{i + 1}", board(40 + i * 3, h))
    for i in range(2):
        save(f"post_{i + 1}", post(50 + i * 3))
    for i in range(2):
        save(f"floor_bounce_{i + 1}", bounce(60 + i * 3))
    save("whistle", whistle(.48, 70))
    save("whistle_long", whistle(1.5, 71))
    save("horn", horn())
    for i in range(3):
        save(f"step_{i + 1}", step(80 + i * 3))
    save("ui_move", ui_move())
    save("ui_ok", ui_ok())
    save("ui_back", ui_back())
