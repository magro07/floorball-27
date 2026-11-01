"""Team-Stärken aus allen Spielergebnissen: Elo, Angriff/Abwehr, Rückrechnung.

Alles sind Schätzungen aus öffentlichen Ergebnissen, keine offiziellen Werte.
Herren und Damen sind getrennte Pools (sie spielen nie gegeneinander).
"""
import math
import re

SEASON_NAMES = {i: f"{2008 + i}/{(2009 + i) % 100:02d}" for i in range(2, 19)}
CURRENT = 18
# Startwerte je Klasse. Danach misst der Lauf die Klassenmittel selbst.
TIER_START = {"1H": 1600.0, "2H": 1350.0, "1D": 1500.0, "2D": 1250.0, "RL": 1150.0, "RD": 1050.0}


def league_class(name, female):
    """Klasse eines Wettbewerbs: 1H, 2H, 1D, 2D, RL, oder Sonderform CUP / CH (neutral) / REL."""
    n = name
    if re.search(r"Regionalligameister", n):
        return "RL"
    if re.search(r"Regionalliga|GF RL|Herren RL|Damen RL", n) and not re.search(r"\bFBL\b.*\bFBL\b|Relegation", n):
        return "RD" if female else "RL"
    if re.search(r"Final ?4|final4|DM\b|Damen-DM|Herren-DM", n):
        return "CH"
    if re.search(r"Pokal|Deutschland Cup", n):
        return "CUP"
    if re.search(r"Relegation|Quali", n):
        return "REL"
    second = re.search(r"\b2\.\s*(MaXxprint\s*|MaXxPrint\s*)?(FBL|BL)", n)
    if second:
        return "2D" if female else "2H"
    return "1D" if female else "1H"


def team_key(club, team_id, name, female):
    """Sportliche Einheit über Saisons: Verein, Pool, Mannschaftsnummer."""
    level = 1
    m = re.search(r"\s(II|III|IV|2|3|4)\s*$", name or "")
    if m:
        level = {"II": 2, "III": 3, "IV": 4, "2": 2, "3": 3, "4": 4}[m.group(1)]
    # Jugendteams im Pokal sind nicht die erste Mannschaft ihres Vereins.
    if club is None or re.search(r"\bU ?\d\d\b", name or ""):
        return f"t{team_id}{'D' if female else ''}"
    return f"{club}{'D' if female else 'H'}{level}"


def pool(key):
    return "D" if "D" in key else "H"


def logistic(x):
    return 1.0 / (1.0 + 10.0 ** (-x / 400.0))


class Elo:
    """Elo mit Heimvorteil, Tordifferenz-Gewicht, Saisonübergang und Stauchung im Klassenvergleich.

    Klassen spielen selten gegeneinander, ihre Mittel laufen auseinander: Im Pokal gewann die 1. Liga
    seltener, als der Abstand sagte. cross staucht darum den Abstand in Querspielen, gemessen an
    Pokal und Relegation. eff() rechnet einen Wert auf die gemeinsame Skala eines Pools um.
    """

    def __init__(self, k=50.0, home=50.0, carry=0.8, newcomer=-70.0, cross=1.0):
        self.k, self.home, self.carry, self.newcomer, self.cross = k, home, carry, newcomer, cross
        self.r = {}
        self.season_of = {}  # Team -> letzte Saison mit Übergang
        self.tier = dict(TIER_START)
        self.tier_hist = {}
        self.snap = {}  # Saison -> Werte zum Saisonende auf gemeinsamer Skala
        self.cls_now = {}

    def eff(self, t):
        """Wert auf der gemeinsamen Skala: tiefere Klassen rücken um die gestauchte Lücke auf."""
        cls = self.cls_now.get(t)
        top = "1D" if pool(t) == "D" else "1H"
        return self.r[t] + (1.0 - self.cross) * (self.tier[top] - self.tier.get(cls, self.tier[top]))

    def _end_season(self, season, members):
        """Klassenmittel der abgelaufenen Saison messen."""
        by = {}
        for t, c in members.items():
            if t in self.r:
                by.setdefault(c, []).append(self.r[t])
        for c, v in by.items():
            self.tier[c] = sum(v) / len(v)
        self.tier_hist[season] = dict(self.tier)
        self.snap[season] = {t: self.eff(t) for t in self.r}

    def _enter(self, t, season, cls):
        """Erstes Spiel eines Teams in einer Saison: Neuling oder Rückführung zum Mittel seiner neuen Klasse."""
        mean = self.tier.get(cls, 1200.0)
        if t not in self.r:
            self.r[t] = mean + self.newcomer
        elif self.season_of.get(t) != season:
            self.r[t] = mean + self.carry * (self.r[t] - mean)
        self.season_of[t] = season
        self.cls_now[t] = cls

    def expected(self, rh, ra, neutral):
        return logistic(rh + (0.0 if neutral else self.home) - ra)

    def play(self, g):
        """g: dict h, a, gh, ga, ot, neutral. Liefert die Erwartung vor dem Spiel."""
        rh, ra = self.r[g["h"]], self.r[g["a"]]
        if self.cls_now.get(g["h"]) != self.cls_now.get(g["a"]):
            mid = (rh + ra) * 0.5
            rh, ra = mid + (rh - mid) * self.cross, mid + (ra - mid) * self.cross
        e = self.expected(rh, ra, g["neutral"])
        d = g["gh"] - g["ga"]
        if d == 0:
            s = 0.5
        elif g["ot"]:
            s = 0.75 if d > 0 else 0.25
        else:
            s = 1.0 if d > 0 else 0.0
        # Hohe Siege zählen mehr, aber der Favorit bekommt dafür weniger.
        gap = (rh + (0.0 if g["neutral"] else self.home) - ra) * (1 if d >= 0 else -1)
        mov = math.log(1.0 + abs(d)) * 2.2 / (gap * 0.001 + 2.2) if d != 0 else 1.0
        delta = self.k * mov * (s - e)
        self.r[g["h"]] += delta
        self.r[g["a"]] -= delta
        return e


def run_elo(games, league_of_team, **kw):
    """games: nach Saison und Datum sortiert. league_of_team[(saison, team)] = Klasse."""
    elo = Elo(**kw)
    season = None
    members = {}
    preds = []
    for g in games:
        if g["season"] != season:
            if season is not None:
                elo._end_season(season, members)
            season = g["season"]
            members = {}
        for t in (g["h"], g["a"]):
            cls = league_of_team.get((season, t)) or elo.cls_now.get(t) or ("RD" if pool(t) == "D" else "RL")
            members[t] = cls
            elo._enter(t, season, cls)
        rh, ra = elo.eff(g["h"]), elo.eff(g["a"])
        e = elo.play(g)
        preds.append((g, e, rh, ra))
    elo._end_season(season, members)
    return elo, preds


def fit_logit(rows, steps=60):
    """Logistische Regression (Newton) mit Achsenabschnitt und einem Merkmal. rows: (x, y)."""
    a, b = 0.0, 1.0
    for _ in range(steps):
        ga = gb = haa = hab = hbb = 0.0
        for x, y in rows:
            p = 1.0 / (1.0 + math.exp(-(a + b * x)))
            w = max(p * (1.0 - p), 1e-6)
            ga += y - p
            gb += (y - p) * x
            haa += w
            hab += w * x
            hbb += w * x * x
        haa += 1e-6
        hbb += 1e-6
        det = haa * hbb - hab * hab
        if abs(det) < 1e-12:
            break
        a += (hbb * ga - hab * gb) / det
        b += (haa * gb - hab * ga) / det
    return a, b


def scores(rows, a, b):
    """Log-Loss, Brier und Trefferquote."""
    ll = br = hit = 0.0
    for x, y in rows:
        p = 1.0 / (1.0 + math.exp(-(a + b * x)))
        p = min(max(p, 1e-6), 1.0 - 1e-6)
        ll -= y * math.log(p) + (1 - y) * math.log(1 - p)
        br += (p - y) ** 2
        hit += 1.0 if (p >= 0.5) == (y == 1) else 0.0
    n = max(len(rows), 1)
    return {"n": len(rows), "logloss": round(ll / n, 4), "brier": round(br / n, 4), "treffer": round(hit / n, 4)}


def backtest(preds, train_upto=15):
    """Elo gegen Tabelle allein: Vorhersage des Siegers jedes Ligaspiels aus dem Stand vor dem Spiel.

    Beide Modelle werden nur auf Saisons bis train_upto angepasst und auf den späteren geprüft.
    Tabelle: Punkte je Spiel beider Teams vor der Partie in dieser Liga und Saison.
    """
    table = {}
    tr_e, tr_t, te_e, te_t, tr_n, te_n = [], [], [], [], [], []
    for g, e, rh, ra in preds:
        key = (g["season"], g["league"])
        th = table.setdefault(key, {}).setdefault(g["h"], [0, 0.0])
        ta = table[key].setdefault(g["a"], [0, 0.0])
        d = g["gh"] - g["ga"]
        league_game = g["kind"] in ("1H", "2H", "1D", "2D")
        if league_game and d != 0:
            pph = th[1] / th[0] if th[0] else 0.0
            ppa = ta[1] / ta[0] if ta[0] else 0.0
            logit_e = math.log(max(e, 1e-6) / max(1.0 - e, 1e-6))
            y = 1 if d > 0 else 0
            usable = th[0] >= 4 and ta[0] >= 4
            if usable:
                (tr_e if g["season"] <= train_upto else te_e).append((logit_e, y))
                (tr_t if g["season"] <= train_upto else te_t).append((pph - ppa, y))
            if g["season"] > train_upto:
                te_n.append((0.0, y))
            else:
                tr_n.append((0.0, y))
        th[0] += 1
        ta[0] += 1
        if d != 0:
            win, lose = (3.0, 0.0) if not g["ot"] else (2.0, 1.0)
            th[1] += win if d > 0 else lose
            ta[1] += lose if d > 0 else win
        else:
            th[1] += 1.0
            ta[1] += 1.0
    ae, be = fit_logit(tr_e)
    at, bt = fit_logit(tr_t)
    return {"train_bis": SEASON_NAMES[train_upto], "elo": scores(te_e, ae, be), "tabelle": scores(te_t, at, bt),
            "immer_heim": scores(te_e, math.log(0.55 / 0.45), 0.0), "elo_faktor": round(be, 3), "tab_faktor": round(bt, 3)}


def _loss(preds, keep):
    ll, n = 0.0, 0
    for g, e, _, _ in preds:
        d = g["gh"] - g["ga"]
        if d == 0 or not keep(g):
            continue
        e = min(max(e, 1e-4), 1.0 - 1e-4)
        ll -= math.log(e) if d > 0 else math.log(1.0 - e)
        n += 1
    return ll / max(n, 1), n


def tune(games, league_of_team, grid, cross=1.0):
    """k, Heimvorteil und Übertrag nach Log-Loss, nur aus Saisons vor der Prüfung (kein Vorgriff)."""
    best = None
    keep = lambda g: 8 <= g["season"] <= 15
    for k in grid["k"]:
        for home in grid["home"]:
            for carry in grid["carry"]:
                _, preds = run_elo(games, league_of_team, k=k, home=home, carry=carry, cross=cross)
                v, n = _loss(preds, keep)
                if best is None or v < best[0]:
                    best = (v, k, home, carry, n)
    return best


def tune_cross(games, league_of_team, grid, **kw):
    """Stauchung an Querspielen 1. gegen 2. Liga wählen, nur aus Saisons vor der Prüfung."""
    def cross(g):
        pair = {league_of_team.get((g["season"], g["h"])), league_of_team.get((g["season"], g["a"]))}
        return 8 <= g["season"] <= 15 and pair in ({"1H", "2H"}, {"1D", "2D"})
    best = None
    for c in grid:
        _, preds = run_elo(games, league_of_team, cross=c, **kw)
        v, n = _loss(preds, cross)
        if best is None or v < best[0]:
            best = (v, c, n)
    return best


def poisson_ratings(games, as_of_days, half_life_days=420.0, ridge=10.0, prior=None, rounds=40):
    """Zeitgewichtetes Angriff/Abwehr-Modell: Tore ~ Poisson(exp(mu + heim + att(i) - dfn(j))).

    prior[t] ist der Elo-Ausgangswert auf der log-Tore-Skala, ridge zählt als Pseudo-Tore.
    So bleiben dünn belegte Teams nah an ihrer Elo-Einordnung. Je größer att und dfn, desto besser.
    """
    w_games = []
    for g in games:
        w = 0.5 ** ((as_of_days - g["day"]) / half_life_days)
        if w > 0.02:
            w_games.append((g, w))
    prior = prior or {}
    teams = {t for g, _ in w_games for t in (g["h"], g["a"])}
    att = {t: prior.get(t, 0.0) for t in teams}
    dfn = {t: prior.get(t, 0.0) for t in teams}
    gf = {t: 0.0 for t in teams}
    ga = {t: 0.0 for t in teams}
    for g, w in w_games:
        gf[g["h"]] += w * g["gh"]
        ga[g["h"]] += w * g["ga"]
        gf[g["a"]] += w * g["ga"]
        ga[g["a"]] += w * g["gh"]
    tot = sum(gf.values())
    mu = math.log(max(tot, 1.0) / (2.0 * max(sum(w for _, w in w_games), 1e-6)))
    home = 0.1
    for _ in range(rounds):
        ea = {t: 0.0 for t in teams}
        for g, w in w_games:
            hb = 0.0 if g["neutral"] else home
            ea[g["h"]] += w * math.exp(mu + hb - dfn[g["a"]])
            ea[g["a"]] += w * math.exp(mu - dfn[g["h"]])
        for t in teams:
            att[t] = math.log((gf[t] + ridge * math.exp(prior.get(t, 0.0))) / (ea[t] + ridge))
        eb = {t: 0.0 for t in teams}
        for g, w in w_games:
            hb = 0.0 if g["neutral"] else home
            eb[g["a"]] += w * math.exp(mu + hb + att[g["h"]])
            eb[g["h"]] += w * math.exp(mu + att[g["a"]])
        for t in teams:
            dfn[t] = -math.log((ga[t] + ridge * math.exp(-prior.get(t, 0.0))) / (eb[t] + ridge))
        nh = eh = n = e = 0.0
        for g, w in w_games:
            hb = 0.0 if g["neutral"] else home
            lh = w * math.exp(mu + hb + att[g["h"]] - dfn[g["a"]])
            la = w * math.exp(mu + att[g["a"]] - dfn[g["h"]])
            n += w * (g["gh"] + g["ga"])
            e += lh + la
            if not g["neutral"]:
                nh += w * g["gh"]
                eh += lh
        home += 0.5 * math.log(max(nh, 1e-6) / max(eh, 1e-6))
        mu += math.log(max(n, 1e-6) / max(e, 1e-6))
    return att, dfn, mu, home
