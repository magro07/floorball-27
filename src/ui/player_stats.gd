class_name PlayerStats
extends RefCounted
## Werte für Spielerkarten und Vergleiche. Nutzt die Felder aus dem Saisonmanager, sobald teams.json
## sie hat, sonst die alten Werte spd, sho, pas, tkl, dri, kpr.

const NOTE := "Werte sind Schätzungen aus öffentlichen Statistiken."
const FIELD := [["Schuss", ["schuss", "shot"], "sho"], ["Schusskraft", ["schusskraft", "shot_power"], "sho"], ["Passen", ["passen", "pass"], "pas"], ["Dribbling", ["dribbling"], "dri"],
	["Tempo", ["tempo", "pace"], "spd"], ["Zweikampf", ["zweikampf", "tackle"], "tkl"], ["Disziplin", ["disziplin", "discipline"], ""], ["Ausdauer", ["ausdauer", "stamina"], ""]]
const KEEPER := [["Reflexe", ["reflexe", "reflexes"], "kpr"], ["Stellung", ["stellung", "positioning"], "kpr"], ["Fangen", ["fangen", "catching"], "kpr"], ["Abwurf", ["abwurf", "throwing"], "pas"]]
const TEAM := [["Angriff", ["angriff", "attack"]], ["Abwehr", ["abwehr", "defense"]], ["Torwart", ["torwart", "keeper"]], ["Tiefe", ["tiefe", "depth"]], ["Form", ["form"]], ["Disziplin", ["disziplin", "discipline"]]]

## Sucht direkt und in den üblichen Unterobjekten. Rückgabe 0..100 oder -1.
static func _read(d: Dictionary, keys: Array) -> float:
	for box: Variant in [d, d.get("stats", {}), d.get("ratings", {}), d.get("werte", {})]:
		if box is Dictionary:
			for k: String in keys:
				if box.has(k) and (box[k] is float or box[k] is int):
					var v := float(box[k])
					return v * 100.0 if v <= 1.0 else v
	return -1.0

## Gesamtwert, ohne neue Daten die Eignung auf der Position.
static func ovr(p: Dictionary, role: int) -> int:
	var v := _read(p, ["ovr", "OVR"])
	return roundi(v) if v >= 0.0 else roundi(Game.player_fit(p, role) * 100.0)

## [[Bezeichnung, Wert 0..100], …]. Felder ohne Daten und ohne alten Wert fallen weg.
static func rows(p: Dictionary, keeper: bool) -> Array:
	var out: Array = []
	for e: Array in (KEEPER if keeper else []) + FIELD:
		var v := _read(p, e[1])
		if v < 0.0 and String(e[2]) != "":
			v = float(p.get(e[2], 0.5)) * 100.0
		if v >= 0.0 and (_read(p, e[1]) >= 0.0 or not _same(out, v)):
			out.append([e[0], v])
	return out

## Ohne neue Daten wären Schuss und Schusskraft gleich: nur einmal zeigen.
static func _same(list: Array, v: float) -> bool:
	return list.any(func(r): return is_equal_approx(float(r[1]), v))

## Teamwerte, sonst Game.team_attrs.
static func team_rows(t: Dictionary) -> Array:
	var out: Array = []
	for e: Array in TEAM:
		var v := _read(t, e[1])
		if v >= 0.0:
			out.append([e[0], v])
	if out.size() >= 3:
		return out
	var old: Dictionary = Game.team_attrs(t)
	return old.keys().map(func(k): return [k, old[k]])
