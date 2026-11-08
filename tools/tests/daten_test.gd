extends SceneTree
## Prüft teams.json und players_history.json und misst die Stärke-Spreizung in der echten Simulation.
## Aufruf: godot --headless --path . --script res://tools/tests/daten_test.gd [-- --spiele=40 --nur-sim]
## Ziel: starkes 1.-FBL-Team schlägt schwaches 2.-FBL-Team in über 80 % der Partien, 3 bis 8 Tore je Partie.

const ATTRS := ["ovr", "shot", "shot_power", "passing", "dribbling", "pace", "tackling", "discipline", "stamina"]
const GK_ATTRS := ["reflexes", "positioning", "catching", "throwing"]
const OLD := ["spd", "sho", "pas", "tkl", "dri", "kpr"]
const STRENGTH := ["elo", "attack", "defense", "goalkeeper", "depth", "form", "discipline", "overall"]

var fails := 0

func _fail(msg: String) -> void:
	fails += 1
	if fails <= 25:
		print("FEHLER: ", msg)

func _check_player(p: Dictionary, t: Dictionary) -> void:
	var who := "%s/%s" % [t.name, p.get("name", "?")]
	for k: String in OLD:
		var v := float(p.get(k, -1.0))
		if v < 0.0 or v > 1.0:
			_fail("%s: %s außerhalb 0..1" % [who, k])
	for k: String in ATTRS:
		var v := int(p.get(k, -1))
		if v < 1 or v > 99:
			_fail("%s: %s fehlt oder außerhalb" % [who, k])
	if int(p.get("ovr", 0)) < 40:
		_fail("%s: OVR unter 40" % who)
	if not (p.get("est", null) is Array):
		_fail("%s: Liste der Schätzwerte fehlt" % who)
	if String(p.get("pos", "")) == "G":
		for k: String in GK_ATTRS:
			if not p.has(k):
				_fail("%s: Torhüterwert %s fehlt" % [who, k])
	for bad: String in ["birth", "birthday", "birthdate", "license", "license_id", "address", "youth", "gender"]:
		if p.has(bad):
			_fail("%s: verbotenes Feld %s" % [who, bad])

func _check_data(GS) -> void:
	var ids := {}
	var pids := {}
	for t: Dictionary in GS.teams:
		if ids.has(t.id):
			_fail("Team doppelt: %s" % t.id)
		ids[t.id] = true
		if (t.players as Array).size() != 6:
			_fail("%s: Startsechs unvollständig" % t.name)
		if not t.has("strength"):
			_fail("%s: strength fehlt" % t.name)
			continue
		for k: String in STRENGTH:
			if not t.strength.has(k):
				_fail("%s: strength.%s fehlt" % [t.name, k])
		if float(t.rating) < 0.3 or float(t.rating) > 0.99:
			_fail("%s: rating %s" % [t.name, t.rating])
		for i in (t.players as Array).size():
			_check_player(t.players[i], t)
			pids[t.players[i].get("pid", -1)] = true
		for p: Dictionary in t.bench:
			_check_player(p, t)
			pids[p.get("pid", -1)] = true
		for p: Dictionary in t.spare_keepers:
			_check_player(p, t)
		if String(t.players[0].get("pos", "")) != "G":
			_fail("%s: erster Spieler ist kein Torhüter" % t.name)
	var hist: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tools/data/echt/players_history.json"))
	if hist == null:
		_fail("players_history.json nicht lesbar")
		return
	var allowed := ["s", "c", "l", "gp", "g", "a", "pim"]
	var rows := 0
	for pid: String in hist.players.keys():
		var e: Dictionary = hist.players[pid]
		for k: String in e.keys():
			if k not in ["name", "seasons"]:
				_fail("Verlauf %s: unerlaubtes Feld %s" % [pid, k])
		for r: Dictionary in e.seasons:
			rows += 1
			for k: String in r.keys():
				if k not in allowed:
					_fail("Verlauf %s: unerlaubtes Feld %s" % [pid, k])
	print("Verlauf: %d Spieler, %d Saisonzeilen" % [hist.players.size(), rows])

## Eine Partie ohne Remis. Liefert [Tore Stark, Tore Schwach, Sieg Stark, Schüsse gesamt].
func _play(strong: Dictionary, weak: Dictionary, seed_: int, strong_home: bool) -> Array:
	var c := {"teams": [strong, weak] if strong_home else [weak, strong], "humans": [false, false], "diff": [2, 2], "period_sec": 180.0, "seed": seed_, "allow_draw": false}
	var s := MatchSim.new(c)
	var steps := 0
	while s.phase != MatchSim.Phase.FULL_TIME and steps < 60 * 900:
		s.tick(1.0 / 60.0)
		steps += 1
		if s.so_pending and s.phase_t > 0.5:
			s.so_advance()
	var a := 0 if strong_home else 1
	var b := 1 - a
	var win: bool = s.score[a] > s.score[b] or (s.score[a] == s.score[b] and s.so_score[a] > s.so_score[b])
	return [s.score[a], s.score[b], win, s.shots[0] + s.shots[1]]

## strong gegen weak über n Partien, Heimrecht wechselt.
func _series(strong: Dictionary, weak: Dictionary, n: int, base: int) -> Dictionary:
	var wins := 0
	var goals := 0
	var shots := 0
	var regular := 0
	for i in n:
		var r := _play(strong, weak, base + i, i % 2 == 0)
		goals += int(r[0]) + int(r[1])
		shots += int(r[3])
		if r[2]:
			wins += 1
		if int(r[0]) != int(r[1]):
			regular += 1
	return {"wins": wins, "n": n, "rate": float(wins) / n, "goals": float(goals) / n, "shots": float(shots) / n, "regular": regular}

func _pick(GS, league_ids: Array, strongest: bool) -> Dictionary:
	var best: Dictionary = {}
	for t: Dictionary in GS.teams:
		if int(t.league) not in league_ids:
			continue
		if best.is_empty() or (float(t.rating) > float(best.rating)) == strongest and float(t.rating) != float(best.rating):
			best = t
	return best

func _init() -> void:
	var GS = load("res://src/core/game_state.gd").new()
	GS._build_teams()
	var n := 40
	var only_sim := false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--spiele="):
			n = int(a.get_slice("=", 1))
		elif a == "--nur-sim":
			only_sim = true
	if not only_sim:
		_check_data(GS)
	var strong := _pick(GS, [2447], true)
	var weak := _pick(GS, [2449, 2450], false)
	var main := _series(strong, weak, n, 5000)
	print("Stark %s (%.3f) gegen schwach %s (%.3f): %d/%d Siege = %.1f %%, %.2f Tore, %.1f Schüsse je Partie" % [strong.name, strong.rating, weak.name, weak.rating, main.wins, main.n, main.rate * 100.0, main.goals, main.shots])
	var mid_1 := _pick(GS, [2447], false)
	var top_2 := _pick(GS, [2449, 2450], true)
	var close := _series(mid_1, top_2, n / 2, 7000)
	print("Schwächstes 1.-FBL-Team %s (%.3f) gegen stärkstes 2.-FBL-Team %s (%.3f): %d/%d Siege, %.2f Tore" % [mid_1.name, mid_1.rating, top_2.name, top_2.rating, close.wins, close.n, close.goals])
	if not only_sim:
		if main.rate <= 0.8:
			_fail("Stark gegen schwach nur %.1f %%" % (main.rate * 100.0))
		if main.goals < 3.0 or main.goals > 8.0 or close.goals < 3.0 or close.goals > 8.0:
			_fail("Tore je Partie außerhalb 3 bis 8: %.2f / %.2f" % [main.goals, close.goals])
	print("daten_test: ", "OK" if fails == 0 else "%d FEHLER" % fails)
	quit(1 if fails > 0 else 0)
