#!/usr/bin/env python3
"""Packt die Rohabrufe aus harvest.js zum Archiv tools/data/saisonmanager_archiv.json.gz.

Aufruf: python3 -I tools/data/pack_raw.py <rohordner>
Rohordner: S.tsv, C.tsv, T.tsv, R.tsv (eine Zeile je Abruf).
Hier greifen die Grenzen: Wer in einem Spielbericht als Jugendspieler markiert ist, fällt mit allen
Zeilen bis zu dieser Saison heraus. Namen bleiben nur für erwachsene Spieler der aktuellen Kader.
"""
import gzip
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "tools/data/saisonmanager_archiv.json.gz"
CURRENT = 18
TOP = (2447, 2448, 2449, 2450)
STAND = "2026-11-01"


def rows(raw, name):
    p = raw / name
    if not p.exists():
        return
    for line in p.read_text(encoding="utf-8").splitlines():
        f = line.split("\t", 3)
        yield f, json.loads(f[3])


def main():
    raw = pathlib.Path(sys.argv[1])
    sched, tables, scorers, cat = {}, {}, {}, []
    season_of = {}
    for f, d in rows(raw, "T.tsv"):
        if f[1] == "0":
            cat += [r.split("|") for r in d]
            continue
        tables[f[2]] = d
    # Keine Jugend- und Kinderwettbewerbe im Archiv, auch wenn der Name durch den Abruf-Filter rutscht.
    cat = [r for r in cat if not re.search(r"\bU ?\d|Kleintor|Junior", r[2])]
    for r in cat:
        season_of[int(r[1])] = int(r[0])
    for f, d in rows(raw, "S.tsv"):
        if int(f[2]) in season_of:
            sched[f[2]] = d
    for f, d in rows(raw, "C.tsv"):
        if int(f[2]) in season_of:
            scorers[f[2]] = d
    reports = [d for _, d in rows(raw, "R.tsv") if d["l"] in season_of]

    # Letzte Saison, in der jemand als Jugendspieler markiert ist.
    youth_until = {}
    for r in reports:
        s = season_of.get(r["l"], 0)
        for side in ("h", "g"):
            for p in r[side]:
                if p[3]:
                    youth_until[p[0]] = max(youth_until.get(p[0], 0), s)

    # Kader der aktuellen Saison: Namen nur für diese Erwachsenen.
    names = {}
    for lid in TOP:
        for p in scorers.get(str(lid), []):
            if p[0] not in youth_until or youth_until[p[0]] < CURRENT:
                names[p[0]] = [p[1], p[2]]
    for r in reports:
        if r["l"] in TOP:
            for side in ("h", "g"):
                for p in r[side]:
                    if not p[3]:
                        names[p[0]] = [p[4], p[5]]
    for pid, s in youth_until.items():
        if s >= CURRENT:
            names.pop(pid, None)

    clean_scorers = {}
    dropped = 0
    for lid, lst in scorers.items():
        s = season_of.get(int(lid), 0)
        out = []
        for p in lst:
            if youth_until.get(p[0], 0) >= s:
                dropped += 1
                continue
            out.append([p[0], p[3]] + p[5:])
        clean_scorers[lid] = out
    clean_reports = []
    for r in reports:
        s = season_of.get(r["l"], 0)
        c = dict(r)
        for side in ("h", "g"):
            # Aufstellung ohne Namen: Kennung, Nummer, Torhüter, Jugend, Kapitän.
            c[side] = [[p[0], p[1], p[2], 1 if p[3] or youth_until.get(p[0], 0) >= s else 0, (p[6] if len(p) > 6 else 0)] for p in r[side]]
        clean_reports.append(c)
    # Team-Namen in Scorer-Zeilen liefern die Spielpläne, hier reicht die Team-Kennung.
    data = {"stand": STAND, "leagues": cat, "sched": sched, "tables": tables, "scorers": clean_scorers, "reports": clean_reports,
            "names": {str(k): v for k, v in names.items()}}
    with gzip.GzipFile(OUT, "wb", 9, mtime=0) as z:
        z.write(json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode("utf-8"))
    print(f"{len(sched)} Spielpläne, {len(clean_scorers)} Scorer-Listen, {len(clean_reports)} Berichte, {len(names)} Namen, "
          f"{dropped} Jugendzeilen entfernt, {OUT.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
