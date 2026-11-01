"""Spieler- und Teamwerte im Stil von EA FC, geschätzt aus öffentlichen Saisonmanager-Daten.

Ablauf: Pro-Spiel-Werte je Saison, umgerechnet auf die Stärke der 1. Liga und der eigenen Mannschaft,
über Saisons gewichtet und per Bayes zum Mittel von Liga und Position gezogen. Was die Daten nicht
hergeben, bleibt ein stabiler Schätzwert nah am Mannschaftsniveau und steht im Feld est.
"""
import datetime
import hashlib
import math
import re

import strength_model as M

CURRENT = M.CURRENT
PLAY_CLASSES = ("1H", "2H", "1D", "2D")
RANK = {"1H": 1, "1D": 1, "2H": 2, "2D": 2, "RL": 3, "RD": 3}
SEASON_DECAY = 0.65   # Gewicht je Saison Abstand
TEAM_ADJUST = 0.5     # Anteil der Mannschaftsstärke, der aus der Produktion herausgerechnet wird
LOG_GOALS_PER_ELO = 0.0009
ELO_PARAMS = {"k": 60.0, "home": 50.0, "carry": 0.8, "cross": 0.5}
ELO_SCALE = 0.034     # Teamniveau je Elo-Punkt
LEVEL_MID = {"H": 74.0, "D": 72.0}   # Teamniveau eines mittleren Erstligisten
ATTR_MID = {"H": 66.0, "D": 64.0}    # Attributwert des Pool-Mittels
ATTR_GAIN = 9.0       # Attributpunkte je Standardabweichung
TEAM_NUDGE = 0.45     # Anteil des Team-Niveaus, der in gemessene Attribute eingeht
BENCH_MAX = 14
KMIN = {"g": 6.0, "a": 6.0, "pim": 8.0, "solo": 10.0}  # Untergrenze der Glättung in Spielen
OVR_WEIGHTS = {
    "F": {"shot": .34, "dribbling": .20, "passing": .16, "pace": .12, "shot_power": .07, "tackling": .05, "stamina": .06},
    "C": {"passing": .29, "dribbling": .20, "shot": .19, "tackling": .13, "pace": .10, "stamina": .06, "shot_power": .03},
    "D": {"tackling": .32, "passing": .21, "pace": .14, "shot": .09, "shot_power": .07, "dribbling": .08, "stamina": .09},
    "G": {"reflexes": .42, "positioning": .30, "catching": .20, "throwing": .08},
}
OVR_STRETCH = 1.2     # Gewichtetes Mittel staucht, EA-artige Spreizung wiederherstellen
OVR_PIVOT = 66.0


def clamp(v, a=0.0, b=1.0):
    return max(a, min(b, v))


def stable(key, span):
    """Fester Versatz je Spieler für Werte ohne Datenbasis, kein Zufall zwischen Läufen."""
    h = hashlib.sha256(key.encode()).digest()
    return (h[0] / 255.0 * 2.0 - 1.0) * span


def pim_of(r):
    """Strafminuten aus der Scorer-Zeile. Matchstrafen zählen 20 Minuten."""
    return 2 * r[5] + 4 * r[6] + 5 * r[7] + 10 * r[8] + 20 * (r[9] + r[10] + r[11] + r[12] + r[13])


def build_world(arc, top_leagues):
    w = {"arc": arc, "top": top_leagues}
    L = {}
    for r in arc["leagues"]:
        L[int(r[1])] = {"s": int(r[0]), "name": r[2], "type": r[3], "f": int(r[4]), "cls": M.league_class(r[2], bool(int(r[4])))}
    w["L"] = L
    # Erster Durchgang: höchste Klasse jeder Kennung je Saison. Zweite Mannschaften heißen in unteren
    # Ligen oft wie die erste. Tritt eine Kennung in einer Saison tiefer auf, ist sie ein eigenes Team.
    top_cls = {}
    for lid, rows in arc["sched"].items():
        l = L[int(lid)]
        if l["cls"] not in PLAY_CLASSES and l["cls"] not in ("RL", "RD"):
            continue
        for r in rows:
            for club, tid, nm in ((r[5], r[3], r[7]), (r[6], r[4], r[8])):
                k = (l["s"], M.team_key(club, tid, nm, bool(l["f"])))
                if k not in top_cls or RANK[l["cls"]] < RANK[top_cls[k]]:
                    top_cls[k] = l["cls"]
    games, lot, name_of, key_of = {}, {}, {}, {}
    for lid, rows in arc["sched"].items():
        l = L[int(lid)]
        f = bool(l["f"])
        lower = l["cls"] in RANK
        for r in rows:
            gid, date, _gd, hid, aid, hc, ac, hn, an, gh, ga, ot, ff, _pf, st, end, _ser = r
            h, a = M.team_key(hc, hid, hn, f), M.team_key(ac, aid, an, f)
            if lower and RANK[l["cls"]] > RANK[top_cls.get((l["s"], h), l["cls"])]:
                h += "r"
            if lower and RANK[l["cls"]] > RANK[top_cls.get((l["s"], a), l["cls"])]:
                a += "r"
            name_of[hid], name_of[aid] = hn, an
            key_of[hid], key_of[aid] = h, a
            if gh is None or date is None or ff or not (end or st == "ended"):
                continue
            games[gid] = {"id": gid, "season": l["s"], "league": int(lid), "kind": l["cls"], "date": date,
                          "day": datetime.date.fromisoformat(date).toordinal(), "h": h, "a": a, "gh": gh, "ga": ga, "ot": bool(ot),
                          "neutral": l["cls"] == "CH" or l["type"] == "champ"}
            if lower:
                for t in (h, a):
                    old = lot.get((l["s"], t))
                    if old is None or RANK[l["cls"]] < RANK[old]:
                        lot[(l["s"], t)] = l["cls"]
    G = sorted(games.values(), key=lambda g: (g["season"], g["date"]))
    w.update(games=G, by_id=games, lot=lot, name_of=name_of, key_of=key_of)
    elo, preds = M.run_elo(G, lot, **ELO_PARAMS)
    w.update(elo=elo, preds=preds)
    # Angriff/Abwehr zu jedem Saisonende, je Pool getrennt.
    w["att"], w["dfn"], w["mu"], w["home"] = {}, {}, {}, {}
    seasons = sorted({g["season"] for g in G})
    for s in seasons:
        if s < 9:
            continue
        upto = [g for g in G if g["season"] <= s]
        as_of = upto[-1]["day"]
        for pl in "HD":
            pg = [g for g in upto if M.pool(g["h"]) == pl]
            snap = elo.snap[s]
            vals = [snap[t] for t in snap if M.pool(t) == pl]
            mean = sum(vals) / len(vals)
            prior = {t: (snap[t] - mean) * LOG_GOALS_PER_ELO for t in snap if M.pool(t) == pl}
            att, dfn, mu, home = M.poisson_ratings(pg, as_of, prior=prior)
            w["att"][(s, pl)], w["dfn"][(s, pl)], w["mu"][(s, pl)], w["home"][(s, pl)] = att, dfn, mu, home
    _class_means(w)
    _player_rows(w)
    _reports(w)
    _league_factors(w)
    _rates(w)
    return w


def _class_means(w):
    """Mittleres Angriffsniveau je Klasse und Saison, Bezug für die Team-Korrektur."""
    w["att_mean"] = {}
    for (s, pl), att in w["att"].items():
        by = {}
        for t, v in att.items():
            c = w["lot"].get((s, t))
            if c:
                by.setdefault(c, []).append(v)
        for c, v in by.items():
            w["att_mean"][(s, c)] = sum(v) / len(v)


def _player_rows(w):
    """Scorer-Zeilen je Spieler, Saison, Mannschaft. Nur Liga, Playoffs, Playdowns gehen ins Modell."""
    rows = []
    for lid, lst in w["arc"]["scorers"].items():
        l = w["L"][int(lid)]
        for r in lst:
            rows.append({"pid": r[0], "tid": r[1], "lid": int(lid), "s": l["s"], "cls": l["cls"], "gp": r[2], "g": r[3], "a": r[4], "pim": pim_of(r),
                         "key": w["key_of"].get(r[1])})
    w["rows"] = rows


def _reports(w):
    """Rollen, Trikotnummern, Torhüter und Alleingänge aus den Spielberichten."""
    arc = w["arc"]
    role, num, keeper, solo, in_report, gk_games = {}, {}, {}, {}, {}, []
    tkey_of_game = {}
    for r in arc["reports"]:
        l = w["L"].get(r["l"])
        if l is None:
            continue
        s = l["s"]
        g = w["by_id"].get(r["id"])
        age = CURRENT - s
        for side, st in (("h", "sh"), ("g", "sg")):
            lineup = {p[1]: p for p in r[side]}
            for p in r[side]:
                if not p[3]:
                    num.setdefault(p[0], (s, p[1]))
                    if s > num[p[0]][0]:
                        num[p[0]] = (s, p[1])
                    in_report[(p[0], s)] = in_report.get((p[0], s), 0) + 1
                    if p[2]:
                        keeper[p[0]] = keeper.get(p[0], 0) + 1
            for pid, pos in r[st]:
                role.setdefault(pid, {})
                role[pid][pos] = role[pid].get(pos, 0) + SEASON_DECAY ** age
                if s == CURRENT:
                    role.setdefault(("cur", pid), {})
                    role[("cur", pid)][pos] = role[("cur", pid)].get(pos, 0) + 1
            # Torhüter der Startsechs mit Gegentoren.
            if g is not None and l["cls"] in PLAY_CLASSES:
                gk = next((pid for pid, pos in r[st] if pos == "goal"), None)
                if gk is not None:
                    home = side == "h"
                    opp = g["a"] if home else g["h"]
                    own = g["h"] if home else g["a"]
                    gk_games.append({"pid": gk, "s": s, "day": g["day"], "ga": g["ga"] if home else g["gh"], "opp": opp, "own": own, "home": home, "neutral": g["neutral"], "cls": l["cls"]})
        for e in r["e"]:
            if e[0] == "g" and e[6] == "regular" and not e[5]:
                p = {q[1]: q for q in r["h" if e[1] == 0 else "g"]}.get(e[4])
                if p is not None and not p[3]:
                    solo[(p[0], s)] = solo.get((p[0], s), 0) + 1
    by = {}
    for (pid, s), n in in_report.items():
        by.setdefault(pid, {})[(pid, s)] = n
    w.update(role=role, num=num, keeper=keeper, solo=solo, in_report=in_report, in_report_by=by, gk_games=gk_games)


def _league_factors(w):
    """Wie viel ein Scorerpunkt der 2. Liga in der 1. wert ist: gemessen an Spielern, die gewechselt sind."""
    per = {}
    for r in w["rows"]:
        if r["cls"] in PLAY_CLASSES and r["gp"] >= 6:
            e = per.setdefault((r["pid"], r["s"], r["cls"]), [0, 0])
            e[0] += r["gp"]
            e[1] += r["g"] + r["a"]
    pairs = {"2H": [0.0, 0.0, 0], "2D": [0.0, 0.0, 0]}
    for (pid, s, c), (gp, pts) in per.items():
        if c not in pairs:
            continue
        top = "1H" if c == "2H" else "1D"
        for ds in (-1, 0, 1):
            o = per.get((pid, s + ds, top))
            if o:
                wt = min(gp, o[0])
                pairs[c][0] += wt * o[1] / o[0]
                pairs[c][1] += wt * pts / gp
                pairs[c][2] += 1
    w["F"] = {"1H": 1.0, "1D": 1.0}
    w["F_n"] = {}
    for c, (hi, lo, n) in pairs.items():
        w["F"][c] = clamp(hi / lo, 0.3, 1.0) if lo > 0 and n >= 12 else 0.6
        w["F_n"][c] = n


def _team_factor(w, s, cls, key):
    """Offensivstärke der Mannschaft relativ zur Klasse, als Faktor auf Scorerwerte."""
    att = w["att"].get((s, "D" if "D" in str(key) else "H"), {}).get(key)
    mean = w["att_mean"].get((s, cls))
    if att is None or mean is None:
        return 1.0
    return math.exp((att - mean) * TEAM_ADJUST)


def _pos_of(w, pid):
    """F, C, D oder G aus den Startaufstellungen, zuerst aus der laufenden Saison. X: nicht ableitbar."""
    apps = sum(n for (p, _), n in w["in_report_by"].get(pid, {}).items())
    if apps and w["keeper"].get(pid, 0) >= 0.5 * apps:
        return "G"
    r = w["role"].get(("cur", pid)) or w["role"].get(pid)
    if not r:
        return "X"
    sums = {"G": r.get("goal", 0), "D": r.get("defender1", 0) + r.get("defender2", 0), "C": r.get("center", 0),
            "F": r.get("forward1", 0) + r.get("forward2", 0)}
    return max(sums, key=sums.get)


def _rates(w):
    """Bayes-Glättung: Mittel und Stärke k je Kennzahl innerhalb von Klasse und Position."""
    F = w["F"]
    adj = {}  # (pid, s) -> Summen in Bezugseinheiten
    for r in sorted(w["rows"], key=lambda x: PLAY_CLASSES.index(x["cls"]) if x["cls"] in PLAY_CLASSES else 9):
        if r["cls"] not in PLAY_CLASSES or r["gp"] <= 0:
            continue
        f = F[r["cls"]] / _team_factor(w, r["s"], r["cls"], r["key"])
        e = adj.get((r["pid"], r["s"]))
        if e is None:
            # Höchste Klasse der Saison zuerst, sie bestimmt den Bezug. Alleingänge nur aus Berichten.
            e = adj[(r["pid"], r["s"])] = {"n": 0, "g": 0.0, "a": 0.0, "pim": 0.0, "cls": r["cls"], "f": f}
        e["n"] += r["gp"]
        e["g"] += r["g"] * f
        e["a"] += r["a"] * f
        e["pim"] += r["pim"]
    for (pid, s), e in adj.items():
        e["nsolo"] = w["in_report"].get((pid, s), 0)
        e["solo"] = w["solo"].get((pid, s), 0) * e["f"]
    w["adj"] = adj
    pos_of = {}
    mu, k = {}, {}
    for stat in ("g", "a", "pim", "solo"):
        groups = {}
        for (pid, s), e in adj.items():
            if s < CURRENT - 4:
                continue
            pos = pos_of.setdefault(pid, _pos_of(w, pid))
            if pos != "G":
                g = groups.setdefault((e["cls"], pos), [])
                n = e["nsolo"] if stat == "solo" else e["n"]
                if n > 0:
                    g.append((e[stat], n))
        ks = []
        for key, vals in groups.items():
            total_n = sum(n for _, n in vals)
            m = sum(x for x, _ in vals) / max(total_n, 1)
            mu[(stat, key[0], key[1])] = m
            big = [(x / n, n) for x, n in vals if n >= 10]
            if len(big) >= 30 and m > 0:
                tot = sum((x - m) ** 2 for x, _ in big) / (len(big) - 1)
                noise = sum(m / n for _, n in big) / len(big)
                ks.append(m / max(tot - noise, 1e-6))
        ks.sort()
        k[stat] = clamp(ks[len(ks) // 2] if ks else 8.0, KMIN[stat], 40.0)
    w["rate_mu"], w["kstat"] = mu, k


def posterior(w, pid, stat, cls, pos):
    """Geglätteter Wert je Spiel in Bezugseinheiten (1. Liga, mittlere Mannschaft)."""
    mean = w["rate_mu"].get((stat, cls, pos))
    if mean is None:
        mean = w["rate_mu"].get((stat, cls, "X"), 0.2)
    num, den = 0.0, 0.0
    for s in range(CURRENT, CURRENT - 9, -1):
        e = w["adj"].get((pid, s))
        if e is None:
            continue
        wt = SEASON_DECAY ** (CURRENT - s)
        num += wt * e[stat]
        den += wt * (e["nsolo"] if stat == "solo" else e["n"])
    k = w["kstat"][stat]
    return (num + k * mean) / (den + k), den


def keeper_values(w):
    """Gegentore je Torhüter gegen die Erwartung aus der Angriffskraft der Gegner, geglättet."""
    agg = {}
    by = {}
    for g in w["gk_games"]:
        s = g["s"]
        pl = "D" if "D" in g["own"] else "H"
        att = w["att"].get((s, pl))
        if att is None:
            continue
        mu = w["mu"][(s, pl)]
        hb = 0.0 if g["home"] or g["neutral"] else w["home"][(s, pl)]
        exp = math.exp(mu + hb + att.get(g["opp"], 0.0))
        wt = SEASON_DECAY ** (CURRENT - s)
        e = agg.setdefault(g["pid"], [0.0, 0.0, 0.0, g["cls"]])
        e[0] += wt * g["ga"]
        e[1] += wt * exp
        e[2] += wt
        if s == CURRENT:
            e[3] = g["cls"]
        c = by.setdefault(pl, [0.0, 0.0])
        c[0] += wt * g["ga"]
        c[1] += wt * exp
    out = {}
    K = 45.0  # Pseudo-Erwartungstore, rund sieben Spiele
    for pid, (ga, exp, n, cls) in agg.items():
        pl = "D" if cls.endswith("D") else "H"
        base = by[pl][0] / by[pl][1]
        out[pid] = (-math.log((ga + K * base) / (exp + K)) + math.log(base), n)
    return out


def team_level(w, key):
    """Teamniveau 0..100 aus dem Elo auf gemeinsamer Skala."""
    pl = M.pool(key)
    top = "1D" if pl == "D" else "1H"
    return LEVEL_MID[pl] + (w["elo"].eff(key) - w["elo"].tier[top]) * ELO_SCALE


def _standard(values):
    n = max(len(values), 1)
    m = sum(values) / n
    sd = math.sqrt(sum((v - m) ** 2 for v in values) / n) or 1.0
    return m, sd


def _make_field(w, pid, ident, ctx, zs):
    level, league_level, tdef, pos, cls, share = ctx
    pl = "D" if cls.endswith("D") else "H"
    key = str(pid)
    nudge = (level - league_level) * TEAM_NUDGE + (league_level - LEVEL_MID[pl]) * 0.25
    mid, gain = ATTR_MID[pl], ATTR_GAIN
    a = {}
    a["shot"] = mid + gain * zs["g"] + nudge
    a["passing"] = mid + gain * zs["a"] + nudge
    a["dribbling"] = mid + gain * (0.6 * (zs["g"] + zs["a"]) * 0.5 + 0.4 * zs["solo"]) + nudge
    a["discipline"] = 70.0 - gain * zs["pim"]
    base = level
    # Schätzwerte: Mannschaftsniveau plus Rolle, eng um das Mittel.
    a["pace"] = base + {"F": 1.5, "C": 1.0, "D": -1.5, "X": 0.0}[pos] + stable(key + "p", 2.5)
    a["shot_power"] = base + 0.25 * (a["shot"] - base) + {"D": 1.0}.get(pos, 0.0) + stable(key + "k", 2.5)
    a["tackling"] = tdef + {"D": 4.0, "C": 1.0, "F": -4.0, "X": -1.0}[pos] + stable(key + "z", 2.0)
    a["stamina"] = base - 5.0 + 11.0 * share + stable(key + "a", 1.5)
    return {k: int(round(clamp(v, 30.0, 99.0))) for k, v in a.items()}


def _ovr(a, pos):
    wts = OVR_WEIGHTS["F" if pos == "X" else pos]
    raw = sum(a[k] * v for k, v in wts.items())
    return int(round(clamp(OVR_PIVOT + (raw - OVR_PIVOT) * OVR_STRETCH, 40.0, 99.0)))


def _old_fields(a, pos):
    """Bisherige Felder 0..1 für die Simulation."""
    if pos == "G":
        v = round(clamp((a["level"] - 10.0) / 100.0, 0.3, 0.99), 3)
        kpr = (a["reflexes"] * 0.5 + a["positioning"] * 0.3 + a["catching"] * 0.2) / 100.0
        return {"spd": v, "sho": v, "pas": v, "tkl": v, "dri": v, "kpr": round(clamp(kpr, 0.3, 0.99), 3)}
    return {"spd": round(a["pace"] / 100.0, 3), "sho": round(a["shot"] / 100.0, 3), "pas": round(a["passing"] / 100.0, 3),
            "tkl": round(a["tackling"] / 100.0, 3), "dri": round(a["dribbling"] / 100.0, 3), "kpr": 0.5}


FIELD_EST = ["pace", "shot_power", "tackling", "stamina"]
GK_EST = ["pace", "shot_power", "tackling", "stamina", "positioning", "catching", "throwing", "shot", "passing", "dribbling"]


def _roster(w, tid, league):
    """Erwachsene der aktuellen Saison in dieser Mannschaft."""
    return [r for r in w["rows"] if r["tid"] == tid and r["lid"] == league and r["s"] == CURRENT]


def build_teams(w, ident):
    names = w["arc"]["names"]
    gk = keeper_values(w)
    entries = []
    assigned = {}
    # Wer in zwei Kadern steht, bleibt beim Team mit den meisten Einsätzen.
    for t in ident.values():
        for r in _roster(w, t["sm_id"], t["league"]):
            if str(r["pid"]) not in names:
                continue
            o = assigned.get(r["pid"])
            if o is None or r["gp"] > o[1]:
                assigned[r["pid"]] = (t["sm_id"], r["gp"])
    # Bezugswerte für z-Werte über alle Kaderspieler eines Pools.
    pools = {"H": {"g": [], "a": [], "solo": [], "pim": []}, "D": {"g": [], "a": [], "solo": [], "pim": []}}
    per = {}
    for pid, (tid, _) in assigned.items():
        t = ident[tid]
        cls = w["L"][t["league"]]["cls"]
        pos = _pos_of(w, pid)
        if pos == "G":
            continue
        vals = {}
        for stat in ("g", "a", "solo", "pim"):
            post, _ = posterior(w, pid, stat, cls, pos)
            vals[stat] = math.log(post + 0.01)
            pools["D" if cls.endswith("D") else "H"][stat].append(vals[stat])
        per[pid] = vals
    # Bezug je Pool: Herren-Skala aus 1. Liga plus 2. Liga, Damen aus ihrer Liga.
    ref = {pl: {s: _standard(v) for s, v in d.items() if v} for pl, d in pools.items()}
    gk_by_pool = {"H": [], "D": []}
    for pid, (tid, _) in assigned.items():
        if _pos_of(w, pid) == "G" and pid in gk:
            gk_by_pool["D" if ident[tid]["league"] == 2448 else "H"].append(gk[pid][0])
    gk_ref = {pl: _standard(v) for pl, v in gk_by_pool.items() if v}
    league_lv = {}
    for t in ident.values():
        key = w["key_of"][t["sm_id"]]
        league_lv.setdefault(t["league"], []).append(team_level(w, key))
    league_lv = {k: sum(v) / len(v) for k, v in league_lv.items()}
    # Abwehr-Niveau je Team auf Skala wie Teamniveau.
    att_cur, dfn_cur = {}, {}
    for pl in "HD":
        a, d = w["att"][(CURRENT, pl)], w["dfn"][(CURRENT, pl)]
        top = "1D" if pl == "D" else "1H"
        keys = [k for (s, k), c in w["lot"].items() if s == CURRENT and c == top]
        ma = sum(a[k] for k in keys) / len(keys)
        md = sum(d[k] for k in keys) / len(keys)
        for k in a:
            att_cur[k] = LEVEL_MID[pl] + (a[k] - ma) * 34.0
            dfn_cur[k] = LEVEL_MID[pl] + (d[k] - md) * 34.0
    teams = []
    for t in sorted(ident.values(), key=lambda x: (x["league"], x["sm_id"])):
        key = w["key_of"][t["sm_id"]]
        cls = w["L"][t["league"]]["cls"]
        pl = "D" if cls.endswith("D") else "H"
        level = team_level(w, key)
        tgames = max((r["games"] for r in _table(w, t)), default=1) or 1
        plist = []
        for r in _roster(w, t["sm_id"], t["league"]):
            pid = r["pid"]
            if assigned.get(pid, (None,))[0] != t["sm_id"]:
                continue
            first, last = names[str(pid)]
            pos = _pos_of(w, pid)
            num = w["num"].get(pid, (0, 0))[1]
            base = {"num": num, "name": f"{first} {last}", "last": last, "gp": r["gp"], "goals": r["g"], "assists": r["a"], "pim": r["pim"], "pid": pid}
            share = _share(w, pid, r["gp"], tgames)
            if pos == "G":
                raw = gk.get(pid)
                ctx = gk_ref.get(pl, (0.0, 0.2))
                z = (raw[0] - ctx[0]) / ctx[1] if raw else -0.7
                if raw:
                    z *= raw[1] / (raw[1] + 3.0)
                z = clamp(z, -2.2, 2.2)
                refl = 72.0 + 6.0 * z + (level - LEVEL_MID[pl]) * 0.6
                a = {"reflexes": refl, "positioning": refl * 0.7 + (dfn_cur.get(key, level) + 2.0) * 0.3 + stable(str(pid) + "s", 1.5),
                     "catching": refl * 0.5 + (level + 1.0) * 0.5 + stable(str(pid) + "f", 2.0),
                     "throwing": level + min((r["a"] / max(r["gp"], 1)) * 40.0, 8.0) + stable(str(pid) + "w", 2.0)}
                a = {k: int(round(clamp(v, 30.0, 99.0))) for k, v in a.items()}
                f = {"shot": int(level - 15), "shot_power": int(level - 10), "passing": int(level - 8), "dribbling": int(level - 15),
                     "pace": int(level - 12), "tackling": int(level - 10), "stamina": int(round(clamp(level - 5.0 + 11.0 * share, 30, 99))),
                     "discipline": int(round(clamp(70.0 - 0.35 * (r["pim"] / max(r["gp"], 1)) * 10.0, 30, 99)))}
                ovr = _ovr(a, "G")
                p = {**base, "pos": "G", "ovr": ovr, **f, **a, "est": GK_EST}
                p.update(_old_fields({**a, "level": level}, "G"))
            else:
                z = {s: (per[pid][s] - ref[pl][s][0]) / ref[pl][s][1] for s in ("g", "a", "solo", "pim")}
                a = _make_field(w, pid, t, (level, league_lv[t["league"]], dfn_cur.get(key, level), pos, cls, share), z)
                p = {**base, "pos": pos if pos != "X" else "F", "pos_est": pos == "X", "ovr": _ovr(a, pos), **a, "est": FIELD_EST}
                p.update(_old_fields(a, pos))
            plist.append(p)
        teams.append(_assemble(w, t, key, level, cls, plist, att_cur, dfn_cur))
    return teams


def _share(w, pid, gp, tgames):
    """Anteil gespielter Spiele, geglättet Richtung 0,6."""
    return (gp + 2.4) / (tgames + 4.0)


def _table(w, t):
    rows = w["arc"]["tables"].get(str(t["league"]), [])
    return [{"team": r[0], "rank": r[2], "games": r[3], "w": r[4], "otw": r[5], "otl": r[6], "l": r[7], "gf": r[9], "ga": r[10], "pts": r[11]} for r in rows if r[0] == t["sm_id"]]


def _starts(w, pid, pos):
    r = w["role"].get(("cur", pid), {})
    return r.get(pos, 0)


def _fit(p, role):
    if role == 0:
        return p["kpr"]
    if role in (1, 2):
        return p["tkl"] * .45 + p["pas"] * .25 + p["spd"] * .2 + p["dri"] * .1
    if role == 3:
        return p["pas"] * .35 + p["dri"] * .25 + p["tkl"] * .2 + p["sho"] * .2
    return p["sho"] * .45 + p["dri"] * .25 + p["spd"] * .2 + p["pas"] * .1


def _assemble(w, t, key, level, cls, plist, att_cur, dfn_cur):
    keepers = [p for p in plist if p["pos"] == "G"]
    field = [p for p in plist if p["pos"] != "G"]
    keepers.sort(key=lambda p: (-_starts(w, p["pid"], "goal"), -p["gp"], -p["ovr"]))
    if not keepers:
        keepers = [_fallback_keeper(t, level)]
    # Startsechs: Zuerst echte Starts der Saison auf der Position, dann beste Eignung.
    used = set()
    def take(tags, role, wanted):
        cand = sorted(field, key=lambda p: (-sum(_starts(w, p["pid"], x) for x in tags), 0 if p["pos"] in wanted else 1, -_fit(p, role)))
        for p in cand:
            if p["pid"] not in used:
                used.add(p["pid"])
                return p
        return None
    c = take(["center"], 3, "C")
    ld = take(["defender1"], 1, "D")
    rd = take(["defender2"], 2, "D")
    lw = take(["forward1"], 4, "F")
    rw = take(["forward2"], 5, "F")
    six = [keepers[0], ld, rd, c, lw, rw]
    bench = sorted((p for p in field if p["pid"] not in used), key=lambda p: -p["ovr"])
    bench = bench[:BENCH_MAX]
    tb = _table(w, t)
    tb = tb[0] if tb else {"rank": 0, "games": 0, "w": 0, "otw": 0, "otl": 0, "l": 0, "gf": 0, "ga": 0, "pts": 0}
    depth_pool = sorted((p["ovr"] for p in bench), reverse=True)[:8]
    depth = sum(depth_pool) / max(len(depth_pool), 1)
    recent = [(g, e) for g, e, _, _ in w["preds"] if key in (g["h"], g["a"]) and g["season"] == CURRENT and g["kind"] in PLAY_CLASSES][-6:]
    form = 0.0
    for g, e in recent:
        d = g["gh"] - g["ga"]
        s = 0.5 if d == 0 else (1.0 if d > 0 else 0.0)
        if g["ot"] and d != 0:
            s = 0.75 if d > 0 else 0.25
        form += (s - e) if g["h"] == key else (e - s)
    form = form / max(len(recent), 1)
    pim = sum(r["pim"] for r in w["rows"] if r["key"] == key and r["s"] >= CURRENT - 1 and r["cls"] in PLAY_CLASSES)
    games = sum(1 for g in w["games"] if key in (g["h"], g["a"]) and g["season"] >= CURRENT - 1 and g["kind"] in PLAY_CLASSES)
    pim_game = (pim + 8.0 * 8.0) / (games + 8.0)
    rating = round(clamp(level / 100.0, 0.40, 0.95), 3)
    strength = {"elo": int(round(w["elo"].eff(key))), "attack": _cap(att_cur.get(key, level)), "defense": _cap(dfn_cur.get(key, level)),
                "goalkeeper": keepers[0]["ovr"], "depth": _cap(depth), "form": _cap(50.0 + form * 80.0, 10, 99),
                "discipline": _cap(50.0 + (8.0 - pim_game) * 6.0, 10, 99), "overall": int(round(rating * 100))}
    return {"id": str(t["sm_id"]), "league": t["league"], "name": t["name"], "city": t["city"], "abbr": t["short"][:4].upper(), "arena": t["arena"],
            "rating": rating, "strength": strength, "history": _team_history(w, key),
            "table": {"rank": tb["rank"], "g": tb["games"], "w": tb["w"], "otw": tb["otw"], "otl": tb["otl"], "l": tb["l"], "gf": tb["gf"], "ga": tb["ga"], "pts": tb["pts"]},
            "players": six, "bench": bench, "spare_keepers": keepers[1:]}


def _team_history(w, key):
    """Ligaverlauf mit Platz, Auf- und Abstieg ("auf"/"ab"), neueste Saison zuerst."""
    seen = {}
    for lid, rows in w["arc"]["tables"].items():
        l = w["L"][int(lid)]
        if l["cls"] not in PLAY_CLASSES:
            continue
        for r in rows:
            if w["key_of"].get(r[0]) == key:
                seen[l["s"]] = {"s": M.SEASON_NAMES[l["s"]], "l": _clean_league(l["name"]), "rank": r[2], "pts": r[11], "cls": l["cls"]}
    out = []
    prev = None
    for s in sorted(seen):
        e = seen[s]
        move = ""
        if prev is not None and prev[0] != e["cls"][0]:
            move = "auf" if e["cls"][0] < prev[0] else "ab"
        prev = e["cls"]
        out.append({"s": e["s"], "l": e["l"], "rank": e["rank"], "pts": e["pts"], "move": move})
    return out[::-1][:9]


def _cap(v, a=30, b=99):
    return int(round(clamp(v, a, b)))


def _fallback_keeper(t, level):
    """Ohne erwachsenen Torhüter im Datenstand: markierter Platzhalter nah am Mannschaftsniveau."""
    a = {"reflexes": int(level - 6), "positioning": int(level - 6), "catching": int(level - 6), "throwing": int(level - 8)}
    f = {"shot": int(level - 15), "shot_power": int(level - 10), "passing": int(level - 8), "dribbling": int(level - 15), "pace": int(level - 12),
         "tackling": int(level - 10), "stamina": int(level - 5), "discipline": 70}
    p = {"num": 1, "name": "Torhüterin" if t["league"] == 2448 else "Torhüter", "last": t["short"], "gp": 0, "goals": 0, "assists": 0, "pim": 0, "pid": -t["sm_id"],
         "pos": "G", "ovr": _ovr(a, "G"), **f, **a, "est": GK_EST + ["reflexes"], "placeholder": True}
    p.update(_old_fields({**a, "level": level}, "G"))
    return p


def build_history(w, teams):
    """Statistik je Saison für die Kaderspieler. Nur Spiele, Tore, Vorlagen, Strafminuten, Verein, Liga."""
    pids = {}
    for t in teams:
        for p in t["players"] + t["bench"] + t["spare_keepers"]:
            if p["pid"] > 0:
                pids[p["pid"]] = p["name"]
    players = {pid: [] for pid in pids}
    for r in sorted(w["rows"], key=lambda x: (-x["s"], x["lid"])):
        if r["pid"] in players and r["gp"] > 0:
            players[r["pid"]].append({"s": M.SEASON_NAMES[r["s"]], "c": w["name_of"].get(r["tid"], "?"), "l": _clean_league(w["L"][r["lid"]]["name"]),
                                      "gp": r["gp"], "g": r["g"], "a": r["a"], "pim": r["pim"]})
    return {"stand": w["arc"]["stand"], "players": {str(k): {"name": pids[k], "seasons": v} for k, v in players.items()}}


def _clean_league(n):
    return re.sub(r"\s+", " ", n.replace("MaXxPrint ", "").replace("MaXxprint ", "").replace("Stena Line ", "")).strip()


def spearman(a, b):
    """Rangkorrelation zweier gleich langer Listen."""
    def ranks(v):
        order = sorted(range(len(v)), key=lambda i: v[i])
        r = [0.0] * len(v)
        i = 0
        while i < len(order):
            j = i
            while j + 1 < len(order) and v[order[j + 1]] == v[order[i]]:
                j += 1
            for k in range(i, j + 1):
                r[order[k]] = (i + j) / 2.0
            i = j + 1
        return r
    ra, rb = ranks(a), ranks(b)
    n = len(a)
    ma, mb = sum(ra) / n, sum(rb) / n
    cov = sum((x - ma) * (y - mb) for x, y in zip(ra, rb))
    va = math.sqrt(sum((x - ma) ** 2 for x in ra))
    vb = math.sqrt(sum((y - mb) ** 2 for y in rb))
    return cov / (va * vb) if va and vb else 0.0


def player_backtest(w, target=17):
    """Sagt das geglättete Modell die Folgesaison besser voraus als der reine Vorjahreswert?

    Nur Daten bis target-1, Ziel sind Scorerpunkte je Spiel der Saison target in Bezugseinheiten.
    """
    adj = w["adj"]
    k = (w["kstat"]["g"] + w["kstat"]["a"]) * 0.5
    raw, model, base = [], [], []
    for (pid, s), e in adj.items():
        if s != target or e["n"] < 10:
            continue
        prev = adj.get((pid, target - 1))
        if prev is None or prev["n"] < 5:
            continue
        pos = _pos_of(w, pid)
        if pos == "G":
            continue
        mean = w["rate_mu"].get(("g", prev["cls"], pos), 0.2) + w["rate_mu"].get(("a", prev["cls"], pos), 0.2)
        num = den = 0.0
        for q in range(target - 1, target - 9, -1):
            o = adj.get((pid, q))
            if o:
                wt = SEASON_DECAY ** (target - 1 - q)
                num += wt * (o["g"] + o["a"])
                den += wt * o["n"]
        y = (e["g"] + e["a"]) / e["n"]
        raw.append(((prev["g"] + prev["a"]) / prev["n"], y))
        model.append(((num + k * mean) / (den + k), y))
        base.append((mean, y))
    rmse = lambda v: math.sqrt(sum((a - b) ** 2 for a, b in v) / max(len(v), 1))
    corr = lambda v: spearman([a for a, _ in v], [b for _, b in v])
    print(f"Spieler-Rückrechnung {M.SEASON_NAMES[target]}: n={len(model)}, Fehler Vorjahr {rmse(raw):.3f}, Modell {rmse(model):.3f}, nur Ligamittel {rmse(base):.3f}; Rangkorrelation Vorjahr {corr(raw):.3f}, Modell {corr(model):.3f}")


def cross_check(w):
    """Elo-Erwartung gegen echte Siegquote der 1. Liga in Querspielen gegen die 2. Liga."""
    out = {}
    for g, e, _, _ in w["preds"]:
        if g["season"] < 9:
            continue
        a, b = w["lot"].get((g["season"], g["h"])), w["lot"].get((g["season"], g["a"]))
        d = g["gh"] - g["ga"]
        if {a, b} != {"1H", "2H"} or d == 0:
            continue
        hi = a == "1H"
        win = (d > 0) == hi
        for k in ("alle", "ab 2024/25" if g["season"] > 15 else "bis 2023/24"):
            c = out.setdefault(k, [0, 0.0, 0])
            c[0] += 1
            c[1] += e if hi else 1.0 - e
            c[2] += win
    print("Querspiele 1. gegen 2. Liga:", {k: f"n={v[0]} erwartet {v[1] / v[0]:.3f} echt {v[2] / v[0]:.3f}" for k, v in out.items()})


def rank_checks(w, teams):
    """Wie gut Werte vor der Saison und heute die Tabellen treffen."""
    print("\nRangkorrelation Team-Wert zu aktueller Tabelle (8 Spieltage, enthält diese Spiele):")
    for lid in w["top"]:
        ts = [t for t in teams if t["league"] == lid and t["table"]["g"] > 0]
        print(" ", w["L"][lid]["name"], round(spearman([t["rating"] for t in ts], [t["table"]["pts"] / t["table"]["g"] for t in ts]), 3), "bei", len(ts), "Teams")
    print("Elo vor der Saison zu Abschlusstabelle (echte Vorhersage):")
    for s in (15, 16, 17):
        for lid, rows in w["arc"]["tables"].items():
            l = w["L"][int(lid)]
            if l["s"] != s or l["cls"] not in PLAY_CLASSES or l["type"] != "league" or len(rows) < 6:
                continue
            snap = w["elo"].snap.get(s - 1, {})
            xs, ys = [], []
            for r in rows:
                k = w["key_of"].get(r[0])
                if k in snap:
                    xs.append(snap[k])
                    ys.append(-r[2])
            if len(xs) >= 6:
                print(" ", M.SEASON_NAMES[s], l["name"], round(spearman(xs, ys), 3), "bei", len(xs), "Teams")


def report(w, teams):
    print("Ligafaktoren:", {k: round(v, 3) for k, v in w["F"].items()}, "Wechsler:", w["F_n"], "Bayes-k:", {k: round(v, 1) for k, v in w["kstat"].items()})
    print("Rückrechnung:", M.backtest(w["preds"]))
    print("Spiele:", len(w["games"]), "Berichte:", len(w["arc"]["reports"]))
    by = {}
    for g in w["games"]:
        by[g["season"]] = by.get(g["season"], 0) + 1
    rep = {}
    for r in w["arc"]["reports"]:
        s = w["L"][r["l"]]["s"] if r["l"] in w["L"] else 0
        rep[s] = rep.get(s, 0) + 1
    sc = {}
    for r in w["rows"]:
        sc[r["s"]] = sc.get(r["s"], 0) + 1
    print("Umfang je Saison (Spiele/Berichte/Scorerzeilen):", {M.SEASON_NAMES[s]: (by[s], rep.get(s, 0), sc.get(s, 0)) for s in sorted(by)})
    cross_check(w)
    rank_checks(w, teams)
    for target in (16, 17):
        player_backtest(w, target)
    allp = []
    for lid in w["top"]:
        ts = sorted([t for t in teams if t["league"] == lid], key=lambda t: -t["rating"])
        print("\n==", lid, w["L"][lid]["name"])
        for t in ts:
            st = t["strength"]
            print(f'{t["table"]["rank"]:2d} {t["name"][:28]:28s} Ges {st["overall"]:2d} Elo {st["elo"]:4d} Ang {st["attack"]:2d} Abw {st["defense"]:2d} TW {st["goalkeeper"]:2d} Tiefe {st["depth"]:2d} Form {st["form"]:2d} Dis {st["discipline"]:2d} Kader {len(t["players"]) + len(t["bench"]) + len(t["spare_keepers"]):2d} Start-OVR {sum(p["ovr"] for p in t["players"]) / 6:.1f}')
        pl = [(p["ovr"], p["name"], p["pos"], t["name"][:18], p["gp"], p["goals"], p["assists"]) for t in ts for p in t["players"] + t["bench"] + t["spare_keepers"]]
        allp += pl
        for x in sorted(pl, reverse=True)[:10]:
            print("  ", x)
    v = sorted(x[0] for x in allp)
    n = len(v)
    print("\nOVR gesamt:", n, "min", v[0], "p10", v[n // 10], "p50", v[n // 2], "p90", v[n * 9 // 10], "max", v[-1])
    h = {}
    for x in v:
        h[x // 5 * 5] = h.get(x // 5 * 5, 0) + 1
    print("Verteilung:", dict(sorted(h.items())))
